// B · Page: the question is a title, the answer a page, the facts sit in the margin.
(() => {
  const toc = () => `<div class="col toc"><div class="row between">${icon("search")}<span class="link">New</span></div>
    ${DATA.projects.map(([n, c], i) => `<div class="ch">${n}</div>${i === 1 ? DATA.projectChats.slice(0, 3).map((t, j) => `<div class="e ${j ? "" : "on"}">${t}</div>`).join("") : `<div class="e soft">${c} pages</div>`}`).join("")}
    <div class="ch">Loose pages</div><div class="e">Explain Bayes simply</div><div class="grow"></div><div class="e">Library of models</div><div class="e">Settings</div></div>`;
  const prompt = () => `<div class="row between prompt"><span class="soft serif" style="font-size:15px">Write the next question…</span><span class="row">${icon("plus")}${icon("mic")}${icon("up")}</span></div>`;
  const body = () => `<h4>${DATA.question}</h4><p class="read">${DATA.answer}</p><div class="code"><pre>${DATA.code}</pre></div><p class="read">${DATA.fix}</p>`;
  const margin = m => `<div class="col margin"><div><b>${m.model}</b>written on this ${m.name}</div><div><b>${m.tps} tok/s</b>212 tokens in ${(212 / m.tps).toFixed(1)} s</div><div><b>Sources</b>ContentView.swift<br>Redraw notes.pdf, p. 3</div><div class="col" style="gap:5px"><span class="link">Copy</span><span class="link">Rewrite</span><span class="link">Compare</span></div></div>`;
  const chapter = () => `<h4>iOS app</h4><p class="read soft">“Answer with Swift 6 code.” 14 documents, one skill.</p>
    ${DATA.projectChats.map((n, i) => `<div class="row between entry"><span class="serif" style="font-size:16px">${n}</span><span class="soft small">${DATA.dates[i]}</span></div>`).join("")}<span class="btn">New page</span>`;
  const need = (m, mem, fit, installed) => installed
    ? `Installed. About ${mem} of ${m.ram} GB, ${m.tps} tok/s measured here.`
    : `${{ fits: "Should fit", tight: "Tight", "too large": "Too large" }[fit]}: about ${mem} of ${m.ram} GB (estimate).`;
  const shelf = m => ["Code", "Write", "See"].map(use => {
    const [first, second] = m.models.filter(x => x[1] === use);
    const [n, , disk, mem, fit] = first;
    const installed = first === m.models[0];
    return `<div class="entry"><h4 style="font-size:20px">To ${use.toLowerCase()}</h4><div class="row between"><span class="serif" style="font-size:16px">${n}</span><span class="${installed ? "soft small" : "link"}">${installed ? "In use" : `Get ${disk} GB`}</span></div>
      <div class="soft small">${need(m, mem, fit, installed)}</div>${second ? `<div class="soft small">Also: ${second[0]}, ${second[4]}.</div>` : ""}</div>`;
  }).join("");
  const prefs = () => [["Appearance", "System, serif answers"], ["Answers", "Balanced, 8 192 tokens of context"], ["Memory", "What is kept across pages"], ["Performance", "Balanced, unload after 10 min"], ["Tools and skills", "Skills and MCP servers"], ["Privacy", "Local unless web, sync or tools are on"], ["Sync", "iCloud Drive is off"]]
    .map(([t, d]) => `<div class="entry row between"><div><h4 style="font-size:18px">${t}</h4><div class="soft">${d}</div></div><span class="soft" style="font-size:18px">›</span></div>`).join("");
  const welcome = (m, size) => `<h4 style="font-size:${size}px">A private notebook<br>that answers.</h4>
    ${[["1. Choose a model", `${m.model} fits this ${m.name}.`], ["2. Download it once", `${m.models[0][2]} GB, then no connection needed.`], ["3. Ask", "Your pages stay here."]].map(([t, d]) => `<div class="entry"><div class="serif" style="font-size:18px">${t}</div><div class="soft">${d}</div></div>`).join("")}<span class="btn">Download and start</span>`;
  const widgets = m => `<div class="wall"><div class="widget w-s col between"><span class="serif" style="font-size:20px">New page</span><span class="soft small">${m.model}, on device</span>${icon("plus")}</div>
    <div class="widget w-s col between"><span class="serif" style="font-size:20px">Dictate</span><span class="soft small">Speech stays here</span>${icon("mic")}</div>
    <div class="widget w-m col between"><span class="small soft">iOS app · today</span><div class="serif" style="font-size:19px;line-height:1.3">${DATA.question}</div><span class="link small">Read the answer</span></div>
    <div class="widget live col" style="gap:6px"><span class="soft small">Live Activity · writing a page · ${m.tps} tok/s</span><span class="serif" style="font-size:16px;line-height:1.3">${DATA.question}</span></div></div>`;

  DIRECTIONS.b = {
    name: "B · Page", pitch: "A calm notebook: reading first, the machinery in the margin",
    conversation: [() => mac(`${toc()}<div class="col grow page">${body()}${prompt()}</div>${margin(MAC)}`), () => phone(`<div class="col grow page"><div class="row between">${icon("menu")}<span class="soft small">iOS app</span>${icon("plus")}</div>${body()}<span class="soft small">${PHONE.model} · ${PHONE.tps} tok/s · 2 sources</span>${prompt()}</div>`)],
    sidebar: [() => mac(`${toc()}<div class="col grow page" style="padding-right:120px">${chapter()}</div>`), () => phone(toc().replace('class="col toc"', 'class="col toc grow" style="width:auto;padding-top:8px;border:0"'))],
    catalog: [() => mac(`${toc()}<div class="col grow page" style="padding-right:90px"><h4>Library of models</h4>${shelf(MAC)}</div>`), () => phone(`<div class="col grow page"><h4>Models</h4>${shelf(PHONE)}</div>`)],
    settings: [() => mac(`${toc()}<div class="col grow page" style="padding-right:90px;gap:8px"><h4>Settings</h4>${prefs()}</div>`), () => phone(`<div class="col grow page" style="gap:4px"><h4>Settings</h4>${prefs()}</div>`)],
    onboarding: [() => mac(`<div class="col grow page center" style="padding:40px 250px">${welcome(MAC, 40)}</div>`), () => phone(`<div class="col grow page center">${welcome(PHONE, 28)}</div>`)],
    widgets: [() => mac(widgets(MAC)), () => phone(widgets(PHONE))],
    site: [() => mac(`<div class="col" style="width:440px;padding:90px 0 0 56px;gap:20px"><h4 style="font-size:50px;line-height:1.05">AI that stays on your device.</h4><p class="read soft">Ask, read and keep the pages. No account, and no connection once a model is downloaded.</p><span class="btn">Get the app</span></div><div class="col grow" style="margin:60px 0 0 40px;background:var(--card);border:1px solid var(--line);border-radius:12px 0 0 0;padding:34px;gap:14px">${body()}</div>`),
      () => phone(`<div class="col grow page"><h4 style="font-size:32px">AI that stays on your device.</h4><p class="read soft">No account, and no connection once a model is downloaded.</p><span class="btn">Get the app</span><div class="col" style="background:var(--card);border:1px solid var(--line);border-radius:12px;padding:16px;gap:10px"><span class="serif" style="font-size:17px">${DATA.question}</span><span class="read">${DATA.answer}</span></div></div>`)],
    type: '<p class="serif" style="font-size:30px">New York</p><p class="serif" style="font-size:16px">New York for answers and titles, 16 pt</p><p>SF Pro for controls, SF Mono for code</p>',
    shape: ["8 · 14 · 20 · 28 · 56: wide page margins", "Radius 6 on buttons; widgets keep the system shape", "No shadows, no cards: rules and space"],
    components: ["Question as page title", "Margin: model, speed, sources, actions", "Project as chapter, models grouped by use"],
    motion: ["Text settles in line by line", "Reduce Motion: it appears at once"],
    signature: "The margin: every page says which model wrote it, where, and from which of your files.",
    icon: '<svg width="220" height="220" viewBox="0 0 100 100" role="img" aria-label="Icon B"><rect width="100" height="100" rx="23" fill="#0d6550"/><path d="M22 30h38M22 43h38M22 56h38M22 69h24" stroke="#fff" stroke-width="5" stroke-linecap="round"/><path d="M70 24v52" stroke="#8fe3c6" stroke-width="2"/><circle cx="79" cy="31" r="5" fill="#8fe3c6"/></svg>'
  };
})();
