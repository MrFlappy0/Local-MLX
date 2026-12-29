// D · Gauge, calibrated: reading first, one gauge per screen, drawn like an instrument. Sample figures.
(() => {
  const pc = (v, t) => `${v / t * 100}%`;
  const gauge = ({ w = 0, c = 0, total = 16, limit, size = "", est }) => {
    const over = w > total;
    const fill = over ? '<i class="over"></i>' : est ? `<i class="est" style="width:${pc(w, total)}"></i>` : `<i class="w" style="width:${pc(w, total)}"></i>${c ? `<i class="c" style="width:${pc(c, total)}"></i>` : ""}`;
    const label = over ? `${w} GB needed, ${total} GB on this device` : `${(w + c).toFixed(1)} of ${total} GB`;
    return `<div class="g ${size}" role="img" aria-label="${label}">${fill}${limit ? `<u style="left:${pc(limit, total)}"></u>` : ""}</div>`;
  };
  const ruler = t => `<div class="ruler">${[0, 1, 2, 3, 4].map(i => `<span>${i * t / 4}${i === 4 ? " GB" : ""}</span>`).join("")}</div>`;
  const MACM = { name: "Mac", total: 16, w: 4.6, c: .6, used: "5.2", limit: 8.8, model: "Qwen3 8B", tps: 44 };
  const IOSM = { name: "iPhone", total: 8, w: 1.9, c: .3, used: "2.2", limit: 3.2, model: "Llama 3.2 3B", tps: 27 };
  const bar = (m, limit) => gauge({ w: m.w, c: m.c, total: m.total, limit: limit ? m.limit : 0 });
  const legend = m => `<div class="legend"><span><b style="background:var(--accent)"></b>Weights ${m.w}</span><span><b style="background:var(--ctx)"></b>Context ${m.c}</span><span><b style="background:var(--track);box-shadow:inset 0 0 0 1px var(--outline)"></b>Not used by Local MLX</span><span>│ Working limit ${m.limit} GB</span></div>`;
  const foot = m => `<div class="foot"><div class="row between small"><b>${m.model}</b><span class="soft mono">${m.used} of ${m.total} GB</span></div>${bar(m, true)}</div>`;
  const side = (m, on = "chat", cls = "") => `<div class="col side ${cls}"><div class="field">${icon("search")}Search</div><div class="item">${icon("plus")}New Chat</div><div class="item ${on === "models" ? "on" : ""}">${icon("stack")}Models</div>
    <div class="label">Projects</div>${DATA.projects.map(([n]) => `<div class="item">${icon("folder")}${n}</div>`).join("")}
    <div class="label">Recents</div>${DATA.chats.map((n, i) => `<div class="item ${on === "chat" && !i ? "on" : ""}">${n}</div>`).join("")}<div class="grow"></div>${foot(m)}<div class="item">${icon("gear")}Settings</div></div>`;
  const ring = m => `<span class="ring" style="--w:${m.w / m.total * 360}deg;--c:${(m.w + m.c) / m.total * 360}deg"></span>`;
  const composer = m => `<div class="composer"><div class="ter" style="font-size:14px">Ask Local MLX anything</div><div class="row between">${icon("plus")}<span class="grow"></span><span class="pill">${ring(m)}${m.model}</span>${icon("mic")}<span class="send">${icon("up")}</span></div></div>`;
  const thread = (m, short) => `<div class="read grow"><div class="bubble">${DATA.question}</div><div class="who">${m.model}</div><div class="think">${icon("check")}Thought for 2 s ›</div><div class="reply">${DATA.answer}</div>
    <div class="codeblock"><header><span>Swift</span><span>Copy</span></header><pre>${DATA.code}</pre></div>${short ? "" : `<div class="reply">${DATA.fix}</div>`}
    <div class="actions">${icon("copy")}${icon("down")}${icon("mic")}<span class="mono">212 tok · ${(212 / m.tps).toFixed(1)} s · ${m.tps} tok/s</span></div></div>`;
  const phoneBar = t => `<div class="bar" style="padding:8px 16px">${icon("menu")}<b>${t}</b>${icon("plus")}</div>`;
  const robot = '<img class="avatar" src="../../website/assets/logo-robot.png" alt="">';
  const panel = (m, style) => `<div class="panel" style="${style}"><div class="row between"><h5>${m.model}</h5><span class="soft small">Loaded</span></div>${bar(m, true)}${legend(m)}
    <div class="hr"></div><div class="kv"><span class="soft">Context</span><span class="mono">3 120 of 8 192 tokens</span></div><div class="hr"></div>
    <div class="kv"><span>Switch model</span><span class="soft">›</span></div><div class="kv"><span>Thinking</span><span class="soft">Auto</span></div><div class="kv"><span>Unload</span></div><div class="kv"><span class="accent">Runtime settings</span></div></div>`;
  const empty = m => `<div class="col grow" style="align-items:center;justify-content:center;gap:16px;padding-bottom:40px">${robot}<h4>What are we working on?</h4>${composer(m)}<div class="row soft small" style="gap:22px"><span>Talk</span><span>Write</span><span>Summarize</span></div><span class="ter small">Private and on your device.</span></div>`;
  const verdict = k => ({ fits: `<span class="fit soft">✓ Likely fits</span>`, tight: `<span class="fit" style="color:var(--warn)">△ Tight memory fit</span>`, over: `<span class="fit" style="color:var(--crit)">⊗ May exceed memory</span>` })[k];
  const LIST = { Mac: [["Q", "Qwen3 8B", "Code · 4-bit", 5.8, "fits"], ["G", "Gemma 3 4B", "Write · 4-bit", 3.6, "fits"], ["Q", "Qwen3-VL 8B", "See · 4-bit", 6.3, "fits"], ["Q", "Qwen3 14B", "Code · 4-bit", 9.4, "tight"], ["M", "Mistral 24B", "Write · 4-bit", 15.2, "over"], ["Q", "Qwen3 30B", "Code · 4-bit", 19.1, "over"]],
    iPhone: [["L", "Llama 3.2 3B", "Write · 4-bit", 2.6, "fits"], ["Q", "Qwen2.5 Coder 1.5B", "Code · 4-bit", 1.4, "fits"], ["Q", "Qwen3 4B", "Code · 4-bit", 3.3, "tight"], ["M", "Mistral 24B", "Write · 4-bit", 15.2, "over"]] };
  // Sample verdicts follow the app's budget: 55 % of memory on Mac, 40 % on iPhone.
  const rows = (m, on) => LIST[m.name].map(([k, n, t, gb, v], i) => `<div class="model ${i === on ? "on" : ""}"><span class="mark">${k}</span><div class="col grow" style="gap:3px"><div class="row between"><b>${n}</b><span class="mono small">${gb} GB</span></div><div class="row between"><span class="soft small">${t}</span>${verdict(v)}</div>${i === on ? gauge({ w: gb, total: m.total, size: "line", est: true }) : ""}</div></div>`).join("");
  const budget = m => `<div class="col" style="gap:8px;padding:0 10px 10px"><h4>Models</h4><span class="soft small">This ${m.name} has ${m.total} GB. Local MLX plans for up to ${m.limit} GB per model.</span>${gauge({ total: m.total, limit: m.limit })}</div>`;
  const detail = `<div class="col grow pane" style="padding-top:44px"><div class="row" style="gap:14px"><span class="mark" style="width:52px;height:52px;font-size:20px">Q</span><div class="col grow"><h4>Qwen3 8B</h4><span class="soft">Qwen · 4-bit · Code</span></div></div><span class="btn">Use this model</span>
    <div class="col" style="gap:8px;padding-top:8px"><div class="kv"><h5>Memory on this Mac</h5><span class="mono">about 5.8 GB</span></div>${gauge({ w: 5.8, total: 16, limit: 8.8, size: "scale", est: true })}${ruler(16)}<span class="soft small">✓ Likely fits · estimate until it has run here</span></div>
    <div class="card" style="padding:14px 16px;display:flex;flex-direction:column;gap:10px"><div class="kv"><span class="soft">Download</span><span class="mono">4.6 GB</span></div><div class="hr"></div><div class="kv"><span class="soft">Licence</span><span>Apache 2.0</span></div><div class="hr"></div><div class="kv"><span class="soft">Minimum Mac memory</span><span class="mono">16 GB</span></div></div>
    <h5>About</h5><p class="soft">[Model card text from the publisher]</p></div>`;
  const runtime = m => `<div class="card" style="padding:18px;display:flex;flex-direction:column;gap:14px"><div class="row between" style="align-items:baseline"><h5>Memory</h5><span class="mono soft">${m.used} of ${m.total} GB</span></div><div>${gauge({ w: m.w, c: m.c, total: m.total, limit: m.limit, size: "scale" })}${ruler(m.total)}</div>${legend(m)}</div>
    <div class="card" style="padding:4px 16px">${[["In use", m.used + " GB"], ["Reusable cache", "0.4 GB"], ["Peak", (+m.used + .7).toFixed(1) + " GB"], ["Model weights", m.w + " GB"], ["Thermal state", "Nominal"]].map(([k, v], i) => `${i ? '<div class="hr"></div>' : ""}<div class="kv" style="padding:10px 0"><span>${k}</span><span class="mono soft">${v}</span></div>`).join("")}</div>`;
  const onboard = (m, wide) => `<div class="col grow" style="justify-content:center;gap:18px;padding:${wide ? "0 150px" : "0 22px"}">${robot}<div><div class="soft" style="font-size:16px">This ${m.name} has</div><div class="big">${m.total} GB</div><div class="soft" style="font-size:16px">of memory for local models.</div></div>
    <div>${gauge({ w: m.name === "Mac" ? 5.8 : 2.6, total: m.total, limit: m.limit, size: "scale", est: true })}${ruler(m.total)}</div>
    <div class="card row" style="padding:14px 16px;${wide ? "" : "flex-direction:column;align-items:stretch"}"><div class="grow"><h5>${m.name === "Mac" ? "Qwen3 8B" : "Llama 3.2 3B"}</h5><span class="soft small">Recommended · about ${m.name === "Mac" ? "5.8" : "2.6"} GB in memory</span></div><span class="btn" style="align-self:center">Download ${m.name === "Mac" ? "4.6" : "1.8"} GB</span></div><span class="soft small">Other models ›</span></div>`;
  const widgets = m => `<div class="wall"><div class="widget w-s col between"><b>${m.model}</b><div><span style="font-size:30px;font-weight:700;letter-spacing:-.03em">${m.used}</span><span class="soft small"> of ${m.total} GB</span></div>${bar(m, true)}<b class="accent small">+ New Chat</b></div>
    <div class="widget w-m col between"><div class="row between"><b>${m.model}</b><span class="soft mono small">${m.used} of ${m.total} GB</span></div>${bar(m, true)}<div class="row" style="gap:8px">${["Talk", "Write", "Summarize"].map(a => `<span class="pill grow" style="justify-content:center;padding:8px">${a}</span>`).join("")}</div></div>
    <div class="widget live col" style="gap:8px"><div class="row between">${robot.replace('class="avatar"', 'style="width:28px;height:28px"')}<b class="grow">Writing…</b><span class="mono small">0:07</span></div><div class="row between"><span class="soft small mono">${m.tps} tok/s · 1 240 characters</span><span class="pill" style="background:#26262b">${icon("stop")}Stop</span></div></div></div>`;
  const hero = wide => `<div class="col grow hero" style="text-align:center"><h4 style="font-size:${wide ? 44 : 28}px;line-height:1.08;letter-spacing:-.035em;${wide ? "" : "padding-top:8px"}">AI that stays on your device.</h4>
    ${wide ? `<div class="shotimg" style="text-align:left"><div class="col grow read" style="padding-top:14px"><div class="bubble">${DATA.question}</div><div class="who">${MACM.model}</div><div class="reply">${DATA.answer}</div><div class="reply">${DATA.fix}</div></div></div>` : `<img src="../../website/assets/shot-iphone-chat.jpg" alt="Local MLX chat on iPhone" style="height:250px;align-self:center;border-radius:18px;border:1px solid var(--line)">`}
    <h5 style="padding-top:6px">Drawn to your memory</h5><div class="tier">${[8, 16, 24, 32, 64].map(n => `<span class="${n === 16 ? "on" : ""}">${n}</span>`).join("")}</div>
    <div>${gauge({ w: 5.8, total: 16, limit: 8.8, size: "scale", est: true })}${ruler(16)}</div><span class="soft small">16 GB · Qwen3 8B, about 5.8 GB</span></div>`;

  DIRECTIONS.d = {
    name: "A+ · Gauge, calibrated", pitch: "Reading first; one gauge, drawn like an instrument",
    conversation: [() => mac(`${side(MACM)}<div class="col grow"><div class="bar"><b>SwiftUI redraw bug</b><span class="tabs"><span class="on">Chat</span><span>Compare</span></span>${icon("grid")}</div>${thread(MACM)}${composer(MACM)}</div>`), () => phone(`${phoneBar("SwiftUI redraw bug")}${thread(IOSM, true)}${composer(IOSM)}`)],
    sidebar: [() => mac(`${side(MACM, "none")}<div class="col grow">${empty(MACM)}</div>${panel(MACM, "left:244px;bottom:14px")}`), () => phone(side(IOSM, "chat", "grow").replace('class="col side grow"', 'class="col side grow" style="width:auto;padding-top:8px;border:0"'))],
    catalog: [() => mac(`${side(MACM, "models")}<div class="col list" style="width:340px">${budget(MACM)}${rows(MACM, 0)}</div>${detail}`), () => phone(`<div class="col grow pane" style="gap:4px">${budget(IOSM)}${rows(IOSM, 0)}</div>`)],
    settings: [() => mac(`<div class="col side"><div class="field">${icon("search")}Search</div>${["General", "Appearance", "Model Defaults", "Runtime", "Storage", "Voice", "Skills", "MCP", "iCloud", "Privacy"].map((s, i) => `<div class="item ${i === 3 ? "on" : ""}">${s}</div>`).join("")}</div><div class="col grow pane" style="padding:38px 70px"><h4>Runtime</h4>${runtime(MACM)}</div>`), () => phone(`<div class="col grow pane"><span class="accent">‹ Settings</span><h4>Runtime</h4>${runtime(IOSM)}</div>`)],
    onboarding: [() => mac(onboard(MACM, true)), () => phone(onboard(IOSM))],
    widgets: [() => mac(widgets(MACM)), () => phone(widgets(IOSM))],
    site: [() => mac(hero(true)), () => phone(hero(false))],
    type: '<p style="font-size:30px;font-weight:700">Large Title</p><p style="font-size:14.5px">Body, +5 line spacing, for replies</p><p class="mono">Mono, measures only: 44 tok/s · 5.2 GB</p>',
    shape: ["Spacing 4 · 8 · 12 · 16 · 24 · 32 · 48", "Radius 10 controls, 16 cards, 26 composer", "Reading column 720 pt", "One shadow: the composer"],
    components: ["Gauge: line 4 pt, bar 8 pt, scale 24 pt", "Context hatched; estimate outlined; limit tick", "Fit verdict: symbol and words", "Model pill with memory ring, memory panel"],
    motion: ["Gauge: spring 0.5 s, no bounce", "Figures: numeric text transition", "Scale draws once, at first launch", "Reduce Motion: values change at once"],
    signature: "One calibrated gauge, from 0 to the device's real memory.",
    icon: '<img src="../../website/assets/logo-robot.png" alt="Current robot icon" style="width:150px"><p class="soft">The current robot icon stays.</p>'
  };
})();
