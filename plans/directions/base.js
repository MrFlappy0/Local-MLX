// Frames, icons, sample data and board layout. All figures are examples, not measurements.
const DIRECTIONS = {};
const PATHS = {
  plus: "M8 3v10M3 8h10", search: "M7 12a5 5 0 1 0 0-10 5 5 0 0 0 0 10M11 11l3 3", mic: "M8 1.5a2 2 0 0 0-2 2v4a2 2 0 0 0 4 0v-4a2 2 0 0 0-2-2M3.5 7a4.5 4.5 0 0 0 9 0M8 11.5v3", stop: "M4 4h8v8H4z",
  up: "M8 13V3M4 7l4-4 4 4", chat: "M2 3h12v8H7l-3 3v-3H2z", stack: "M8 2 2 5l6 3 6-3zM2 8l6 3 6-3M2 11l6 3 6-3",
  gear: "M8 10a2 2 0 1 0 0-4 2 2 0 0 0 0 4M8 1v2M8 13v2M1 8h2M13 8h2M3 3l1.5 1.5M11.5 11.5 13 13M3 13l1.5-1.5M11.5 4.5 13 3",
  folder: "M2 4h4l1.5 2H14v7H2z", doc: "M4 2h6l3 3v9H4zM10 2v3h3", menu: "M2 4h12M2 8h12M2 12h12", down: "M8 3v9M4 8l4 4 4-4",
  check: "M3 8l3 3 7-7", copy: "M5 5h8v8H5zM3 11V3h8", grid: "M2 2h5v5H2zM9 2h5v5H9zM2 9h5v5H2zM9 9h5v5H9z"
};
const icon = n => `<svg class="i" viewBox="0 0 16 16" aria-hidden="true"><path d="${PATHS[n]}"/></svg>`;
const lights = '<div class="lights"><i></i><i></i><i></i></div>';
const mac = inner => `<div class="mac">${lights}<div class="screen">${inner}</div></div>`;
const phone = inner => `<div class="phone"><div class="status"><span>9:41</span><span>100%</span></div><div class="island"></div><div class="body">${inner}</div></div>`;

const DATA = {
  question: "Why does this list redraw on every keystroke?",
  answer: "The text field's state lives in the parent view, so each character invalidates the whole body, list included.",
  fix: "Move the draft into its own view. The list then only redraws when <code>items</code> changes.",
  code: "struct Composer: View {\n  @State private var draft = \"\"\n  var body: some View {\n    TextField(\"Message\", text: $draft)\n  }\n}",
  chats: ["SwiftUI redraw bug", "Lab report outline", "Kyoto in three days", "Explain Bayes simply"],
  projectChats: ["SwiftUI redraw bug", "Widget timeline refresh", "App Intent names", "Swift 6 actor warning"],
  dates: ["Today", "Today", "Mon", "12 Dec"],
  projects: [["Thesis", 12], ["iOS app", 8], ["Travel", 3]],
  settings: ["General", "Appearance", "Chat & Generation", "Performance", "Models & Storage", "Memory", "iCloud Sync", "Skills", "MCP", "Privacy"]
};

// One device per format. Only an installed model has a measured speed.
// models: name, use, GB on disk, GB in memory, verdict. The first one is installed.
const MAC = {
  name: "Mac", ram: 16, model: "Qwen3 8B", weights: 5.4, context: .6, used: "6.0", tps: 44, limit: 12,
  models: [["Qwen3 8B · 4-bit", "Code", 4.6, 5.4, "fits"], ["Gemma 3 4B · 4-bit", "Write", 2.6, 3.3, "fits"],
    ["Qwen3-VL 8B · 4-bit", "See", 5.1, 6.2, "fits"], ["Llama 3.3 70B · 4-bit", "Write", 39.8, 43.0, "too large"],
    ["Qwen3 30B · 4-bit", "Code", 17.2, 19.0, "too large"], ["Mistral Small 24B · 4-bit", "Write", 13.3, 14.6, "tight"]]
};
const PHONE = {
  name: "iPhone", ram: 8, model: "Qwen3 4B", weights: 2.9, context: .4, used: "3.3", tps: 27, limit: 5,
  models: [["Qwen3 4B · 4-bit", "Code", 2.3, 2.9, "fits"], ["Gemma 3 4B · 4-bit", "Write", 2.6, 3.3, "fits"],
    ["Qwen3-VL 4B · 4-bit", "See", 2.6, 3.4, "fits"], ["Qwen3 8B · 4-bit", "Code", 4.6, 5.4, "tight"],
    ["Llama 3.3 70B · 4-bit", "Write", 39.8, 43.0, "too large"], ["Mistral Small 24B · 4-bit", "Write", 13.3, 14.6, "too large"]]
};

