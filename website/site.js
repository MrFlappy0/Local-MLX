"use strict";
const root = document.documentElement;
const load = k => { try { return localStorage.getItem(k); } catch { return null; } };
const save = (k, v) => { try { localStorage.setItem(k, v); } catch {} };

// Theme: follows the system until the visitor picks one.
if (load("theme")) root.dataset.theme = load("theme");
document.getElementById("theme")?.addEventListener("click", () => {
  const dark = root.dataset.theme ? root.dataset.theme === "dark" : matchMedia("(prefers-color-scheme: dark)").matches;
  root.dataset.theme = dark ? "light" : "dark";
  save("theme", root.dataset.theme);
});

// Language: English is in the markup, French in data-fr.
const translated = [...document.querySelectorAll("[data-fr]")];
translated.forEach(el => { el.dataset.en = el.innerHTML; });
const langButton = document.getElementById("lang");
function setLang(lang) {
  translated.forEach(el => { el.innerHTML = el.dataset[lang]; });
  root.lang = lang;
  if (langButton) {
    langButton.textContent = lang === "fr" ? "EN" : "FR";
    langButton.setAttribute("aria-label", lang === "fr" ? "Switch to English" : "Passer en français");
  }
}
langButton?.addEventListener("click", () => {
  const next = root.lang === "fr" ? "en" : "fr";
  setLang(next); save("lang", next); renderFit();
});

// Same suggestions as DeviceModelRecommendations.swift.
const USES = { en: ["Quick chat", "Documents", "Coding", "Images"], fr: ["Discussion", "Documents", "Code", "Images"] };
const TIERS = [
  [["Qwen3-0.6B-4bit", .4], ["LFM2.5-1.2B-Instruct-4bit", .7], ["Qwen2.5-Coder-1.5B-Instruct-4bit", .9], ["SmolVLM2-500M-Video-Instruct-mlx", 1]],
  [["Llama-3.2-3B-Instruct-4bit", 1.8], ["Qwen3-4B-4bit", 2.3], ["Qwen2.5-Coder-1.5B-Instruct-4bit", .9], ["Qwen2.5-VL-3B-Instruct-4bit", 1.8]],
  [["Llama-3.2-3B-Instruct-4bit", 1.8], ["Qwen3-4B-4bit", 2.3], ["Qwen2.5-Coder-1.5B-Instruct-4bit", .9], ["gemma-4-e2b-it-4bit", 3.6]],
  [["Qwen3-8B-4bit", 4.6], ["Qwen3-14B-4bit", 7.9], ["Qwen2.5-Coder-7B-Instruct-4bit", 4.3], ["gemma-4-e4b-it-4bit", 5.2]],
  [["Qwen3-30B-A3B-4bit", 17], ["Mistral-Small-3.2-24B-Instruct-2506-4bit", 14], ["Qwen3-Coder-30B-A3B-Instruct-4bit", 17], ["gemma-3-27b-it-qat-4bit", 17]],
];
let tier = 1;
const list = document.getElementById("fit");
function renderFit() {
  if (!list) return;
  const uses = USES[root.lang] || USES.en;
  list.innerHTML = TIERS[tier].map(([name, gb], i) =>
    `<li><span class="use">${uses[i]}</span><span class="name">${name}</span><span class="gb">${gb} GB</span><span class="meter" style="width:${Math.max(3, gb / 20 * 100)}%"></span></li>`).join("");
}
document.querySelectorAll("[data-tier]").forEach(button => button.addEventListener("click", () => {
  tier = Number(button.dataset.tier);
  document.querySelectorAll("[data-tier]").forEach(b => b.setAttribute("aria-pressed", String(b === button)));
  renderFit();
}));

if (load("lang") === "fr") setLang("fr");
renderFit();

// Mark the section being read in the navigation.
const links = [...document.querySelectorAll('.bar nav a[href^="#"]')];
const spy = new IntersectionObserver(entries => entries.forEach(entry => {
  if (!entry.isIntersecting) return;
  links.forEach(a => a.getAttribute("href") === "#" + entry.target.id ? a.setAttribute("aria-current", "true") : a.removeAttribute("aria-current"));
}), { rootMargin: "-40% 0px -55% 0px" });
links.forEach(a => { const s = document.querySelector(a.getAttribute("href")); if (s) spy.observe(s); });
