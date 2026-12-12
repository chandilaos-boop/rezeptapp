/**
 * Screen Wake Lock Manager – verhindert den Ruhezustand des Geräts beim Kochen.
 * Re-akquiriert den Wake Lock automatisch nach Tab-Wechsel (visibilitychange).
 */
class WakeLockManager {
  constructor() {
    this.sentinel = null;
    this.desired = false;
    this.listeners = new Set();

    if (typeof document !== 'undefined') {
      document.addEventListener('visibilitychange', () => {
        if (document.visibilityState === 'visible' && this.desired && !this.sentinel) {
          this.acquire();
        }
      });
    }
  }

  isSupported() {
    return typeof navigator !== 'undefined' && 'wakeLock' in navigator;
  }

  isActive() {
    return Boolean(this.sentinel && !this.sentinel.released);
  }

  subscribe(fn) {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  notify() {
    const state = {
      supported: this.isSupported(),
      active: this.isActive(),
      desired: this.desired
    };
    this.listeners.forEach((fn) => fn(state));
  }

  async acquire() {
    this.desired = true;
    if (!this.isSupported()) {
      this.notify();
      return false;
    }
    try {
      this.sentinel = await navigator.wakeLock.request('screen');
      this.sentinel.addEventListener('release', () => {
        this.sentinel = null;
        this.notify();
      });
      this.notify();
      return true;
    } catch {
      this.sentinel = null;
      this.notify();
      return false;
    }
  }

  async release() {
    this.desired = false;
    if (this.sentinel) {
      try {
        await this.sentinel.release();
      } catch {
        // ignore
      }
      this.sentinel = null;
    }
    this.notify();
  }

  async toggle() {
    if (this.desired || this.isActive()) {
      await this.release();
      return false;
    }
    return this.acquire();
  }
}

export const wakeLockManager = new WakeLockManager();
