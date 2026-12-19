/**
 * Zwei-Wege-Synchronisation zwischen der Rezept-App (PWA) und einem privaten GitHub-Repo.
 * - Liest Obsidian-Markdown-Dateien & Bilder (Bilder/*.webp) direkt per GitHub REST API
 * - Cacht Bilder nach Git-SHA in IndexedDB für schnelle & offlinefähige Nutzung auf dem iPhone
 * - Speichert & löscht Rezepte (inkl. neu aufgenommener Fotos) direkt als Git-Commits zurück ins Repo
 */

import {
  isNonRecipeNote,
  parseObsidianRecipe,
  serializeObsidianRecipe,
  slugify
} from './markdown.js';

const GH_CONFIG_KEY = 'rezepte_github_config_v1';
const IMG_DB_NAME = 'rezepte_gh_images_v1';
const IMG_STORE = 'blobs';

const MIME_BY_EXT = {
  webp: 'image/webp',
  jpg: 'image/jpeg',
  jpeg: 'image/jpeg',
  png: 'image/png',
  gif: 'image/gif',
  avif: 'image/avif'
};

export function encodeUtf8Base64(str) {
  const bytes = new TextEncoder().encode(String(str ?? ''));
  let binary = '';
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(binary);
}

export function decodeUtf8Base64(b64) {
  const clean = String(b64 || '').replace(/\s+/g, '');
  const binary = atob(clean);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return new TextDecoder('utf-8').decode(bytes);
}

export function getGitHubConfig() {
  try {
    const raw = localStorage.getItem(GH_CONFIG_KEY);
    if (!raw) return null;
    const cfg = JSON.parse(raw);
    if (!cfg || !cfg.owner || !cfg.repo || !cfg.token) return null;
    return {
      owner: String(cfg.owner).trim(),
      repo: String(cfg.repo).trim(),
      branch: String(cfg.branch || 'main').trim() || 'main',
      basePath: String(cfg.basePath || '').replace(/^\/+|\/+$/g, '').trim(),
      token: String(cfg.token).trim()
    };
  } catch {
    return null;
  }
}

export function saveGitHubConfig(cfg) {
  const clean = {
    owner: String(cfg.owner || '').trim(),
    repo: String(cfg.repo || '').trim(),
    branch: String(cfg.branch || 'main').trim() || 'main',
    basePath: String(cfg.basePath || '').replace(/^\/+|\/+$/g, '').trim(),
    token: String(cfg.token || '').trim()
  };
  localStorage.setItem(GH_CONFIG_KEY, JSON.stringify(clean));
  return clean;
}

export function clearGitHubConfig() {
  try {
    localStorage.removeItem(GH_CONFIG_KEY);
  } catch {
    // ignore
  }
}

function ghHeaders(token) {
  return {
    Accept: 'application/vnd.github+json',
    Authorization: `Bearer ${token}`,
    'X-GitHub-Api-Version': '2022-11-28'
  };
}

function encodeRepoPath(relPath) {
  return relPath
    .split('/')
    .filter(Boolean)
    .map((seg) => encodeURIComponent(seg))
    .join('/');
}

function joinRepoPath(basePath, relPath) {
  const cleanRel = String(relPath || '').replace(/^\/+/, '');
  return basePath ? `${basePath}/${cleanRel}` : cleanRel;
}

function openImageDb() {
  return new Promise((resolve) => {
    try {
      if (typeof indexedDB === 'undefined') {
        resolve(null);
        return;
      }
      const req = indexedDB.open(IMG_DB_NAME, 1);
      req.onupgradeneeded = () => {
        if (!req.result.objectStoreNames.contains(IMG_STORE)) {
          req.result.createObjectStore(IMG_STORE);
        }
      };
      req.onsuccess = () => resolve(req.result);
      req.onerror = () => resolve(null);
    } catch {
      resolve(null);
    }
  });
}

async function getCachedImageDataUrl(sha) {
  const db = await openImageDb();
  if (!db) return null;
  return new Promise((resolve) => {
    try {
      const tx = db.transaction(IMG_STORE, 'readonly');
      const req = tx.objectStore(IMG_STORE).get(sha);
      req.onsuccess = () => resolve(req.result || null);
      req.onerror = () => resolve(null);
    } catch {
      resolve(null);
    }
  });
}

async function putCachedImageDataUrl(sha, dataUrl) {
  const db = await openImageDb();
  if (!db) return;
  return new Promise((resolve) => {
    try {
      const tx = db.transaction(IMG_STORE, 'readwrite');
      tx.objectStore(IMG_STORE).put(dataUrl, sha);
      tx.oncomplete = () => resolve();
      tx.onerror = () => resolve();
    } catch {
      resolve();
    }
  });
}

