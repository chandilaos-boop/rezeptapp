import { BUILTIN_NUTRITION_DB } from '../data/nutritionDb.js';
import { parseIngredientLine, scaleIngredient } from './scaling.js';

const CUSTOM_DB_KEY = 'paprikanote_custom_nutrition_v1';

/**
 * Standard-Gewichtsumrechnung (in Gramm) für typische Küchenmaße.
 */
const UNIT_TO_GRAMS = {
  g: 1,
  gramm: 1,
  kg: 1000,
  kilogramm: 1000,
  mg: 0.001,
  ml: 1,
  milliliter: 1,
  l: 1000,
  liter: 1000,
  cl: 10,
  dl: 100,
  el: 15,
  esslöffel: 15,
  tbsp: 15,
  tl: 5,
  teelöffel: 5,
  tsp: 5,
  prise: 0.5,
  prisen: 0.5,
  msp: 0.5,
  messerspitze: 0.5,
  messerspitzen: 0.5,
  tasse: 200,
  tassen: 200,
  cup: 240,
  cups: 240,
  becher: 200,
  handvoll: 35,
  bund: 30,
  bünde: 30,
  zweig: 5,
  zweige: 5,
  stiel: 5,
  stiele: 5,
  blatt: 1,
  blätter: 1,
  scheibe: 30,
  scheiben: 30,
  dose: 400,
  dosen: 400,
  glas: 300,
  gläser: 300,
  packung: 200,
  packungen: 200,
  pck: 200,
  'pck.': 200,
  päckchen: 15,
  pkg: 200,
  zehe: 4,
  zehen: 4,
  spritzer: 3,
  tropfen: 0.5,
  schuss: 25,
  cm: 10,
  oz: 28.35,
  lb: 453.6
};

