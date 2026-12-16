const CHIP_PROFILES = {
  "m5-pro": {
    label: "Apple M5 Pro (24 GB)",
    bandwidth: "307 GB/s",
    wired: "75% / 85%",
    prefill: "1,024 – 2,048 tok",
    kv: "KVCacheSimple (unbounded)",
    tps: "~110 tok/s (est. 2B–4B 4-bit)",
    sample: "Automatic profile: WiredMemoryTicket active · KVCacheSimple · Metal working-set aware."
  },
  "m5-max": {
    label: "Apple M5 Max (64+ GB)",
    bandwidth: "614 GB/s",
    wired: "85% GPU",
    prefill: "2,048 tok",
    kv: "KVCacheSimple (unbounded)",
    tps: "~190+ tok/s (est. 4B–8B 4-bit)",
    sample: "614 GB/s unified bandwidth profile · Release -O3 execution · warm Metal shaders retained."
  },
  "m4-pro": {
    label: "Apple M4 Pro (24 GB)",
    bandwidth: "273 GB/s",
    wired: "75% / 85%",
    prefill: "1,024 – 2,048 tok",
    kv: "KVCacheSimple",
    tps: "~98 tok/s (est. 4B 4-bit)",
    sample: "Release -O3 execution with persistent GPU shader warm-up across conversation turns."
  },
  "m1": {
    label: "Apple M1 (8–16 GB)",
    bandwidth: "68 GB/s",
    wired: "75% GPU",
    prefill: "512 – 1,024 tok",
    kv: "Balanced",
    tps: "~28 tok/s (est. 3B 4-bit)",
    sample: "Adaptive profile preserving macOS desktop responsiveness on 8–16 GB unified memory."
  },
  "a19-pro": {
    label: "iPhone A19 Pro (8+ GB)",
    bandwidth: "75 GB/s",
    wired: "62% (anti-Jetsam)",
    prefill: "512 tok",
    kv: "Bounded · 6,144 tok",
    tps: "~32 tok/s (est. 1.5B–3B 4-bit)",
    sample: "Liquid Glass iOS TabView + automatic background cache trim and thermal adaptation."
  },
  "a18-pro": {
    label: "iPhone A18 Pro (8 GB)",
    bandwidth: "60 GB/s",
    wired: "55% / 62% (anti-Jetsam)",
    prefill: "512 tok",
    kv: "Bounded · 6,144 tok",
    tps: "~25 tok/s (est. 1.5B–3B 4-bit)",
    sample: "Dynamic Island Live Activity + thermal & Low Power Mode adaptation."
  }
};

function showToast(message) {
  const toast = document.getElementById("toast");
  if (!toast) return;
  toast.textContent = message;
  toast.classList.add("show");
  clearTimeout(window.__toastTimer);
  window.__toastTimer = setTimeout(() => toast.classList.remove("show"), 2200);
}

function initTheme() {
  const saved = localStorage.getItem("localmlx-web-theme");
  if (saved) {
    document.documentElement.setAttribute("data-theme", saved);
  }
  const btn = document.getElementById("theme-toggle");
  if (!btn) return;
  const syncLabel = () => {
    const isLight = document.documentElement.getAttribute("data-theme") === "light";
    btn.textContent = isLight ? "Dark" : "Light";
  };
  syncLabel();
  btn.addEventListener("click", () => {
    const current = document.documentElement.getAttribute("data-theme");
    const next = current === "light" ? "dark" : "light";
    document.documentElement.setAttribute("data-theme", next);
    localStorage.setItem("localmlx-web-theme", next);
    syncLabel();
  });
}

function initReveal() {
  const nodes = document.querySelectorAll(".reveal");
  if (!("IntersectionObserver" in window)) {
    nodes.forEach((el) => el.classList.add("visible"));
    return;
  }
  const observer = new IntersectionObserver(
    (entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          entry.target.classList.add("visible");
          observer.unobserve(entry.target);
        }
      });
    },
    { threshold: 0.12 }
  );
  nodes.forEach((el) => observer.observe(el));
}

function initSimulator() {
  const buttons = document.querySelectorAll(".chip-btn[data-chip]");
  const streamOutput = document.getElementById("sim-stream-text");
  if (!buttons.length || !streamOutput) return;

  let streamTimer = null;

  function renderChip(key) {
    const data = CHIP_PROFILES[key];
    if (!data) return;

    buttons.forEach((b) => b.classList.toggle("active", b.dataset.chip === key));
    document.getElementById("sim-bandwidth").textContent = data.bandwidth;
    document.getElementById("sim-wired").textContent = data.wired;
    document.getElementById("sim-kv").textContent = data.kv;
    document.getElementById("sim-tps").textContent = data.tps;

    clearInterval(streamTimer);
    streamOutput.textContent = "";
    let idx = 0;
    streamTimer = setInterval(() => {
      if (idx < data.sample.length) {
        streamOutput.textContent += data.sample[idx];
        idx += 1;
      } else {
        clearInterval(streamTimer);
      }
    }, 18);
  }

  buttons.forEach((btn) => {
    btn.addEventListener("click", () => renderChip(btn.dataset.chip));
  });
  renderChip("m5-pro");
}

