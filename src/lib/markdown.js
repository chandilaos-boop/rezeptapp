/**
 * Obsidian-kompatibler YAML-Frontmatter & Markdown Parser / Serializer.
 * Unterstützt reale Obsidian-Vaults inkl. [[Wikilinks]], ![[Foto.jpg]]-Einbettungen,
 * Inline-#Tags, deutsche Frontmatter-Felder und automatisches Überspringen von MOC-Dateien.
 */

export function slugify(text) {
  return String(text || 'rezept')
    .toLowerCase()
    .replace(/ä/g, 'ae')
    .replace(/ö/g, 'oe')
    .replace(/ü/g, 'ue')
    .replace(/ß/g, 'ss')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '') || 'rezept';
}

/**
 * Erkennt Obsidian-Übersichtsseiten (MOCs, Vorlagen, Index-Dateien), die keine Rezepte sind.
 */
export function isNonRecipeNote(fileName, content = '') {
  const name = String(fileName || '').toLowerCase();
  if (/^00\s|\bmoc\b|vorlage|template|index\.md$/i.test(name)) return true;
  const text = String(content || '').trim();
  if (!text) return true;
  return false;
}

function stripWikilinks(text) {
  return String(text || '')
    // [[Ziel|Anzeigename]] -> Anzeigename
    .replace(/\[\[[^\]|]+\|([^\]]+)\]\]/g, '$1')
    // [[Ziel]] -> Ziel
    .replace(/\[\[([^\]]+)\]\]/g, '$1')
    .trim();
}

function extractEmbeddedImage(body) {
  // Obsidian embed: ![[foto.jpg]] or ![[ordner/foto.png|400]]
  const obsidianEmbed = body.match(/!\[\[([^\]|]+?\.(?:jpg|jpeg|png|webp|heic|gif))(?:\|[^\]]*)?\]\]/i);
  if (obsidianEmbed) return obsidianEmbed[1].trim();
  // Standard markdown image: ![alt](path/to/img.jpg)
  const mdImg = body.match(/!\[[^\]]*\]\(([^)]+\.(?:jpg|jpeg|png|webp|gif)[^)]*)\)/i);
  if (mdImg) return mdImg[1].trim();
  return '';
}