async function fetchBlobContent(cfg, sha, fetchImpl = fetch) {
  const url = `https://api.github.com/repos/${encodeURIComponent(cfg.owner)}/${encodeURIComponent(cfg.repo)}/git/blobs/${sha}`;
  const res = await fetchImpl(url, { headers: ghHeaders(cfg.token) });
  if (!res.ok) throw new Error(`GitHub Blob-Fehler (${res.status})`);
  const data = await res.json();
  return String(data.content || '').replace(/\s+/g, '');
}

async function resolveGitHubImage(cfg, imageRef, imageByPath, imageByName, fetchImpl = fetch) {
  if (!imageRef || /^https?:\/\//i.test(imageRef) || imageRef.startsWith('data:')) {
    return imageRef;
  }
  const clean = imageRef.replace(/^\/+/, '');
  const baseName = clean.split('/').pop()?.toLowerCase() || '';
  const entry =
    imageByPath.get(clean.toLowerCase()) ||
    imageByPath.get(joinRepoPath(cfg.basePath, clean).toLowerCase()) ||
    imageByName.get(baseName);

  if (!entry) return '';

  const cached = await getCachedImageDataUrl(entry.sha);
  if (cached) return cached;

  try {
    const b64 = await fetchBlobContent(cfg, entry.sha, fetchImpl);
    const ext = baseName.split('.').pop()?.toLowerCase() || 'webp';
    const mime = MIME_BY_EXT[ext] || 'image/webp';
    const dataUrl = `data:${mime};base64,${b64}`;
    await putCachedImageDataUrl(entry.sha, dataUrl);
    return dataUrl;
  } catch {
    return '';
  }
}

async function runWithConcurrency(items, limit, fn) {
  const results = new Array(items.length);
  let nextIdx = 0;
  async function worker() {
    while (nextIdx < items.length) {
      const idx = nextIdx++;
      results[idx] = await fn(items[idx], idx);
    }
  }
  const workers = Array.from({ length: Math.min(limit, items.length) }, () => worker());
  await Promise.all(workers);
  return results;
}

/**
 * Lädt alle Rezepte & zugehörige Bilder aus dem konfigurierten GitHub-Repo.
 */
export async function fetchRecipesFromGitHub(cfg, fetchImpl = fetch) {
  const treeUrl = `https://api.github.com/repos/${encodeURIComponent(cfg.owner)}/${encodeURIComponent(cfg.repo)}/git/trees/${encodeURIComponent(cfg.branch)}?recursive=1`;
  const res = await fetchImpl(treeUrl, { headers: ghHeaders(cfg.token) });
  if (!res.ok) {
    if (res.status === 401) throw new Error('GitHub Token ungültig oder abgelaufen.');
    if (res.status === 404) throw new Error('GitHub Repo oder Branch nicht gefunden (Token-Zugriff prüfen).');
    throw new Error(`GitHub Fehler (${res.status})`);
  }
  const treeData = await res.json();
  const entries = Array.isArray(treeData.tree) ? treeData.tree : [];

  const prefix = cfg.basePath ? `${cfg.basePath}/` : '';
  const mdEntries = [];
  const imageByPath = new Map();
  const imageByName = new Map();

  for (const item of entries) {
    if (item.type !== 'blob' || !item.path) continue;
    if (prefix && !item.path.startsWith(prefix)) continue;
    const relPath = prefix ? item.path.slice(prefix.length) : item.path;
    const parts = relPath.split('/');
    if (parts.some((p) => p.startsWith('.') || p.startsWith('_backup'))) continue;

    if (/\.md$/i.test(relPath)) {
      mdEntries.push({ ...item, relPath });
    } else if (/\.(?:webp|jpg|jpeg|png|gif|avif)$/i.test(relPath)) {
      imageByPath.set(relPath.toLowerCase(), item);
      imageByPath.set(item.path.toLowerCase(), item);
      const base = parts[parts.length - 1].toLowerCase();
      if (!imageByName.has(base)) imageByName.set(base, item);
    }
  }

  const parsedList = await runWithConcurrency(mdEntries, 6, async (item) => {
    try {
      const b64 = await fetchBlobContent(cfg, item.sha, fetchImpl);
      const content = decodeUtf8Base64(b64);
      const fileName = item.relPath.split('/').pop() || item.relPath;
      if (isNonRecipeNote(fileName, content)) return null;

      const parsed = parseObsidianRecipe(content, {
        fileName,
        relPath: item.relPath,
        id: slugify(item.relPath.replace(/\.md$/i, ''))
      });
      parsed.githubSha = item.sha;

      if (parsed.image && !/^https?:\/\//i.test(parsed.image) && !parsed.image.startsWith('data:')) {
        parsed.rawImage = parsed.image;
        parsed.image = await resolveGitHubImage(cfg, parsed.image, imageByPath, imageByName, fetchImpl);
      }
      return parsed;
    } catch {
      return null;
    }
  });

  return parsedList.filter(Boolean).sort((a, b) => a.title.localeCompare(b.title, 'de'));
}