function initTabs() {
  document.querySelectorAll("[data-tab-group]").forEach((group) => {
    const btns = group.querySelectorAll(".tab-btn[data-tab]");
    const panels = group.querySelectorAll(".tab-panel[data-panel]");
    btns.forEach((btn) => {
      btn.addEventListener("click", () => {
        const target = btn.dataset.tab;
        btns.forEach((b) => b.classList.toggle("active", b === btn));
        panels.forEach((p) => p.classList.toggle("active", p.dataset.panel === target));
      });
    });
  });
}

function initCopyButtons() {
  document.querySelectorAll("[data-copy-text]").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const text = btn.getAttribute("data-copy-text");
      if (!text) return;
      try {
        await navigator.clipboard.writeText(text);
        showToast("Copied to clipboard!");
      } catch {
        showToast("Unable to copy automatically.");
      }
    });
  });

  document.querySelectorAll(".code-block .copy-btn").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const code = btn.parentElement?.querySelector("code, pre")?.textContent?.trim();
      if (!code) return;
      try {
        await navigator.clipboard.writeText(code);
        btn.textContent = "Copied";
        showToast("Snippet copied!");
        setTimeout(() => { btn.textContent = "Copy"; }, 1500);
      } catch {
        showToast("Unable to copy.");
      }
    });
  });
}

function initContactForm() {
  const form = document.getElementById("contact-form");
  if (!form) return;
  form.addEventListener("submit", (e) => {
    e.preventDefault();
    const name = document.getElementById("contact-name")?.value.trim() || "Local MLX User";
    const topic = document.getElementById("contact-topic")?.value || "General question";
    const message = document.getElementById("contact-message")?.value.trim() || "";
    const subject = encodeURIComponent(`[Local MLX] ${topic} — ${name}`);
    const body = encodeURIComponent(message);
    window.location.href = `mailto:LocalMLX@mrflappy.com?subject=${subject}&body=${body}`;
    showToast("Opening email client for LocalMLX@mrflappy.com");
  });
}

function initMobileMenu() {
  const toggle = document.getElementById("menu-toggle");
  const links = document.getElementById("nav-links");
  if (!toggle || !links) return;
  toggle.addEventListener("click", () => links.classList.toggle("open"));
  links.querySelectorAll("a").forEach((a) => {
    a.addEventListener("click", () => links.classList.remove("open"));
  });
}

const WEB_TRANSLATIONS = {
  en: {
    navHome: "Home",
    navFeatures: "Features",
    navBenchmarks: "Benchmarks",
    navArchitecture: "Architecture",
    navDocs: "Documentation",
    navPrivacy: "Privacy",
    navContact: "Contact",
    heroTitle: "Your local AI models, at full Apple Silicon speed.",
    heroLead: "Local MLX runs LLMs and Vision-Language Models (VLMs) natively on Mac (M1–M5+), iPad, and iPhone (A16–A19 Pro+) with decoupled conversation history, a Native Skills Center, MCP integrations, Swift Charts telemetry, and zero forced cloud.",
    heroDocsCta: "Read Documentation",
    heroDownloadCta: "Explore on GitHub"
  },
  fr: {
    navHome: "Accueil",
    navFeatures: "Fonctionnalités",
    navBenchmarks: "Benchmarks",
    navArchitecture: "Architecture",
    navDocs: "Documentation",
    navPrivacy: "Confidentialité",
    navContact: "Contact",
    heroTitle: "Vos modèles IA locaux, à pleine vitesse Apple Silicon.",
    heroLead: "Local MLX exécute vos LLM et modèles Vision (VLM) nativement sur Mac (M1–M5+), iPad et iPhone (A16–A19 Pro+) avec historique indépendant du modèle, Skills Center, intégrations MCP, télémétrie Swift Charts et zéro cloud imposé.",
    heroDocsCta: "Lire la documentation",
    heroDownloadCta: "Voir sur GitHub"
  }
};

function initLanguageToggle() {
  const toggle = document.getElementById("lang-toggle");
  if (!toggle) return;

  function applyLang(lang) {
    const dict = WEB_TRANSLATIONS[lang] || WEB_TRANSLATIONS.en;
    document.documentElement.lang = lang;
    document.querySelectorAll("[data-i18n]").forEach((el) => {
      const key = el.getAttribute("data-i18n");
      if (key && dict[key]) el.textContent = dict[key];
    });
    toggle.textContent = lang === "en" ? "FR" : "EN";
    localStorage.setItem("localmlx-web-lang", lang);
  }

  const saved = localStorage.getItem("localmlx-web-lang") || "en";
  applyLang(saved);

  toggle.addEventListener("click", () => {
    const current = document.documentElement.lang === "fr" ? "fr" : "en";
    applyLang(current === "en" ? "fr" : "en");
  });
}

document.addEventListener("DOMContentLoaded", () => {
  initTheme();
  initReveal();
  initSimulator();
  initTabs();
  initCopyButtons();
  initContactForm();
  initMobileMenu();
  initLanguageToggle();
});
