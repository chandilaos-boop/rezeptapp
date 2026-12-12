/**
 * Erkennt Zeitangaben im Rezepttext (z. B. "15 Minuten", "20 Min.", "1 Stunde", "10-15 Min.")
 * und verwaltet mehrere parallele Koch-Timer mit akustischem Signal.
 */

const TIME_REGEX = /\b(\d+(?:[.,]\d+)?)\s*(?:[-–]\s*(\d+(?:[.,]\d+)?)\s*)?(stunden?|std\.?|h|minuten?|min\.?|sekunden?|sek\.?|sec\.?)\b/gi;

export function parseDurationToSeconds(numStr, unitStr) {
  const num = Number(String(numStr).replace(',', '.'));
  if (Number.isNaN(num) || num <= 0) return 0;
  const u = unitStr.toLowerCase();
  if (/^(stunden?|std\.?|h)$/.test(u)) return Math.round(num * 3600);
  if (/^(minuten?|min\.?)$/.test(u)) return Math.round(num * 60);
  return Math.round(num);
}

/**
 * Zerlegt einen Zubereitungsschritt in Text- und Timer-Segmente.
 */
export function tokenizeStepTimers(text) {
  const str = String(text || '');
  const segments = [];
  let lastIndex = 0;

  TIME_REGEX.lastIndex = 0;
  let match;
  while ((match = TIME_REGEX.exec(str)) !== null) {
    if (match.index > lastIndex) {
      segments.push({ type: 'text', value: str.slice(lastIndex, match.index) });
    }
    const primaryNum = match[2] || match[1]; // Use upper bound for ranges like 10-15 Min.
    const seconds = parseDurationToSeconds(primaryNum, match[3]);
    if (seconds > 0) {
      segments.push({
        type: 'timer',
        label: match[0],
        seconds
      });
    } else {
      segments.push({ type: 'text', value: match[0] });
    }
    lastIndex = match.index + match[0].length;
  }

  if (lastIndex < str.length) {
    segments.push({ type: 'text', value: str.slice(lastIndex) });
  }

  return segments;
}

export function formatTimerSeconds(totalSec) {
  const s = Math.max(0, Math.floor(totalSec));
  const hrs = Math.floor(s / 3600);
  const mins = Math.floor((s % 3600) / 60);
  const secs = s % 60;
  if (hrs > 0) {
    return `${hrs}:${String(mins).padStart(2, '0')}:${String(secs).padStart(2, '0')}`;
  }
  return `${String(mins).padStart(2, '0')}:${String(secs).padStart(2, '0')}`;
}

function playChime() {
  try {
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtx) return;
    const ctx = new AudioCtx();
    const notes = [587.33, 783.99, 1046.5]; // D5 - G5 - C6 warm kitchen chime
    notes.forEach((freq, i) => {
      const osc = ctx.createOscillator();
      const gain = ctx.createGain();
      osc.type = 'sine';
      osc.frequency.value = freq;
      gain.gain.setValueAtTime(0.001, ctx.currentTime + i * 0.18);
      gain.gain.exponentialRampToValueAtTime(0.18, ctx.currentTime + i * 0.18 + 0.03);
      gain.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + i * 0.18 + 0.6);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(ctx.currentTime + i * 0.18);
      osc.stop(ctx.currentTime + i * 0.18 + 0.65);
    });
  } catch {
    // ignore audio errors
  }
}

class TimerManager {
  constructor() {
    this.timers = [];
    this.listeners = new Set();
    this.intervalId = null;
  }

  subscribe(fn) {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  notify() {
    const snapshot = this.timers.map((t) => ({ ...t }));
    this.listeners.forEach((fn) => fn(snapshot));
  }

  ensureTicking() {
    if (this.intervalId) return;
    this.intervalId = setInterval(() => this.tick(), 500);
  }

  stopTickingIfIdle() {
    if (!this.timers.some((t) => t.running) && this.intervalId) {
      clearInterval(this.intervalId);
      this.intervalId = null;
    }
  }

  tick() {
    const now = Date.now();
    let changed = false;
    for (const t of this.timers) {
      if (!t.running) continue;
      const remaining = Math.max(0, Math.ceil((t.endTime - now) / 1000));
      if (remaining !== t.remaining) {
        t.remaining = remaining;
        changed = true;
      }
      if (remaining === 0 && !t.finished) {
        t.running = false;
        t.finished = true;
        changed = true;
        playChime();
      }
    }
    if (changed) this.notify();
    this.stopTickingIfIdle();
  }

  start(label, seconds) {
    const id = `timer-${Date.now()}-${Math.random().toString(36).slice(2, 6)}`;
    const now = Date.now();
    this.timers.push({
      id,
      label: label || formatTimerSeconds(seconds),
      total: seconds,
      remaining: seconds,
      running: true,
      finished: false,
      endTime: now + seconds * 1000
    });
    this.ensureTicking();
    this.notify();
    return id;
  }

  togglePause(id) {
    const t = this.timers.find((x) => x.id === id);
    if (!t || t.finished) return;
    if (t.running) {
      t.running = false;
    } else {
      t.running = true;
      t.endTime = Date.now() + t.remaining * 1000;
      this.ensureTicking();
    }
    this.notify();
    this.stopTickingIfIdle();
  }

  reset(id) {
    const t = this.timers.find((x) => x.id === id);
    if (!t) return;
    t.remaining = t.total;
    t.finished = false;
    t.running = true;
    t.endTime = Date.now() + t.total * 1000;
    this.ensureTicking();
    this.notify();
  }

  remove(id) {
    this.timers = this.timers.filter((x) => x.id !== id);
    this.notify();
    this.stopTickingIfIdle();
  }
}

export const timerManager = new TimerManager();