export function loadCustomNutritionDb() {
  try {
    const raw = localStorage.getItem(CUSTOM_DB_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

export function saveCustomNutritionEntry(entry) {
  const existing = loadCustomNutritionDb();
  const normalized = {
    id: entry.id || `custom-${Date.now()}`,
    name: String(entry.name || '').trim(),
    aliases: (entry.aliases || [entry.name])
      .map((a) => String(a).toLowerCase().trim())
      .filter(Boolean),
    kcal: Number(entry.kcal) || 0,
    protein: Number(entry.protein) || 0,
    carbs: Number(entry.carbs) || 0,
    fat: Number(entry.fat) || 0,
    pieceGrams: entry.pieceGrams ? Number(entry.pieceGrams) : undefined,
    custom: true
  };

  const idx = existing.findIndex(
    (e) => e.id === normalized.id || e.name.toLowerCase() === normalized.name.toLowerCase()
  );
  if (idx >= 0) {
    existing[idx] = normalized;
  } else {
    existing.unshift(normalized);
  }

  try {
    localStorage.setItem(CUSTOM_DB_KEY, JSON.stringify(existing));
  } catch {
    // ignore storage quota error
  }
  return existing;
}

export function deleteCustomNutritionEntry(id) {
  const next = loadCustomNutritionDb().filter((e) => e.id !== id);
  try {
    localStorage.setItem(CUSTOM_DB_KEY, JSON.stringify(next));
  } catch {
    // ignore
  }
  return next;
}

export function getFullNutritionDb(customEntries = null) {
  let custom = customEntries;
  if (custom === null) {
    try {
      custom = typeof localStorage !== 'undefined' ? loadCustomNutritionDb() : [];
    } catch {
      custom = [];
    }
  }
  return [...custom, ...BUILTIN_NUTRITION_DB];
}

function cleanIngredientSearchText(name) {
  return String(name || '')
    .toLowerCase()
    .replace(/\([^)]*\)/g, ' ')
    .replace(/,.*$/g, ' ')
    .replace(/\b(frisch|frische|frischer|frisches|fein|grob|gehackt|gehackte|gewürfelt|gewürfelte|gerieben|geriebener|geriebenes|geschnitten|geschält|klein|groß|mittelgroß|mittelgroße|reif|reife|bio|optional|nach geschmack|etwas|ca\.?|zum braten|zum servieren|zum bestäuben)\b/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

export function matchNutritionItem(ingredientName, db = getFullNutritionDb()) {
  const rawLower = String(ingredientName || '').toLowerCase();
  const cleaned = cleanIngredientSearchText(ingredientName);
  if (!cleaned && !rawLower) return null;

  let bestMatch = null;
  let bestScore = 0;

  for (const item of db) {
    const candidates = [item.name.toLowerCase(), ...(item.aliases || []).map((a) => a.toLowerCase())];
    for (const alias of candidates) {
      if (!alias) continue;
      if (cleaned === alias || rawLower === alias) {
        return item;
      }
      // Prefer longer, more specific alias matches (especially multi-word matches like "gehackte tomaten")
      if (rawLower.includes(alias) || cleaned.includes(alias)) {
        const isMultiWord = alias.includes(' ');
        const score = alias.length + (isMultiWord ? 12 : 0) + (cleaned.startsWith(alias) ? 5 : 0) + (item.custom ? 10 : 0);
        if (score > bestScore) {
          bestScore = score;
          bestMatch = item;
        }
      }
    }
  }

  return bestMatch;
}

export function estimateGrams(scaledIngredient, matchedItem) {
  const amount = scaledIngredient.scaledAmount;
  if (amount === null || amount === undefined || amount <= 0) {
    // e.g. "Salz und Pfeffer" or "Etwas Öl"
    const lower = scaledIngredient.name.toLowerCase();
    if (/salz|pfeffer/.test(lower)) return 2;
    return 0;
  }

  // Average if it's a range like 2-3
  const effectiveAmount = scaledIngredient.scaledAmountMax
    ? (amount + scaledIngredient.scaledAmountMax) / 2
    : amount;

  const unit = (scaledIngredient.unit || '').toLowerCase().trim();

  // Direct weight or volume unit
  if (unit && UNIT_TO_GRAMS[unit] !== undefined) {
    // Check for explicit per-package weight in parentheses, e.g. "(à 400 g)" or "(400 g)"
    if (['dose', 'dosen', 'glas', 'gläser', 'packung', 'packungen', 'pck', 'pck.', 'becher'].includes(unit)) {
      const explicitWeight = String(scaledIngredient.name || '').match(/\((?:à|a|je)?\s*(\d+(?:[.,]\d+)?)\s*(g|ml|kg|l)\)/i);
      if (explicitWeight) {
        const w = Number(explicitWeight[1].replace(',', '.'));
        const wUnit = explicitWeight[2].toLowerCase();
        const mult = (wUnit === 'kg' || wUnit === 'l') ? 1000 : 1;
        return effectiveAmount * w * mult;
      }
      if (matchedItem?.pieceGrams) {
        return effectiveAmount * matchedItem.pieceGrams;
      }
    }
    if ((unit === 'scheibe' || unit === 'scheiben') && matchedItem?.pieceGrams) {
      return effectiveAmount * matchedItem.pieceGrams;
    }
    if ((unit === 'zehe' || unit === 'zehen') && matchedItem?.pieceGrams) {
      return effectiveAmount * matchedItem.pieceGrams;
    }
    // Oil is slightly lighter per EL (~13.5g)
    if ((unit === 'el' || unit === 'esslöffel') && matchedItem?.id === 'olivenoel') {
      return effectiveAmount * 13.5;
    }
    return effectiveAmount * UNIT_TO_GRAMS[unit];
  }

  // Piece / unitless (e.g. "2 Zwiebeln", "3 Eier", "1 Stk. Paprika")
  if (!unit || ['stück', 'stk', 'stk.', 'st.', 'st', 'schote', 'schoten', 'stange', 'stangen', 'knolle', 'knollen', 'kopf', 'köpfe'].includes(unit)) {
    const pieceWeight = matchedItem?.pieceGrams || 100;
    return effectiveAmount * pieceWeight;
  }

  return effectiveAmount * 50;
}

export function calculateRecipeNutrition(recipe, targetServings = null, customDb = null) {
  const baseServings = Number(recipe.servings) || 4;
  const currentServings = targetServings || baseServings;
  const factor = currentServings / baseServings;
  const db = getFullNutritionDb(customDb);

  const items = [];
  let totalGrams = 0;
  let totalKcal = 0;
  let totalProtein = 0;
  let totalCarbs = 0;
  let totalFat = 0;
  let matchedCount = 0;
  let ingredientCount = 0;

  for (const rawLine of recipe.ingredients || []) {
    const parsed = parseIngredientLine(rawLine);
    if (parsed.isGroup || !parsed.raw) continue;
    ingredientCount++;

    const scaled = scaleIngredient(parsed, factor);
    const matched = matchNutritionItem(parsed.name, db);
    const grams = estimateGrams(scaled, matched);

    if (matched) {
      matchedCount++;
      const mult = grams / 100;
      const kcal = matched.kcal * mult;
      const protein = matched.protein * mult;
      const carbs = matched.carbs * mult;
      const fat = matched.fat * mult;

      totalGrams += grams;
      totalKcal += kcal;
      totalProtein += protein;
      totalCarbs += carbs;
      totalFat += fat;

      items.push({
        raw: rawLine,
        name: parsed.name,
        displayAmount: [scaled.displayAmount, scaled.unit].filter(Boolean).join(' '),
        matched,
        grams: Math.round(grams),
        kcal: Math.round(kcal),
        protein: Math.round(protein * 10) / 10,
        carbs: Math.round(carbs * 10) / 10,
        fat: Math.round(fat * 10) / 10
      });
    } else {
      items.push({
        raw: rawLine,
        name: parsed.name,
        displayAmount: [scaled.displayAmount, scaled.unit].filter(Boolean).join(' '),
        matched: null,
        grams: Math.round(grams),
        kcal: 0,
        protein: 0,
        carbs: 0,
        fat: 0
      });
    }
  }

  const perServing = {
    grams: Math.round(totalGrams / currentServings),
    kcal: Math.round(totalKcal / currentServings),
    protein: Math.round((totalProtein / currentServings) * 10) / 10,
    carbs: Math.round((totalCarbs / currentServings) * 10) / 10,
    fat: Math.round((totalFat / currentServings) * 10) / 10
  };

  const per100g = totalGrams > 0
    ? {
        kcal: Math.round((totalKcal / totalGrams) * 100),
        protein: Math.round((totalProtein / totalGrams) * 1000) / 10,
        carbs: Math.round((totalCarbs / totalGrams) * 1000) / 10,
        fat: Math.round((totalFat / totalGrams) * 1000) / 10
      }
    : { kcal: 0, protein: 0, carbs: 0, fat: 0 };

  return {
    servings: currentServings,
    total: {
      grams: Math.round(totalGrams),
      kcal: Math.round(totalKcal),
      protein: Math.round(totalProtein * 10) / 10,
      carbs: Math.round(totalCarbs * 10) / 10,
      fat: Math.round(totalFat * 10) / 10
    },
    perServing,
    per100g,
    coverage: ingredientCount > 0 ? Math.round((matchedCount / ingredientCount) * 100) : 100,
    matchedCount,
    ingredientCount,
    items
  };
}

/**
 * Live-Suche über die kostenlose Open Food Facts API (ohne API-Key).
 */
export async function searchOpenFoodFacts(query) {
  const q = String(query || '').trim();
  if (!q) return [];

  const url = `https://de.openfoodfacts.org/cgi/search.pl?search_terms=${encodeURIComponent(q)}&search_simple=1&action=process&json=1&page_size=8&fields=product_name,brands,nutriments,code`;
  const res = await fetch(url);
  if (!res.ok) throw new Error(`Open Food Facts antwortete mit Status ${res.status}`);
  const data = await res.json();

  return (data.products || [])
    .filter((p) => p.product_name && p.nutriments && (p.nutriments['energy-kcal_100g'] !== undefined || p.nutriments['energy-kcal'] !== undefined))
    .map((p) => ({
      id: `off-${p.code || Date.now()}`,
      name: p.brands ? `${p.product_name} (${p.brands.split(',')[0]})` : p.product_name,
      kcal: Math.round(Number(p.nutriments['energy-kcal_100g'] ?? p.nutriments['energy-kcal'] ?? 0)),
      protein: Math.round(Number(p.nutriments.proteins_100g ?? 0) * 10) / 10,
      carbs: Math.round(Number(p.nutriments.carbohydrates_100g ?? 0) * 10) / 10,
      fat: Math.round(Number(p.nutriments.fat_100g ?? 0) * 10) / 10,
      source: 'Open Food Facts'
    }));
}
