#!/usr/bin/env node
/**
 * Konvertiert bestehende Obsidian-Rezeptnotizen sicher in das saubere Markdown-Format der Rezept-App.
 *
 * Verwendung:
 *   npm run format-vault              (Dry-Run: zeigt Vorschau, ändert KEINE Dateien)
 *   npm run format-vault -- --apply   (Legt automatisches Backup an und formatiert Dateien)
 *
 * Optional eigenen Pfad übergeben:
 *   OBSIDIAN_DIR="/pfad/zu/rezepten" npm run format-vault
 */

import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import {
  isNonRecipeNote,
  parseObsidianRecipe,
  serializeObsidianRecipe
} from '../src/lib/markdown.js';

const DEFAULT_DIR = path.join(
  os.homedir(),
  'Library',
  'Mobile Documents',
  'iCloud~md~obsidian',
  'Documents',
  'Zweites Gehirn',
  '60 🍳 Kochen',
  'Rezepte'
);

const args = process.argv.slice(2);
const apply = args.includes('--apply');
const dirArg = args.find((a) => !a.startsWith('--'));
const targetDir = dirArg || process.env.OBSIDIAN_DIR || DEFAULT_DIR;

async function collectMarkdown(dir, depth = 0) {
  const files = [];
  if (depth > 4) return files;
  const entries = await fs.readdir(dir, { withFileTypes: true });
  for (const entry of entries) {
    if (entry.name.startsWith('.') || entry.name.startsWith('_backup')) continue;
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      files.push(...(await collectMarkdown(full, depth + 1)));
    } else if (entry.isFile() && /\.md$/i.test(entry.name)) {
      files.push(full);
    }
  }
  return files;
}

async function main() {
  const stat = await fs.stat(targetDir).catch(() => null);
  if (!stat || !stat.isDirectory()) {
    console.error(`Ordner nicht gefunden: ${targetDir}`);
    console.error('Tipp: Pfad direkt übergeben, z. B.: node scripts/format-obsidian-recipes.mjs "/pfad/zum/ordner"');
    process.exit(1);
  }

  const allFiles = await collectMarkdown(targetDir);
  console.log(`\nOrdner: ${targetDir}`);
  console.log(`Modus:  ${apply ? 'APPLY (mit automatischem Backup)' : 'DRY-RUN (nur Vorschau, keine Änderungen)'}`);
  console.log(`Gefundene .md Dateien: ${allFiles.length}\n`);

  const stamp = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
  const backupDir = path.join(targetDir, `_backup_rezepte_${stamp}`);
  let converted = 0;
  let skipped = 0;

  for (const fullPath of allFiles) {
    const fileName = path.basename(fullPath);
    const relPath = path.relative(targetDir, fullPath);
    const raw = await fs.readFile(fullPath, 'utf8');

    if (isNonRecipeNote(fileName, raw)) {
      console.log(`  [ÜBERSPRUNGEN - MOC/Index] ${relPath}`);
      skipped++;
      continue;
    }

    const parsed = parseObsidianRecipe(raw, { fileName, relPath });
    const formatted = serializeObsidianRecipe(parsed);

    console.log(
      `  [OK] ${relPath} -> "${parsed.title}" (${parsed.ingredients.length} Zutaten, ${parsed.directions.length} Schritte${parsed.image ? ', Foto erkannt' : ''})`
    );

    if (apply) {
      const backupTarget = path.join(backupDir, relPath);
      await fs.mkdir(path.dirname(backupTarget), { recursive: true });
      await fs.writeFile(backupTarget, raw, 'utf8');
      await fs.writeFile(fullPath, formatted, 'utf8');
    }
    converted++;
  }

  console.log(`\nZusammenfassung: ${converted} Rezept(e) ${apply ? 'formatiert' : 'bereit zur Formatierung'}, ${skipped} übersprungen.`);
  if (apply && converted > 0) {
    console.log(`Backup gespeichert unter: ${backupDir}`);
  } else if (!apply && converted > 0) {
    console.log(`Zum Anwenden (inkl. Backup): npm run format-vault -- --apply`);
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
