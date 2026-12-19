import test from 'node:test';
import assert from 'node:assert/strict';

import { isNonRecipeNote, parseObsidianRecipe, serializeObsidianRecipe } from '../src/lib/markdown.js';
import {
  encodeUtf8Base64,
  decodeUtf8Base64,
  fetchRecipesFromGitHub,
  saveRecipeToGitHub,
  deleteRecipeFromGitHub
} from '../src/lib/githubSync.js';
import {
  fetchTodoistProjects,
  sendIngredientsToTodoist
} from '../src/lib/todoist.js';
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

test('GitHub two-way sync: UTF-8 base64, fetch with WebP image, save & delete', async () => {
  const sampleMd = `---
title: Kürbissuppe 🎃
tags: [kochen, rezepte, suppe]
servings: 4
---

# Kürbissuppe 🎃

![[Bilder/kuerbissuppe.webp]]

## Zutaten
- 800 g Hokkaido-Kürbis
- 1 Zwiebel

## Zubereitung
1. Kürbis würfeln und 20 Minuten kochen.
`;

  assert.equal(decodeUtf8Base64(encodeUtf8Base64(sampleMd)), sampleMd);

  const calls = [];
  const mockFetch = async (url, opts = {}) => {
    calls.push({ url, method: opts.method || 'GET', body: opts.body ? JSON.parse(opts.body) : null });
    if (url.includes('/git/trees/')) {
      return {
        ok: true,
        status: 200,
        json: async () => ({
          tree: [
            { path: 'Kürbissuppe.md', type: 'blob', sha: 'sha-md-1' },
            { path: 'Bilder/kuerbissuppe.webp', type: 'blob', sha: 'sha-img-1' },
            { path: '_backup_rezepte/alt.md', type: 'blob', sha: 'sha-skip' }
          ]
        })
      };
    }
    if (url.endsWith('/git/blobs/sha-md-1')) {
      return { ok: true, status: 200, json: async () => ({ content: encodeUtf8Base64(sampleMd) }) };
    }
    if (url.endsWith('/git/blobs/sha-img-1')) {
      return { ok: true, status: 200, json: async () => ({ content: 'UklGRg==' }) };
    }
    if (opts.method === 'PUT') {
      return { ok: true, status: 200, json: async () => ({ content: { sha: 'sha-md-2' } }) };
    }
    if (opts.method === 'DELETE') {
      return { ok: true, status: 200, json: async () => ({}) };
    }
    return { ok: false, status: 404, text: async () => 'Not found' };
  };

  const cfg = { owner: 'chandilaos-boop', repo: 'rezepte-vault', branch: 'main', basePath: '', token: 'ghp_test' };
  const recipes = await fetchRecipesFromGitHub(cfg, mockFetch);
  assert.equal(recipes.length, 1);
  assert.equal(recipes[0].title, 'Kürbissuppe 🎃');
  assert.equal(recipes[0].rawImage, 'Bilder/kuerbissuppe.webp');
  assert.equal(recipes[0].image, 'data:image/webp;base64,UklGRg==');

  recipes[0].servings = 6;
  const saved = await saveRecipeToGitHub(cfg, recipes[0], mockFetch);
  assert.equal(saved, true);
  assert.equal(recipes[0].githubSha, 'sha-md-2');
  const putCall = calls.find((c) => c.method === 'PUT');
  assert.ok(decodeUtf8Base64(putCall.body.content).includes('![[Bilder/kuerbissuppe.webp]]'));
  assert.ok(decodeUtf8Base64(putCall.body.content).includes('servings: 6'));

  const deleted = await deleteRecipeFromGitHub(cfg, recipes[0], mockFetch);
  assert.equal(deleted, true);
});

test('Todoist API v1: list projects and send scaled ingredients as tasks', async () => {
  const sent = [];
  const mockFetch = async (url, opts = {}) => {
    if (url.endsWith('/projects')) {
      return {
        ok: true,
        status: 200,
        json: async () => ({ results: [{ id: 'p1', name: 'Einkauf' }, { id: 'p2', name: 'Inbox' }] })
      };
    }
    if (url.endsWith('/tasks') && opts.method === 'POST') {
      sent.push(JSON.parse(opts.body));
      return { ok: true, status: 200, json: async () => ({ id: `t-${sent.length}` }) };
    }
    return { ok: false, status: 404 };
  };

  const projects = await fetchTodoistProjects('tok_test', mockFetch);
  assert.equal(projects.length, 2);
  assert.equal(projects[0].name, 'Einkauf');

  const res = await sendIngredientsToTodoist(
    { token: 'tok_test', projectId: 'p1', projectName: 'Einkauf' },
    ['400 g Spaghetti', '2 EL Olivenöl'],
    'Spaghetti Bolognese',
    mockFetch
  );
  assert.equal(res.created, 2);
  assert.equal(res.failed, 0);
  assert.equal(sent.length, 2);
  assert.equal(sent[0].project_id, 'p1');
  assert.equal(sent[0].description, 'Rezept: Spaghetti Bolognese');
});



