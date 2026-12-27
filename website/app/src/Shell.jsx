import { createContext, useContext, useEffect, useMemo, useRef, useState } from "react";

export const store = {
  get(key) {
    try { return localStorage.getItem(key); } catch { return null; }
  },
  set(key, value) {
    try { localStorage.setItem(key, value); } catch { /* storage can be blocked */ }
  },
};

const Lang = createContext("en");
export const useLang = () => useContext(Lang);
/** `t("English", "Français")` */
export function useT() {
  const lang = useLang();
  return (en, fr) => (lang === "fr" ? fr : en);
}

export const REPO = "https://github.com/MrFlappy0/Local-MLX";

const LINKS = [
  ["index.html#try", "Try it", "Essayer"],
  ["index.html#models", "Models", "Modèles"],
  ["index.html#studio", "Your robot", "Votre robot"],
  ["docs.html", "Docs", "Docs"],
  ["privacy.html", "Privacy", "Confidentialité"],
  ["contact.html", "Contact", "Contact"],
];

function Palette({ open, onClose, actions }) {
  const t = useT();
  const ref = useRef(null);
  const [query, setQuery] = useState("");
  const [index, setIndex] = useState(0);
  const found = actions.filter((a) => a.label.toLowerCase().includes(query.toLowerCase()));

  useEffect(() => {
    const dialog = ref.current;
    if (open && !dialog.open) { setQuery(""); setIndex(0); dialog.showModal(); }
    if (!open && dialog.open) dialog.close();
  }, [open]);

  const run = (action) => { onClose(); action?.run(); };
  const onKey = (event) => {
    if (event.key === "ArrowDown") { event.preventDefault(); setIndex((i) => Math.min(i + 1, found.length - 1)); }
    if (event.key === "ArrowUp") { event.preventDefault(); setIndex((i) => Math.max(i - 1, 0)); }
    if (event.key === "Enter") { event.preventDefault(); run(found[index]); }
  };

  return (
    <dialog ref={ref} className="palette" onClose={onClose} onClick={(e) => e.target === ref.current && onClose()} aria-label={t("Quick navigation", "Navigation rapide")}>
      <input autoFocus value={query} onKeyDown={onKey} placeholder={t("Where to?", "Aller où ?")} aria-label={t("Search", "Rechercher")}
        onChange={(e) => { setQuery(e.target.value); setIndex(0); }} />
      <ul>
        {found.map((a, i) => (
          <li key={a.label}>
            <button type="button" className={i === index ? "on" : ""} onClick={() => run(a)}>{a.label}</button>
          </li>
        ))}
        {!found.length && <li className="muted">{t("Nothing matches", "Aucun résultat")}</li>}
      </ul>
    </dialog>
  );
}

export function Shell({ page, children }) {
  const [lang, setLang] = useState(() => store.get("lang") ?? (navigator.language?.startsWith("fr") ? "fr" : "en"));
  const [theme, setTheme] = useState(() => document.documentElement.dataset.theme ?? "dark");
  const [palette, setPalette] = useState(false);

  useEffect(() => { document.documentElement.lang = lang; store.set("lang", lang); }, [lang]);
  useEffect(() => { document.documentElement.dataset.theme = theme; store.set("theme", theme); }, [theme]);
  useEffect(() => {
    const onKey = (e) => {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") { e.preventDefault(); setPalette((v) => !v); }
    };
    addEventListener("keydown", onKey);
    return () => removeEventListener("keydown", onKey);
  }, []);

  // Sections are rendered by React after load, so the browser's own jump to #anchor comes too early.
  useEffect(() => {
    if (location.hash) document.getElementById(location.hash.slice(1))?.scrollIntoView();
    const seen = new IntersectionObserver((entries) => entries.forEach((e) => {
      if (e.isIntersecting) { e.target.classList.add("in"); seen.unobserve(e.target); }
    }), { threshold: 0.12 });
    document.querySelectorAll(".reveal").forEach((el) => seen.observe(el));
    return () => seen.disconnect();
  }, []);

  const t = (en, fr) => (lang === "fr" ? fr : en);
  const actions = useMemo(() => [
    ...[["index.html", "Home", "Accueil"], ...LINKS, ["license.html", "License", "Licence"], ["terms.html", "Terms and legal notice", "Conditions et mentions légales"]]
      .map(([href, en, fr]) => ({ label: lang === "fr" ? fr : en, run: () => { location.href = href; } })),
    { label: lang === "fr" ? "Changer de thème" : "Switch theme", run: () => setTheme((v) => (v === "dark" ? "light" : "dark")) },
    { label: lang === "fr" ? "Switch to English" : "Passer en français", run: () => setLang((v) => (v === "fr" ? "en" : "fr")) },
    { label: lang === "fr" ? "Code source sur GitHub" : "Source code on GitHub", run: () => { location.href = REPO; } },
  ], [lang]);

  return (
    <Lang.Provider value={lang}>
      <a className="skip" href="#main">{t("Skip to content", "Aller au contenu")}</a>
      <header className="bar">
        <a className="brand" href="index.html"><img src="assets/logo-robot.png" alt="" width="30" height="30" />Local MLX</a>
        <nav aria-label="Main">
          {LINKS.map(([href, en, fr]) => (
            <a key={href} href={href} aria-current={href === `${page}.html` ? "page" : undefined}>{t(en, fr)}</a>
          ))}
        </nav>
        <div className="ctl">
          <button type="button" onClick={() => setPalette(true)} aria-label={t("Quick navigation", "Navigation rapide")}>⌘K</button>
          <button type="button" onClick={() => setLang(lang === "fr" ? "en" : "fr")} aria-label={t("Passer en français", "Switch to English")}>{lang === "fr" ? "EN" : "FR"}</button>
          <button type="button" onClick={() => setTheme(theme === "dark" ? "light" : "dark")} aria-label={t("Switch theme", "Changer de thème")}>{theme === "dark" ? "☀︎" : "☾"}</button>
        </div>
      </header>
      <main id="main">{children}</main>
      <footer className="foot">
        <div>
          <strong>Local MLX</strong>
          <p>{t("AI that stays on your device.", "Une IA qui reste sur votre appareil.")}</p>
          <p className="muted">© 2026 Théo Noël</p>
        </div>
        <nav aria-label="Footer">
          <a href="privacy.html">{t("Privacy", "Confidentialité")}</a>
          <a href="terms.html">{t("Terms and legal notice", "Conditions et mentions légales")}</a>
          <a href="license.html">{t("MIT License", "Licence MIT")}</a>
          <a href="contact.html">{t("Contact and support", "Contact et assistance")}</a>
          <a href={REPO}>GitHub</a>
        </nav>
      </footer>
      <Palette open={palette} onClose={() => setPalette(false)} actions={actions} />
    </Lang.Provider>
  );
}
