// YouTube chapters for the recording. demo.mjs notes when each part and demo starts and saves the lists while it plays.
// The recording rarely starts exactly with the title card, so shift the times afterwards. Give the time at which the
// first part (its dark "Part ..." card) appears in your finished video:
//   node demorun/chapters.mjs 0:52
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
const file = (name) => fileURLToPath(new URL(`./${name}`, import.meta.url));
const TIMES = file(".chapters.json"); export const LIST = file("youtube-chapters.txt"); export const DETAILED = file("youtube-chapters-detailed.txt");

export const clock = (seconds) => { const s = Math.max(0, Math.floor(seconds)); const two = (n) => String(n).padStart(2, "0"); const h = Math.floor(s / 3600); return h ? `${h}:${two(Math.floor(s / 60) % 60)}:${two(s % 60)}` : `${Math.floor(s / 60)}:${two(s % 60)}`; };
export const seconds = (text) => /^\d+(:[0-5]?\d){0,2}$/.test(text ?? "") ? text.split(":").reduce((sum, x) => sum * 60 + Number(x), 0) : NaN;
/** The list for a set of marks. YouTube wants 0:00 first, rising times, at least three chapters and 10 s for each. */
export function list(marks, shift = 0) {
  const out = []; for (const m of marks) { const at = out.length ? Math.floor(m.at + shift) : 0; if (!out.length || at - out.at(-1).at >= 10) out.push({ at, title: m.title }); }
  return out.map((m) => `${clock(m.at)} ${m.title}`);
}
function save(marks, shift = 0) {
  const parts = marks.filter((m) => m.kind !== "demo"); const demos = marks.filter((m, i) => m.kind !== "part" || marks[i + 1]?.kind !== "demo");
  const short = list(parts, shift); writeFileSync(LIST, `${(parts.filter((m) => m.kind === "part").length > 1 && short.length >= 3 ? short : list(demos, shift)).join("\n")}\n`); writeFileSync(DETAILED, `${list(demos, shift).join("\n")}\n`);
}
/** Starts the clock; returns mark(kind, title) with kind "intro", "part", "demo" or "closing". */
export function startChapters() {
  const t0 = Date.now(); const marks = [];
  return (kind, title) => { marks.push({ kind, title, at: (Date.now() - t0) / 1000 }); writeFileSync(TIMES, JSON.stringify(marks)); save(marks); };
}
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  if (!existsSync(TIMES)) { console.error("No times yet. Play the demo first: demorun/run.sh"); process.exit(1); }
  const marks = JSON.parse(readFileSync(TIMES, "utf8")); const first = marks.find((m) => m.kind === "part") ?? marks.find((m) => m.kind === "demo"); const at = seconds(process.argv[2]);
  if (process.argv[2] && (Number.isNaN(at) || !first)) { console.error("Give the time as minutes:seconds, for example 0:52"); process.exit(1); }
  save(marks, process.argv[2] ? at - first.at : 0); console.log(readFileSync(LIST, "utf8")); console.log(`Saved in ${LIST}\nWith every demo: ${DETAILED}`);
}
