import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import { fileURLToPath } from "node:url";

const pages = ["index", "docs", "privacy", "license", "terms", "contact"];
const here = (path) => fileURLToPath(new URL(path, import.meta.url));

// The build lands in website/ itself, which GitHub Pages serves as it is.
export default defineConfig({
  base: "./",
  plugins: [react()],
  server: { fs: { allow: ["../.."] } },
  build: {
    outDir: "..",
    emptyOutDir: false,
    assetsDir: "assets/build",
    rollupOptions: { input: Object.fromEntries(pages.map((p) => [p, here(`./${p}.html`)])) },
  },
});