function extractInlineTags(body) {
  const tags = new Set();
  const matches = body.matchAll(/(?:^|\s)#([a-zA-ZäöüÄÖÜß][a-zA-Z0-9äöüÄÖÜß/_-]*)/g);
  for (const m of matches) {
    const t = m[1].split('/').pop();
    if (t && !/^(rezept|rezepte|kochen|moc)$/i.test(t)) {
      tags.add(t.charAt(0).toUpperCase() + t.slice(1));
    }
  }
  return Array.from(tags);
}

function parseYamlValue(raw) {
  const val = raw.trim();
  if (val === 'true') return true;
  if (val === 'false') return false;
  if (val === 'null' || val === '') return '';
  if (/^-?\d+(\.\d+)?$/.test(val)) return Number(val);
  if (val.startsWith('[') && val.endsWith(']')) {
    const inner = val.slice(1, -1).trim();
    if (!inner) return [];
    return inner
      .split(',')
      .map((s) => stripWikilinks(s.trim().replace(/^["']|["']$/g, '')))
      .filter(Boolean);
  }
  if ((val.startsWith('"') && val.endsWith('"')) || (val.startsWith("'") && val.endsWith("'"))) {
    return val.slice(1, -1);
  }
  return val;
}

export function parseFrontmatter(markdown) {
  const text = String(markdown || '').replace(/\r\n/g, '\n');
  const match = text.match(/^---\n([\s\S]*?)\n---\n?([\s\S]*)$/);
  if (!match) {
    return { data: {}, body: text };
  }

  const yamlBlock = match[1];
  const body = match[2];
  const data = {};
  const lines = yamlBlock.split('\n');

  let currentKey = null;
  for (const line of lines) {
    if (!line.trim() || line.trim().startsWith('#')) continue;

    const listMatch = line.match(/^\s*-\s+(.*)$/);
    if (listMatch && currentKey) {
      if (!Array.isArray(data[currentKey])) data[currentKey] = [];
      data[currentKey].push(parseYamlValue(listMatch[1]));
      continue;
    }

    const kvMatch = line.match(/^([a-zA-Z0-9äöüÄÖÜß_-]+):\s*(.*)$/);
    if (kvMatch) {
      const key = kvMatch[1].trim();
      const rawVal = kvMatch[2];
      currentKey = key;
      if (rawVal.trim() === '') {
        data[key] = [];
      } else {
        data[key] = parseYamlValue(rawVal);
      }
    }
  }

  return { data, body };
}

export function parseObsidianRecipe(markdown, meta = {}) {
  const { data, body } = parseFrontmatter(markdown);

  let title = typeof (data.title || data.titel) === 'string' && String(data.title || data.titel).trim()
    ? String(data.title || data.titel).trim()
    : '';
  const h1Match = body.match(/^#\s+(.+)$/m);
  if (!title && h1Match) {
    title = stripWikilinks(h1Match[1]);
  }
  if (!title && meta.fileName) {
    title = meta.fileName.replace(/\.md$/i, '').replace(/[-_]+/g, ' ').trim();
  }
  if (!title) title = 'Unbenanntes Rezept';

  const sections = { intro: [], ingredients: [], directions: [], notes: [] };
  let activeSection = 'intro';

  for (const rawLine of body.split('\n')) {
    const line = rawLine.trim();
    // Skip embedded image lines so they don't clutter ingredients or notes
    if (/^!\[\[[^\]]+\]\]$/.test(line) || /^!\[[^\]]*\]\([^)]+\)$/.test(line)) {
      continue;
    }

    const headingMatch = line.match(/^#{2,3}\s+(.+)$/) || line.match(/^\*\*(Zutaten|Ingredients|Zubereitung|Anleitung|Schritte|Directions|Notizen|Tipps)\*\*:?$/i);
    if (headingMatch) {
      const heading = headingMatch[1].toLowerCase();
      if (/zutat|ingredient/.test(heading)) {
        activeSection = 'ingredients';
        continue;
      } else if (/zubereitung|anleitung|schritt|direction|instruction|method/.test(heading)) {
        activeSection = 'directions';
        continue;
      } else if (/notiz|hinweis|tipp|note/.test(heading)) {
        activeSection = 'notes';
        continue;
      }
      // Keep ### subheadings inside ingredients as group markers
      if (activeSection === 'ingredients' && line.startsWith('### ')) {
        sections.ingredients.push(rawLine);
        continue;
      }
    }

    if (/^#\s+/.test(line) && activeSection === 'intro') continue;
    sections[activeSection].push(rawLine);
  }

  const ingredients = sections.ingredients
    .map((l) => l.trim())
    .filter(Boolean)
    .map((l) => {
      if (/^###\s+/.test(l)) return l;
      if (/^\*\*[^*]+\*\*:?$/.test(l)) return `### ${l.replace(/^\*\*|\*\*:?$/g, '').trim()}`;
      return stripWikilinks(l.replace(/^[-*•]\s+(?:\[[ xX]\]\s+)?/, '').trim());
    })
    .filter(Boolean);

  const directions = [];
  let currentStep = '';
  for (const rawLine of sections.directions) {
    const line = rawLine.trim();
    if (!line) {
      if (currentStep) {
        directions.push(stripWikilinks(currentStep));
        currentStep = '';
      }
      continue;
    }
    const numbered = line.match(/^\d+[.)]\s+(.*)$/);
    const bulleted = line.match(/^[-*•]\s+(?:\[[ xX]\]\s+)?(.*)$/);
    if (numbered) {
      if (currentStep) directions.push(stripWikilinks(currentStep));
      currentStep = numbered[1];
    } else if (bulleted) {
      if (currentStep) directions.push(stripWikilinks(currentStep));
      currentStep = bulleted[1];
    } else if (currentStep) {
      currentStep += ' ' + line;
    } else {
      currentStep = line;
    }
  }
  if (currentStep) directions.push(stripWikilinks(currentStep));

  const notesFromBody = stripWikilinks(sections.notes.join('\n').trim());
  const notes = notesFromBody || (typeof (data.notes || data.notizen) === 'string' ? (data.notes || data.notizen) : '');

  const categoriesRaw = data.categories || data.kategorie || data.kategorien || data.category || data.tags || [];
  let categories = (Array.isArray(categoriesRaw) ? categoriesRaw : [categoriesRaw])
    .map((c) => stripWikilinks(String(c).replace(/^#/, '').trim()))
    .filter((c) => c && !/^(rezept|rezepte|kochen|moc)$/i.test(c));

  if (categories.length === 0) {
    categories = extractInlineTags(body);
  }

  const rawServings = data.servings || data.portionen || data.yield || 4;
  const servingsNum = Number(String(rawServings).match(/\d+(?:[.,]\d+)?/)?.[0]?.replace(',', '.') || 4);
  const rating = Math.min(5, Math.max(0, Number(data.rating || data.bewertung || 0) || 0));

  let image = String(data.image || data.bild || data.cover || '').trim();
  if (image) {
    image = image.replace(/^!\[\[|\]\]$/g, '').split('|')[0].trim();
  } else {
    image = extractEmbeddedImage(body);
  }

  const id = meta.id || data.id || slugify(title);
  const fileName = meta.fileName || `${slugify(title)}.md`;

  return {
    id,
    fileName,
    relPath: meta.relPath || fileName,
    title,
    categories: categories.length ? categories : ['Allgemein'],
    prepTime: String(data.prep_time || data.prepTime || data.vorbereitungszeit || '').trim(),
    cookTime: String(data.cook_time || data.cookTime || data.kochzeit || data.zeit || '').trim(),
    servings: servingsNum || 4,
    rating,
    favorite: Boolean(data.favorite || data.favorit),
    source: stripWikilinks(String(data.source || data.quelle || data.url || '').trim()),
    image,
    ingredients,
    directions,
    notes,
    updatedAt: meta.updatedAt || data.updated_at || new Date().toISOString()
  };
}

function yamlEscape(str) {
  const s = String(str ?? '').trim();
  if (!s) return '""';
  if (/[:#[\]{}&*!|>'"%@`\n]/.test(s)) {
    return `"${s.replace(/\\/g, '\\\\').replace(/"/g, '\\"')}"`;
  }
  return s;
}

export function serializeObsidianRecipe(recipe) {
  const lines = ['---'];
  lines.push(`title: ${yamlEscape(recipe.title)}`);
  lines.push('categories:');
  const cats = recipe.categories?.length ? recipe.categories : ['Allgemein'];
  for (const cat of cats) {
    lines.push(`  - ${yamlEscape(cat)}`);
  }
  if (recipe.prepTime) lines.push(`prep_time: ${yamlEscape(recipe.prepTime)}`);
  if (recipe.cookTime) lines.push(`cook_time: ${yamlEscape(recipe.cookTime)}`);
  lines.push(`servings: ${Number(recipe.servings) || 4}`);
  if (recipe.rating) lines.push(`rating: ${Number(recipe.rating)}`);
  if (recipe.favorite) lines.push('favorite: true');
  if (recipe.source) lines.push(`source: ${yamlEscape(recipe.source)}`);
  if (recipe.image && !recipe.image.startsWith('/api/vault/asset')) {
    lines.push(`image: ${yamlEscape(recipe.image)}`);
  }
  lines.push('---', '');

  lines.push(`# ${recipe.title}`, '');
  lines.push('## Zutaten');
  for (const ing of recipe.ingredients || []) {
    const trimmed = String(ing).trim();
    if (!trimmed) continue;
    if (trimmed.startsWith('### ')) {
      lines.push('', trimmed);
    } else {
      lines.push(`- ${trimmed}`);
    }
  }
  lines.push('');

  lines.push('## Zubereitung');
  (recipe.directions || []).forEach((step, idx) => {
    const trimmed = String(step).trim();
    if (trimmed) lines.push(`${idx + 1}. ${trimmed}`);
  });

  if (recipe.notes && recipe.notes.trim()) {
    lines.push('', '## Notizen', recipe.notes.trim());
  }

  lines.push('');
  return lines.join('\n');
}
