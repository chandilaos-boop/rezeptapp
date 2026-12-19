import http from 'node:http';
import fs from 'node:fs/promises';
import fsSync from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  isNonRecipeNote,
  parseObsidianRecipe,
  serializeObsidianRecipe,
  slugify
} from './src/lib/markdown.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const PORT = Number(process.env.PORT || 5173);

// Auto-detect configured or default iCloud Obsidian recipe folder on macOS
const DEFAULT_ICLOUD_RECIPE_DIR = path.join(
  os.homedir(),
  'Library',
  'Mobile Documents',
  'iCloud~md~obsidian',
  'Documents',
  'Zweites Gehirn',
  '60 🍳 Kochen',
  'Rezepte'
);

function resolveObsidianDir() {
  const candidates = [
    process.env.OBSIDIAN_DIR,
    DEFAULT_ICLOUD_RECIPE_DIR
  ].filter(Boolean);

  for (const dir of candidates) {
    try {
      if (fsSync.statSync(dir).isDirectory()) return dir;
    } catch {
      // path does not exist on this machine
    }
  }
  return null;
}

function resolveVaultRoot(recipeDir) {
  if (!recipeDir) return null;
  let curr = path.resolve(recipeDir);
  for (let i = 0; i < 4; i++) {
    try {
      if (fsSync.statSync(path.join(curr, '.obsidian')).isDirectory()) return curr;
    } catch {
      // keep walking up
    }
    const parent = path.dirname(curr);
    if (parent === curr) break;
    curr = parent;
  }
  return path.dirname(recipeDir);
}

const OBSIDIAN_DIR = resolveObsidianDir();
// Parent vault root (e.g. "Zweites Gehirn") for locating Obsidian attachment images
const VAULT_ROOT = resolveVaultRoot(OBSIDIAN_DIR);

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
  '.webp': 'image/webp',
  '.jxl': 'image/jxl',
  '.avif': 'image/avif',
  '.gif': 'image/gif',
  '.md': 'text/markdown; charset=utf-8',
  '.ico': 'image/x-icon'
};

async function readJsonBody(req) {
  const chunks = [];
  for await (const chunk of req) chunks.push(chunk);
  return JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}');
}

async function walkMarkdownFiles(dir, baseDir = dir, depth = 0) {
  const results = [];
  if (depth > 4) return results;
  const entries = await fs.readdir(dir, { withFileTypes: true }).catch(() => []);
  for (const entry of entries) {
    if (entry.name.startsWith('.') || entry.name.startsWith('_backup')) continue;
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      results.push(...(await walkMarkdownFiles(full, baseDir, depth + 1)));
    } else if (entry.isFile() && /\.md$/i.test(entry.name)) {
      const content = await fs.readFile(full, 'utf8').catch(() => '');
      if (isNonRecipeNote(entry.name, content)) continue;
      const stat = await fs.stat(full);
      const relPath = path.relative(baseDir, full);
      const parsed = parseObsidianRecipe(content, {
        fileName: entry.name,
        relPath,
        id: slugify(relPath.replace(/\.md$/i, '')),
        updatedAt: stat.mtime.toISOString()
      });

      // Rewrite relative/Obsidian-embedded image references to /api/vault/asset
      if (
        parsed.image &&
        !/^https?:\/\//i.test(parsed.image) &&
        !parsed.image.startsWith('data:') &&
        !parsed.image.startsWith('./images/')
      ) {
        parsed.rawImage = parsed.image;
        parsed.image = `/api/vault/asset?file=${encodeURIComponent(parsed.image)}`;
      }
      results.push(parsed);
    }
  }
  return results;
}

