// A script error must be visible in the render, not a blank image.
onerror = (message, file, line) => document.body.insertAdjacentHTML('beforeend', `<pre style="position:fixed;inset:0;z-index:9;margin:0;background:#b00020;color:#fff;font:32px monospace;white-space:pre-wrap">${message}\n${file}:${line}</pre>`);
// Shared scene engine: sizes the stage from ?w&h, applies brand.js, builds the backdrop.
const Q = new URLSearchParams(location.search);
const W = +Q.get('w') || 1080, H = +Q.get('h') || 1920, U = W / 100;
const $ = (s) => document.querySelector(s);

function el(parent, cls, style = {}, html = '') {
  const node = document.createElement('div');
  node.className = cls; node.innerHTML = html;
  Object.assign(node.style, style);
  parent.appendChild(node);
  return node;
}

function stage() {
  const root = document.documentElement.style;
  const vars = { ...BRAND.colors, w: `${W}px`, h: `${H}px`, u: `${U}px` };
  for (const [k, v] of Object.entries(vars)) root.setProperty(`--${k}`, v);
  if (BRAND.font) document.head.insertAdjacentHTML('beforeend', `<style>@font-face{font-family:Brand;src:url("${BRAND.font}");font-weight:200 800}</style>`);
  const s = $('#stage');
  const back = el(s, 'layer');
  el(back, 'grid');
  const blobs = [['accent', -30, 8, 90], ['local', 55, 62, 70]].map(([c, x, y, d]) =>
    el(back, 'blob', { background: `var(--${c})`, left: `${x}%`, top: `${y}%`, width: `${d * U}px`, height: `${d * U}px` }));
  el(s, 'grain', { zIndex: 50 });
  return { s, blobs };
}

// Splits a title into masked words; *stars* mark the accent words, "/" breaks the line.
function words(parent, cls, text, style) {
  // A starred phrase stars each of its words, since the title is split word by word.
  const starred = text.replace(/\*([^*]+)\*/g, (_, phrase) => phrase.split(' ').map((w) => `*${w}*`).join(' '));
  const html = starred.split('/').map((line) => line.trim().split(' ').map((w) =>
    `<span class="word${w.includes('*') ? ' hl' : ''}"><i>${w.replaceAll('*', '')}</i></span>`).join(' ')).join('<br>');
  return el(parent, cls, { position: 'absolute', left: `${7 * U}px`, right: `${7 * U}px`, ...style }, html);
}

function phone(parent, src, width, left, top) {
  const node = el(parent, 'phone', { width: `${width}px`, left: `${left}px`, top: `${top}px`, padding: `${width * .022}px` });
  node.appendChild(Object.assign(new Image(), { src, alt: '' }));
  return node;
}
