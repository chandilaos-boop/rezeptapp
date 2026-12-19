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
  const obsidianEmbed = body.match(/!\[\[([^\]|]+?\.(?:jpg|jpeg|png|webp|jxl|avif|heic|gif))(?:\|[^\]]*)?\]\]/i);
  if (obsidianEmbed) return obsidianEmbed[1].trim();
  // Standard markdown image: ![alt](path/to/img.jpg)
  const mdImg = body.match(/!\[[^\]]*\]\(([^)]+\.(?:jpg|jpeg|png|webp|jxl|avif|gif)[^)]*)\)/i);
  if (mdImg) return mdImg[1].trim();
  return '';
}

function extractStandaloneUrl(text) {
  const mdLink = text.match(/\[(https?:\/\/[^\]]+)\]\((https?:\/\/[^)]+)\)/);
  if (mdLink) return mdLink[2].trim();
  const raw = text.match(/https?:\/\/[^\s)>]+/);
  return raw ? raw[0].trim() : '';
}

function parseTableIngredientRow(line) {
  if (!line.startsWith('|') || !line.endsWith('|')) return null;
  const cells = line
    .slice(1, -1)
    .split('|')
    .map((c) => c.trim());
  // Skip markdown table separator rows like | --- | --- |
  if (cells.every((c) => /^:?-+:?$/.test(c) || c === '')) return '';
  // Skip header rows like | Menge | Zutat | Hinweis |
  if (/^(menge|zutat|zutaten|anzahl|einheit)$/i.test(cells[0])) return '';
  const nonEmpty = cells.filter(Boolean);
  if (nonEmpty.length === 0) return '';
  if (nonEmpty.length >= 3) {
    return `${nonEmpty[0]} ${nonEmpty[1]} (${nonEmpty.slice(2).join(', ')})`;
  }
  return nonEmpty.join(' ');
}

