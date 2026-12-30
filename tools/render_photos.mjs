// Renders the example condition photos from the portal's own 3D machines into services/rental-core/photos. Needs Chrome. Run only when a machine changes.
import { spawn } from "node:child_process"; import { writeFileSync, mkdirSync } from "node:fs"; import { createRequire } from "node:module"; import path from "node:path";
const root = path.resolve(import.meta.dirname, ".."), { chromium } = createRequire(root + "/demorun/")("playwright-core"), out = process.argv[2] ?? root + "/services/rental-core/photos"; mkdirSync(out, { recursive: true });
const vite = spawn("node_modules/.bin/vite", ["--port", "5199", "--strictPort"], { cwd: root + "/web/portal", stdio: "ignore" }); const b = await chromium.launch({ channel: "chrome", args: ["--use-angle=metal", "--enable-gpu"] });
try {
  const p = await b.newPage({ viewport: { width: 960, height: 720 } }); for (let i = 0; i < 40; i++) { try { await p.goto("http://localhost:5199/photo.html"); await p.waitForFunction(() => window.shoot, null, { timeout: 8000 }); break; } catch { await new Promise((r) => setTimeout(r, 300)); } }
  const kinds = ["excavator", "dumper", "scissor", "boom", "plate", "roller", "generator", "lighttower", "scaffold", "breaker", "coredrill", "saw", "heater"], jobs = kinds.flatMap((k) => [[k, "front", "clean"], [k, "front", "dirty"]]);
  for (const s of ["left", "right", "back", "attachment"]) jobs.push(["excavator", s, "clean"]); for (const s of ["left", "right", "back"]) jobs.push(["excavator", s, "dirty"]); jobs.push(["excavator", "attachment", "damaged"]);
  for (const [k, s, st] of jobs) writeFileSync(`${out}/${k}-${s}-${st}.jpg`, Buffer.from((await p.evaluate(([a, c, d]) => window.shoot(a, c, d), [k, s, st])).split(",")[1], "base64")); console.log(jobs.length + " photos in " + out);
} finally { await b.close(); vite.kill(); }
