// Runs before the page paints, so the chosen language and theme never flash.
(() => {
  const root = document.documentElement;
  let lang, theme;
  try {
    lang = localStorage.getItem("lang");
    theme = localStorage.getItem("theme");
  } catch {
    /* storage can be blocked */
  }
  lang ||= navigator.language?.startsWith("fr") ? "fr" : "en";
  root.lang = root.dataset.lang = lang === "fr" ? "fr" : "en";
  if (theme === "light" || theme === "dark") root.dataset.theme = theme;
  root.classList.add("js");
})();
