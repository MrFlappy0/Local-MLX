import { createContext, useContext, useEffect, useState } from "react";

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
  ["index.html#tour", "Overview", "Aperçu"],
  ["index.html#models", "Models", "Modèles"],
  ["privacy.html", "Privacy", "Confidentialité"],
  ["docs.html", "Docs", "Docs"],
  ["contact.html", "Support", "Assistance"],
];

const Icon = ({ children }) => (
  <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{children}</svg>
);
const Sun = () => <Icon><circle cx="12" cy="12" r="4" /><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4" /></Icon>;
const Moon = () => <Icon><path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z" /></Icon>;

export function Shell({ page, children }) {
  const [lang, setLang] = useState(() => store.get("lang") ?? (navigator.language?.startsWith("fr") ? "fr" : "en"));
  const [theme, setTheme] = useState(() => document.documentElement.dataset.theme ?? (matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light"));

  useEffect(() => { document.documentElement.lang = lang; store.set("lang", lang); }, [lang]);
  useEffect(() => { document.documentElement.dataset.theme = theme; }, [theme]);
  // Sections are rendered by React after load, so the browser's own jump to #anchor comes too early.
  useEffect(() => { if (location.hash) document.getElementById(location.hash.slice(1))?.scrollIntoView(); }, []);

  const t = (en, fr) => (lang === "fr" ? fr : en);
  const toggleTheme = () => { const next = theme === "dark" ? "light" : "dark"; setTheme(next); store.set("theme", next); };

  return (
    <Lang.Provider value={lang}>
      <a className="skip" href="#main">{t("Skip to content", "Aller au contenu")}</a>
      <header className="bar">
        <div className="bar-in">
          <a className="brand" href="index.html"><img src="assets/logo-robot.png" alt="" width="24" height="24" />Local MLX</a>
          <nav aria-label="Main">
            {LINKS.map(([href, en, fr]) => (
              <a key={href} href={href} aria-current={href === `${page}.html` ? "page" : undefined}>{t(en, fr)}</a>
            ))}
          </nav>
          <div className="ctl">
            <button type="button" onClick={() => setLang(lang === "fr" ? "en" : "fr")} aria-label={t("Passer en français", "Switch to English")}>{lang === "fr" ? "EN" : "FR"}</button>
            <button type="button" onClick={toggleTheme} aria-label={t("Switch light or dark theme", "Passer au thème clair ou sombre")}>{theme === "dark" ? <Sun /> : <Moon />}</button>
          </div>
        </div>
      </header>
      <main id="main">{children}</main>
      <footer className="foot">
        <div className="foot-in">
          <p>© 2026 Théo Noël</p>
          <nav aria-label="Footer">
            <a href="privacy.html">{t("Privacy", "Confidentialité")}</a>
            <a href="terms.html">{t("Terms and legal notice", "Conditions et mentions légales")}</a>
            <a href="license.html">{t("MIT License", "Licence MIT")}</a>
            <a href="contact.html">{t("Contact", "Contact")}</a>
            <a href={REPO}>GitHub</a>
          </nav>
        </div>
      </footer>
    </Lang.Provider>
  );
}