async function findAssetInVault(fileParam) {
  if (!OBSIDIAN_DIR || !fileParam) return null;
  const clean = fileParam.replace(/^\/+/, '').replace(/\.\./g, '');
  const baseName = path.basename(clean);

  // Direct checks first
  const directCandidates = [
    path.join(OBSIDIAN_DIR, clean),
    VAULT_ROOT ? path.join(VAULT_ROOT, clean) : null,
    VAULT_ROOT ? path.join(VAULT_ROOT, 'attachments', baseName) : null,
    VAULT_ROOT ? path.join(VAULT_ROOT, 'Attachments', baseName) : null,
    VAULT_ROOT ? path.join(VAULT_ROOT, 'Medien', baseName) : null,
    path.join(OBSIDIAN_DIR, 'Bilder', baseName),
    path.join(OBSIDIAN_DIR, 'attachments', baseName)
  ].filter(Boolean);

  for (const candidate of directCandidates) {
    const resolved = path.resolve(candidate);
    if (VAULT_ROOT && !resolved.startsWith(path.resolve(VAULT_ROOT))) continue;
    const stat = await fs.stat(resolved).catch(() => null);
    if (stat && stat.isFile()) return resolved;
  }

  return null;
}

function getLanAddresses() {
  const nets = os.networkInterfaces();
  const preferred = [];
  const fallback = [];
  for (const [iface, list] of Object.entries(nets)) {
    // Skip virtual/VPN/bridge/docker interfaces that iPad/iPhone cannot reach
    if (/^(lo|utun|tun|tap|bridge|docker|veth|awdl|llw|anpi)/i.test(iface)) continue;
    for (const net of list || []) {
      if (net.family !== 'IPv4' || net.internal) continue;
      if (net.address.startsWith('169.254.') || net.address.startsWith('198.18.')) continue;
      if (/^(en0|en1|wlan0|wlp)/i.test(iface)) {
        preferred.push({ iface, address: net.address });
      } else {
        fallback.push({ iface, address: net.address });
      }
    }
  }
  return [...preferred, ...fallback];
}

function sendJson(res, status, obj) {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(obj));
}

