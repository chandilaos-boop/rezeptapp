import { isNonRecipeNote, parseObsidianRecipe, serializeObsidianRecipe, slugify } from './markdown.js';
import { SAMPLE_RECIPES_MD } from '../data/sampleRecipes.js';
import {
  clearGitHubConfig,
  deleteRecipeFromGitHub,
  fetchRecipesFromGitHub,
  getGitHubConfig,
  saveGitHubConfig,
  saveRecipeToGitHub
} from './githubSync.js';

const RECIPES_STORAGE_KEY = 'rezepte_recipes_v1';
const IDB_NAME = 'rezepte_vault_db';
const IDB_STORE = 'handles';
const VAULT_HANDLE_KEY = 'obsidian_vault_dir';

let activeDirHandle = null;
let serverVaultConnected = false;
let serverVaultName = null;
let githubSyncConnected = false;
let githubVaultName = null;

function openHandleDb() {
  return new Promise((resolve, reject) => {
    try {
      if (typeof indexedDB === 'undefined') {
        resolve(null);
        return;
      }
      const req = indexedDB.open(IDB_NAME, 1);
      req.onupgradeneeded = () => {
        if (!req.result.objectStoreNames.contains(IDB_STORE)) {
          req.result.createObjectStore(IDB_STORE);
        }
      };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => reject(req.error);
    } catch {
      resolve(null);
    }
  });
}

async function saveDirHandle(handle) {
  try {
    const db = await openHandleDb();
    if (!db) return;
    await new Promise((resolve, reject) => {
      const tx = db.transaction(IDB_STORE, 'readwrite');
      tx.objectStore(IDB_STORE).put(handle, VAULT_HANDLE_KEY);
      tx.oncomplete = () => resolve();
      tx.onerror = () => reject(tx.error);
    });
  } catch {
    // ignore
  }
}

export async function getSavedDirHandle() {
  try {
    const db = await openHandleDb();
    if (!db) return null;
    return await new Promise((resolve, reject) => {
      const tx = db.transaction(IDB_STORE, 'readonly');
      const req = tx.objectStore(IDB_STORE).get(VAULT_HANDLE_KEY);
      req.onsuccess = () => resolve(req.result || null);
      req.onerror = () => reject(req.error);
    });
  } catch {
    return null;
  }
}

export function supportsFileSystemAccess() {
  return typeof window !== 'undefined' && typeof window.showDirectoryPicker === 'function';
}

export function getActiveVaultName() {
  if (serverVaultConnected && serverVaultName) return `${serverVaultName} (iCloud)`;
  if (githubSyncConnected && githubVaultName) return `${githubVaultName.split('/').pop()} (GitHub)`;
  return activeDirHandle ? activeDirHandle.name : null;
}

export function isGitHubConnected() {
  return githubSyncConnected && Boolean(getGitHubConfig());
}

export function getSavedGitHubConfig() {
  return getGitHubConfig();
}

export function disconnectVault() {
  activeDirHandle = null;
  serverVaultConnected = false;
  serverVaultName = null;
  githubSyncConnected = false;
  githubVaultName = null;
}

export function disconnectGitHubVault() {
  clearGitHubConfig();
  githubSyncConnected = false;
  githubVaultName = null;
}

/**
 * Verbindet die App mit einem privaten GitHub-Repo und lädt alle Rezepte (Zwei-Wege-Sync).
 */
export async function connectGitHubVault(configInput = null) {
  const cfg = configInput ? saveGitHubConfig(configInput) : getGitHubConfig();
  if (!cfg) return null;
  const recipes = await fetchRecipesFromGitHub(cfg);
  githubSyncConnected = true;
  githubVaultName = `${cfg.owner}/${cfg.repo}`;
  if (recipes.length > 0) {
    saveLocalRecipes(recipes);
  }
  return {
    vaultName: getActiveVaultName(),
    recipes
  };
}

/**
 * Prüft beim Start, ob der lokale Server direkt mit dem Obsidian iCloud-Ordner verbunden ist.
 * Funktioniert dadurch automatisch auch auf iPhone & iPad im WLAN!
 */
export async function loadServerVaultRecipes() {
  try {
    const res = await fetch('/api/vault/recipes');
    if (!res.ok) return null;
    const data = await res.json();
    if (!data.connected) return null;
    serverVaultConnected = true;
    serverVaultName = data.vaultName || 'Obsidian';
    if (Array.isArray(data.recipes) && data.recipes.length > 0) {
      saveLocalRecipes(data.recipes);
    }
    return {
      vaultName: getActiveVaultName(),
      recipes: Array.isArray(data.recipes) ? data.recipes : []
    };
  } catch {
    return null;
  }
}

export function loadLocalRecipes() {
  try {
    const raw = localStorage.getItem(RECIPES_STORAGE_KEY);
    if (raw) {
      const parsed = JSON.parse(raw);
      if (Array.isArray(parsed) && parsed.length > 0) return parsed;
    }
  } catch {
    // ignore
  }
  const starter = SAMPLE_RECIPES_MD.map((s) =>
    parseObsidianRecipe(s.content, { fileName: s.fileName })
  );
  saveLocalRecipes(starter);
  return starter;
}

