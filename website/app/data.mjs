import { readFileSync } from "node:fs";

export const escapeHtml = (text) =>
  text.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);

const t = (en, fr) => `<span lang="en">${en}</span><span lang="fr">${fr}</span>`;

const USES = [["Quick chat", "Discussion"], ["Documents", "Documents"], ["Coding", "Code"], ["Images", "Images"]];

// Mirrors Local MLX/Services/Models/DeviceModelRecommendations.swift (sizes in GB).
const TIERS = [
  ["iPhone, iPad < 8 GB", "iPhone, iPad < 8 Go", [["Qwen3-0.6B-4bit", 0.4], ["LFM2.5-1.2B-Instruct-4bit", 0.7], ["Qwen2.5-Coder-1.5B-Instruct-4bit", 0.9], ["SmolVLM2-500M-Video-Instruct-mlx", 1]]],
  ["iPhone, iPad 8 GB+", "iPhone, iPad 8 Go +", [["Llama-3.2-3B-Instruct-4bit", 1.8], ["Qwen3-4B-4bit", 2.3], ["Qwen2.5-Coder-1.5B-Instruct-4bit", 0.9], ["Qwen2.5-VL-3B-Instruct-4bit", 1.8]]],
  ["Mac < 16 GB", "Mac < 16 Go", [["Llama-3.2-3B-Instruct-4bit", 1.8], ["Qwen3-4B-4bit", 2.3], ["Qwen2.5-Coder-1.5B-Instruct-4bit", 0.9], ["gemma-4-e2b-it-4bit", 3.6]]],
  ["Mac 16–31 GB", "Mac 16–31 Go", [["Qwen3-8B-4bit", 4.6], ["Qwen3-14B-4bit", 7.9], ["Qwen2.5-Coder-7B-Instruct-4bit", 4.3], ["gemma-4-e4b-it-4bit", 5.2]]],
  ["Mac 32 GB+", "Mac 32 Go +", [["Qwen3-30B-A3B-4bit", 17], ["Mistral-Small-3.2-24B-Instruct-2506-4bit", 14], ["Qwen3-Coder-30B-A3B-Instruct-4bit", 17], ["gemma-3-27b-it-qat-4bit", 17]]],
];
const LARGEST = 17;

export function modelsTables() {
  const buttons = TIERS.map(
    ([en, fr], i) => `<button type="button" data-tier="${i}" aria-pressed="${i === 1}">${t(en, fr)}</button>`,
  ).join("");
  const tables = TIERS.map(([en, fr, models], i) => {
    const rows = models
      .map(([name, size], use) => `<tr><th scope="row">${t(...USES[use])}</th><td class="model">${name}</td>
<td class="size"><span class="gauge" style="--share:${(size / LARGEST).toFixed(3)}" aria-hidden="true"></span>${t(`${size} GB`, `${String(size).replace(".", ",")} Go`)}</td></tr>`)
      .join("\n");
    return `<table class="models" data-tier="${i}"><caption>${t(en, fr)}</caption><tbody>${rows}</tbody></table>`;
  }).join("\n");
  return `<div class="seg" role="group" aria-label="Device memory" data-fr-label="Mémoire de l'appareil">${buttons}</div>\n<div class="tiers">${tables}</div>`;
}

const CATEGORIES = [
  ["development", "Development", "Développement"], ["writing", "Writing", "Rédaction"], ["research", "Research", "Recherche"],
  ["analysis", "Analysis", "Analyse"], ["planning", "Planning", "Planification"], ["productivity", "Productivity", "Productivité"],
];

/** Two decorative rows of the real Skill names, duplicated so the drift never shows an edge. */
export function skillsDrift() {
  const names = JSON.parse(readFileSync(new URL("data/skills.json", import.meta.url), "utf8")).map(([name]) => escapeHtml(name));
  const half = Math.ceil(names.length / 2);
  return [names.slice(0, half), names.slice(half)]
    .map((row) => `<p class="keep" lang="en">${[...row, ...row].map((name) => `<span>${name}</span>`).join("")}</p>`)
    .join("");
}

export function skillsList() {
  const skills = JSON.parse(readFileSync(new URL("data/skills.json", import.meta.url), "utf8"));
  return CATEGORIES.map(([key, en, fr]) => {
    const rows = skills
      .filter(([, , category]) => category === key)
      .map(([name, summary]) => `<li lang="en" class="keep"><strong>${escapeHtml(name)}</strong> ${escapeHtml(summary)}</li>`)
      .join("\n");
    return rows && `<details><summary>${t(en, fr)}</summary><ul>${rows}</ul></details>`;
  }).join("\n");
}
