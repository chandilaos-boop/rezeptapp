/**
 * Klare, minimalistische SVG-Icons (ohne externe CDN-Abhängigkeit).
 */
const svg = (paths, size = 18) =>
  `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${paths}</svg>`;

export const icons = {
  search: (s = 17) => svg('<circle cx="11" cy="11" r="7.5"/><path d="m20 20-3.8-3.8"/>', s),
  plus: (s = 18) => svg('<path d="M12 5v14M5 12h14"/>', s),
  folder: (s = 17) => svg('<path d="M3 7a2 2 0 0 1 2-2h4.2l2 2H19a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2Z"/>', s),
  sun: (s = 17) => svg('<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M4.93 19.07l1.41-1.41M17.66 6.34l1.41-1.41"/>', s),
  moon: (s = 17) => svg('<path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8Z"/>', s),
  flame: (s = 17) => svg('<path d="M12 22c4.5 0 7.5-3.2 7.5-7.4 0-3.4-2-6.4-4.7-8.6-.4 2.1-1.5 3.4-2.8 4-1.3-3-1.2-6 .4-8-4.5 2-7.9 6.6-7.9 12.2 0 4.5 3 7.8 7.5 7.8Z"/>', s),
  clock: (s = 16) => svg('<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>', s),
  timer: (s = 16) => svg('<path d="M10 2h4M12 14l3-3"/><circle cx="12" cy="14" r="8"/>', s),
  users: (s = 16) => svg('<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/>', s),
  star: (s = 15, filled = false) =>
    `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="${filled ? 'currentColor' : 'none'}" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/></svg>`,
  heart: (s = 17, filled = false) =>
    `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="${filled ? 'currentColor' : 'none'}" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z"/></svg>`,
  chef: (s = 17) => svg('<path d="M6 13.87A4 4 0 0 1 7.41 6a5.11 5.11 0 0 1 1.05-1.54 5 5 0 0 1 7.08 0A5.11 5.11 0 0 1 16.59 6 4 4 0 0 1 18 13.87V21H6Z"/><line x1="6" y1="17" x2="18" y2="17"/>', s),
  edit: (s = 16) => svg('<path d="M12 20h9"/><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z"/>', s),
  download: (s = 16) => svg('<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4M7 10l5 5 5-5M12 15V3"/>', s),
  upload: (s = 16) => svg('<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4M17 8l-5-5-5 5M12 3v12"/>', s),
  link: (s = 16) => svg('<path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/>', s),
  trash: (s = 16) => svg('<path d="M3 6h18M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6M8 6V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2"/>', s),
  close: (s = 18) => svg('<path d="M18 6 6 18M6 6l12 12"/>', s),
  check: (s = 15) => svg('<path d="M20 6 9 17l-5-5"/>', s),
  play: (s = 14) => svg('<polygon points="6 3 20 12 6 21 6 3"/>', s),
  pause: (s = 14) => svg('<rect x="6" y="4" width="4" height="16"/><rect x="14" y="4" width="4" height="16"/>', s),
  rotateCcw: (s = 14) => svg('<path d="M3 12a9 9 0 1 0 3-6.7L3 8"/><path d="M3 3v5h5"/>', s),
  scale: (s = 17) => svg('<path d="M12 3v18M5 8h14M6 8l-2 6h4l-2-6ZM18 8l-2 6h4l-2-6Z"/>', s),
  book: (s = 17) => svg('<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"/><path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2Z"/>', s),
  arrowLeft: (s = 18) => svg('<path d="m15 18-6-6 6-6"/>', s),
  database: (s = 16) => svg('<ellipse cx="12" cy="5" rx="9" ry="3"/><path d="M3 5v14c0 1.66 4 3 9 3s9-1.34 9-3V5"/><path d="M3 12c0 1.66 4 3 9 3s9-1.34 9-3"/>', s),
  externalLink: (s = 14) => svg('<path d="M15 3h6v6M10 14 21 3M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/>', s),
  smartphone: (s = 15) => svg('<rect x="6" y="2" width="12" height="20" rx="2.5"/><path d="M12 18h.01"/>', s),
  tablet: (s = 15) => svg('<rect x="4" y="3" width="16" height="18" rx="2"/><path d="M12 17h.01"/>', s),
  monitor: (s = 15) => svg('<rect x="2" y="3" width="20" height="14" rx="2"/><path d="M8 21h8M12 17v4"/>', s),
  camera: (s = 15) => svg('<path d="M14.5 4h-5L7.5 7H4a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-3.5Z"/><circle cx="12" cy="13" r="3.5"/>', s),
  chevronRight: (s = 16) => svg('<path d="m9 18 6-6-6-6"/>', s),
  list: (s = 16) => svg('<path d="M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01"/>', s)
};