export function saveLocalRecipes(recipes) {
  try {
    localStorage.setItem(RECIPES_STORAGE_KEY, JSON.stringify(recipes));
  } catch {
    // ignore quota errors
  }
}

async function readMarkdownFilesFromDirectory(dirHandle, depth = 0) {
  const recipes = [];
  if (depth > 3) return recipes;

  for await (const [name, handle] of dirHandle.entries()) {
    if (name.startsWith('.') || name.startsWith('_backup')) continue;
    if (handle.kind === 'file' && /\.md$/i.test(name)) {
      try {
        const file = await handle.getFile();
        const text = await file.text();
        if (isNonRecipeNote(name, text)) continue;
        const parsed = parseObsidianRecipe(text, {
          fileName: name,
          id: slugify(name.replace(/\.md$/i, '')),
          updatedAt: new Date(file.lastModified).toISOString()
        });
        recipes.push(parsed);
      } catch {
        // skip unreadable file
      }
    } else if (handle.kind === 'directory' && depth < 2) {
      const sub = await readMarkdownFilesFromDirectory(handle, depth + 1);
      recipes.push(...sub);
    }
  }
  return recipes;
}

export async function connectObsidianVault(existingHandle = null) {
  if (!supportsFileSystemAccess()) {
    throw new Error('Dein Browser unterstützt keinen direkten Ordnerzugriff. Starte die Rezept-App auf dem Mac mit npm run dev für Live-Sync auf iPhone & iPad.');
  }

  const handle = existingHandle || (await window.showDirectoryPicker({ mode: 'readwrite' }));
  const perm = await handle.requestPermission({ mode: 'readwrite' });
  if (perm !== 'granted') {
    throw new Error('Ordnerberechtigung wurde nicht erteilt.');
  }

  activeDirHandle = handle;
  await saveDirHandle(handle);

  const recipes = await readMarkdownFilesFromDirectory(handle);
  if (recipes.length > 0) {
    saveLocalRecipes(recipes);
  }
  return { vaultName: handle.name, recipes };
}

export async function writeRecipeToVault(recipe) {
  if (serverVaultConnected) {
    try {
      const res = await fetch('/api/vault/save', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(recipe)
      });
      return res.ok;
    } catch {
      return false;
    }
  }
  const ghCfg = getGitHubConfig();
  if (githubSyncConnected && ghCfg) {
    try {
      return await saveRecipeToGitHub(ghCfg, recipe);
    } catch (err) {
      console.warn('Fehler beim GitHub-Sync (Speichern):', err);
      return false;
    }
  }
  if (!activeDirHandle) return false;
  try {
    const fileName = recipe.fileName && /\.md$/i.test(recipe.fileName)
      ? recipe.fileName
      : `${slugify(recipe.title)}.md`;
    const fileHandle = await activeDirHandle.getFileHandle(fileName, { create: true });
    const writable = await fileHandle.createWritable();
    await writable.write(serializeObsidianRecipe(recipe));
    await writable.close();
    return true;
  } catch (err) {
    console.warn('Fehler beim Schreiben in den Obsidian-Ordner:', err);
    return false;
  }
}

export async function deleteRecipeFromVault(recipe) {
  if (serverVaultConnected) {
    try {
      const res = await fetch('/api/vault/delete', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ relPath: recipe.relPath, fileName: recipe.fileName })
      });
      return res.ok;
    } catch {
      return false;
    }
  }
  const ghCfg = getGitHubConfig();
  if (githubSyncConnected && ghCfg) {
    try {
      return await deleteRecipeFromGitHub(ghCfg, recipe);
    } catch (err) {
      console.warn('Fehler beim GitHub-Sync (Löschen):', err);
      return false;
    }
  }
  if (!activeDirHandle || !recipe.fileName) return false;
  try {
    await activeDirHandle.removeEntry(recipe.fileName);
    return true;
  } catch {
    return false;
  }
}

export async function syncAllRecipesToVault(recipes) {
  if (!serverVaultConnected && !activeDirHandle && !isGitHubConnected()) return 0;
  let written = 0;
  for (const recipe of recipes) {
    const ok = await writeRecipeToVault(recipe);
    if (ok) written++;
  }
  return written;
}

export async function importMarkdownFiles(fileList) {
  const imported = [];
  for (const file of Array.from(fileList || [])) {
    if (!/\.md$/i.test(file.name)) continue;
    const text = await file.text();
    if (isNonRecipeNote(file.name, text)) continue;
    const parsed = parseObsidianRecipe(text, {
      fileName: file.name,
      id: slugify(file.name.replace(/\.md$/i, '')),
      updatedAt: new Date(file.lastModified).toISOString()
    });
    imported.push(parsed);
  }
  return imported;
}

export function downloadRecipeMarkdown(recipe) {
  const content = serializeObsidianRecipe(recipe);
  const fileName = recipe.fileName && /\.md$/i.test(recipe.fileName)
    ? recipe.fileName
    : `${slugify(recipe.title)}.md`;
  const blob = new Blob([content], { type: 'text/markdown;charset=utf-8' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = fileName;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
