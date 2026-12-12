/**
 * Intelligenter Zutaten-Parser & Portions-Skalierer (Deutsch & Englisch).
 */

const UNICODE_FRACTIONS = {
  '¼': 0.25,
  '½': 0.5,
  '¾': 0.75,
  '⅓': 1 / 3,
  '⅔': 2 / 3,
  '⅛': 0.125,
  '⅜': 0.375,
  '⅝': 0.625,
  '⅞': 0.875
};

const KNOWN_UNITS = [
  'kg', 'kilogramm', 'g', 'gramm', 'mg',
  'l', 'liter', 'ml', 'milliliter', 'cl', 'dl',
  'el', 'esslöffel', 'tbsp', 'tl', 'teelöffel', 'tsp',
  'prise', 'prisen', 'msp', 'messerspitze', 'messerspitzen',
  'stück', 'stk', 'stk.', 'st.', 'st',
  'zehe', 'zehen',
  'dose', 'dosen', 'glas', 'gläser',
  'packung', 'packungen', 'pck', 'pck.', 'päckchen', 'pkg',
  'bund', 'bünde', 'zweig', 'zweige', 'stiel', 'stiele', 'blatt', 'blätter',
  'scheibe', 'scheiben', 'tasse', 'tassen', 'cup', 'cups', 'becher',
  'handvoll', 'knolle', 'knollen', 'stange', 'stangen', 'schote', 'schoten',
  'kopf', 'köpfe', 'würfel', 'tropfen', 'spritzer', 'schuss', 'cm', 'oz', 'lb'
];

// Sort longest first so "esslöffel" matches before "l"
const SORTED_UNITS = [...KNOWN_UNITS].sort((a, b) => b.length - a.length);

function parseNumberToken(token) {
  if (!token) return null;
  let t = token.trim();

  // Mixed unicode fraction e.g. "1½" or "1 ½"
  for (const [char, val] of Object.entries(UNICODE_FRACTIONS)) {
    if (t === char) return val;
    if (t.endsWith(char)) {
      const whole = Number(t.slice(0, -1).trim().replace(',', '.'));
      if (!Number.isNaN(whole)) return whole + val;
    }
  }

  // Mixed ASCII fraction e.g. "1 1/2"
  const mixedMatch = t.match(/^(\d+)\s+(\d+)\/(\d+)$/);
  if (mixedMatch) {
    return Number(mixedMatch[1]) + Number(mixedMatch[2]) / Number(mixedMatch[3]);
  }

  // Simple fraction e.g. "1/2"
  const fracMatch = t.match(/^(\d+)\/(\d+)$/);
  if (fracMatch && Number(fracMatch[2]) !== 0) {
    return Number(fracMatch[1]) / Number(fracMatch[2]);
  }

  // Decimal with German comma or dot
  const num = Number(t.replace(',', '.'));
  return Number.isNaN(num) ? null : num;
}

export function parseIngredientLine(rawLine) {
  const original = String(rawLine || '').trim();
  if (!original) {
    return { isGroup: false, raw: '', amount: null, amountMax: null, unit: '', name: '' };
  }

  if (original.startsWith('### ')) {
    return {
      isGroup: true,
      raw: original,
      groupTitle: original.replace(/^###\s+/, '').trim(),
      amount: null,
      amountMax: null,
      unit: '',
      name: ''
    };
  }

  // Match optional leading quantity or range: e.g. "400", "1,5", "1/2", "1 1/2", "½", "2-3", "2–3"
  const qtyPattern = /^((?:\d+\s+)?\d+\/\d+|\d+[.,]\d+|\d+\s*[¼½¾⅓⅔⅛⅜⅝⅞]|[¼½¾⅓⅔⅛⅜⅝⅞]|\d+)(?:\s*[-–]\s*((?:\d+\s+)?\d+\/\d+|\d+[.,]\d+|\d+\s*[¼½¾⅓⅔⅛⅜⅝⅞]|[¼½¾⅓⅔⅛⅜⅝⅞]|\d+))?\s*(.*)$/;
  const match = original.match(qtyPattern);

  let amount = null;
  let amountMax = null;
  let rest = original;

  if (match) {
    const parsedMin = parseNumberToken(match[1]);
    if (parsedMin !== null) {
      amount = parsedMin;
      amountMax = match[2] ? parseNumberToken(match[2]) : null;
      rest = match[3] || '';
    }
  }

  // Match optional unit at start of `rest`
  let unit = '';
  let name = rest.trim();

  if (amount !== null && name) {
    const lowerRest = name.toLowerCase();
    for (const u of SORTED_UNITS) {
      const escaped = u.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
      const re = new RegExp(`^(${escaped})(?:(?=\\s)|(?=,)|(?=$))`, 'i');
      const uMatch = lowerRest.match(re);
      if (uMatch) {
        unit = name.slice(0, uMatch[1].length);
        name = name.slice(uMatch[1].length).trim();
        break;
      }
    }
  }

  return {
    isGroup: false,
    raw: original,
    amount,
    amountMax,
    unit,
    name: name || original
  };
}

export function formatScaledAmount(value, unit = '') {
  if (value === null || value === undefined || Number.isNaN(value)) return '';

  const u = unit.toLowerCase();
  const isMetric = ['g', 'gramm', 'kg', 'kilogramm', 'mg', 'ml', 'milliliter', 'l', 'liter', 'cl', 'dl'].includes(u);

  if (isMetric) {
    if (value >= 100) return String(Math.round(value));
    if (value >= 10) {
      const rounded = Math.round(value * 2) / 2;
      return Number.isInteger(rounded) ? String(rounded) : rounded.toFixed(1).replace('.', ',');
    }
    const rounded = Math.round(value * 10) / 10;
    return Number.isInteger(rounded) ? String(rounded) : rounded.toFixed(1).replace('.', ',');
  }

  // Nice culinary fractions for spoons, pieces, cups, etc.
  const whole = Math.floor(value);
  const frac = value - whole;

  const fractionMap = [
    [0, ''],
    [0.25, '¼'],
    [1 / 3, '⅓'],
    [0.5, '½'],
    [2 / 3, '⅔'],
    [0.75, '¾'],
    [1, '']
  ];

  let closest = fractionMap[0];
  let minDiff = Math.abs(frac - closest[0]);
  for (const entry of fractionMap) {
    const diff = Math.abs(frac - entry[0]);
    if (diff < minDiff) {
      minDiff = diff;
      closest = entry;
    }
  }

  if (minDiff <= 0.06) {
    if (closest[0] === 1) return String(whole + 1);
    if (closest[0] === 0) return whole === 0 ? (value > 0 ? '¼' : '0') : String(whole);
    return whole > 0 ? `${whole} ${closest[1]}` : closest[1];
  }

  const rounded = Math.round(value * 10) / 10;
  return Number.isInteger(rounded) ? String(rounded) : rounded.toFixed(1).replace('.', ',');
}

export function scaleIngredient(parsed, factor) {
  if (parsed.isGroup || parsed.amount === null) {
    return { ...parsed, scaledAmount: parsed.amount, scaledAmountMax: parsed.amountMax, displayAmount: '' };
  }

  const scaledAmount = parsed.amount * factor;
  const scaledAmountMax = parsed.amountMax !== null ? parsed.amountMax * factor : null;

  const minStr = formatScaledAmount(scaledAmount, parsed.unit);
  const displayAmount = scaledAmountMax !== null
    ? `${minStr}–${formatScaledAmount(scaledAmountMax, parsed.unit)}`
    : minStr;

  return {
    ...parsed,
    scaledAmount,
    scaledAmountMax,
    displayAmount
  };
}