const server = http.createServer(async (req, res) => {
  try {
    const reqUrl = new URL(req.url || '/', `http://localhost:${PORT}`);

    // --- Live Obsidian iCloud Vault API ---
    if (reqUrl.pathname === '/api/vault/status') {
      sendJson(res, 200, {
        connected: Boolean(OBSIDIAN_DIR),
        vaultName: OBSIDIAN_DIR ? path.basename(OBSIDIAN_DIR) : null,
        dir: OBSIDIAN_DIR
      });
      return;
    }

    if (reqUrl.pathname === '/api/vault/recipes' && req.method === 'GET') {
      if (!OBSIDIAN_DIR) {
        sendJson(res, 200, { connected: false, recipes: [] });
        return;
      }
      const recipes = await walkMarkdownFiles(OBSIDIAN_DIR);
      sendJson(res, 200, {
        connected: true,
        vaultName: path.basename(OBSIDIAN_DIR),
        recipes
      });
      return;
    }

    if (reqUrl.pathname === '/api/vault/save' && req.method === 'POST') {
      if (!OBSIDIAN_DIR) {
        sendJson(res, 400, { error: 'Kein Obsidian-Ordner verbunden.' });
        return;
      }
      const recipe = await readJsonBody(req);
      const targetRel = (recipe.relPath || recipe.fileName || `${slugify(recipe.title)}.md`)
        .replace(/^(\.\.(\/|\\|$))+/, '');
      const fullTarget = path.resolve(OBSIDIAN_DIR, targetRel.endsWith('.md') ? targetRel : `${targetRel}.md`);
      if (!fullTarget.startsWith(path.resolve(OBSIDIAN_DIR))) {
        sendJson(res, 403, { error: 'Ungültiger Dateipfad.' });
        return;
      }
      await fs.mkdir(path.dirname(fullTarget), { recursive: true });
      const toSerialize = { ...recipe, image: recipe.rawImage || recipe.image };
      await fs.writeFile(fullTarget, serializeObsidianRecipe(toSerialize), 'utf8');
      sendJson(res, 200, { ok: true, fileName: path.basename(fullTarget) });
      return;
    }

    if (reqUrl.pathname === '/api/vault/delete' && req.method === 'POST') {
      if (!OBSIDIAN_DIR) {
        sendJson(res, 400, { error: 'Kein Obsidian-Ordner verbunden.' });
        return;
      }
      const { relPath, fileName } = await readJsonBody(req);
      const targetRel = (relPath || fileName || '').replace(/^(\.\.(\/|\\|$))+/, '');
      if (!targetRel) {
        sendJson(res, 400, { error: 'Dateiname fehlt.' });
        return;
      }
      const fullTarget = path.resolve(OBSIDIAN_DIR, targetRel);
      if (!fullTarget.startsWith(path.resolve(OBSIDIAN_DIR))) {
        sendJson(res, 403, { error: 'Ungültiger Dateipfad.' });
        return;
      }
      await fs.unlink(fullTarget).catch(() => {});
      sendJson(res, 200, { ok: true });
      return;
    }

    if (reqUrl.pathname === '/api/vault/asset' && req.method === 'GET') {
      const fileParam = reqUrl.searchParams.get('file');
      const assetPath = await findAssetInVault(fileParam);
      if (!assetPath) {
        res.writeHead(404);
        res.end('Asset not found');
        return;
      }
      const ext = path.extname(assetPath).toLowerCase();
      const content = await fs.readFile(assetPath);
      res.writeHead(200, { 'Content-Type': MIME_TYPES[ext] || 'application/octet-stream' });
      res.end(content);
      return;
    }

    // --- Built-in recipe URL proxy ---
    if (reqUrl.pathname === '/api/import-url') {
      const target = reqUrl.searchParams.get('url');
      if (!target || !/^https?:\/\//i.test(target)) {
        sendJson(res, 400, { error: 'Ungültige URL. Bitte eine http(s)-Adresse angeben.' });
        return;
      }
      try {
        const controller = new AbortController();
        const timeout = setTimeout(() => controller.abort(), 10000);
        const upstream = await fetch(target, {
          signal: controller.signal,
          headers: {
            'User-Agent': 'RezepteApp/1.0 (+https://github.com/chandilaos-boop/rezeptapp)',
            Accept: 'text/html,application/xhtml+xml'
          }
        });
        clearTimeout(timeout);
        if (!upstream.ok) {
          sendJson(res, 502, { error: `Website antwortete mit Status ${upstream.status}` });
          return;
        }
        const html = await upstream.text();
        sendJson(res, 200, { html, url: target });
      } catch (err) {
        sendJson(res, 502, { error: `Abruf fehlgeschlagen: ${err.message}` });
      }
      return;
    }

    // --- Static PWA files ---
    let relPath = decodeURIComponent(reqUrl.pathname);
    if (relPath === '/') relPath = '/index.html';
    const safePath = path.normalize(relPath).replace(/^(\.\.(\/|\\|$))+/, '');
    const fullPath = path.join(__dirname, safePath);

    if (!fullPath.startsWith(__dirname)) {
      res.writeHead(403);
      res.end('Forbidden');
      return;
    }

    const stat = await fs.stat(fullPath).catch(() => null);
    if (!stat || stat.isDirectory()) {
      res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end('Not found');
      return;
    }

    const ext = path.extname(fullPath).toLowerCase();
    const content = await fs.readFile(fullPath);
    res.writeHead(200, {
      'Content-Type': MIME_TYPES[ext] || 'application/octet-stream',
      'Cache-Control': 'no-cache'
    });
    res.end(content);
  } catch (err) {
    res.writeHead(500, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end(`Server error: ${err.message}`);
  }
});

server.listen(PORT, '0.0.0.0', () => {
  const host = os.hostname().replace(/\.local$/i, '');
  console.log(`\nRezepte-App läuft lokal auf:      http://localhost:${PORT}`);
  console.log(`iPhone / iPad (Bonjour im WLAN):  http://${host}.local:${PORT}`);
  const lans = getLanAddresses();
  for (const item of lans) {
    console.log(`iPhone / iPad (IP via ${item.iface}):      http://${item.address}:${PORT}`);
  }
  if (OBSIDIAN_DIR) {
    console.log(`Obsidian iCloud-Ordner verbunden: ${OBSIDIAN_DIR}\n`);
  } else {
    console.log(`Obsidian-Ordner (optional per OBSIDIAN_DIR="..." setzen): nicht lokal gefunden, nutze Browser-Speicher.\n`);
  }
});
