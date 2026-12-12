import { parseObsidianRecipe, slugify } from './markdown.js';

function formatIsoDuration(iso) {
  if (!iso || typeof iso !== 'string') return '';
  const m = iso.match(/^P(?:\d+D)?T?(?:(\d+)H)?(?:(\d+)M)?/i);
  if (!m) return iso;
  const h = Number(m[1] || 0);
  const min = Number(m[2] || 0);
  if (h && min) return `${h} Std. ${min} Min.`;
  if (h) return `${h} Std.`;
  if (min) return `${min} Min.`;
  return '';
}

function decodeHtmlEntities(str) {
  if (!str) return '';
  return String(str)
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&nbsp;/g, ' ')
    .replace(/<[^>]+>/g, '')
    .trim();
}

function findRecipeJsonLd(node) {
  if (!node) return null;
  if (Array.isArray(node)) {
    for (const item of node) {
      const found = findRecipeJsonLd(item);
      if (found) return found;
    }
    return null;
  }
  if (typeof node === 'object') {
    const t = node['@type'];
    const isRecipe = t === 'Recipe' || (Array.isArray(t) && t.includes('Recipe'));
    if (isRecipe) return node;
    if (node['@graph']) return findRecipeJsonLd(node['@graph']);
  }
  return null;
}

function extractInstructions(raw) {
  if (!raw) return [];
  if (typeof raw === 'string') {
    return raw.split(/\n+/).map((s) => decodeHtmlEntities(s)).filter(Boolean);
  }
  if (Array.isArray(raw)) {
    const out = [];
    for (const item of raw) {
      if (typeof item === 'string') {
        const clean = decodeHtmlEntities(item);
        if (clean) out.push(clean);
      } else if (item && typeof item === 'object') {
        if (item.itemListElement) {
          out.push(...extractInstructions(item.itemListElement));
        } else if (item.text) {
          const clean = decodeHtmlEntities(item.text);
          if (clean) out.push(clean);
        }
      }
    }
    return out;
  }
  return [];
}

function extractImage(img) {
  if (!img) return '';
  if (typeof img === 'string') return img;
  if (Array.isArray(img)) return extractImage(img[0]);
  if (typeof img === 'object') return img.url || '';
  return '';
}

export function parseRecipeFromHtml(html, sourceUrl = '') {
  const scriptRegex = /<script[^>]*type=["']application\/ld\+json["'][^>]*>([\s\S]*?)<\/script>/gi;
  let match;
  let recipeLd = null;

  while ((match = scriptRegex.exec(html)) !== null) {
    try {
      const json = JSON.parse(match[1].trim());
      recipeLd = findRecipeJsonLd(json);
      if (recipeLd) break;
    } catch {
      // ignore malformed json-ld block
    }
  }

  if (!recipeLd) {
    throw new Error('Auf dieser Seite wurden keine strukturierten Rezeptdaten (Schema.org/Recipe) gefunden.');
  }

  const title = decodeHtmlEntities(recipeLd.name || 'Importiertes Rezept');
  const yieldStr = Array.isArray(recipeLd.recipeYield) ? recipeLd.recipeYield[0] : recipeLd.recipeYield;
  const yieldNum = Number(String(yieldStr || '').match(/\d+/)?.[0] || 4);

  const rawCats = recipeLd.recipeCategory || recipeLd.recipeCuisine || ['Importiert'];
  const categories = (Array.isArray(rawCats) ? rawCats : String(rawCats).split(','))
    .map((c) => decodeHtmlEntities(c))
    .filter(Boolean);

  const ingredients = (recipeLd.recipeIngredient || [])
    .map((i) => decodeHtmlEntities(i))
    .filter(Boolean);

  const directions = extractInstructions(recipeLd.recipeInstructions);

  return {
    id: slugify(title) + '-' + Date.now().toString(36).slice(-4),
    fileName: `${slugify(title)}.md`,
    title,
    categories: categories.length ? categories : ['Importiert'],
    prepTime: formatIsoDuration(recipeLd.prepTime),
    cookTime: formatIsoDuration(recipeLd.cookTime || recipeLd.totalTime),
    servings: yieldNum || 4,
    rating: 0,
    favorite: false,
    source: sourceUrl || recipeLd.url || '',
    image: extractImage(recipeLd.image),
    ingredients,
    directions,
    notes: decodeHtmlEntities(recipeLd.description || ''),
    updatedAt: new Date().toISOString()
  };
}

export async function importRecipeFromUrl(url) {
  const trimmed = String(url || '').trim();
  if (!/^https?:\/\//i.test(trimmed)) {
    throw new Error('Bitte eine vollständige URL mit https:// eingeben.');
  }

  // Try built-in local server proxy first (avoids CORS when running locally via npm run dev)
  const proxyRes = await fetch(`/api/import-url?url=${encodeURIComponent(trimmed)}`);
  if (proxyRes.ok) {
    const payload = await proxyRes.json();
    if (payload.html) {
      return parseRecipeFromHtml(payload.html, trimmed);
    }
  }

  const errData = await proxyRes.json().catch(() => null);
  throw new Error(
    errData?.error ||
      'Direkter URL-Abruf ist hier nicht verfügbar (CORS/Offline). Du kannst stattdessen den Seiten-Quelltext oder Obsidian-Markdown direkt einfügen.'
  );
}

export function importRecipeFromText(rawText) {
  const text = String(rawText || '').trim();
  if (!text) throw new Error('Bitte Rezepttext, HTML oder Markdown einfügen.');

  if (text.includes('application/ld+json') || text.startsWith('<')) {
    return parseRecipeFromHtml(text);
  }
  return parseObsidianRecipe(text, {
    id: `import-${Date.now().toString(36)}`
  });
}
