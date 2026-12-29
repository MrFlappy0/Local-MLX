// C · Companion: the app's robot becomes the status of the model (ready, loading, writing).
(() => {
  let n = 0;
  // Redrawn after website/assets/logo-robot.png.
  const robot = state => {
    const id = `bot${n++}`, eye = state === "loading" ? 'y="52" height="4" rx="2"' : 'y="47" height="12" rx="3.5"';
    const ring = state === "ready" ? "" : '<circle cx="50" cy="48" r="52" fill="none" stroke="var(--accent)" stroke-width="4" stroke-linecap="round" stroke-dasharray="210 120"/>';
    const mouth = state === "writing" ? '<rect x="44" y="62" width="12" height="5" rx="2.5" fill="#7ef0c4"/>' : '<path d="M45 64h10" stroke="#7ef0c4" stroke-width="2.6" stroke-linecap="round"/>';
    return `<defs><linearGradient id="${id}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#9aa0ff"/><stop offset="1" stop-color="#4bd3c0"/></linearGradient></defs>
      ${ring}<path d="M50 28V17" stroke="url(#${id})" stroke-width="4"/><circle cx="50" cy="13" r="6" fill="#7ef0c4"/>
      <rect x="8" y="44" width="12" height="22" rx="5" fill="url(#${id})"/><rect x="80" y="44" width="12" height="22" rx="5" fill="url(#${id})"/>
      <rect x="16" y="28" width="68" height="54" rx="19" fill="url(#${id})"/><rect x="25" y="39" width="50" height="32" rx="13" fill="#141a2e"/>
      <rect x="37" width="7" ${eye} fill="#7ef0c4"/><rect x="56" width="7" ${eye} fill="#7ef0c4"/>${mouth}`;
  };
  const bot = (size, state = "ready") => `<svg width="${size}" height="${size}" viewBox="-6 -6 112 112" role="img" aria-label="Companion, ${state}" style="flex:none">${robot(state)}</svg>`;
  const rail = on => `<div class="col rail">${["plus", "grid", "chat", "stack"].map((x, i) => `<div class="rb ${i === on ? "on" : ""}">${icon(x)}</div>`).join("")}<div class="grow"></div><div class="rb">${icon("gear")}</div></div>`;
  const composer = (m, small) => `<div class="dock">${small ? "" : bot(78, "writing")}<div class="col composer"><span class="soft">Say anything…</span><div class="row between">${icon("plus")}<span class="pill">${m.model} · writing</span><span class="grow"></span>${icon("mic")}<span class="send stop" aria-label="Stop">${icon("stop")}</span></div></div></div>`;
  const thread = m => `<div class="col grow thread"><div class="ask">${DATA.question}</div><div class="say">${DATA.answer}<div class="code"><pre>${DATA.code}</pre></div>${DATA.fix}<span class="caret"></span></div><span class="soft small">Writing · ${m.tps} tok/s · on this ${m.name}</span></div>`;
  const home = m => `<div class="row">${bot(72)}<div><h4>Good morning</h4><div class="soft">Ready on ${m.model}. Pick up where you left off.</div></div></div>
    <div class="tiles">${[...DATA.projects.map(([p, c]) => [p, `${c} chats`, "folder"]), ["SwiftUI redraw bug", "iOS app · 2 min ago", "chat"], ["Lab report outline", "Thesis · today", "chat"], ["New project", "Files and instruction", "plus"]].map(([t, d, i]) => `<div class="col tile">${icon(i)}<div><b class="round" style="font-size:15px">${t}</b><div class="soft small">${d}</div></div></div>`).join("")}</div>`;
  const cards = m => `<div class="tiles">${m.models.map(([name, use, disk, mem, fit], i) => {
    const [dots, word] = { fits: [3, "Comfortable"], tight: [2, "Tight"], "too large": [0, "Too large"] }[fit];
    return `<div class="col tile"><span class="pill" style="align-self:flex-start">${i ? use : "In use"}</span><b class="round" style="font-size:15px">${name}</b><div class="row"><span class="dots">${[0, 1, 2].map(k => `<i class="${k < dots ? "f" : ""}"></i>`).join("")}</span><span class="small">${word}</span></div><span class="soft small">${i ? `${disk} GB · about ${mem} GB` : `${mem} GB · ${m.tps} tok/s`}</span></div>`;
  }).join("")}</div>`;
  const prefs = () => `<div class="row group" style="padding:12px 16px">${bot(58)}<div class="grow" style="border:0;padding:0"><b class="round" style="font-size:16px">Your companion</b><div class="soft small">Colour and outfit, also on widgets</div></div><span class="accent">›</span></div>
    ${[["Appearance", "Answers and length", "Voice", "Memory"], ["Models and storage", "Performance", "iCloud sync"], ["Skills", "Tools (MCP)", "Privacy"]].map(g => `<div class="group">${g.map(x => `<div class="row between">${x}<span class="soft">›</span></div>`).join("")}</div>`).join("")}`;
  const hello = (m, size) => `<div class="col grow" style="align-items:center;justify-content:center;text-align:center;gap:18px;padding:30px">${bot(size)}<h4 style="font-size:30px">Hello. I live on this device.</h4><p class="soft" style="max-width:420px">Give me a model and we can talk, even offline. ${m.model} fits this ${m.name} comfortably.</p><span class="btn">Download ${m.models[0][2]} GB</span><span class="accent">Choose another model</span></div>`;
  const widgets = m => `<div class="wall"><div class="widget w-s col" style="align-items:center;justify-content:center;gap:4px">${bot(88)}<b class="round">Ready</b></div>
    <div class="widget w-s col between">${icon("mic")}<b class="round" style="font-size:18px">Talk</b><span class="soft small">Stays on device</span></div>
    <div class="widget w-m row">${bot(90, "writing")}<div class="col grow" style="gap:6px"><b class="round" style="font-size:16px">Writing…</b><span class="soft small">SwiftUI redraw bug</span><span class="pill" style="align-self:flex-start">Stop</span></div></div>
    <div class="widget live row">${bot(46, "writing")}<div class="col grow"><b class="round">Writing…</b><span class="soft small">Live Activity · ${m.tps} tok/s</span></div></div></div>`;
  const states = size => `<div class="row" style="gap:${size > 60 ? 44 : 24}px">${["ready", "loading", "writing"].map(s => `<div class="col" style="align-items:center;gap:4px">${bot(size, s)}<b class="round" style="text-transform:capitalize">${s}</b></div>`).join("")}</div>`;
  const hero = small => `<div class="col grow" style="align-items:center;text-align:center;gap:18px;padding:${small ? "26px 18px" : "44px 40px"}">${bot(small ? 120 : 160)}<h4 style="font-size:${small ? 30 : 52}px;line-height:1.08">Your AI lives<br>on your device.</h4><p class="soft" style="font-size:${small ? 14 : 18}px">Open models on Mac, iPad and iPhone. No account.</p><span class="btn">Get the app</span><div style="margin-top:14px">${states(small ? 58 : 82)}</div></div>`;
  const icon2027 = () => `<svg width="220" height="220" viewBox="0 0 100 100" role="img" aria-label="Icon C"><rect width="100" height="100" rx="23" fill="#121a33"/><svg x="8" y="8" width="84" height="84" viewBox="-6 -6 112 112">${robot("ready")}</svg></svg>`;

  DIRECTIONS.c = {
    name: "C · Companion", pitch: "Friendly and spatial: the robot tells you what the model is doing",
    conversation: [() => mac(`${rail(2)}<div class="col grow"><div class="row between" style="padding:14px 24px"><b class="round">SwiftUI redraw bug</b><span class="pill">iOS app</span></div>${thread(MAC)}${composer(MAC)}</div>`), () => phone(`<div class="row between" style="padding:6px 16px">${icon("grid")}${bot(46, "writing")}${icon("plus")}</div>${thread(PHONE)}${composer(PHONE, true)}`)],
    sidebar: [() => mac(`${rail(1)}<div class="col grow pane">${home(MAC)}</div>`), () => phone(`<div class="col grow pane">${home(PHONE)}</div>`)],
    catalog: [() => mac(`${rail(3)}<div class="col grow pane"><h4>Models</h4><div class="soft">Three dots: comfortable on this Mac. None: too large.</div>${cards(MAC)}</div>`), () => phone(`<div class="col grow pane" style="gap:10px"><h4>Models</h4><div class="soft small">Three dots: comfortable on this iPhone.</div>${cards(PHONE)}</div>`)],
    settings: [() => mac(`${rail(-1)}<div class="col grow pane" style="padding:44px 200px 0;gap:12px"><h4>Settings</h4>${prefs()}</div>`), () => phone(`<div class="col grow pane" style="gap:10px"><h4>Settings</h4>${prefs()}</div>`)],
    onboarding: [() => mac(hello(MAC, 200)), () => phone(hello(PHONE, 160))],
    widgets: [() => mac(widgets(MAC)), () => phone(widgets(PHONE))],
    site: [() => mac(hero(false)), () => phone(hero(true))],
    type: '<p class="round" style="font-size:30px;font-weight:700">SF Pro Rounded</p><p>SF Pro Text for reading, 14 pt</p><p class="mono">SF Mono for code</p>',
    shape: ["6 · 10 · 14 · 16 · 34: roomy", "Radius 20 to 28, pill buttons", "Liquid Glass on the composer only"],
    components: ["Companion with three states, always with a word", "Project tiles instead of a sidebar list", "Three-dot fit meter with a word"],
    motion: ["Ring turns while loading or writing", "Reduce Motion: still ring and a word"],
    signature: "The app's robot becomes the model's face: ready, loading, writing, in the app, widgets and Dynamic Island.",
    get icon() { return icon2027(); }
  };
})();
