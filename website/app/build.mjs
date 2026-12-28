// Builds pages/*.html into website/ (the folder GitHub Pages already serves).
import { cpSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { DONATE_URL, layout, SITE } from "./layout.mjs";
import { escapeHtml, modelsTables, skillsList, skillsDrift } from "./data.mjs";

const here = (path) => new URL(path, import.meta.url);
const read = (path) => readFileSync(here(path), "utf8");
const assets = "../assets/";

rmSync(here(`${assets}build`), { recursive: true, force: true });
mkdirSync(here(`${assets}vendor`), { recursive: true });
mkdirSync(here(`${assets}fonts`), { recursive: true });
cpSync(here("node_modules/gsap/dist/gsap.min.js"), here(`${assets}vendor/gsap.min.js`));
cpSync(here("node_modules/gsap/dist/ScrollTrigger.min.js"), here(`${assets}vendor/ScrollTrigger.min.js`));
cpSync(
  here("node_modules/@fontsource-variable/bricolage-grotesque/files/bricolage-grotesque-latin-wght-normal.woff2"),
  here(`${assets}fonts/bricolage.woff2`),
);

cpSync(here("node_modules/@fontsource-variable/bricolage-grotesque/LICENSE"), here(`${assets}fonts/OFL.txt`));

const tokens = {
  // The holder's name stays in the LICENSE file only: the site publisher is anonymous.
  license: () => escapeHtml(read("../../LICENSE").replace(/^Copyright .*$/m, "Copyright: see the LICENSE file in the repository.")),
  models: modelsTables,
  skills: skillsList,
  skillsDrift,
  skillCount: () => JSON.parse(read("data/skills.json")).length,
};

const pages = readdirSync(here("pages")).filter((name) => name.endsWith(".html"));

for (const file of pages) {
  const source = read(`pages/${file}`);
  const match = source.match(/^<!--(\{[\s\S]*?\})-->\n/);
  if (!match) throw new Error(`${file}: missing front matter`);
  const meta = { ...JSON.parse(match[1]), file };
  // The 404 page is served from any depth, so it uses absolute paths.
  const base = file === "404.html" ? "/website/" : "";
  const body = source
    .slice(match[0].length)
    .replace(/<!--donate-->\n([\s\S]*?)<!--\/donate-->\n/g, DONATE_URL ? "$1" : "")
    .replaceAll("{{donateUrl}}", escapeHtml(DONATE_URL))
    .replace(/\{\{(license|models|skills|skillsDrift|skillCount)\}\}/g, (_, key) => tokens[key]())
    .replaceAll("{{base}}", base);
  const html = layout({ meta, body, base });
  // GitHub Pages only reads 404.html at the root of the site.
  writeFileSync(here(file === "404.html" ? "../../404.html" : `../${file}`), html);
}

const urls = pages
  .filter((file) => file !== "404.html")
  .map((file) => `  <url><loc>${SITE}/website/${file === "index.html" ? "" : file}</loc></url>`);
writeFileSync(here("../../sitemap.xml"), `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${urls.join("\n")}
</urlset>
`);
writeFileSync(here("../../robots.txt"), `User-agent: *\nAllow: /\nSitemap: ${SITE}/sitemap.xml\n`);
