import { rmSync } from "node:fs";
rmSync(new URL("../assets/build", import.meta.url), { recursive: true, force: true });
