import { icons } from './ui/icons.js';
import { serializeObsidianRecipe, slugify } from './lib/markdown.js';
import { parseIngredientLine, scaleIngredient } from './lib/scaling.js';
import {
  calculateRecipeNutrition,
  loadCustomNutritionDb,
  saveCustomNutritionEntry,
  deleteCustomNutritionEntry,
  searchOpenFoodFacts
} from './lib/nutrition.js';
import {
  loadLocalRecipes,
  loadServerVaultRecipes,
  saveLocalRecipes,
  supportsFileSystemAccess,
  connectObsidianVault,
  connectGitHubVault,
  disconnectGitHubVault,
  getSavedGitHubConfig,
  isGitHubConnected,
  getSavedDirHandle,
  getActiveVaultName,
  disconnectVault,
  writeRecipeToVault,
  deleteRecipeFromVault,
  syncAllRecipesToVault,
  importMarkdownFiles,
  downloadRecipeMarkdown
} from './lib/storage.js';
import { wakeLockManager } from './lib/wakelock.js';
import { tokenizeStepTimers, formatTimerSeconds, timerManager } from './lib/timers.js';
import { importRecipeFromUrl, importRecipeFromText } from './lib/importer.js';
import {
  getTodoistConfig,
  saveTodoistConfig,
  clearTodoistConfig,
  fetchTodoistProjects,
  sendIngredientsToTodoist
} from './lib/todoist.js';

const appEl = document.getElementById('app');
const mdFileInput = document.getElementById('md-file-input');
const mdFolderInput = document.getElementById('md-folder-input');

const DEVICE_PREF_KEY = 'rezepte_device_pref_v1';

function detectDevice() {
  const ua = typeof navigator !== 'undefined' ? navigator.userAgent || '' : '';
  const w = typeof window !== 'undefined' ? window.innerWidth : 1280;
  const isIPhoneUA = /iPhone|iPod/i.test(ua);
  const isIPadUA =
    /iPad/i.test(ua) ||
    (typeof navigator !== 'undefined' && navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  if (isIPhoneUA || w <= 640) return 'iphone';
  if (isIPadUA || w <= 1120) return 'ipad';
  return 'desktop';
}

function loadDevicePref() {
  try {
    const saved = localStorage.getItem(DEVICE_PREF_KEY);
    if (['auto', 'iphone', 'ipad', 'desktop'].includes(saved)) return saved;
  } catch { /* ignore */ }
  return 'auto';
}

function saveDevicePref(pref) {
  try {
    localStorage.setItem(DEVICE_PREF_KEY, pref);
  } catch { /* ignore */ }
}

const state = {
  recipes: loadLocalRecipes(),
  selectedId: null,
  searchQuery: '',
  selectedCategory: 'Alle',
  servingsMap: new Map(),
  checkedIngredients: new Set(),
  activeStepMap: new Map(),
  doneSteps: new Set(),
  cookMode: false,
  devicePref: loadDevicePref(),
  detectedDevice: detectDevice(),
  iphoneScreen: 'detail', // 'list' | 'detail'
  iphoneTab: 'ingredients', // 'ingredients' | 'directions' | 'nutrition' | 'info'
  iphoneStepFocus: true, // Step-by-step kitchen stand mode on iPhone
  wakeLock: {
    supported: wakeLockManager.isSupported(),
    active: wakeLockManager.isActive(),
    desired: false
  },
  timers: [],
  vaultName: getActiveVaultName(),
  savedVaultHandle: null,
  githubSyncLoading: false,
  githubSyncError: '',
  todoistProjects: [],
  todoistLoading: false,
  todoistError: '',
  showNutritionBreakdown: false,
  showMarkdownPreview: false,
  modal: null,
  editorImageDraft: null,
  offSearchResults: [],
  offSearchLoading: false,
  offSearchError: '',
  importLoading: false,
  importError: '',
  toast: null
};

if (state.recipes.length > 0) {
  state.selectedId = state.recipes[0].id;
}

function getEffectiveDevice() {
  return state.devicePref === 'auto' ? state.detectedDevice : state.devicePref;
}

function isSimulatedFrame() {
  return state.devicePref !== 'auto' && state.detectedDevice === 'desktop' && state.devicePref !== 'desktop';
}

let toastTimer = null;
function showToast(msg) {
  state.toast = msg;
  renderToastOnly();
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => {
    state.toast = null;
    renderToastOnly();
  }, 3000);
}

