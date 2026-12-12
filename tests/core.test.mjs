import test from 'node:test';
import assert from 'node:assert/strict';

import { isNonRecipeNote, parseObsidianRecipe, serializeObsidianRecipe } from '../src/lib/markdown.js';
import { parseIngredientLine, scaleIngredient } from '../src/lib/scaling.js';
import { calculateRecipeNutrition } from '../src/lib/nutrition.js';
import { tokenizeStepTimers, formatTimerSeconds } from '../src/lib/timers.js';
import { parseRecipeFromHtml } from '../src/lib/importer.js';
import { SAMPLE_RECIPES_MD } from '../src/data/sampleRecipes.js';

test('Obsidian Markdown parser and serializer round-trip', () => {
  const sample = SAMPLE_RECIPES_MD[0];
  const parsed = parseObsidianRecipe(sample.content, { fileName: sample.fileName });

  assert.equal(parsed.title, 'Klassische Spaghetti Bolognese');
  assert.equal(parsed.servings, 4);
  assert.equal(parsed.rating, 5);
  assert.equal(parsed.favorite, true);
  assert.deepEqual(parsed.categories, ['Hauptgericht', 'Pasta', 'Italienisch']);
  assert.ok(parsed.ingredients.length >= 10);
  assert.equal(parsed.directions.length, 6);

  const md = serializeObsidianRecipe(parsed);
  const reparsed = parseObsidianRecipe(md, { fileName: parsed.fileName });
  assert.equal(reparsed.title, parsed.title);
  assert.equal(reparsed.servings, parsed.servings);
  assert.equal(reparsed.ingredients.length, parsed.ingredients.length);
  assert.equal(reparsed.directions.length, parsed.directions.length);
});

test('Ingredient parser and portion scaling', () => {
  const spaghetti = parseIngredientLine('400 g Spaghetti');
  assert.equal(spaghetti.amount, 400);
  assert.equal(spaghetti.unit, 'g');
  assert.equal(spaghetti.name, 'Spaghetti');

  const scaledHalf = scaleIngredient(spaghetti, 0.5);
  assert.equal(scaledHalf.displayAmount, '200');

  const oil = parseIngredientLine('1 EL Olivenöl');
  const oilHalf = scaleIngredient(oil, 0.5);
  assert.equal(oilHalf.displayAmount, '½');

  const range = parseIngredientLine('2-3 EL Tomatenmark');
  const rangeDouble = scaleIngredient(range, 2);
  assert.equal(rangeDouble.displayAmount, '4–6');
});

test('Calorie and weight calculation scales accurately', () => {
  const recipe = parseObsidianRecipe(SAMPLE_RECIPES_MD[0].content);
  const nut4 = calculateRecipeNutrition(recipe, 4, []);
  const nut8 = calculateRecipeNutrition(recipe, 8, []);

  assert.ok(nut4.total.grams > 1500, 'Expected substantial total dish weight');
  assert.ok(nut4.perServing.kcal > 400 && nut4.perServing.kcal < 1200);
  assert.equal(nut4.coverage, 100, 'All starter ingredients should match built-in DB');

  // Doubling portions should double total weight & kcal, keeping perServing & per100g consistent
  assert.ok(Math.abs(nut8.total.kcal - nut4.total.kcal * 2) <= 2);
  assert.ok(Math.abs(nut8.perServing.kcal - nut4.perServing.kcal) <= 2);
  assert.ok(Math.abs(nut8.per100g.kcal - nut4.per100g.kcal) <= 1);
});

test('Timer extraction from German instructions', () => {
  const segs = tokenizeStepTimers('Zwiebeln 6 Minuten dünsten, dann 10-15 Min. köcheln und 1 Stunde ruhen lassen.');
  const timers = segs.filter((s) => s.type === 'timer');
  assert.equal(timers.length, 3);
  assert.equal(timers[0].seconds, 360);
  assert.equal(timers[1].seconds, 900);
  assert.equal(timers[2].seconds, 3600);
  assert.equal(formatTimerSeconds(3661), '1:01:01');
  assert.equal(formatTimerSeconds(125), '02:05');
});

test('Schema.org JSON-LD HTML recipe import', () => {
  const html = `
    <html><head>
      <script type="application/ld+json">
      {
        "@context": "https://schema.org",
        "@type": "Recipe",
        "name": "Schnelle Tomatensuppe",
        "prepTime": "PT10M",
        "cookTime": "PT20M",
        "recipeYield": "4 Portionen",
        "recipeCategory": ["Suppe", "Vegetarisch"],
        "recipeIngredient": ["800 g gehackte Tomaten", "1 Zwiebel", "2 EL Olivenöl"],
        "recipeInstructions": [
          {"@type": "HowToStep", "text": "Zwiebel 5 Minuten anbraten."},
          {"@type": "HowToStep", "text": "Tomaten zugeben und 15 Minuten köcheln."}
        ]
      }
      </script>
    </head></html>
  `;
  const imported = parseRecipeFromHtml(html, 'https://example.com/suppe');
  assert.equal(imported.title, 'Schnelle Tomatensuppe');
  assert.equal(imported.servings, 4);
  assert.equal(imported.prepTime, '10 Min.');
  assert.equal(imported.cookTime, '20 Min.');
  assert.equal(imported.ingredients.length, 3);
  assert.equal(imported.directions.length, 2);
});

test('Obsidian MOC skipping, [[Wikilinks]] and ![[embedded image]] extraction', () => {
  assert.equal(isNonRecipeNote('00 Kochen & Rezepte MOC.md', '# Kochen MOC\n- [[Pasta]]'), true);
  assert.equal(isNonRecipeNote('Pasta Carbonara.md', '## Zutaten\n- 400 g Spaghetti'), false);

  const realObsidianNote = `---
kategorie: ["[[Pasta]]", Italienisch]
portionen: 2 Portionen
kochzeit: 20 Min.
---
# Pasta Carbonara
![[carbonara-foto.jpg|400]]

## Zutaten
- 250 g [[Spaghetti]]
- 2 Eier
- 80 g [[Parmesan|Parmigiano-Reggiano]]

## Zubereitung
1. Nudeln 9 Minuten kochen.
`;

  const parsed = parseObsidianRecipe(realObsidianNote, { fileName: 'Pasta Carbonara.md' });
  assert.equal(parsed.title, 'Pasta Carbonara');
  assert.equal(parsed.servings, 2);
  assert.equal(parsed.image, 'carbonara-foto.jpg');
  assert.deepEqual(parsed.categories, ['Pasta', 'Italienisch']);
  assert.equal(parsed.ingredients[0], '250 g Spaghetti');
  assert.equal(parsed.ingredients[2], '80 g Parmigiano-Reggiano');
});

