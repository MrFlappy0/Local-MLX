const CHIP_PROFILES = {
  "m5-pro": {
    label: "Apple M5 Pro (24 Go)",
    bandwidth: "307 Go/s",
    wired: "75 % / 85 %",
    prefill: "1 024 – 2 048 tok",
    kv: "KVCacheSimple (illimité)",
    tps: "~115 tok/s (2B–4B 4-bit)",
    sample: "WiredMemoryTicket actif · KVCacheSimple · TurboQuant prêt sur M5 Pro à 115,9 tok/s."
  },
  "m5-max": {
    label: "Apple M5 Max (64+ Go)",
    bandwidth: "614 Go/s",
    wired: "85 % GPU",
    prefill: "2 048 tok",
    kv: "KVCacheSimple (illimité)",
    tps: "~190+ tok/s (4B–8B 4-bit)",
    sample: "Bande passante 614 Go/s saturée via Metal ResidencySet sans perte Debug."
  },
  "m4-pro": {
    label: "Apple M4 Pro (24 Go)",
    bandwidth: "273 Go/s",
    wired: "75 % / 85 %",
    prefill: "1 024 – 2 048 tok",
    kv: "KVCacheSimple",
    tps: "~98 tok/s (4B 4-bit)",
    sample: "Exécution Release -O3 avec warm-up GPU conservé entre les tours."
  },
  "m1": {
    label: "Apple M1 (8–16 Go)",
    bandwidth: "68 Go/s",
    wired: "75 % GPU",
    prefill: "512 – 1 024 tok",
    kv: "Balanced / 8-bit",
    tps: "~28 tok/s (3B 4-bit)",
    sample: "Profil adaptatif préservant la fluidité système sur Mac 8 Go."
  },
  "a19-pro": {
    label: "iPhone A19 Pro (8+ Go)",
    bandwidth: "75 Go/s",
    wired: "62 % (anti-Jetsam)",
    prefill: "512 tok",
    kv: "8-bit · 6 144 tok",
    tps: "~32 tok/s (1.5B–3B 4-bit)",
    sample: "Navigation TabView Liquid Glass iPhone + purge mémoire automatique en arrière-plan."
  },
  "a17-pro": {
    label: "iPhone A17 Pro (8 Go)",
    bandwidth: "51,2 Go/s",
    wired: "55 % (anti-Jetsam)",
    prefill: "512 tok",
    kv: "8-bit · 4 096 tok",
    tps: "~22 tok/s (1.5B–3B 4-bit)",
    sample: "Dynamic Island & Live Activity temps réel pendant la génération locale."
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
    btn.textContent = isLight ? "Sombre" : "Clair";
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
        showToast("Copié dans le presse-papiers !");
      } catch {
        showToast("Copie impossible automatiquement.");
      }
    });
  });

  document.querySelectorAll(".code-block .copy-btn").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const code = btn.parentElement?.querySelector("code, pre")?.textContent?.trim();
      if (!code) return;
      try {
        await navigator.clipboard.writeText(code);
        btn.textContent = "Copié";
        showToast("Extrait copié !");
        setTimeout(() => { btn.textContent = "Copier"; }, 1500);
      } catch {
        showToast("Copie impossible.");
      }
    });
  });
}

function initContactForm() {
  const form = document.getElementById("contact-form");
  if (!form) return;
  form.addEventListener("submit", (e) => {
    e.preventDefault();
    const name = document.getElementById("contact-name")?.value.trim() || "Utilisateur Local MLX";
    const topic = document.getElementById("contact-topic")?.value || "Question générale";
    const message = document.getElementById("contact-message")?.value.trim() || "";
    const subject = encodeURIComponent(`[Local MLX] ${topic} — ${name}`);
    const body = encodeURIComponent(message);
    window.location.href = `mailto:LocalMLX@mrflappy.com?subject=${subject}&body=${body}`;
    showToast("Ouverture de votre client mail vers LocalMLX@mrflappy.com");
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
  fr: {
    navHome: "Accueil",
    navFeatures: "Fonctionnalités",
    navArchitecture: "Architecture",
    navDocs: "Documentation",
    navPrivacy: "Confidentialité",
    navContact: "Contact",
    heroTitle: "Vos modèles IA locaux, à pleine vitesse Apple Silicon.",
    heroLead: "Local MLX exécute vos LLM et modèles Vision (VLM) directement sur Mac (M1–M5) et iPhone (A16–A19 Pro) sans aucun cloud imposé. Design Liquid Glass, Wired Memory Metal, RAG hybride et API OpenAI locale.",
    heroDocsCta: "Lire la documentation",
    heroDownloadCta: "Télécharger v1.0"
  },
  en: {
    navHome: "Home",
    navFeatures: "Features",
    navArchitecture: "Architecture",
    navDocs: "Documentation",
    navPrivacy: "Privacy",
    navContact: "Contact",
    heroTitle: "Your local AI models, at full Apple Silicon speed.",
    heroLead: "Local MLX runs your LLMs and Vision models (VLMs) directly on Mac (M1–M5) and iPhone (A16–A19 Pro) with zero forced cloud. Liquid Glass UI, Metal Wired Memory, hybrid RAG, and local OpenAI API.",
    heroDocsCta: "Read Documentation",
    heroDownloadCta: "Download v1.0"
  }
};

function initLanguageToggle() {
  const toggle = document.getElementById("lang-toggle");
  if (!toggle) return;

  function applyLang(lang) {
    const dict = WEB_TRANSLATIONS[lang] || WEB_TRANSLATIONS.fr;
    document.documentElement.lang = lang;
    document.querySelectorAll("[data-i18n]").forEach((el) => {
      const key = el.getAttribute("data-i18n");
      if (key && dict[key]) el.textContent = dict[key];
    });
    toggle.textContent = lang === "fr" ? "EN" : "FR";
    localStorage.setItem("localmlx-web-lang", lang);
  }

  const saved = localStorage.getItem("localmlx-web-lang");
  if (saved === "en" || saved === "fr") {
    applyLang(saved);
  }

  toggle.addEventListener("click", () => {
    const next = document.documentElement.lang === "en" ? "fr" : "en";
    applyLang(next);
  });
}

document.addEventListener("DOMContentLoaded", () => {
  initLanguageToggle();
  initTheme();
  initReveal();
  initSimulator();
  initTabs();
  initCopyButtons();
  initContactForm();
  initMobileMenu();
});