function escapeHtml(str) {
  return String(str ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function getSelectedRecipe() {
  return state.recipes.find((r) => r.id === state.selectedId) || state.recipes[0] || null;
}

function getCurrentServings(recipe) {
  if (!recipe) return 4;
  return state.servingsMap.get(recipe.id) || Number(recipe.servings) || 4;
}

function getAllCategories() {
  const counts = new Map();
  for (const r of state.recipes) {
    for (const c of r.categories || []) {
      counts.set(c, (counts.get(c) || 0) + 1);
    }
  }
  return Array.from(counts.entries()).sort((a, b) => b[1] - a[1]);
}

function getFilteredRecipes() {
  const q = state.searchQuery.trim().toLowerCase();
  return state.recipes.filter((r) => {
    if (state.selectedCategory === 'Favoriten' && !r.favorite) return false;
    if (
      state.selectedCategory !== 'Alle' &&
      state.selectedCategory !== 'Favoriten' &&
      !(r.categories || []).includes(state.selectedCategory)
    ) {
      return false;
    }
    if (!q) return true;
    return (
      r.title.toLowerCase().includes(q) ||
      (r.categories || []).some((c) => c.toLowerCase().includes(q)) ||
      (r.ingredients || []).some((i) => i.toLowerCase().includes(q))
    );
  });
}

function renderDeviceSwitcher(compact = false) {
  const autoHint = state.detectedDevice === 'iphone' ? 'iPhone' : state.detectedDevice === 'ipad' ? 'iPad' : 'Mac';
  const items = [
    { id: 'auto', label: compact ? 'Auto' : `Auto (${autoHint})`, icon: '' },
    { id: 'iphone', label: 'iPhone', icon: icons.smartphone(13) },
    { id: 'ipad', label: 'iPad', icon: icons.tablet(13) },
    { id: 'desktop', label: 'Mac', icon: icons.monitor(13) }
  ];
  return `
    <div class="device-segmented" role="group" aria-label="Geräteansicht wählen">
      ${items
        .map(
          (it) => `
        <button
          class="device-seg-btn ${state.devicePref === it.id ? 'active' : ''}"
          data-set-device="${it.id}"
          title="Ansicht: ${it.label}"
        >
          ${it.icon}<span>${it.label}</span>
        </button>
      `
        )
        .join('')}
    </div>
  `;
}

function renderInlineMarkdown(text) {
  let html = escapeHtml(text);
  // Bold (**text** or __text__)
  html = html.replace(/\*\*([^*]+?)\*\*/g, '<strong>$1</strong>');
  html = html.replace(/__([^_]+?)__/g, '<strong>$1</strong>');
  // Italic (*text*)
  html = html.replace(/(^|[\s(])\*([^*\n]+?)\*(?=[\s.,;:!?)]|$)/g, '$1<em>$2</em>');
  // Inline code (`text`)
  html = html.replace(/`([^`]+?)`/g, '<code>$1</code>');
  return html;
}

function renderStepWithTimers(text, stepIdx) {
  const segments = tokenizeStepTimers(text);
  const timerHtmlMap = [];
  const combined = segments
    .map((seg) => {
      if (seg.type === 'timer') {
        const idx = timerHtmlMap.length;
        timerHtmlMap.push(
          `<button class="inline-timer-chip" data-start-timer="${seg.seconds}" data-timer-label="Schritt ${stepIdx + 1}: ${escapeHtml(seg.label)}" title="Timer starten">${icons.timer(13)} ${escapeHtml(seg.label)}</button>`
        );
        return `@@TIMER${idx}@@`;
      }
      return seg.value;
    })
    .join('');

  let rendered = renderInlineMarkdown(combined);
  timerHtmlMap.forEach((btnHtml, idx) => {
    rendered = rendered.replace(`@@TIMER${idx}@@`, btnHtml);
  });
  return rendered;
}

function renderWakeLockPill(compact = false) {
  const wlActive = state.wakeLock.active || state.wakeLock.desired;
  const label = compact
    ? wlActive
      ? 'Wach'
      : 'Ruhe'
    : wlActive
      ? 'Bildschirm bleibt an'
      : 'Ruhezustand zulassen';
  return `
    <button
      class="wakelock-pill ${wlActive ? 'active' : ''}"
      id="wakelock-toggle-btn"
      data-action="toggle-wakelock"
      title="Verhindert den Ruhezustand beim Kochen (Screen Wake Lock API)"
    >
      ${wlActive ? icons.sun(14) : icons.moon(14)}
      <span>${label}</span>
    </button>
  `;
}

function renderIngredientsListHtml(recipe, factor) {
  return (recipe.ingredients || [])
    .map((rawLine, idx) => {
      const parsed = parseIngredientLine(rawLine);
      if (parsed.isGroup) {
        return `<li class="ingredient-group">${escapeHtml(parsed.groupTitle)}</li>`;
      }
      const scaled = scaleIngredient(parsed, factor);
      const key = `${recipe.id}::${idx}`;
      const checked = state.checkedIngredients.has(key);
      const qtyPart = [scaled.displayAmount, scaled.unit].filter(Boolean).join(' ');

      return `
        <li class="ingredient-item ${checked ? 'checked' : ''}" data-toggle-ingredient="${escapeHtml(key)}">
          <span class="check-circle">${checked ? icons.check(12) : ''}</span>
          <span>
            ${qtyPart ? `<span class="ing-qty">${escapeHtml(qtyPart)}</span>` : ''}
            <span>${renderInlineMarkdown(scaled.name)}</span>
          </span>
        </li>
      `;
    })
    .join('');
}

function renderScalerHtml(recipe, currentServings) {
  const baseServings = Number(recipe.servings) || 4;
  const factor = currentServings / baseServings;
  const multipliers = [
    { label: '½×', value: 0.5 },
    { label: '1×', value: 1 },
    { label: '1,5×', value: 1.5 },
    { label: '2×', value: 2 },
    { label: '3×', value: 3 }
  ];

  return `
    <div class="scaler-card">
      <div class="card-kicker">
        <span>Portionsgröße</span>
        ${
          currentServings !== baseServings
            ? `<button class="btn btn-sm btn-ghost" data-set-servings="${baseServings}" style="padding:2px 6px;font-size:0.72rem;">Reset (${baseServings})</button>`
            : ''
        }
      </div>
      <div class="scaler-stepper">
        <button class="step-btn" id="servings-dec" data-step-servings="-1" aria-label="Weniger Portionen">−</button>
        <div class="servings-readout" id="servings-readout">${currentServings} ${currentServings === 1 ? 'Portion' : 'Portionen'}</div>
        <button class="step-btn" id="servings-inc" data-step-servings="1" aria-label="Mehr Portionen">+</button>
      </div>
      <div class="multiplier-row">
        ${multipliers
          .map((m) => {
            const target = Math.max(0.5, Math.round(baseServings * m.value * 2) / 2);
            const isAct = Math.abs(factor - m.value) < 0.01;
            return `<button class="mult-btn ${isAct ? 'active' : ''}" data-set-servings="${target}">${m.label}</button>`;
          })
          .join('')}
      </div>
    </div>
  `;
}

function renderNutritionCardHtml(nutrition, alwaysExpand = false) {
  const expanded = alwaysExpand || state.showNutritionBreakdown;
  return `
    <div class="nutrition-card">
      <div class="card-kicker">
        <span>Kalorien &amp; Gewicht · ${nutrition.coverage}% erkannt</span>
        ${
          alwaysExpand
            ? ''
            : `<button class="btn btn-sm btn-ghost" id="toggle-nutrition-details" data-action="toggle-nutrition-breakdown" style="padding:2px 8px;">${
                expanded ? 'Weniger' : 'Aufschlüsselung'
              }</button>`
        }
      </div>
      <div class="nutrition-summary">
        <div class="nutrition-primary">
          <div>
            <span class="kcal-big" id="kcal-per-serving">${nutrition.perServing.kcal}</span>
            <span class="kcal-unit">kcal / Portion</span>
          </div>
          <div class="nutrition-secondary-stats">
            <span><strong>${nutrition.total.kcal}</strong> kcal gesamt</span>
            <span><strong>${nutrition.total.grams} g</strong> Gewicht</span>
            <span><strong>${nutrition.per100g.kcal}</strong> kcal / 100 g</span>
          </div>
        </div>
        <div class="macro-pills">
          <span class="macro-pill">Eiweiß <strong>${nutrition.perServing.protein} g</strong></span>
          <span class="macro-pill">KH <strong>${nutrition.perServing.carbs} g</strong></span>
          <span class="macro-pill">Fett <strong>${nutrition.perServing.fat} g</strong></span>
        </div>
      </div>

      ${
        expanded
          ? `
        <div class="nutrition-breakdown">
          <table class="nutrition-table">
            <thead>
              <tr>
                <th>Zutat</th>
                <th>Menge</th>
                <th class="num">Gewicht</th>
                <th class="num">Kalorien</th>
                <th class="num">Datenbank</th>
              </tr>
            </thead>
            <tbody>
              ${nutrition.items
                .map(
                  (it) => `
                <tr>
                  <td>${escapeHtml(it.name)}</td>
                  <td>${escapeHtml(it.displayAmount || '–')}</td>
                  <td class="num">${it.grams} g</td>
                  <td class="num"><strong>${it.kcal} kcal</strong></td>
                  <td class="num">
                    ${
                      it.matched
                        ? `<span style="color:var(--sage);font-size:0.75rem;">${escapeHtml(it.matched.name)}</span>`
                        : `<button class="unmatched-badge" data-lookup-ingredient="${escapeHtml(it.name)}">+ Zuordnen</button>`
                    }
                  </td>
                </tr>
              `
                )
                .join('')}
            </tbody>
          </table>
        </div>
      `
          : ''
      }
    </div>
  `;
}

// ============================================================================
// Dedicated iPhone Kitchen View
// ============================================================================

function renderIPhoneApp(recipe) {
  const filtered = getFilteredRecipes();
  const categories = getAllCategories();

  if (state.iphoneScreen === 'list' || !recipe) {
    return `
      <div class="iphone-shell">
        <header class="ios-navbar">
          <div class="brand">
            <img src="./icons/icon.svg" alt="Rezepte" class="brand-icon" style="width:28px;height:28px;" />
            <span class="brand-name" style="font-size:1.12rem;">Rezepte</span>
          </div>
          <div style="display:flex;gap:6px;align-items:center;">
            <button class="btn btn-sm btn-secondary" data-action="open-import">${icons.link(14)}</button>
            <button class="btn btn-sm btn-primary" data-action="open-editor-new">${icons.plus(14)} Neu</button>
          </div>
        </header>

        <div class="ios-list-view">
          <div class="search-box">
            ${icons.search(15)}
            <input id="recipe-search" type="search" placeholder="Rezept oder Zutat suchen…" value="${escapeHtml(state.searchQuery)}" />
          </div>

          <div class="category-strip" style="padding:0;">
            <button class="cat-chip ${state.selectedCategory === 'Alle' ? 'active' : ''}" data-category="Alle">Alle (${state.recipes.length})</button>
            <button class="cat-chip ${state.selectedCategory === 'Favoriten' ? 'active' : ''}" data-category="Favoriten">Favoriten</button>
            ${categories
              .map(
                ([cat, count]) =>
                  `<button class="cat-chip ${state.selectedCategory === cat ? 'active' : ''}" data-category="${escapeHtml(cat)}">${escapeHtml(cat)} (${count})</button>`
              )
              .join('')}
          </div>

          ${filtered
            .map((r) => {
              const nut = calculateRecipeNutrition(r);
              return `
                <button class="ios-recipe-card" data-select-recipe="${escapeHtml(r.id)}">
                  ${
                    r.image
                      ? `<img class="ios-recipe-card-img" src="${escapeHtml(r.image)}" alt="${escapeHtml(r.title)}" loading="lazy" />`
                      : ''
                  }
                  <div class="ios-recipe-card-body">
                    <div class="ios-recipe-card-title">${escapeHtml(r.title)}</div>
                    <div class="ios-recipe-card-meta">
                      <span class="kcal-mini">${nut.perServing.kcal} kcal / Portion</span>
                      ${r.cookTime ? `<span>· ${escapeHtml(r.cookTime)}</span>` : ''}
                      <span>· ${r.servings} Port.</span>
                    </div>
                  </div>
                </button>
              `;
            })
            .join('')}

          <div class="vault-card" style="margin:6px 0 0;">
            <div class="vault-card-top">
              <div class="vault-status">
                <span class="status-dot ${state.vaultName ? 'connected' : ''}"></span>
                <span>${state.vaultName ? escapeHtml(state.vaultName) : 'Obsidian / GitHub'}</span>
              </div>
              <div style="display:flex;gap:6px;">
                ${
                  isGitHubConnected()
                    ? `<button class="btn btn-sm btn-secondary" data-action="pull-github" ${state.githubSyncLoading ? 'disabled' : ''}>${state.githubSyncLoading ? 'Lädt…' : 'Sync'}</button>`
                    : ''
                }
                <button class="btn btn-sm btn-secondary" data-action="open-github-sync">GitHub</button>
              </div>
            </div>
          </div>

          ${
            !isSimulatedFrame()
              ? `<div style="display:flex;justify-content:center;padding-top:8px;">${renderDeviceSwitcher(true)}</div>`
              : ''
          }
        </div>
      </div>
    `;
  }

  // iPhone Detail / Kitchen Stand View
  const baseServings = Number(recipe.servings) || 4;
  const currentServings = getCurrentServings(recipe);
  const factor = currentServings / baseServings;
  const nutrition = calculateRecipeNutrition(recipe, currentServings);
  const activeStep = Math.min(state.activeStepMap.get(recipe.id) ?? 0, Math.max(0, recipe.directions.length - 1));

  let tabBody = '';
  if (state.iphoneTab === 'ingredients') {
    tabBody = `
      <div style="display:flex;flex-direction:column;gap:14px;">
        ${renderScalerHtml(recipe, currentServings)}
        <section class="panel" style="padding:16px;">
          <div class="panel-header" style="margin-bottom:10px;">
            <h2 class="panel-title" style="font-size:1.1rem;">Zutaten</h2>
            <div style="display:flex;gap:6px;align-items:center;">
              <button class="btn btn-sm btn-secondary" data-action="open-todoist-modal">An Todoist</button>
              <button class="btn btn-sm btn-ghost" data-action="clear-checked-ingredients">Zurücksetzen</button>
            </div>
          </div>
          <ul class="ingredient-list">${renderIngredientsListHtml(recipe, factor)}</ul>
        </section>
      </div>
    `;
  } else if (state.iphoneTab === 'directions') {
    const totalSteps = recipe.directions.length;
    const stepText = recipe.directions[activeStep] || '';
    tabBody = `
      <div style="display:flex;flex-direction:column;gap:14px;">
        <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;">
          <span style="font-size:0.78rem;color:var(--ink-muted);font-weight:600;">Küchenständer-Ansicht</span>
          <button class="btn btn-sm btn-secondary" data-action="toggle-iphone-step-focus">
            ${state.iphoneStepFocus ? `${icons.list(14)} Alle Schritte` : `${icons.smartphone(14)} Fokus-Schritt`}
          </button>
        </div>

        ${
          state.iphoneStepFocus && totalSteps > 0
            ? `
          <div class="ios-stand-card">
            <div class="ios-stand-progress">
              <span>Schritt ${activeStep + 1} von ${totalSteps}</span>
              <span style="color:var(--accent);">${Math.round(((activeStep + 1) / totalSteps) * 100)}%</span>
            </div>
            <div class="ios-stand-text">${renderStepWithTimers(stepText, activeStep)}</div>
            <div class="ios-stand-nav">
              <button class="btn btn-secondary" data-click-step="${Math.max(0, activeStep - 1)}" ${activeStep === 0 ? 'disabled style="opacity:0.4;"' : ''}>
                ${icons.arrowLeft(15)} Zurück
              </button>
              <button class="btn btn-primary" data-click-step="${Math.min(totalSteps - 1, activeStep + 1)}" ${activeStep >= totalSteps - 1 ? 'disabled style="opacity:0.4;"' : ''}>
                Weiter ${icons.chevronRight(15)}
              </button>
            </div>
          </div>
        `
            : `
          <ol class="step-list">
            ${(recipe.directions || [])
              .map((step, idx) => {
                const key = `${recipe.id}::step::${idx}`;
                const isDone = state.doneSteps.has(key);
                const isActive = activeStep === idx && !isDone;
                return `
                <li class="step-item ${isActive ? 'active-step' : ''} ${isDone ? 'done-step' : ''}" data-click-step="${idx}">
                  <span class="step-num" data-toggle-step-done="${escapeHtml(key)}">${isDone ? icons.check(14) : idx + 1}</span>
                  <div class="step-text">${renderStepWithTimers(step, idx)}</div>
                </li>
              `;
              })
              .join('')}
          </ol>
        `
        }
      </div>
    `;
  } else if (state.iphoneTab === 'nutrition') {
    tabBody = `
      <div style="display:flex;flex-direction:column;gap:14px;">
        ${renderNutritionCardHtml(nutrition, true)}
        <button class="btn btn-secondary" data-action="open-nutrition-modal" style="width:100%;">
          ${icons.database(15)} Open Food Facts / Eigene Zutat
        </button>
      </div>
    `;
  } else {
    tabBody = `
      <div style="display:flex;flex-direction:column;gap:14px;">
        <section class="panel" style="padding:16px;">
          <div class="panel-header"><h2 class="panel-title" style="font-size:1.1rem;">Notizen &amp; Aktionen</h2></div>
          <p class="notes-text" style="margin-bottom:14px;">${renderInlineMarkdown(recipe.notes || 'Keine Notizen hinterlegt.')}</p>
          <div style="display:flex;flex-wrap:wrap;gap:8px;">
            <button class="btn btn-secondary" data-action="open-editor-current">${icons.edit(14)} Bearbeiten</button>
            <button class="btn btn-secondary" data-action="export-md">${icons.download(14)} .md laden</button>
            <button class="btn btn-secondary" data-action="copy-md">Markdown kopieren</button>
          </div>
        </section>
        <section class="panel" style="padding:16px;">
          <div class="panel-header"><h2 class="panel-title" style="font-size:1.05rem;">Obsidian Markdown</h2></div>
          <pre class="md-preview">${escapeHtml(serializeObsidianRecipe(recipe))}</pre>
        </section>
        ${
          !isSimulatedFrame()
            ? `<div style="display:flex;justify-content:center;">${renderDeviceSwitcher(true)}</div>`
            : ''
        }
      </div>
    `;
  }

  return `
    <div class="iphone-shell">
      <header class="ios-navbar">
        <button class="ios-back-btn" data-action="iphone-back">${icons.arrowLeft(18)} Rezepte</button>
        <div style="display:flex;align-items:center;gap:6px;">
          ${renderWakeLockPill(true)}
        </div>
      </header>

      ${
        recipe.image && state.iphoneTab !== 'directions'
          ? `<div class="ios-detail-hero"><img src="${escapeHtml(recipe.image)}" alt="${escapeHtml(recipe.title)}" /></div>`
          : ''
      }

      <div class="ios-detail-header">
        <h1 class="ios-detail-title">${escapeHtml(recipe.title)}</h1>
        <div class="ios-detail-sub">
          <span>${currentServings} Port. · ${nutrition.perServing.kcal} kcal/Port. · ${recipe.cookTime || recipe.prepTime || ''}</span>
        </div>
      </div>

      <main class="ios-tab-content">
        ${tabBody}
      </main>

      <nav class="ios-tabbar" aria-label="Rezept-Bereiche">
        <button class="ios-tab-btn ${state.iphoneTab === 'ingredients' ? 'active' : ''}" data-iphone-tab="ingredients">
          ${icons.list(18)}<span>Zutaten</span>
        </button>
        <button class="ios-tab-btn ${state.iphoneTab === 'directions' ? 'active' : ''}" data-iphone-tab="directions">
          ${icons.chef(18)}<span>Kochen</span>
        </button>
        <button class="ios-tab-btn ${state.iphoneTab === 'nutrition' ? 'active' : ''}" data-iphone-tab="nutrition">
          ${icons.flame(18)}<span>Kalorien</span>
        </button>
        <button class="ios-tab-btn ${state.iphoneTab === 'info' ? 'active' : ''}" data-iphone-tab="info">
          ${icons.book(18)}<span>Obsidian</span>
        </button>
      </nav>
    </div>
  `;
}

// ============================================================================
// Desktop & iPad Split-View Layout
// ============================================================================

function renderSidebar() {
  const categories = getAllCategories();
  const filtered = getFilteredRecipes();
  const activeRecipe = getSelectedRecipe();

  const vaultSection = state.vaultName
    ? `
      <div class="vault-card-top">
        <div class="vault-status" title="${escapeHtml(state.vaultName)}">
          <span class="status-dot connected"></span>
          <span>${escapeHtml(state.vaultName)}</span>
        </div>
        <button class="btn btn-sm btn-ghost" data-action="disconnect-vault">Trennen</button>
      </div>
      <div class="vault-buttons">
        ${
          isGitHubConnected()
            ? `<button class="btn btn-sm btn-secondary" data-action="pull-github" ${state.githubSyncLoading ? 'disabled' : ''}>${state.githubSyncLoading ? 'Lädt…' : 'Von GitHub laden'}</button>`
            : `<button class="btn btn-sm btn-secondary" data-action="sync-vault">${icons.upload(14)} Alle in Vault speichern</button>`
        }
        <button class="btn btn-sm btn-ghost" data-action="open-github-sync">GitHub-Sync</button>
      </div>
    `
    : `
      <div class="vault-card-top">
        <div class="vault-status">
          <span class="status-dot"></span>
          <span>Obsidian Vault / GitHub</span>
        </div>
      </div>
      <div class="vault-buttons">
        <button class="btn btn-sm btn-secondary" data-action="open-github-sync">GitHub verbinden</button>
        ${
          supportsFileSystemAccess()
            ? `<button class="btn btn-sm btn-secondary" id="connect-vault-btn" data-action="connect-vault">${icons.folder(14)} ${
                state.savedVaultHandle ? `„${escapeHtml(state.savedVaultHandle.name)}“ öffnen` : 'Ordner'
              }</button>`
            : ''
        }
        <button class="btn btn-sm btn-secondary" data-action="import-md-files">${icons.upload(14)} .md</button>
      </div>
    `;

  return `
    <aside class="sidebar" aria-label="Rezeptliste und Navigation">
      <div class="sidebar-header">
        <div class="brand">
          <img src="./icons/icon.svg" alt="Rezepte" class="brand-icon" />
          <div>
            <div class="brand-name">Rezepte</div>
            <div class="brand-sub">Obsidian Kochbuch</div>
          </div>
        </div>
      </div>

      <div class="sidebar-actions">
        <button class="btn btn-primary" id="new-recipe-btn" data-action="open-editor-new">
          ${icons.plus(15)} Neues Rezept
        </button>
        <button class="btn btn-secondary" id="import-url-btn" data-action="open-import" title="URL oder Markdown importieren">
          ${icons.link(15)} Import
        </button>
      </div>

      <div class="sidebar-search">
        <div class="search-box">
          ${icons.search(15)}
          <input id="recipe-search" type="search" placeholder="Rezept oder Zutat suchen…" value="${escapeHtml(state.searchQuery)}" />
        </div>
      </div>

      <div class="vault-card">${vaultSection}</div>

      <div class="category-strip" role="tablist">
        <button class="cat-chip ${state.selectedCategory === 'Alle' ? 'active' : ''}" data-category="Alle">Alle (${state.recipes.length})</button>
        <button class="cat-chip ${state.selectedCategory === 'Favoriten' ? 'active' : ''}" data-category="Favoriten">Favoriten</button>
        ${categories
          .map(
            ([cat, count]) =>
              `<button class="cat-chip ${state.selectedCategory === cat ? 'active' : ''}" data-category="${escapeHtml(cat)}">${escapeHtml(cat)} (${count})</button>`
          )
          .join('')}
      </div>

      <div class="recipe-list" role="listbox">
        ${
          filtered.length === 0
            ? `<div style="padding:18px 10px;text-align:center;color:var(--ink-muted);font-size:0.84rem;">Keine passenden Rezepte.</div>`
            : filtered
                .map((r) => {
                  const nut = calculateRecipeNutrition(r);
                  const isActive = activeRecipe && activeRecipe.id === r.id;
                  const timeLabel = r.cookTime || r.prepTime || '';
                  return `
                  <button class="recipe-list-item ${isActive ? 'active' : ''}" data-select-recipe="${escapeHtml(r.id)}">
                    <div class="recipe-thumb">
                      ${
                        r.image
                          ? `<img src="${escapeHtml(r.image)}" alt="" loading="lazy" />`
                          : escapeHtml(r.title.slice(0, 1).toUpperCase())
                      }
                    </div>
                    <div class="recipe-list-meta">
                      <div class="recipe-list-title">${escapeHtml(r.title)}</div>
                      <div class="recipe-list-sub">
                        <span class="kcal-mini">${nut.perServing.kcal} kcal</span>
                        ${timeLabel ? `<span>· ${escapeHtml(timeLabel)}</span>` : ''}
                      </div>
                    </div>
                  </button>
                `;
                })
                .join('')
        }
      </div>
    </aside>
  `;
}

function renderTopbar(recipe, showSwitcher) {
  const compact = getEffectiveDevice() === 'ipad' || window.innerWidth < 1200;
  return `
    <header class="topbar">
      <div class="topbar-left">
        ${
          state.cookMode
            ? `<button class="btn btn-secondary" id="exit-cook-mode-btn" data-action="toggle-cook-mode">${icons.arrowLeft(15)} Kochmodus beenden</button>`
            : `<button class="btn btn-ghost btn-sm" id="nutrition-db-btn" data-action="open-nutrition-modal">${icons.database(15)} Nährwert-DB</button>`
        }
        ${showSwitcher ? renderDeviceSwitcher(compact) : ''}
      </div>
      <div class="topbar-right">
        ${renderWakeLockPill(compact)}
        ${
          recipe && !state.cookMode
            ? `<button class="btn btn-sage" id="enter-cook-mode-btn" data-action="toggle-cook-mode">${icons.chef(15)} Kochmodus</button>`
            : ''
        }
      </div>
    </header>
  `;
}

function renderRecipeDetail(recipe) {
  if (!recipe) {
    return `
      <div class="empty-state">
        <h2>Noch keine Rezepte vorhanden</h2>
        <button class="btn btn-primary" data-action="open-editor-new" style="margin-top:12px;">${icons.plus(15)} Neues Rezept</button>
      </div>
    `;
  }

  const baseServings = Number(recipe.servings) || 4;
  const currentServings = getCurrentServings(recipe);
  const factor = currentServings / baseServings;
  const nutrition = calculateRecipeNutrition(recipe, currentServings);
  const activeStep = state.activeStepMap.get(recipe.id) ?? 0;

  const starsHtml = [1, 2, 3, 4, 5]
    .map(
      (n) =>
        `<button class="${n <= (recipe.rating || 0) ? 'filled' : ''}" data-set-rating="${n}" aria-label="${n} Sterne">${icons.star(15, n <= (recipe.rating || 0))}</button>`
    )
    .join('');

  const heroHtml = state.cookMode
    ? `
      <div style="margin-bottom:18px;display:flex;align-items:center;gap:16px;">
        ${
          recipe.image
            ? `<img src="${escapeHtml(recipe.image)}" alt="${escapeHtml(recipe.title)}" style="width:76px;height:76px;border-radius:12px;object-fit:cover;flex-shrink:0;" />`
            : ''
        }
        <div>
          <h1 class="recipe-title" style="margin:0;">${escapeHtml(recipe.title)}</h1>
          <div style="font-size:0.86rem;color:var(--ink-secondary);margin-top:4px;">
            ${currentServings} ${currentServings === 1 ? 'Portion' : 'Portionen'} · ${nutrition.perServing.kcal} kcal / Portion
          </div>
        </div>
      </div>
    `
    : `
      <section class="recipe-hero ${recipe.image ? '' : 'no-image'}">
        ${
          recipe.image
            ? `<div class="recipe-hero-media"><img src="${escapeHtml(recipe.image)}" alt="${escapeHtml(recipe.title)}" /></div>`
            : ''
        }
        <div class="recipe-hero-body">
          <div>
            <div class="recipe-tags">
              ${(recipe.categories || []).map((c) => `<span class="tag-pill">${escapeHtml(c)}</span>`).join('')}
              <span style="margin-left:auto;" class="recipe-rating">${starsHtml}</span>
            </div>
            <h1 class="recipe-title">${escapeHtml(recipe.title)}</h1>
          </div>

          <div class="recipe-meta-grid">
            <div class="meta-item">
              <span class="meta-label">Vorbereitung</span>
              <span class="meta-value">${icons.clock(14)} ${escapeHtml(recipe.prepTime || '–')}</span>
            </div>
            <div class="meta-item">
              <span class="meta-label">Kochzeit</span>
              <span class="meta-value">${icons.flame(14)} ${escapeHtml(recipe.cookTime || '–')}</span>
            </div>
            <div class="meta-item">
              <span class="meta-label">Portionen</span>
              <span class="meta-value">${icons.users(14)} ${currentServings}</span>
            </div>
          </div>

          <div class="hero-toolbar">
            <button class="btn btn-primary" data-action="toggle-cook-mode">${icons.chef(15)} Kochmodus</button>
            <button class="btn btn-secondary" data-action="toggle-favorite" style="${recipe.favorite ? 'color:var(--accent);border-color:var(--accent-border);background:var(--accent-soft);' : ''}">
              ${icons.heart(14, recipe.favorite)} ${recipe.favorite ? 'Favorit' : 'Merken'}
            </button>
            <button class="btn btn-secondary" data-action="open-editor-current">${icons.edit(14)} Bearbeiten</button>
            <button class="btn btn-secondary" data-action="export-md">${icons.download(14)} .md</button>
            <button class="btn btn-ghost btn-danger-ghost" data-action="delete-recipe" title="Rezept löschen">${icons.trash(14)}</button>
          </div>
        </div>
      </section>
    `;

  return `
    <main class="recipe-container">
      ${heroHtml}
      <section class="controls-grid">
        ${renderScalerHtml(recipe, currentServings)}
        ${renderNutritionCardHtml(nutrition, false)}
      </section>

      <div class="recipe-split">
        <section class="panel">
          <div class="panel-header">
            <h2 class="panel-title">Zutaten</h2>
            <div style="display:flex;gap:6px;align-items:center;">
              <button class="btn btn-sm btn-secondary" data-action="open-todoist-modal">An Todoist</button>
              <button class="btn btn-sm btn-ghost" data-action="clear-checked-ingredients">Zurücksetzen</button>
            </div>
          </div>
          <ul class="ingredient-list">${renderIngredientsListHtml(recipe, factor)}</ul>
        </section>

        <section class="panel">
          <div class="panel-header">
            <h2 class="panel-title">Zubereitung</h2>
            <span style="font-size:0.76rem;color:var(--ink-muted);">Zeitangaben anklicken für Timer</span>
          </div>
          <ol class="step-list">
            ${(recipe.directions || [])
              .map((step, idx) => {
                const key = `${recipe.id}::step::${idx}`;
                const isDone = state.doneSteps.has(key);
                const isActive = activeStep === idx && !isDone;
                return `
                <li class="step-item ${isActive ? 'active-step' : ''} ${isDone ? 'done-step' : ''}" data-click-step="${idx}">
                  <span class="step-num" data-toggle-step-done="${escapeHtml(key)}">${isDone ? icons.check(14) : idx + 1}</span>
                  <div class="step-text">${renderStepWithTimers(step, idx)}</div>
                </li>
              `;
              })
              .join('')}
          </ol>
        </section>
      </div>

      ${
        state.cookMode
          ? ''
          : `
        <div class="recipe-footer-panels">
          ${
            recipe.notes || recipe.source
              ? `
            <section class="panel">
              <div class="panel-header">
                <h2 class="panel-title">Notizen &amp; Quelle</h2>
                ${
                  recipe.source
                    ? /^https?:\/\//i.test(recipe.source)
                      ? `<a href="${escapeHtml(recipe.source)}" target="_blank" rel="noopener noreferrer" class="btn btn-sm btn-ghost">${icons.externalLink(13)} Quelle</a>`
                      : `<span style="font-size:0.8rem;color:var(--ink-muted);">Quelle: ${escapeHtml(recipe.source)}</span>`
                    : ''
                }
              </div>
              <p class="notes-text">${renderInlineMarkdown(recipe.notes || 'Keine Notizen hinterlegt.')}</p>
            </section>
          `
              : ''
          }
          <section class="panel">
            <div class="panel-header">
              <h2 class="panel-title">Obsidian Markdown (${escapeHtml(recipe.fileName || `${slugify(recipe.title)}.md`)})</h2>
              <div style="display:flex;gap:8px;">
                <button class="btn btn-sm btn-secondary" data-action="copy-md">Kopieren</button>
                <button class="btn btn-sm btn-ghost" data-action="toggle-md-preview">${state.showMarkdownPreview ? 'Ausblenden' : 'Vorschau'}</button>
              </div>
            </div>
            ${
              state.showMarkdownPreview
                ? `<pre class="md-preview">${escapeHtml(serializeObsidianRecipe(recipe))}</pre>`
                : `<p style="margin:0;font-size:0.82rem;color:var(--ink-muted);">Gespeichert im Obsidian-Format mit YAML-Frontmatter, Zutatenliste und Zubereitung.</p>`
            }
          </section>
        </div>
      `
      }
    </main>
  `;
}

// ============================================================================
// Timers & Modals (including Photo Upload!)
// ============================================================================

function renderTimerDockHtml() {
  if (!state.timers.length) return '';
  return `
    <div class="timer-dock" aria-label="Aktive Koch-Timer">
      ${state.timers
        .map(
          (t) => `
        <div class="timer-card ${t.finished ? 'finished' : ''}">
          <div class="timer-info">
            <div class="timer-label">${escapeHtml(t.label)} ${t.finished ? '– Fertig!' : ''}</div>
            <div class="timer-clock">${formatTimerSeconds(t.remaining)}</div>
          </div>
          <div class="timer-controls">
            ${
              !t.finished
                ? `<button class="timer-ctrl-btn" data-timer-toggle="${t.id}">${t.running ? icons.pause(13) : icons.play(13)}</button>`
                : ''
            }
            <button class="timer-ctrl-btn" data-timer-reset="${t.id}">${icons.rotateCcw(13)}</button>
            <button class="timer-ctrl-btn" data-timer-remove="${t.id}">${icons.close(13)}</button>
          </div>
        </div>
      `
        )
        .join('')}
    </div>
  `;
}

function renderModal() {
  if (!state.modal) return '';

  if (state.modal.type === 'editor') {
    const r = state.modal.recipe || {
      title: '',
      categories: ['Hauptgericht'],
      prepTime: '15 Min.',
      cookTime: '25 Min.',
      servings: 4,
      rating: 5,
      source: '',
      image: '',
      ingredients: [],
      directions: [],
      notes: ''
    };
    const isEdit = Boolean(state.modal.recipe);
    const currentImage = state.editorImageDraft !== null ? state.editorImageDraft : r.image || '';

    return `
      <div class="modal-backdrop" data-action="close-modal-backdrop">
        <form class="modal-dialog" id="recipe-editor-form">
          <div class="modal-header">
            <h2 class="modal-title">${isEdit ? 'Rezept bearbeiten' : 'Neues Rezept erstellen'}</h2>
            <button type="button" class="btn btn-icon btn-ghost" data-action="close-modal">${icons.close(18)}</button>
          </div>
          <div class="modal-body">
            <div class="form-grid">
              <div class="form-field full">
                <label for="ed-title">Titel *</label>
                <input id="ed-title" name="title" required value="${escapeHtml(r.title)}" placeholder="z. B. Cremiges Pilzrisotto" />
              </div>
              <div class="form-field full">
                <label>Foto vom Gericht (Datei hochladen oder URL)</label>
                <div class="photo-preview-row">
                  ${
                    currentImage
                      ? `<img class="photo-preview-thumb" src="${escapeHtml(currentImage)}" alt="Vorschau" />`
                      : `<div class="photo-preview-thumb" style="display:flex;align-items:center;justify-content:center;color:var(--ink-muted);">${icons.camera(18)}</div>`
                  }
                  <input id="ed-image" name="image" value="${escapeHtml(currentImage)}" placeholder="./images/... oder https://..." style="flex:1;" />
                  <label class="btn btn-sm btn-secondary" style="cursor:pointer;margin:0;">
                    ${icons.camera(14)} Foto wählen
                    <input id="ed-photo-file" type="file" accept="image/*" hidden />
                  </label>
                </div>
              </div>
              <div class="form-field">
                <label for="ed-categories">Kategorien (kommagetrennt)</label>
                <input id="ed-categories" name="categories" value="${escapeHtml((r.categories || []).join(', '))}" />
              </div>
              <div class="form-field">
                <label for="ed-servings">Portionen</label>
                <input id="ed-servings" name="servings" type="number" min="1" max="50" value="${Number(r.servings) || 4}" />
              </div>
              <div class="form-field">
                <label for="ed-prep">Vorbereitungszeit</label>
                <input id="ed-prep" name="prepTime" value="${escapeHtml(r.prepTime || '')}" />
              </div>
              <div class="form-field">
                <label for="ed-cook">Kochzeit</label>
                <input id="ed-cook" name="cookTime" value="${escapeHtml(r.cookTime || '')}" />
              </div>
              <div class="form-field full">
                <label for="ed-source">Quelle / URL</label>
                <input id="ed-source" name="source" value="${escapeHtml(r.source || '')}" />
              </div>
              <div class="form-field full">
                <label for="ed-ingredients">Zutaten (eine pro Zeile)</label>
                <textarea id="ed-ingredients" name="ingredients" rows="6">${escapeHtml((r.ingredients || []).join('\n'))}</textarea>
              </div>
              <div class="form-field full">
                <label for="ed-directions">Zubereitung (ein Schritt pro Zeile)</label>
                <textarea id="ed-directions" name="directions" rows="6">${escapeHtml((r.directions || []).join('\n'))}</textarea>
              </div>
              <div class="form-field full">
                <label for="ed-notes">Notizen</label>
                <textarea id="ed-notes" name="notes" rows="3">${escapeHtml(r.notes || '')}</textarea>
              </div>
            </div>
          </div>
          <div class="modal-footer">
            <button type="button" class="btn btn-secondary" data-action="close-modal">Abbrechen</button>
            <button type="submit" class="btn btn-primary">${isEdit ? 'Speichern' : 'Erstellen'}</button>
          </div>
        </form>
      </div>
    `;
  }

  if (state.modal.type === 'import') {
    return `
      <div class="modal-backdrop" data-action="close-modal-backdrop">
        <div class="modal-dialog">
          <div class="modal-header">
            <h2 class="modal-title">Rezept importieren</h2>
            <button type="button" class="btn btn-icon btn-ghost" data-action="close-modal">${icons.close(18)}</button>
          </div>
          <div class="modal-body">
            <form id="import-url-form" class="form-field">
              <label for="import-url-input">Von Website-URL importieren (Schema.org / JSON-LD)</label>
              <div style="display:flex;gap:8px;">
                <input id="import-url-input" type="url" placeholder="https://..." style="flex:1;" required />
                <button type="submit" class="btn btn-primary" ${state.importLoading ? 'disabled' : ''}>${state.importLoading ? 'Lädt…' : 'Abrufen'}</button>
              </div>
            </form>
            ${
              state.importError
                ? `<div style="padding:9px 12px;border-radius:8px;background:var(--danger-soft);color:var(--danger);font-size:0.83rem;">${escapeHtml(state.importError)}</div>`
                : ''
            }
            <form id="import-text-form" class="form-field" style="border-top:1px solid var(--border-subtle);padding-top:14px;">
              <label for="import-text-input">Oder Obsidian-Markdown / HTML direkt einfügen</label>
              <textarea id="import-text-input" rows="7"></textarea>
              <div style="display:flex;justify-content:space-between;margin-top:8px;">
                <button type="button" class="btn btn-sm btn-secondary" data-action="import-md-files">${icons.upload(14)} .md Datei wählen</button>
                <button type="submit" class="btn btn-primary">Importieren</button>
              </div>
            </form>
          </div>
        </div>
      </div>
    `;
  }

  if (state.modal.type === 'nutrition') {
    const customDb = loadCustomNutritionDb();
    const initialQuery = state.modal.query || '';
    return `
      <div class="modal-backdrop" data-action="close-modal-backdrop">
        <div class="modal-dialog">
          <div class="modal-header">
            <h2 class="modal-title">Nährwertdatenbank &amp; Open Food Facts</h2>
            <button type="button" class="btn btn-icon btn-ghost" data-action="close-modal">${icons.close(18)}</button>
          </div>
          <div class="modal-body">
            <form id="off-search-form" class="form-field">
              <label for="off-query">Online in Open Food Facts suchen (pro 100 g)</label>
              <div style="display:flex;gap:8px;">
                <input id="off-query" value="${escapeHtml(initialQuery)}" placeholder="z. B. Halloumi, Burrata…" style="flex:1;" />
                <button type="submit" class="btn btn-primary" ${state.offSearchLoading ? 'disabled' : ''}>${state.offSearchLoading ? 'Suche…' : 'Suchen'}</button>
              </div>
            </form>
            ${state.offSearchError ? `<div style="padding:9px 12px;border-radius:8px;background:var(--amber-soft);color:var(--amber);font-size:0.82rem;">${escapeHtml(state.offSearchError)}</div>` : ''}
            ${
              state.offSearchResults.length > 0
                ? `<div class="off-results">${state.offSearchResults
                    .map(
                      (item, i) => `
                    <div class="off-item">
                      <div>
                        <div class="off-item-name">${escapeHtml(item.name)}</div>
                        <div class="off-item-macros">${item.kcal} kcal · E: ${item.protein}g · KH: ${item.carbs}g · F: ${item.fat}g</div>
                      </div>
                      <button class="btn btn-sm btn-sage" data-save-off-idx="${i}">Übernehmen</button>
                    </div>
                  `
                    )
                    .join('')}</div>`
                : ''
            }
            <form id="custom-nutrition-form" style="border-top:1px solid var(--border-subtle);padding-top:14px;">
              <div class="card-kicker" style="margin-bottom:10px;">Eigene Zutat lokal hinzufügen (pro 100 g)</div>
              <div class="form-grid">
                <div class="form-field"><label for="cn-name">Name *</label><input id="cn-name" name="name" required value="${escapeHtml(initialQuery)}" /></div>
                <div class="form-field"><label for="cn-kcal">kcal / 100 g *</label><input id="cn-kcal" name="kcal" type="number" min="0" required /></div>
                <div class="form-field"><label for="cn-protein">Eiweiß (g)</label><input id="cn-protein" name="protein" type="number" step="0.1" value="0" /></div>
                <div class="form-field"><label for="cn-carbs">Kohlenhydrate (g)</label><input id="cn-carbs" name="carbs" type="number" step="0.1" value="0" /></div>
                <div class="form-field"><label for="cn-fat">Fett (g)</label><input id="cn-fat" name="fat" type="number" step="0.1" value="0" /></div>
                <div class="form-field"><label for="cn-piece">Stückgewicht g</label><input id="cn-piece" name="pieceGrams" type="number" min="1" /></div>
              </div>
              <div style="margin-top:12px;display:flex;justify-content:flex-end;">
                <button type="submit" class="btn btn-secondary">Zutat speichern</button>
              </div>
            </form>
            ${
              customDb.length > 0
                ? `<div style="border-top:1px solid var(--border-subtle);padding-top:14px;">
                    <div class="card-kicker" style="margin-bottom:8px;">Eigene Zutaten (${customDb.length})</div>
                    <div class="off-results">${customDb
                      .map(
                        (c) => `
                      <div class="off-item">
                        <div><div class="off-item-name">${escapeHtml(c.name)}</div><div class="off-item-macros">${c.kcal} kcal · E: ${c.protein}g · KH: ${c.carbs}g · F: ${c.fat}g</div></div>
                        <button class="btn btn-sm btn-ghost btn-danger-ghost" data-delete-custom-nut="${escapeHtml(c.id)}">${icons.trash(14)}</button>
                      </div>
                    `
                      )
                      .join('')}</div>
                  </div>`
                : ''
            }
          </div>
        </div>
      </div>
    `;
  }

  if (state.modal.type === 'github-sync') {
    const saved = getSavedGitHubConfig() || {
      owner: 'chandilaos-boop',
      repo: 'rezepte-vault',
      branch: 'main',
      basePath: '',
      token: ''
    };
    return `
      <div class="modal-backdrop" data-action="close-modal-backdrop">
        <form class="modal-dialog" id="github-sync-form">
          <div class="modal-header">
            <h2 class="modal-title">GitHub Zwei-Wege-Sync</h2>
            <button type="button" class="btn btn-icon btn-ghost" data-action="close-modal">${icons.close(18)}</button>
          </div>
          <div class="modal-body" style="display:flex;flex-direction:column;gap:12px;">
            <p style="margin:0;color:var(--text-muted);font-size:0.88rem;line-height:1.45;">
              Verbinde ein privates GitHub-Repo mit deinen Obsidian-Rezepten. Änderungen werden direkt gespeichert und offline auf diesem Gerät zwischengespeichert.
            </p>
            <div class="form-row">
              <div class="form-group">
                <label class="form-label">GitHub-Nutzer</label>
                <input class="form-input" name="owner" required value="${escapeHtml(saved.owner)}" placeholder="chandilaos-boop" />
              </div>
              <div class="form-group">
                <label class="form-label">Privates Repo</label>
                <input class="form-input" name="repo" required value="${escapeHtml(saved.repo)}" placeholder="rezepte-vault" />
              </div>
            </div>
            <div class="form-row">
              <div class="form-group">
                <label class="form-label">Branch</label>
                <input class="form-input" name="branch" value="${escapeHtml(saved.branch || 'main')}" placeholder="main" />
              </div>
              <div class="form-group">
                <label class="form-label">Unterordner (optional)</label>
                <input class="form-input" name="basePath" value="${escapeHtml(saved.basePath || '')}" placeholder="leer = Repo-Root" />
              </div>
            </div>
            <div class="form-group">
              <label class="form-label">Fine-Grained Access Token (Contents: Read & Write)</label>
              <input class="form-input" type="password" name="token" required value="${escapeHtml(saved.token)}" placeholder="github_pat_..." autocomplete="off" />
              <div style="font-size:0.78rem;color:var(--text-muted);margin-top:4px;">Wird ausschließlich lokal im Browser dieses Geräts gespeichert.</div>
            </div>
            ${state.githubSyncError ? `<div style="color:var(--danger,#c0392b);font-size:0.86rem;">${escapeHtml(state.githubSyncError)}</div>` : ''}
          </div>
          <div class="modal-footer" style="justify-content:space-between;">
            <div>
              ${
                getSavedGitHubConfig()
                  ? `<button type="button" class="btn btn-ghost btn-danger-ghost" data-action="disconnect-github">Trennen</button>`
                  : ''
              }
            </div>
            <div style="display:flex;gap:8px;">
              <button type="button" class="btn btn-secondary" data-action="close-modal">Abbrechen</button>
              <button type="submit" class="btn btn-primary" ${state.githubSyncLoading ? 'disabled' : ''}>
                ${state.githubSyncLoading ? 'Verbinde…' : 'Verbinden & Laden'}
              </button>
            </div>
          </div>
        </form>
      </div>
    `;
  }

  if (state.modal.type === 'todoist') {
    const recipe = getSelectedRecipe();
    const saved = getTodoistConfig() || { token: '', projectId: '', projectName: '' };
    const baseServings = Number(recipe?.servings) || 4;
    const currentServings = recipe ? getCurrentServings(recipe) : 4;
    const factor = currentServings / baseServings;
    const items = (recipe?.ingredients || [])
      .map((rawLine, idx) => {
        const parsed = parseIngredientLine(rawLine);
        if (parsed.isGroup) return null;
        const scaled = scaleIngredient(parsed, factor);
        const qtyPart = [scaled.displayAmount, scaled.unit].filter(Boolean).join(' ');
        const label = [qtyPart, scaled.name].filter(Boolean).join(' ').trim();
        if (!label) return null;
        const alreadyHave = state.checkedIngredients.has(`${recipe.id}::${idx}`);
        return { idx, label, selectedByDefault: !alreadyHave };
      })
      .filter(Boolean);

    const projectOptions = state.todoistProjects.length
      ? state.todoistProjects
      : saved.projectId && saved.projectName
        ? [{ id: saved.projectId, name: saved.projectName }]
        : [];

    return `
      <div class="modal-backdrop" data-action="close-modal-backdrop">
        <form class="modal-dialog" id="todoist-send-form">
          <div class="modal-header">
            <h2 class="modal-title">Einkaufsliste → Todoist</h2>
            <button type="button" class="btn btn-icon btn-ghost" data-action="close-modal">${icons.close(18)}</button>
          </div>
          <div class="modal-body" style="display:flex;flex-direction:column;gap:12px;">
            <div class="form-group">
              <label class="form-label">Todoist API-Token</label>
              <div style="display:flex;gap:8px;">
                <input class="form-input" type="password" id="todoist-token-input" name="token" required value="${escapeHtml(saved.token)}" placeholder="API-Token aus Todoist → Einstellungen → Integrationen" autocomplete="off" />
                <button type="button" class="btn btn-sm btn-secondary" data-action="load-todoist-projects" ${state.todoistLoading ? 'disabled' : ''}>
                  ${state.todoistLoading ? 'Lädt…' : 'Projekte'}
                </button>
              </div>
              <div style="font-size:0.78rem;color:var(--text-muted);margin-top:4px;">
                Token findest du unter <a href="https://app.todoist.com/app/settings/integrations/developer" target="_blank" rel="noopener">Todoist Entwickler-Einstellungen</a>. Bleibt nur lokal auf diesem Gerät.
              </div>
            </div>

            <div class="form-group">
              <label class="form-label">Ziel-Projekt in Todoist</label>
              <select class="form-input" name="projectId">
                <option value="">Eingang (Standard)</option>
                ${projectOptions
                  .map(
                    (p) =>
                      `<option value="${escapeHtml(p.id)}" ${p.id === saved.projectId ? 'selected' : ''}>${escapeHtml(p.name)}</option>`
                  )
                  .join('')}
              </select>
            </div>

            <div class="form-group">
              <label class="form-label">Fehlende Zutaten für ${currentServings} Portionen (${items.length})</label>
              ${
                items.length
                  ? `<div style="max-height:220px;overflow-y:auto;border:1px solid var(--border-subtle);border-radius:10px;padding:8px 10px;display:flex;flex-direction:column;gap:6px;">
                      ${items
                        .map(
                          (item) => `
                        <label style="display:flex;align-items:center;gap:8px;font-size:0.9rem;cursor:pointer;">
                          <input type="checkbox" name="todoistItem" value="${escapeHtml(item.label)}" ${item.selectedByDefault ? 'checked' : ''} />
                          <span>${escapeHtml(item.label)}</span>
                        </label>
                      `
                        )
                        .join('')}
                    </div>`
                  : `<div style="font-size:0.86rem;color:var(--text-muted);">Dieses Rezept hat noch keine Zutaten.</div>`
              }
            </div>

            ${state.todoistError ? `<div style="color:var(--danger,#c0392b);font-size:0.86rem;">${escapeHtml(state.todoistError)}</div>` : ''}
          </div>
          <div class="modal-footer" style="justify-content:space-between;">
            <div>
              ${
                getTodoistConfig()
                  ? `<button type="button" class="btn btn-ghost btn-danger-ghost" data-action="disconnect-todoist">Token löschen</button>`
                  : ''
              }
            </div>
            <div style="display:flex;gap:8px;">
              <button type="button" class="btn btn-secondary" data-action="close-modal">Abbrechen</button>
              <button type="submit" class="btn btn-primary" ${state.todoistLoading || !items.length ? 'disabled' : ''}>
                ${state.todoistLoading ? 'Sende…' : 'An Todoist senden'}
              </button>
            </div>
          </div>
        </form>
      </div>
    `;
  }
  return '';
}

function renderToastOnly() {
  let existing = document.querySelector('.toast');
  if (!state.toast) {
    if (existing) existing.remove();
    return;
  }
  if (!existing) {
    existing = document.createElement('div');
    existing.className = 'toast';
    document.body.appendChild(existing);
  }
  existing.textContent = state.toast;
}

function renderTimersOnly() {
  const existing = document.querySelector('.timer-dock');
  const html = renderTimerDockHtml();
  if (!html) {
    if (existing) existing.remove();
    return;
  }
  const wrapper = document.createElement('div');
  wrapper.innerHTML = html.trim();
  const nextEl = wrapper.firstElementChild;
  if (existing) existing.replaceWith(nextEl);
  else document.body.appendChild(nextEl);
}

function render() {
  const recipe = getSelectedRecipe();
  const device = getEffectiveDevice();
  const simulated = isSimulatedFrame();

  if (device === 'iphone') {
    const inner = renderIPhoneApp(recipe);
    if (simulated) {
      appEl.className = '';
      appEl.innerHTML = `
        <div class="device-stage-outer">
          <div class="device-stage-bar">
            <span class="device-stage-label">iPhone Küchen-Ansicht (aufstellbar mit Wake Lock)</span>
            ${renderDeviceSwitcher(false)}
          </div>
          <div class="device-frame-iphone">${inner}</div>
        </div>
        ${renderModal()}
      `;
    } else {
      appEl.className = '';
      appEl.innerHTML = `${inner}${renderModal()}`;
    }
  } else if (device === 'ipad' && simulated) {
    appEl.className = '';
    appEl.innerHTML = `
      <div class="device-stage-outer">
        <div class="device-stage-bar">
          <span class="device-stage-label">iPad Split-Screen-Ansicht</span>
          ${renderDeviceSwitcher(false)}
        </div>
        <div class="device-frame-ipad ${state.cookMode ? 'cook-mode' : ''}">
          ${state.cookMode ? '' : renderSidebar()}
          <div class="main-area">
            ${renderTopbar(recipe, false)}
            ${renderRecipeDetail(recipe)}
          </div>
        </div>
      </div>
      ${renderModal()}
    `;
  } else {
    appEl.className = `app-shell ${state.cookMode ? 'cook-mode' : ''}`;
    appEl.innerHTML = `
      ${state.cookMode ? '' : renderSidebar()}
      <div class="main-area">
        ${renderTopbar(recipe, true)}
        ${renderRecipeDetail(recipe)}
      </div>
      ${renderModal()}
    `;
  }

  renderTimersOnly();
  renderToastOnly();
}

// --- Photo Resize Helper for Camera / Library Uploads ---
function resizePhotoFile(file) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => {
      const img = new Image();
      img.onload = () => {
        const maxSide = 1000;
        let w = img.width;
        let h = img.height;
        if (w > maxSide || h > maxSide) {
          const scale = maxSide / Math.max(w, h);
          w = Math.round(w * scale);
          h = Math.round(h * scale);
        }
        const canvas = document.createElement('canvas');
        canvas.width = w;
        canvas.height = h;
        canvas.getContext('2d').drawImage(img, 0, 0, w, h);
        resolve(canvas.toDataURL('image/jpeg', 0.82));
      };
      img.onerror = reject;
      img.src = reader.result;
    };
    reader.onerror = reject;
    reader.readAsDataURL(file);
  });
}

// --- Events ---

document.addEventListener('change', async (e) => {
  if (e.target && e.target.id === 'ed-photo-file' && e.target.files?.[0]) {
    try {
      const dataUrl = await resizePhotoFile(e.target.files[0]);
      state.editorImageDraft = dataUrl;
      const urlInput = document.getElementById('ed-image');
      if (urlInput) urlInput.value = dataUrl;
      const thumb = document.querySelector('.photo-preview-thumb');
      if (thumb && thumb.tagName === 'IMG') {
        thumb.src = dataUrl;
      } else {
        render();
      }
      showToast('Foto übernommen');
    } catch {
      showToast('Foto konnte nicht geladen werden');
    }
  }
});

document.addEventListener('input', (e) => {
  if (e.target && e.target.id === 'recipe-search') {
    state.searchQuery = e.target.value;
    const cursorPos = e.target.selectionStart;
    render();
    const input = document.getElementById('recipe-search');
    if (input) {
      input.focus();
      input.setSelectionRange(cursorPos, cursorPos);
    }
  }
});

document.addEventListener('click', async (e) => {
  const target = e.target.closest(
    '[data-action], [data-set-device], [data-iphone-tab], [data-select-recipe], [data-category], [data-set-servings], [data-step-servings], [data-toggle-ingredient], [data-click-step], [data-toggle-step-done], [data-start-timer], [data-timer-toggle], [data-timer-reset], [data-timer-remove], [data-set-rating], [data-lookup-ingredient], [data-save-off-idx], [data-delete-custom-nut]'
  );
  if (!target) return;

  if (target.hasAttribute('data-set-device')) {
    const pref = target.getAttribute('data-set-device');
    state.devicePref = pref;
    saveDevicePref(pref);
    if (pref === 'iphone') state.iphoneScreen = 'detail';
    render();
    return;
  }

  if (target.hasAttribute('data-iphone-tab')) {
    state.iphoneTab = target.getAttribute('data-iphone-tab');
    if (state.iphoneTab === 'directions') {
      wakeLockManager.acquire();
    }
    render();
    return;
  }

  if (target.hasAttribute('data-start-timer')) {
    e.stopPropagation();
    const sec = Number(target.getAttribute('data-start-timer'));
    const label = target.getAttribute('data-timer-label') || 'Timer';
    timerManager.start(label, sec);
    showToast(`Timer gestartet: ${label}`);
    return;
  }

  if (target.hasAttribute('data-timer-toggle')) {
    timerManager.togglePause(target.getAttribute('data-timer-toggle'));
    return;
  }
  if (target.hasAttribute('data-timer-reset')) {
    timerManager.reset(target.getAttribute('data-timer-reset'));
    return;
  }
  if (target.hasAttribute('data-timer-remove')) {
    timerManager.remove(target.getAttribute('data-timer-remove'));
    return;
  }

  if (target.hasAttribute('data-select-recipe')) {
    state.selectedId = target.getAttribute('data-select-recipe');
    state.iphoneScreen = 'detail';
    state.showNutritionBreakdown = false;
    state.showMarkdownPreview = false;
    render();
    window.scrollTo({ top: 0, behavior: 'smooth' });
    return;
  }

  if (target.hasAttribute('data-category')) {
    state.selectedCategory = target.getAttribute('data-category');
    render();
    return;
  }

  const recipe = getSelectedRecipe();
  if (target.hasAttribute('data-set-servings') && recipe) {
    state.servingsMap.set(recipe.id, Math.max(0.5, Number(target.getAttribute('data-set-servings'))));
    render();
    return;
  }
  if (target.hasAttribute('data-step-servings') && recipe) {
    const curr = getCurrentServings(recipe);
    state.servingsMap.set(recipe.id, Math.max(1, Math.round(curr + Number(target.getAttribute('data-step-servings')))));
    render();
    return;
  }

  if (target.hasAttribute('data-toggle-ingredient')) {
    const key = target.getAttribute('data-toggle-ingredient');
    state.checkedIngredients.has(key) ? state.checkedIngredients.delete(key) : state.checkedIngredients.add(key);
    render();
    return;
  }

  if (target.hasAttribute('data-toggle-step-done')) {
    e.stopPropagation();
    const key = target.getAttribute('data-toggle-step-done');
    state.doneSteps.has(key) ? state.doneSteps.delete(key) : state.doneSteps.add(key);
    render();
    return;
  }

  if (target.hasAttribute('data-click-step') && recipe) {
    state.activeStepMap.set(recipe.id, Number(target.getAttribute('data-click-step')));
    render();
    return;
  }

  if (target.hasAttribute('data-set-rating') && recipe) {
    recipe.rating = Number(target.getAttribute('data-set-rating'));
    saveLocalRecipes(state.recipes);
    await writeRecipeToVault(recipe);
    render();
    return;
  }

  if (target.hasAttribute('data-lookup-ingredient')) {
    state.modal = { type: 'nutrition', query: target.getAttribute('data-lookup-ingredient') };
    state.offSearchResults = [];
    state.offSearchError = '';
    render();
    return;
  }

  if (target.hasAttribute('data-save-off-idx')) {
    const item = state.offSearchResults[Number(target.getAttribute('data-save-off-idx'))];
    if (item) {
      saveCustomNutritionEntry({ ...item, aliases: [item.name, state.modal?.query || item.name] });
      showToast(`„${item.name}“ gespeichert`);
      render();
    }
    return;
  }

  if (target.hasAttribute('data-delete-custom-nut')) {
    deleteCustomNutritionEntry(target.getAttribute('data-delete-custom-nut'));
    showToast('Zutat entfernt');
    render();
    return;
  }

  const action = target.getAttribute('data-action');
  switch (action) {
    case 'iphone-back':
      state.iphoneScreen = 'list';
      render();
      break;
    case 'toggle-iphone-step-focus':
      state.iphoneStepFocus = !state.iphoneStepFocus;
      render();
      break;
    case 'close-modal':
      state.modal = null;
      state.editorImageDraft = null;
      render();
      break;
    case 'close-modal-backdrop':
      if (e.target === target) {
        state.modal = null;
        state.editorImageDraft = null;
        render();
      }
      break;
    case 'toggle-wakelock': {
      const ok = await wakeLockManager.toggle();
      showToast(ok ? 'Bildschirm bleibt beim Kochen aktiv' : 'Ruhezustand wieder erlaubt');
      break;
    }
    case 'toggle-cook-mode':
      state.cookMode = !state.cookMode;
      if (state.cookMode) await wakeLockManager.acquire();
      else await wakeLockManager.release();
      render();
      window.scrollTo({ top: 0 });
      break;
    case 'toggle-favorite':
      if (recipe) {
        recipe.favorite = !recipe.favorite;
        saveLocalRecipes(state.recipes);
        await writeRecipeToVault(recipe);
        render();
      }
      break;
    case 'toggle-nutrition-breakdown':
      state.showNutritionBreakdown = !state.showNutritionBreakdown;
      render();
      break;
    case 'toggle-md-preview':
      state.showMarkdownPreview = !state.showMarkdownPreview;
      render();
      break;
    case 'copy-md':
      if (recipe) {
        await navigator.clipboard.writeText(serializeObsidianRecipe(recipe)).catch(() => {});
        showToast('Obsidian Markdown kopiert');
      }
      break;
    case 'export-md':
      if (recipe) {
        downloadRecipeMarkdown(recipe);
        showToast('Markdown-Datei heruntergeladen');
      }
      break;
    case 'clear-checked-ingredients':
      if (recipe) {
        for (const k of Array.from(state.checkedIngredients)) {
          if (k.startsWith(`${recipe.id}::`)) state.checkedIngredients.delete(k);
        }
        render();
      }
      break;
    case 'open-editor-new':
      state.editorImageDraft = null;
      state.modal = { type: 'editor', recipe: null };
      render();
      break;
    case 'open-editor-current':
      if (recipe) {
        state.editorImageDraft = null;
        state.modal = { type: 'editor', recipe };
        render();
      }
      break;
    case 'open-import':
      state.modal = { type: 'import' };
      state.importError = '';
      render();
      break;
    case 'open-nutrition-modal':
      state.modal = { type: 'nutrition', query: '' };
      state.offSearchResults = [];
      state.offSearchError = '';
      render();
      break;
    case 'delete-recipe':
      if (recipe && confirm(`Rezept „${recipe.title}“ wirklich löschen?`)) {
        await deleteRecipeFromVault(recipe);
        state.recipes = state.recipes.filter((r) => r.id !== recipe.id);
        saveLocalRecipes(state.recipes);
        state.selectedId = state.recipes[0]?.id || null;
        showToast('Rezept gelöscht');
        render();
      }
      break;
    case 'connect-vault':
      try {
        const res = await connectObsidianVault(state.savedVaultHandle);
        state.vaultName = res.vaultName;
        state.savedVaultHandle = null;
        if (res.recipes.length > 0) {
          state.recipes = res.recipes;
          state.selectedId = res.recipes[0].id;
        }
        showToast(`Obsidian Vault „${res.vaultName}“ verbunden`);
        render();
      } catch (err) {
        if (err.name !== 'AbortError') showToast(err.message || 'Vault-Verbindung fehlgeschlagen');
      }
      break;
    case 'disconnect-vault':
      disconnectVault();
      state.vaultName = null;
      showToast('Vault getrennt');
      render();
      break;
    case 'open-github-sync':
      state.githubSyncError = '';
      state.modal = { type: 'github-sync' };
      render();
      break;
    case 'open-todoist-modal': {
      state.todoistError = '';
      state.modal = { type: 'todoist' };
      const saved = getTodoistConfig();
      render();
      if (saved?.token && state.todoistProjects.length === 0) {
        state.todoistLoading = true;
        render();
        try {
          state.todoistProjects = await fetchTodoistProjects(saved.token);
        } catch (err) {
          state.todoistError = err.message || 'Todoist-Projekte konnten nicht geladen werden.';
        } finally {
          state.todoistLoading = false;
          render();
        }
      }
      break;
    }
    case 'load-todoist-projects': {
      const tokenInput = document.getElementById('todoist-token-input')?.value.trim() || getTodoistConfig()?.token || '';
      if (!tokenInput) {
        state.todoistError = 'Bitte zuerst den Todoist API-Token einfügen.';
        render();
        break;
      }
      state.todoistLoading = true;
      state.todoistError = '';
      render();
      try {
        const projects = await fetchTodoistProjects(tokenInput);
        state.todoistProjects = projects;
        const prev = getTodoistConfig() || {};
        saveTodoistConfig({ token: tokenInput, projectId: prev.projectId || '', projectName: prev.projectName || '' });
        showToast(`${projects.length} Todoist-Projekte geladen`);
      } catch (err) {
        state.todoistError = err.message || 'Todoist-Projekte konnten nicht geladen werden.';
      } finally {
        state.todoistLoading = false;
        render();
      }
      break;
    }
    case 'disconnect-todoist':
      clearTodoistConfig();
      state.todoistProjects = [];
      state.todoistError = '';
      state.modal = null;
      showToast('Todoist-Token entfernt');
      render();
      break;
    case 'disconnect-github':
      disconnectGitHubVault();
      state.vaultName = getActiveVaultName();
      state.modal = null;
      showToast('GitHub-Sync getrennt');
      render();
      break;
    case 'pull-github':
      if (!state.githubSyncLoading) {
        state.githubSyncLoading = true;
        render();
        try {
          const res = await connectGitHubVault();
          if (res) {
            state.vaultName = res.vaultName;
            if (res.recipes.length > 0) {
              state.recipes = res.recipes;
              if (!res.recipes.some((r) => r.id === state.selectedId)) {
                state.selectedId = res.recipes[0].id;
              }
            }
            showToast(`${res.recipes.length} Rezepte von GitHub synchronisiert`);
          }
        } catch (err) {
          showToast(err.message || 'GitHub-Sync fehlgeschlagen (Offline-Stand aktiv)');
        } finally {
          state.githubSyncLoading = false;
          render();
        }
      }
      break;
    case 'sync-vault': {
      const count = await syncAllRecipesToVault(state.recipes);
      showToast(`${count} Rezepte im Obsidian-Ordner gespeichert`);
      break;
    }
    case 'import-md-files':
      mdFileInput.value = '';
      mdFileInput.click();
      break;
  }
});

document.addEventListener('submit', async (e) => {
  if (e.target.id === 'recipe-editor-form') {
    e.preventDefault();
    const fd = new FormData(e.target);
    const title = String(fd.get('title') || '').trim();
    if (!title) return;
    const existing = state.modal?.recipe;
    const recipe = {
      id: existing?.id || `${slugify(title)}-${Date.now().toString(36).slice(-4)}`,
      fileName: existing?.fileName || `${slugify(title)}.md`,
      relPath: existing?.relPath || existing?.fileName || `${slugify(title)}.md`,
      githubSha: existing?.githubSha || null,
      rawImage: state.editorImageDraft ? '' : existing?.rawImage || '',
      title,
      categories: String(fd.get('categories') || '').split(',').map((s) => s.trim()).filter(Boolean),
      servings: Math.max(1, Number(fd.get('servings')) || 4),
      prepTime: String(fd.get('prepTime') || '').trim(),
      cookTime: String(fd.get('cookTime') || '').trim(),
      source: String(fd.get('source') || '').trim(),
      image: state.editorImageDraft || String(fd.get('image') || '').trim(),
      rating: existing?.rating || 0,
      favorite: existing?.favorite || false,
      ingredients: String(fd.get('ingredients') || '').split('\n').map((s) => s.trim()).filter(Boolean),
      directions: String(fd.get('directions') || '').split('\n').map((s) => s.trim()).filter(Boolean),
      notes: String(fd.get('notes') || '').trim(),
      updatedAt: new Date().toISOString()
    };
    if (!recipe.categories.length) recipe.categories = ['Allgemein'];
    if (existing) state.recipes = state.recipes.map((r) => (r.id === existing.id ? recipe : r));
    else state.recipes.unshift(recipe);
    state.selectedId = recipe.id;
    state.modal = null;
    state.editorImageDraft = null;
    saveLocalRecipes(state.recipes);
    await writeRecipeToVault(recipe);
    showToast('Rezept gespeichert');
    render();
    return;
  }

  if (e.target.id === 'todoist-send-form') {
    e.preventDefault();
    const fd = new FormData(e.target);
    const token = String(fd.get('token') || '').trim();
    const projectId = String(fd.get('projectId') || '').trim();
    const items = fd.getAll('todoistItem').map((v) => String(v).trim()).filter(Boolean);
    if (!token) return;
    if (!items.length) {
      state.todoistError = 'Bitte mindestens eine Zutat auswählen.';
      render();
      return;
    }
    const chosenProj = state.todoistProjects.find((p) => p.id === projectId);
    const cfg = saveTodoistConfig({
      token,
      projectId,
      projectName: chosenProj?.name || ''
    });
    const currentRecipe = getSelectedRecipe();
    state.todoistLoading = true;
    state.todoistError = '';
    render();
    try {
      const { created, failed } = await sendIngredientsToTodoist(cfg, items, currentRecipe?.title || '');
      state.modal = null;
      const projLabel = chosenProj?.name ? ` (${chosenProj.name})` : '';
      showToast(
        failed > 0
          ? `${created} Zutaten an Todoist${projLabel} gesendet, ${failed} fehlgeschlagen`
          : `${created} Zutaten an Todoist${projLabel} gesendet`
      );
    } catch (err) {
      state.todoistError = err.message || 'Senden an Todoist fehlgeschlagen.';
    } finally {
      state.todoistLoading = false;
      render();
    }
    return;
  }

  if (e.target.id === 'github-sync-form') {
    e.preventDefault();
    const fd = new FormData(e.target);
    const cfg = {
      owner: String(fd.get('owner') || '').trim(),
      repo: String(fd.get('repo') || '').trim(),
      branch: String(fd.get('branch') || 'main').trim() || 'main',
      basePath: String(fd.get('basePath') || '').trim(),
      token: String(fd.get('token') || '').trim()
    };
    if (!cfg.owner || !cfg.repo || !cfg.token) return;
    state.githubSyncLoading = true;
    state.githubSyncError = '';
    render();
    try {
      const res = await connectGitHubVault(cfg);
      state.vaultName = res.vaultName;
      if (res.recipes.length > 0) {
        state.recipes = res.recipes;
        state.selectedId = res.recipes[0].id;
      }
      state.modal = null;
      showToast(`GitHub verbunden (${res.recipes.length} Rezepte geladen)`);
    } catch (err) {
      state.githubSyncError = err.message || 'Verbindung zu GitHub fehlgeschlagen.';
    } finally {
      state.githubSyncLoading = false;
      render();
    }
    return;
  }

  if (e.target.id === 'import-url-form') {
    e.preventDefault();
    const url = document.getElementById('import-url-input')?.value.trim();
    if (!url) return;
    state.importLoading = true;
    state.importError = '';
    render();
    try {
      const imported = await importRecipeFromUrl(url);
      state.recipes.unshift(imported);
      state.selectedId = imported.id;
      state.modal = null;
      saveLocalRecipes(state.recipes);
      await writeRecipeToVault(imported);
      showToast(`„${imported.title}“ importiert`);
    } catch (err) {
      state.importError = err.message;
    } finally {
      state.importLoading = false;
      render();
    }
    return;
  }

  if (e.target.id === 'import-text-form') {
    e.preventDefault();
    try {
      const imported = importRecipeFromText(document.getElementById('import-text-input')?.value);
      state.recipes.unshift(imported);
      state.selectedId = imported.id;
      state.modal = null;
      saveLocalRecipes(state.recipes);
      await writeRecipeToVault(imported);
      showToast(`„${imported.title}“ importiert`);
      render();
    } catch (err) {
      state.importError = err.message;
      render();
    }
    return;
  }

  if (e.target.id === 'off-search-form') {
    e.preventDefault();
    const query = document.getElementById('off-query')?.value.trim();
    if (!query) return;
    state.modal.query = query;
    state.offSearchLoading = true;
    state.offSearchError = '';
    render();
    try {
      const results = await searchOpenFoodFacts(query);
      state.offSearchResults = results;
      if (!results.length) state.offSearchError = 'Keine Treffer gefunden. Unten manuell anlegen.';
    } catch {
      state.offSearchError = 'Open Food Facts aktuell nicht erreichbar. Zutat unten lokal eintragen.';
    } finally {
      state.offSearchLoading = false;
      render();
    }
    return;
  }

  if (e.target.id === 'custom-nutrition-form') {
    e.preventDefault();
    const fd = new FormData(e.target);
    const name = String(fd.get('name') || '').trim();
    if (!name) return;
    saveCustomNutritionEntry({
      name,
      aliases: [name, state.modal?.query || ''].filter(Boolean),
      kcal: Number(fd.get('kcal')) || 0,
      protein: Number(fd.get('protein')) || 0,
      carbs: Number(fd.get('carbs')) || 0,
      fat: Number(fd.get('fat')) || 0,
      pieceGrams: fd.get('pieceGrams') ? Number(fd.get('pieceGrams')) : undefined
    });
    state.modal = null;
    showToast(`„${name}“ gespeichert`);
    render();
  }
});

async function handleMdFileImport(files) {
  const imported = await importMarkdownFiles(files);
  if (!imported.length) return;
  const existingIds = new Set(state.recipes.map((r) => r.id));
  for (const r of imported) {
    if (existingIds.has(r.id)) state.recipes = state.recipes.map((x) => (x.id === r.id ? r : x));
    else state.recipes.unshift(r);
  }
  state.selectedId = imported[0].id;
  state.modal = null;
  saveLocalRecipes(state.recipes);
  showToast(`${imported.length} Rezept(e) geladen`);
  render();
}

mdFileInput.addEventListener('change', (e) => handleMdFileImport(e.target.files));
mdFolderInput.addEventListener('change', (e) => handleMdFileImport(e.target.files));

document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && state.modal) {
    state.modal = null;
    state.editorImageDraft = null;
    render();
  }
});

window.addEventListener('resize', () => {
  const next = detectDevice();
  if (next !== state.detectedDevice) {
    state.detectedDevice = next;
    if (state.devicePref === 'auto') render();
  }
});

wakeLockManager.subscribe((wl) => {
  state.wakeLock = wl;
  render();
});

timerManager.subscribe((timers) => {
  state.timers = timers;
  renderTimersOnly();
});

loadServerVaultRecipes().then(async (res) => {
  if (res) {
    state.vaultName = res.vaultName;
    if (res.recipes.length > 0) {
      state.recipes = res.recipes;
      state.selectedId = res.recipes[0].id;
    }
    render();
    return;
  }
  if (getSavedGitHubConfig()) {
    try {
      const ghRes = await connectGitHubVault();
      if (ghRes) {
        state.vaultName = ghRes.vaultName;
        if (ghRes.recipes.length > 0) {
          state.recipes = ghRes.recipes;
          state.selectedId = ghRes.recipes[0].id;
        }
        render();
      }
    } catch {
      // Offline: cached recipes from localStorage stay active
    }
  }
});

getSavedDirHandle().then((handle) => {
  if (handle && !state.vaultName) {
    state.savedVaultHandle = handle;
    render();
  }
});

// Disable pinch-to-zoom, gesture zoom, and trackpad ctrl+wheel zoom across iOS/iPadOS & desktop
for (const evt of ['gesturestart', 'gesturechange', 'gestureend']) {
  document.addEventListener(evt, (e) => e.preventDefault(), { passive: false });
}
document.addEventListener(
  'touchmove',
  (e) => {
    if (e.touches && e.touches.length > 1) e.preventDefault();
  },
  { passive: false }
);
document.addEventListener(
  'wheel',
  (e) => {
    if (e.ctrlKey) e.preventDefault();
  },
  { passive: false }
);

if ('serviceWorker' in navigator) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('./sw.js').catch(() => {});
  });
}

render();
