#!/usr/bin/env node
/**
 * Zwei-Wege-Sync zwischen dem lokalen Obsidian-Rezepte-Ordner (iCloud)
 * und dem privaten GitHub-Repo (rezepte-vault).
 *
 * Hält den Git-Klon bewusst außerhalb von iCloud (~/.cache/rezepte-vault-git),
 * damit iCloud Drive niemals Konflikte auf .git-Dateien erzeugt.
 *
 * Verwendung:
 *   npm run sync-vault
 */

import crypto from 'node:crypto';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';

const OBSIDIAN_DIR =
  process.env.OBSIDIAN_DIR ||
  path.join(
    os.homedir(),
    'Library',
    'Mobile Documents',
    'iCloud~md~obsidian',
    'Documents',
    'Zweites Gehirn',
    '60 🍳 Kochen',
    'Rezepte'
  );

const REPO_URL =
  process.env.VAULT_REPO_URL || 'https://github.com/chandilaos-boop/rezepte-vault.git';
const CACHE_DIR = path.join(os.homedir(), '.cache', 'rezepte-vault-git');
const STATE_FILE = path.join(os.homedir(), '.cache', 'rezepte-vault-sync-state.json');

function git(args, cwd = CACHE_DIR) {
  return execFileSync('git', args, { cwd, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim();
}

function shouldIgnore(name) {
  return (
    name.startsWith('.') ||
    name.startsWith('_backup') ||
    name === 'Thumbs.db'
  );
}

async function listFiles(rootDir, rel = '') {
  const out = new Map();
  const dir = rel ? path.join(rootDir, rel) : rootDir;
  const entries = await fs.readdir(dir, { withFileTypes: true }).catch(() => []);
  for (const entry of entries) {
    if (shouldIgnore(entry.name)) continue;
    const childRel = rel ? `${rel}/${entry.name}` : entry.name;
    const full = path.join(rootDir, childRel);
    if (entry.isDirectory()) {
      const sub = await listFiles(rootDir, childRel);
      for (const [k, v] of sub) out.set(k, v);
    } else if (entry.isFile()) {
      const buf = await fs.readFile(full);
      const stat = await fs.stat(full);
      const hash = crypto.createHash('sha256').update(buf).digest('hex');
      out.set(childRel.normalize('NFC'), {
        full,
        relPath: childRel,
        hash,
        mtimeMs: stat.mtimeMs
      });
    }
  }
  return out;
}

async function copyFileEnsureDir(src, dst) {
  await fs.mkdir(path.dirname(dst), { recursive: true });
  await fs.copyFile(src, dst);
}

async function loadState() {
  try {
    const raw = await fs.readFile(STATE_FILE, 'utf8');
    return JSON.parse(raw);
  } catch {
    return {};
  }
}

async function saveState(stateObj) {
  await fs.mkdir(path.dirname(STATE_FILE), { recursive: true });
  await fs.writeFile(STATE_FILE, JSON.stringify(stateObj, null, 2), 'utf8');
}

async function ensureMirrorRepo() {
  const gitDir = path.join(CACHE_DIR, '.git');
  const exists = await fs.stat(gitDir).then((s) => s.isDirectory()).catch(() => false);
  if (!exists) {
    await fs.mkdir(path.dirname(CACHE_DIR), { recursive: true });
    console.log(`Klone ${REPO_URL} nach ${CACHE_DIR} ...`);
    execFileSync('git', ['clone', REPO_URL, CACHE_DIR], { stdio: 'inherit' });
  } else {
    git(['fetch', 'origin', 'main']);
    git(['checkout', 'main']);
    git(['pull', '--rebase', 'origin', 'main']);
  }
}

async function main() {
  const obsStat = await fs.stat(OBSIDIAN_DIR).catch(() => null);
  if (!obsStat || !obsStat.isDirectory()) {
    console.error(`Obsidian-Ordner nicht gefunden: ${OBSIDIAN_DIR}`);
    process.exit(1);
  }

  await ensureMirrorRepo();

  const lastState = await loadState();
  const obsFiles = await listFiles(OBSIDIAN_DIR);
  const gitFiles = await listFiles(CACHE_DIR);

  const allKeys = new Set([...obsFiles.keys(), ...gitFiles.keys()]);
  let toObsidian = 0;
  let toGitHub = 0;
  let deletedObs = 0;
  let deletedGit = 0;

  for (const key of allKeys) {
    const obs = obsFiles.get(key);
    const rep = gitFiles.get(key);
    const prevHash = lastState[key] || null;

    if (obs && rep) {
      if (obs.hash === rep.hash) continue;
      if (prevHash && obs.hash === prevHash && rep.hash !== prevHash) {
        await copyFileEnsureDir(rep.full, obs.full);
        toObsidian++;
      } else if (prevHash && rep.hash === prevHash && obs.hash !== prevHash) {
        await copyFileEnsureDir(obs.full, rep.full);
        toGitHub++;
      } else if (rep.mtimeMs > obs.mtimeMs) {
        await copyFileEnsureDir(rep.full, obs.full);
        toObsidian++;
      } else {
        await copyFileEnsureDir(obs.full, rep.full);
        toGitHub++;
      }
    } else if (obs && !rep) {
      if (prevHash && obs.hash === prevHash) {
        // Wurde auf GitHub gelöscht und in Obsidian nicht verändert
        await fs.unlink(obs.full);
        deletedObs++;
      } else {
        // Neu in Obsidian angelegt
        await copyFileEnsureDir(obs.full, path.join(CACHE_DIR, obs.relPath));
        toGitHub++;
      }
    } else if (!obs && rep) {
      if (prevHash && rep.hash === prevHash) {
        // Wurde in Obsidian gelöscht und auf GitHub nicht verändert
        await fs.unlink(rep.full);
        deletedGit++;
      } else {
        // Neu auf GitHub (z. B. am iPhone) angelegt
        await copyFileEnsureDir(rep.full, path.join(OBSIDIAN_DIR, rep.relPath));
        toObsidian++;
      }
    }
  }

  const status = git(['status', '--porcelain']);
  if (status) {
    git(['add', '-A']);
    const stamp = new Date().toISOString().slice(0, 16).replace('T', ' ');
    git(['commit', '-m', `Obsidian Sync (${stamp})`]);
    git(['push', 'origin', 'main']);
  }

  const finalObs = await listFiles(OBSIDIAN_DIR);
  const nextState = {};
  for (const [k, v] of finalObs) nextState[k] = v.hash;
  await saveState(nextState);

  console.log(
    `Sync fertig: ${toObsidian} von GitHub → Obsidian, ${toGitHub} von Obsidian → GitHub, ${deletedObs} lokal gelöscht, ${deletedGit} auf GitHub gelöscht.`
  );
}

main().catch((err) => {
  console.error('Sync fehlgeschlagen:', err.message || err);
  process.exit(1);
});
