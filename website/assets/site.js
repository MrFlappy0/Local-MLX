(() => {
  const root = document.documentElement;
  const $ = (selector) => document.querySelector(selector);
  const $$ = (selector) => [...document.querySelectorAll(selector)];
  const save = (key, value) => {
    try {
      localStorage.setItem(key, value);
    } catch {
      /* storage can be blocked */
    }
  };

  /* Language */
  const langButton = $("#lang-toggle");
  const title = $("title");
  const titles = { en: title.textContent, fr: title.dataset.fr };
  const setLang = (lang) => {
    root.lang = root.dataset.lang = lang;
    document.title = titles[lang];
    langButton.textContent = lang === "fr" ? "EN" : "FR";
    langButton.setAttribute("aria-label", lang === "fr" ? "Switch to English" : "Passer en français");
    $$("[data-placeholder-en]").forEach((el) => (el.placeholder = el.dataset[lang === "fr" ? "placeholderFr" : "placeholderEn"]));
    for (const [data, attr] of [["frLabel", "aria-label"], ["frAlt", "alt"]]) {
      $$(`[data-${data === "frLabel" ? "fr-label" : "fr-alt"}]`).forEach((el) => {
        el.dataset.en ??= el.getAttribute(attr);
        el.setAttribute(attr, lang === "fr" ? el.dataset[data] : el.dataset.en);
      });
    }
    window.ScrollTrigger?.refresh();
  };
  setLang(root.dataset.lang);
  langButton.addEventListener("click", () => {
    const next = root.dataset.lang === "fr" ? "en" : "fr";
    setLang(next);
    save("lang", next);
  });

  /* Theme */
  $("#theme-toggle").addEventListener("click", () => {
    const dark = root.dataset.theme ? root.dataset.theme === "dark" : matchMedia("(prefers-color-scheme: dark)").matches;
    root.dataset.theme = dark ? "light" : "dark";
    save("theme", root.dataset.theme);
  });

  /* Device boundary: each switch opens one route out */
  const boundary = $(".boundary");
  if (boundary) {
    const switches = $$(".route input");
    const update = () => {
      const open = switches.filter((input) => input.checked).length;
      switches.forEach((input) => input.closest(".route").classList.toggle("open", input.checked));
      boundary.dataset.open = open ? "some" : "none";
    };
    switches.forEach((input) => input.addEventListener("change", update));
    update();
  }

  /* Model suggestions by memory */
  const tierButtons = $$("button[data-tier]");
  const showTier = (tier) => {
    tierButtons.forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.tier === tier)));
    $$("table[data-tier]").forEach((table) => (table.hidden = table.dataset.tier !== tier));
  };
  if (tierButtons.length) {
    showTier("1");
    tierButtons.forEach((b) => b.addEventListener("click", () => showTier(b.dataset.tier)));
  }

  /* Copy buttons */
  $$("[data-copy]").forEach((button) =>
    button.addEventListener("click", () => {
      navigator.clipboard?.writeText($(button.dataset.copy).textContent).then(() => {
        button.classList.add("done");
        setTimeout(() => button.classList.remove("done"), 1800);
      });
    }),
  );

  /* Contact form: opens a pre-filled GitHub issue */
  const form = $("#issue-form");
  form?.addEventListener("submit", (event) => {
    event.preventDefault();
    const data = new FormData(form);
    const query = new URLSearchParams({ title: `[${data.get("kind")}] ${data.get("title")}`, body: data.get("body") });
    location.href = `https://github.com/MrFlappy0/Local-MLX/issues/new?${query}`;
  });

  /* Motion. Content is fully visible without it. */
  const { gsap, ScrollTrigger } = window;
  if (!gsap || !ScrollTrigger) return;
  gsap.registerPlugin(ScrollTrigger);
  gsap.matchMedia().add("(prefers-reduced-motion: no-preference)", () => {
    if ($(".hero")) {
      gsap.timeline({ defaults: { ease: "power3.out" } })
        .from(".hero-copy > *", { y: 24, autoAlpha: 0, duration: 0.7, stagger: 0.09 })
        .from(".hero-devices .phone", { y: 80, rotation: 0, autoAlpha: 0, duration: 1.1, stagger: 0.12 }, "-=0.6");
      gsap.to(".hero-devices .back", { yPercent: -10, ease: "none", scrollTrigger: { trigger: ".hero", start: "top top", end: "bottom top", scrub: true } });
    }
    if ($(".boundary")) {
      gsap.from(".stays li", { x: -18, autoAlpha: 0, stagger: 0.08, duration: 0.5, scrollTrigger: { trigger: ".boundary", start: "top 70%", once: true } });
    }
    if ($(".tiers")) {
      gsap.from(".gauge", { scaleX: 0, duration: 0.8, ease: "power2.out", stagger: 0.04, scrollTrigger: { trigger: ".tiers", start: "top 80%", once: true } });
    }
  });

  /* Tour: the text scrolls, the screen follows (wide screens only) */
  const steps = $$(".step");
  if (steps.length) {
    const show = (index) => $$(".tour-view img").forEach((img, i) => img.classList.toggle("on", i === index));
    steps.forEach((step, i) =>
      ScrollTrigger.create({ trigger: step, start: "top 55%", end: "bottom 55%", onToggle: (self) => self.isActive && show(i) }),
    );
    show(0);
  }
})();