async function getFileSha(cfg, repoPath, fetchImpl = fetch) {
  const url = `https://api.github.com/repos/${encodeURIComponent(cfg.owner)}/${encodeURIComponent(cfg.repo)}/contents/${encodeRepoPath(repoPath)}?ref=${encodeURIComponent(cfg.branch)}`;
  const res = await fetchImpl(url, { headers: ghHeaders(cfg.token) });
  if (res.status === 404) return null;
  if (!res.ok) return null;
  const data = await res.json();
  return data.sha || null;
}

async function putFileBase64(cfg, repoPath, base64Content, message, existingSha = null, fetchImpl = fetch) {
  const sha = existingSha || (await getFileSha(cfg, repoPath, fetchImpl));
  const url = `https://api.github.com/repos/${encodeURIComponent(cfg.owner)}/${encodeURIComponent(cfg.repo)}/contents/${encodeRepoPath(repoPath)}`;
  const body = {
    message,
    content: base64Content,
    branch: cfg.branch
  };
  if (sha) body.sha = sha;

  const res = await fetchImpl(url, {
    method: 'PUT',
    headers: {
      ...ghHeaders(cfg.token),
      'Content-Type': 'application/json'
    },
    body: JSON.stringify(body)
  });
  if (!res.ok) {
    const errText = await res.text().catch(() => '');
    throw new Error(`GitHub Speichern fehlgeschlagen (${res.status}): ${errText.slice(0, 120)}`);
  }
  const data = await res.json();
  return data?.content?.sha || null;
}

/**
 * Speichert ein Rezept (und ggf. ein neu aufgenommenes Foto als Bilder/<slug>.<ext>) zurück ins GitHub-Repo.
 */
export async function saveRecipeToGitHub(cfg, recipe, fetchImpl = fetch) {
  const toSave = { ...recipe };

  // Wenn im Editor ein neues Foto als data:image/... gewählt wurde, direkt nach Bilder/ hochladen
  if (toSave.image && toSave.image.startsWith('data:image/') && !toSave.rawImage) {
    const match = toSave.image.match(/^data:image\/([a-zA-Z0-9+.-]+);base64,(.+)$/);
    if (match) {
      const ext = match[1] === 'jpeg' ? 'jpg' : match[1].toLowerCase();
      const imgRel = `Bilder/${slugify(toSave.title)}.${ext}`;
      const imgRepoPath = joinRepoPath(cfg.basePath, imgRel);
      await putFileBase64(
        cfg,
        imgRepoPath,
        match[2],
        `Foto hinzugefügt: ${toSave.title}`,
        null,
        fetchImpl
      );
      toSave.rawImage = imgRel;
      recipe.rawImage = imgRel;
    }
  }

  const relPath = (toSave.relPath || toSave.fileName || `${slugify(toSave.title)}.md`).replace(/^\/+/, '');
  const fullRel = relPath.endsWith('.md') ? relPath : `${relPath}.md`;
  const repoPath = joinRepoPath(cfg.basePath, fullRel);
  const md = serializeObsidianRecipe(toSave);

  const newSha = await putFileBase64(
    cfg,
    repoPath,
    encodeUtf8Base64(md),
    `Rezept gespeichert: ${toSave.title}`,
    toSave.githubSha || null,
    fetchImpl
  );
  if (newSha) recipe.githubSha = newSha;
  recipe.relPath = fullRel;
  return true;
}

/**
 * Löscht ein Rezept aus dem GitHub-Repo.
 */
export async function deleteRecipeFromGitHub(cfg, recipe, fetchImpl = fetch) {
  const relPath = (recipe.relPath || recipe.fileName || '').replace(/^\/+/, '');
  if (!relPath) return false;
  const repoPath = joinRepoPath(cfg.basePath, relPath);
  const sha = recipe.githubSha || (await getFileSha(cfg, repoPath, fetchImpl));
  if (!sha) return false;

  const url = `https://api.github.com/repos/${encodeURIComponent(cfg.owner)}/${encodeURIComponent(cfg.repo)}/contents/${encodeRepoPath(repoPath)}`;
  const res = await fetchImpl(url, {
    method: 'DELETE',
    headers: {
      ...ghHeaders(cfg.token),
      'Content-Type': 'application/json'
    },
    body: JSON.stringify({
      message: `Rezept gelöscht: ${recipe.title || relPath}`,
      sha,
      branch: cfg.branch
    })
  });
  return res.ok;
}
