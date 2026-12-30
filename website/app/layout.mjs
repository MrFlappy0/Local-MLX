import { escapeHtml } from "./data.mjs";

export const SITE = "https://localmlx.mrflappy.com";
export const REPO = "https://github.com/MrFlappy0/Local-MLX";
/** Donation page on an external platform (https). Empty: no button, no donation text. */
export const DONATE_URL = "https://github.com/sponsors/MrFlappy0";

/** Both languages side by side; CSS shows the active one. */
export const t = (en, fr) => `<span lang="en">${en}</span><span lang="fr">${fr}</span>`;

const NAV = [
  ["index.html#boundary", "Privacy", "Vie privée"],
  ["index.html#models", "Models", "Modèles"],
  ["docs.html", "Docs", "Docs"],
  ["support.html", "Support", "Assistance"],
];

const FOOT = [
  ["privacy.html", "Privacy policy", "Confidentialité"],
  ["terms.html", "Terms of use", "Conditions"],
  ["legal.html", "Legal notice", "Mentions légales"],
  ["license.html", "MIT License", "Licence MIT"],
  ["contact.html", "Contact", "Contact"],
  ["support.html", "Support", "Assistance"],
];

export function layout({ meta, body, base }) {
  const { file, title, titleFr, description } = meta;
  const url = `${SITE}/website/${file === "index.html" ? "" : file}`;
  const links = (items) =>
    items
      .map(([href, en, fr]) => {
        const current = href === file ? ' aria-current="page"' : "";
        return `<a href="${base}${href}"${current}>${t(en, fr)}</a>`;
      })
      .join("\n");
  return `<!doctype html>
<html lang="en" data-lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self'; base-uri 'none'; form-action 'none'">
<meta name="referrer" content="strict-origin-when-cross-origin">
<title data-fr="${escapeHtml(titleFr)}">${escapeHtml(title)}</title>
<meta name="description" content="${escapeHtml(description)}">
${file === "404.html" ? '<meta name="robots" content="noindex">' : `<link rel="canonical" href="${url}">`}
<meta property="og:title" content="${escapeHtml(title)}">
<meta property="og:description" content="${escapeHtml(description)}">
<meta property="og:type" content="website">
<meta property="og:url" content="${url}">
<meta property="og:image" content="${SITE}/website/assets/media/banner.jpg">
<meta name="twitter:card" content="summary_large_image">
<link rel="icon" type="image/png" href="${base}assets/logo-robot.png">
<link rel="preload" href="${base}assets/fonts/bricolage.woff2" as="font" type="font/woff2" crossorigin>
<link rel="stylesheet" href="${base}assets/site.css">
<link rel="stylesheet" href="${base}assets/motion.css">
<script src="${base}assets/prefs.js"></script>
<script defer src="${base}assets/vendor/gsap.min.js"></script>
<script defer src="${base}assets/vendor/ScrollTrigger.min.js"></script>
<script defer src="${base}assets/motion.js"></script>
<script defer src="${base}assets/site.js"></script>
</head>
<body>
<a class="skip" href="#main">${t("Skip to content", "Aller au contenu")}</a>
<header class="bar">
<div class="bar-in">
<a class="brand" href="${base}index.html"><img src="${base}assets/logo-robot.png" alt="" width="28" height="28">Local MLX</a>
<nav aria-label="Main" data-fr-label="Principale">
${links(NAV)}
</nav>
<div class="ctl">
<button type="button" id="lang-toggle" aria-label="Passer en français">FR</button>
<button type="button" id="theme-toggle" aria-label="Switch light or dark theme" data-fr-label="Basculer le thème clair ou sombre"><svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="8" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M12 4a8 8 0 0 1 0 16z" fill="currentColor"/></svg></button>
</div>
</div>
</header>
<main id="main">
${body}
</main>
<footer class="foot">
<div class="wrap">
<nav aria-label="Footer" data-fr-label="Pied de page">
${links(FOOT)}
<a href="${REPO}">GitHub</a>${DONATE_URL ? `\n<a href="${escapeHtml(DONATE_URL)}">${t("Sponsor on GitHub", "Soutenir sur GitHub")}</a>` : ""}
</nav>
<p>© 2026 Local MLX</p>
</div>
</footer>
</body>
</html>
`;
}
