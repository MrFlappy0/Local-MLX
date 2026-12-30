// A · Gauge: every surface answers "what is running, and does it fit on this device?"
(() => {
  const gauge = (w, c, total) => w > total
    ? `<div class="gauge" role="img" aria-label="Too large: ${w} of ${total} GB"><i class="over" style="width:100%"></i></div>`
    : `<div class="gauge" role="img" aria-label="${(w + c).toFixed(1)} of ${total} GB"><i style="width:${w / total * 100}%"></i><i style="width:${c / total * 100}%"></i></div>`;
  const now = m => gauge(m.weights, m.context, m.ram);
  const side = m => `<div class="col side"><div class="item">${icon("plus")}New chat</div><div class="item">${icon("search")}Search</div><div class="item">${icon("stack")}Models</div>
    <div class="label">Projects</div>${DATA.projects.map(([n, c], i) => `<div class="item ${i === 1 ? "on" : ""}">${icon("folder")}<span class="grow">${n}</span><span class="soft mono small">${c}</span></div>`).join("")}
    <div class="label">Recent</div>${DATA.chats.map(n => `<div class="item">${icon("chat")}${n}</div>`).join("")}<div class="grow"></div>
    <div style="padding:0 9px 12px"><div class="row between small" style="margin-bottom:5px"><b>This ${m.name}</b><span class="soft mono">${m.used} / ${m.ram} GB</span></div>${now(m)}</div><div class="item">${icon("gear")}Settings</div></div>`;
  const composer = (m, small) => `<div class="col composer"><div class="soft">Ask anything. Runs on this ${m.name}.</div>${now(m)}
    <div class="row between">${icon("plus")}<b class="small">${m.model}</b><span class="soft mono small grow">${m.used} of ${m.ram} GB${small ? "" : ` · ${m.tps} tok/s`}</span>${icon("mic")}<span class="send">${icon("up")}</span></div></div>`;
  const thread = m => `<div class="col grow thread"><div class="ask">${DATA.question}</div><p>${DATA.answer}</p><div class="code"><pre>${DATA.code}</pre></div><p>${DATA.fix}</p>
    <div class="row soft mono small">212 tok · ${(212 / m.tps).toFixed(1)} s · ${m.tps} tok/s ${icon("copy")}</div></div>`;
  const project = () => `<div class="row between"><h4>iOS app</h4><span class="btn">New chat</span></div>
    <div class="box"><div class="row line between"><b>Instruction</b><span class="soft">Answer with Swift 6 code</span></div><div class="row line between"><b>Documents</b><span class="soft">14 files · indexed here</span></div><div class="row line between"><b>Skills</b><span class="soft">Code Review</span></div></div>
    <div class="box">${DATA.projectChats.map((n, i) => `<div class="row line between"><span>${n}</span><span class="soft small">${DATA.dates[i]}</span></div>`).join("")}</div>`;
  const tag = fit => `<span class="fit" style="color:var(${fit === "fits" ? "--accent" : "--warn"})">${{ fits: "Fits", tight: "Tight", "too large": "Too large" }[fit]}</span>`;
  const rows = (m, compact) => m.models.slice(0, compact ? 5 : 6).map(([n, use, disk, mem, fit], i) => compact
    ? `<div class="col line" style="gap:5px"><div class="row between"><b>${n}</b>${tag(fit)}</div>${gauge(mem, 0, m.ram)}<span class="soft mono small">${mem} GB · ${i ? "estimate" : `${m.tps} tok/s measured`}</span></div>`
    : `<div class="row line"><div style="width:190px"><b>${n}</b><div class="soft small">${use} · ${disk} GB download</div></div><div class="grow">${gauge(mem, 0, m.ram)}<div class="soft mono small" style="margin-top:4px">${mem} of ${m.ram} GB · ${i ? "estimate, not downloaded" : `installed, ${m.tps} tok/s measured here`}</div></div>${tag(fit)}</div>`
  ).join("");
  const guard = m => `<div class="box"><div class="col line" style="gap:8px"><div class="row between"><b>Memory limit</b><span class="mono">${m.limit} GB</span></div>${gauge(m.weights, m.limit - m.weights, m.ram)}<span class="soft small">Models above this line ask before loading.</span></div>
    <div class="row line between"><span>Performance profile</span><span class="soft">Balanced</span></div><div class="row line between"><span>Unload when idle</span><span class="soft">After 10 min</span></div><div class="row line between"><span>Context length</span><span class="soft mono">8 192 tok</span></div></div>`;
  const starters = m => m.models.slice(0, 3).map(([n, use, disk, mem], i) => `<div class="col line" style="gap:6px"><div class="row between"><b>${n}</b><span class="soft small">${use} · ${disk} GB</span></div>${gauge(mem, m.context, m.ram)}${i ? "" : `<span class="small accent">Recommended for this ${m.name}</span>`}</div>`).join("");
  const onboard = m => `<div class="soft">This ${m.name} has</div><div class="big">${m.ram} GB</div><h4>of memory for local models.</h4><div class="box">${starters(m)}</div><span class="btn" style="align-self:flex-start">Download ${m.models[0][2]} GB</span>`;
  const widgets = m => `<div class="wall"><div class="widget w-s col between"><b>${m.model}</b><div><span class="mono" style="font-size:30px;font-weight:700">${m.tps}</span> <span class="soft">tok/s</span></div>${now(m)}<span class="soft small">${+(m.ram - m.used).toFixed(1)} GB free</span></div>
    <div class="widget w-s col between">${icon("plus")}<b style="font-size:17px">New chat</b><span class="soft small">On device</span></div>
    <div class="widget w-m col between"><div class="row between"><b>Ask Local MLX</b>${icon("mic")}</div><div class="soft">Last: SwiftUI redraw bug</div>${now(m)}<span class="small soft mono">${m.model} ready · ${m.used} / ${m.ram} GB</span></div>
    <div class="widget live col" style="gap:8px"><div class="row between"><b>Writing…</b><span class="soft small mono">${m.tps} tok/s</span></div>${now(m)}<span class="soft small">Live Activity · SwiftUI redraw bug</span></div></div>`;
  const hero = size => `<div class="col grow" style="align-items:center;text-align:center;padding:${size > 40 ? "60px 80px" : "26px 18px"};gap:18px"><h4 style="font-size:${size}px;line-height:1.05;letter-spacing:-.035em">Will it run on<br>your machine?</h4>
    <p class="soft" style="font-size:${size > 40 ? 18 : 14}px">Open models on Mac, iPad and iPhone. Pick your memory, see what fits.</p>
    <div class="row">${[8, 16, 32].map(n => `<span class="seg ${n === 16 ? "on" : ""}">${n} GB</span>`).join("")}</div>
    <div class="box" style="width:100%;text-align:left">${MAC.models.slice(0, 4).map(([n, , , mem]) => `<div class="col line" style="gap:6px"><div class="row between"><b>${n}</b><span class="soft mono small">${mem > 16 ? "Too large · " : ""}${mem} GB</span></div>${gauge(mem, 0, 16)}</div>`).join("")}</div><span class="btn">Get the app</span></div>`;

  DIRECTIONS.a = {
    name: "A · Gauge", pitch: "A precise instrument: you always see what your device is doing",
    conversation: [() => mac(`${side(MAC)}<div class="col grow"><div class="row between bar"><b>SwiftUI redraw bug</b><span class="soft small">iOS app</span></div>${thread(MAC)}${composer(MAC)}</div>`), () => phone(`<div class="row between" style="padding:8px 16px">${icon("menu")}<b>SwiftUI redraw bug</b>${icon("plus")}</div>${thread(PHONE)}${composer(PHONE, true)}`)],
    sidebar: [() => mac(`${side(MAC)}<div class="col grow pane">${project()}</div>`), () => phone(side(PHONE).replace('class="col side"', 'class="col side grow" style="width:auto;padding-top:8px"'))],
    catalog: [() => mac(`${side(MAC)}<div class="col grow pane"><div class="row between"><h4>Models</h4><span class="soft">${icon("search")}</span></div><div class="soft">Drawn to the scale of this Mac's 16 GB. Estimates until a model has run here.</div><div class="box">${rows(MAC, false)}</div></div>`), () => phone(`<div class="col grow pane"><h4>Models</h4><div class="soft small">To the scale of this iPhone's 8 GB</div><div class="box">${rows(PHONE, true)}</div></div>`)],
    settings: [() => mac(`<div class="col side">${DATA.settings.map((s, i) => `<div class="item ${i === 3 ? "on" : ""}">${s}</div>`).join("")}</div><div class="col grow pane"><h4>Performance</h4>${guard(MAC)}</div>`), () => phone(`<div class="col grow pane"><span class="accent">‹ Settings</span><h4>Performance</h4>${guard(PHONE)}</div>`)],
    onboarding: [() => mac(`<div class="col grow pane center" style="padding:40px 210px">${onboard(MAC)}</div>`), () => phone(`<div class="col grow pane center">${onboard(PHONE)}</div>`)],
    widgets: [() => mac(widgets(MAC)), () => phone(widgets(PHONE))],
    site: [() => mac(hero(52)), () => phone(hero(30))],
    type: '<p style="font-size:30px;font-weight:700">SF Pro Display</p><p>SF Pro Text for reading, 14 pt</p><p class="mono">SF Mono 44 tok/s · 6.0 GB</p>',
    shape: ["4 · 8 · 12 · 16 · 24 · 32", "Radius 10 controls, 12 lists, 18 composer", "Hairlines, one shadow: the composer"],
    components: ["Memory gauge (weights, context, free)", "Fit label: word + colour, never colour alone", "Project page, model row, metrics line"],
    motion: ["The gauge fills while a model loads", "Reduce Motion: it jumps, with a percentage"],
    signature: "One gauge, drawn to the real memory of the device, from first launch to widgets and website.",
    icon: '<svg width="220" height="220" viewBox="0 0 100 100" role="img" aria-label="Icon A"><rect width="100" height="100" rx="23" fill="#0a5fe0"/><rect x="18" y="43" width="64" height="14" rx="7" fill="#fff" opacity=".28"/><rect x="18" y="43" width="34" height="14" rx="7" fill="#fff"/><rect x="54" y="43" width="11" height="14" rx="3" fill="#a9ccff"/></svg>'
  };
})();
