/**
 * Todoist API v1 Integration für die Einkaufsliste direkt aus der Rezept-App.
 * Läuft direkt im Browser (Todoist API v1 unterstützt CORS für GitHub Pages & localhost).
 */

const TODOIST_CONFIG_KEY = 'rezepte_todoist_config_v1';
const TODOIST_API_BASE = 'https://api.todoist.com/api/v1';

export function getTodoistConfig() {
  try {
    const raw = localStorage.getItem(TODOIST_CONFIG_KEY);
    if (!raw) return null;
    const cfg = JSON.parse(raw);
    if (!cfg || !cfg.token) return null;
    return {
      token: String(cfg.token).trim(),
      projectId: String(cfg.projectId || '').trim(),
      projectName: String(cfg.projectName || '').trim()
    };
  } catch {
    return null;
  }
}

export function saveTodoistConfig(cfg) {
  const clean = {
    token: String(cfg.token || '').trim(),
    projectId: String(cfg.projectId || '').trim(),
    projectName: String(cfg.projectName || '').trim()
  };
  localStorage.setItem(TODOIST_CONFIG_KEY, JSON.stringify(clean));
  return clean;
}

export function clearTodoistConfig() {
  try {
    localStorage.removeItem(TODOIST_CONFIG_KEY);
  } catch {
    // ignore
  }
}

function todoistHeaders(token) {
  return {
    Authorization: `Bearer ${token}`,
    'Content-Type': 'application/json'
  };
}

/**
 * Lädt alle Todoist-Projekte (unterstützt v1 `{ results: [...] }` sowie einfache Arrays).
 */
export async function fetchTodoistProjects(token, fetchImpl = fetch) {
  const res = await fetchImpl(`${TODOIST_API_BASE}/projects`, {
    method: 'GET',
    headers: { Authorization: `Bearer ${String(token || '').trim()}` }
  });
  if (!res.ok) {
    if (res.status === 401 || res.status === 403) {
      throw new Error('Todoist API-Token ungültig.');
    }
    throw new Error(`Todoist Fehler (${res.status})`);
  }
  const data = await res.json();
  const list = Array.isArray(data) ? data : Array.isArray(data?.results) ? data.results : [];
  return list
    .filter((p) => p && p.id && p.name)
    .map((p) => ({
      id: String(p.id),
      name: String(p.name)
    }));
}

/**
 * Sendet ausgewählte Zutaten als einzelne Einkaufsaufgaben an Todoist.
 */
export async function sendIngredientsToTodoist(cfg, items, recipeTitle, fetchImpl = fetch) {
  const token = String(cfg?.token || '').trim();
  if (!token) throw new Error('Kein Todoist API-Token hinterlegt.');

  const cleanItems = (items || []).map((s) => String(s || '').trim()).filter(Boolean);
  if (cleanItems.length === 0) return { created: 0, failed: 0 };

  let created = 0;
  let failed = 0;
  let nextIdx = 0;
  const concurrency = Math.min(4, cleanItems.length);

  async function worker() {
    while (nextIdx < cleanItems.length) {
      const idx = nextIdx++;
      const content = cleanItems[idx];
      const body = {
        content,
        description: recipeTitle ? `Rezept: ${recipeTitle}` : ''
      };
      if (cfg.projectId) body.project_id = cfg.projectId;
      try {
        const res = await fetchImpl(`${TODOIST_API_BASE}/tasks`, {
          method: 'POST',
          headers: todoistHeaders(token),
          body: JSON.stringify(body)
        });
        if (res.ok) created++;
        else failed++;
      } catch {
        failed++;
      }
    }
  }

  await Promise.all(Array.from({ length: concurrency }, () => worker()));
  return { created, failed };
}