function looksLikeIngredientLine(line) {
  const clean = line.replace(/^[-*•]\s+(?:\[[ xX]\]\s+)?/, '').trim();
  if (!clean) return false;
  if (/^https?:\/\//i.test(clean) || /^\[https?:\/\//i.test(clean)) return false;
  if (/^(?:ca\.?\s*)?\d+(?:[.,/–-]\d+)?\s*(?:g|kg|ml|l|el|tl|prise|prisen|bund|stück|stk|dose|dosen|becher|pck|päckchen|scheiben?|zehe|zehen|tasse|tassen|handvoll|messerspitze|msp|cm|%)\b/i.test(clean)) {
    return true;
  }
  if (/^(?:ca\.?\s*)?\d+(?:[.,/–-]\d+)?\s+[A-ZÄÖÜa-zäöü]/.test(clean) && clean.length < 75) {
    return true;
  }
  return false;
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
  const firstHeadingMatch = body.match(/^(#{1,2})\s+(.+)$/m);
  if (!title && firstHeadingMatch && firstHeadingMatch[1] === '#') {
    title = stripWikilinks(firstHeadingMatch[2]);
  }
  if (!title && meta.fileName) {
    title = meta.fileName.replace(/\.md$/i, '').replace(/[-_]+/g, ' ').trim();
  }
  if (!title) title = 'Unbenanntes Rezept';

  const sections = { intro: [], ingredients: [], directions: [], notes: [] };
  let activeSection = 'intro';

  let extractedSource = '';

  for (const rawLine of body.split('\n')) {
    const line = rawLine.trim();
    // Skip embedded image lines so they don't clutter ingredients or notes
    if (/^!\[\[[^\]]+\]\]$/.test(line) || /^!\[[^\]]*\]\([^)]+\)$/.test(line)) {
      continue;
    }

    // Detect standalone URL lines as source metadata
    if (/^(?:\[https?:\/\/[^\]]+\]\(https?:\/\/[^)]+\)|https?:\/\/\S+)$/.test(line)) {
      if (!extractedSource) extractedSource = extractStandaloneUrl(line);
      continue;
    }

    // Match markdown headings (#..###), bold headings (**Zutaten (...)**), emoji-prefixed bold headings, or standalone section labels
    const mdHeadingMatch = line.match(/^#{1,3}\s+(.+)$/);
    const boldHeadingMatch = line.match(/^[^\p{L}\p{N}]*\*\*([^*]+)\*\*:?$/u);
    const plainSectionMatch = /^(Zutaten|Ingredients|Zubereitung|Anleitung|Schritte|Directions|Notizen|Tipps)\s*(?:\([^)]*\))?:?$/i.test(line)
      ? [line, line]
      : null;

    const headingMatch = mdHeadingMatch || boldHeadingMatch || plainSectionMatch;
    if (headingMatch) {
      const heading = headingMatch[1].replace(/[^\p{L}\p{N}\s()–-]/gu, '').trim().toLowerCase();
      if (/^(zutat|ingredient|einkaufsliste)/.test(heading)) {
        activeSection = 'ingredients';
        continue;
      } else if (/^(zubereitung|anleitung|schritt|direction|instruction|method|cómo hacer|preparación)/.test(heading)) {
        activeSection = 'directions';
        continue;
      } else if (/^(notiz|hinweis|tipp|note|servier|variation)/.test(heading)) {
        activeSection = 'notes';
        continue;
      }
      // Keep ### subheadings inside ingredients as group markers
      if (activeSection === 'ingredients' && line.startsWith('### ')) {
        sections.ingredients.push(rawLine);
        continue;
      }
      // Skip duplicate H1 title lines in intro
      if (/^#\s+/.test(line) && activeSection === 'intro') continue;
    }

    if (/^#\s+/.test(line) && activeSection === 'intro') continue;
    sections[activeSection].push(rawLine);
  }

  // Fallback for heading-less recipes (e.g. bullet list / quantity lines followed by prose paragraphs)
  if (sections.ingredients.length === 0 && sections.directions.length === 0 && sections.intro.length > 0) {
    let seenNonIngredientProse = false;
    for (const rawLine of sections.intro) {
      const line = rawLine.trim();
      if (!line) {
        if (seenNonIngredientProse) sections.directions.push('');
        continue;
      }
      // Skip metadata lines like "**Portionen:** 4" or "**Für 6 Portionen**"
      if (/^\*\*(?:für\s+\d|portionen|quelle|\d+\s*(?:–|-)?\s*\d*\s*portionen)/i.test(line) || /^>\s*/.test(line)) {
        sections.notes.push(line.replace(/^>\s*/, ''));
        continue;
      }
      if (/^\d+\s+portionen$/i.test(line) || /^für eine\s+/i.test(line)) {
        sections.notes.push(line);
        continue;
      }
      if (line.startsWith('|') && line.endsWith('|')) {
        sections.ingredients.push(rawLine);
        continue;
      }
      const isBullet = /^[-*•]\s+/.test(line);
      if (!seenNonIngredientProse && (isBullet || looksLikeIngredientLine(line))) {
        sections.ingredients.push(rawLine);
      } else if (!seenNonIngredientProse && /^###\s+/.test(line)) {
        sections.directions.push(rawLine);
        seenNonIngredientProse = true;
      } else {
        seenNonIngredientProse = true;
        sections.directions.push(rawLine);
      }
    }
  } else if (sections.ingredients.length === 0 && sections.intro.length > 0) {
    // Recipe had ## Zubereitung but ingredients were listed directly above it without a heading (e.g. Creme Brulee)
    for (const rawLine of sections.intro) {
      const line = rawLine.trim();
      if (!line) continue;
      if ((line.startsWith('|') && line.endsWith('|')) || /^[-*•]\s+/.test(line) || looksLikeIngredientLine(line)) {
        sections.ingredients.push(rawLine);
      }
    }
  }

  const ingredients = sections.ingredients
    .map((l) => l.trim())
    .filter(Boolean)
    .map((l) => {
      if (l.startsWith('|') && l.endsWith('|')) {
        const parsedRow = parseTableIngredientRow(l);
        return parsedRow ? stripWikilinks(parsedRow) : '';
      }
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
    source: stripWikilinks(String(data.source || data.quelle || data.url || extractedSource || '').trim()),
    status: String(data.status || 'aktiv').trim(),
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
  const cats = recipe.categories?.length ? recipe.categories : ['Allgemein'];
  const tagSet = new Set(['kochen', 'rezepte']);
  for (const cat of cats) {
    const slug = slugify(cat);
    if (slug && slug !== 'allgemein' && slug !== 'rezept') tagSet.add(slug);
  }
  lines.push(`tags: [${Array.from(tagSet).join(', ')}]`);
  lines.push(`status: ${yamlEscape(recipe.status || 'aktiv')}`);
  lines.push('categories:');
  for (const cat of cats) {
    lines.push(`  - ${yamlEscape(cat)}`);
  }
  if (recipe.prepTime) lines.push(`prep_time: ${yamlEscape(recipe.prepTime)}`);
  if (recipe.cookTime) lines.push(`cook_time: ${yamlEscape(recipe.cookTime)}`);
  lines.push(`servings: ${Number(recipe.servings) || 4}`);
  if (recipe.rating) lines.push(`rating: ${Number(recipe.rating)}`);
  if (recipe.favorite) lines.push('favorite: true');
  if (recipe.source) lines.push(`source: ${yamlEscape(recipe.source)}`);
  lines.push('---', '');

  lines.push(`# ${recipe.title}`, '');
  const imgRef = recipe.rawImage || (recipe.image && !recipe.image.startsWith('/api/vault/asset') ? recipe.image : '');
  if (imgRef) {
    if (/^https?:\/\//i.test(imgRef)) {
      lines.push(`![${recipe.title}](${imgRef})`, '');
    } else {
      lines.push(`![[${imgRef}]]`, '');
    }
  }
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