const SCREENS = [
  [["conversation", "Conversation"], ["sidebar", "Sidebar and project"], ["catalog", "Model catalog"], ["settings", "Settings"]],
  [["onboarding", "First launch"], ["widgets", "Widgets"], ["site", "Website home"]]
];

function render() {
  const q = new URLSearchParams(location.search);
  const key = q.get("d") || "a", theme = q.get("t") || "light", page = Number(q.get("p") || 1);
  const d = DIRECTIONS[key];
  const board = document.getElementById("board");
  board.className = `${key} ${theme}`;
  let cells = SCREENS[page - 1].map(([id, title]) => `<section class="shot"><h2>${title}</h2><div class="pair">${d[id][0]()}${d[id][1]()}</div></section>`).join("");
  if (page === 2) cells += `<section class="shot"><h2>Design system</h2>${system(d)}</section>`;
  board.innerHTML = `<div class="head"><h1>${d.name}</h1><p>${d.pitch} · ${theme} · mockup with sample data</p></div><div class="grid">${cells}</div>`;
  measure(board);
}

// Writes each swatch's hex value and its contrast on the canvas, from the rendered colours.
function measure(board) {
  const rgb = v => { const e = document.createElement("i"); e.style.color = `var(${v})`; board.appendChild(e);
    const c = getComputedStyle(e).color.match(/[\d.]+/g).slice(0, 3).map(Number); e.remove(); return c; };
  const lum = c => c.map(x => x / 255).map(x => x <= .03928 ? x / 12.92 : ((x + .055) / 1.055) ** 2.4)
    .reduce((t, x, i) => t + x * [.2126, .7152, .0722][i], 0);
  const ratio = (a, b) => { const [x, y] = [lum(rgb(a)), lum(rgb(b))].sort((m, n) => n - m); return (x + .05) / (y + .05); };
  board.querySelectorAll("[data-v]").forEach(e => {
    const v = e.dataset.v, hex = "#" + rgb(v).map(x => x.toString(16).padStart(2, "0")).join("");
    const against = { "--text": "--bg", "--soft": "--bg", "--accent": "--bg" }[v];
    const on = v === "--accent" ? ` · label on it ${ratio("--on", "--accent").toFixed(1)}:1` : "";
    e.textContent = hex + (against ? ` · ${ratio(v, against).toFixed(1)}:1 on canvas` : "") + on;
  });
}

function system(d) {
  const sw = [["--bg", "Canvas"], ["--card", "Surface"], ["--text", "Text"], ["--soft", "Secondary text"], ["--accent", "Accent"], ["--line", "Hairline"]]
    .map(([v, n]) => `<div class="swatch"><b style="background:var(${v})"></b><div>${n}<div class="small soft mono" data-v="${v}"></div></div></div>`).join("");
  const li = a => `<ul>${a.map(x => `<li>${x}</li>`).join("")}</ul>`;
  return `<div class="tokens"><div><h3>Colour</h3>${sw}<h3 style="margin-top:22px">Type</h3>${d.type}</div>
    <div><h3>Spacing and shape</h3>${li(d.shape)}<h3>Components</h3>${li(d.components)}<h3>Motion</h3>${li(d.motion)}<h3>Signature</h3><p>${d.signature}</p></div>
    <div><h3>App icon</h3>${d.icon}</div></div>`;
}
