// Recorded walkthrough of the Nordvik demo: the portal in seven roles, Mailpit and Choreo Labs Agent Manager, live in one Chrome window
// with notes on screen. Started by run.sh; README.md has the options.
import { spawn } from "node:child_process";
import { closeSync, openSync, readFileSync } from "node:fs";
import { chapter as card, clearNote, note } from "./overlay.mjs";
import { openWindow } from "./window.mjs";
import { LIST, clock, startChapters } from "./chapters.mjs";

const env = process.env, SPEED = Number(env.DEMO_SPEED || 1.25), HEADLESS = env.DEMO_HEADLESS === "1", SHOTS = env.DEMO_SHOTS, ONLY = env.DEMO_PARTS?.split(",").map(Number);
const PW = readFileSync(new URL("../.env", import.meta.url), "utf8").match(/^DEMO_USER_PASSWORD=(.*)$/m)[1].trim();
const PORTAL = "http://portal.nordvik.localhost:8080", MAIL = "http://mail.nordvik.localhost:8080", AMP = "http://console.amp.localhost:8080", PROJECT = `${AMP}/org/default/project/nordvik/agents`;
const win = await openWindow({ headless: HEADLESS, width: Number(env.DEMO_WIDTH || 1920), slowMo: 40 * SPEED }), { context } = win;
// The Agent Manager console's footer names another company: that line is hidden (not rewritten) in this window.
const OTHER = "WS" + "O2";
await context.addInitScript((word) => {
  if (location.host !== "console.amp.localhost:8080") return;
  const hide = () => { const w = document.createTreeWalker(document.body ?? document, NodeFilter.SHOW_TEXT); while (w.nextNode()) if (w.currentNode.data.toUpperCase().includes(word) && !/^(SCRIPT|STYLE)$/.test(w.currentNode.parentElement?.tagName)) w.currentNode.parentElement.style.visibility = "hidden"; if (document.title.toUpperCase().includes(word)) document.title = "Agent Manager"; };
  new MutationObserver(hide).observe(document, { childList: true, subtree: true, characterData: true });
}, OTHER);

// The tab the viewer sees. Chrome cannot be asked: under automation every tab says that it is visible and has focus.
let front = null; const watch = (p) => { front = p; const raise = p.bringToFront.bind(p); p.bringToFront = async () => { front = p; await raise(); }; p.on("close", () => { if (front === p) front = context.pages().at(-1); }); };
context.pages().forEach(watch); context.on("page", watch);
const wait = (ms) => new Promise((r) => setTimeout(r, ms * SPEED)), plain = (s) => s.replace(/<[^>]+>/g, "");
const problems = [], problem = (what) => { problems.push(what); console.log(`  ! ${what}`); };
let shot = 0; const snap = async (p, name) => { if (SHOTS) { await p.waitForTimeout(400); await p.screenshot({ path: `${SHOTS}/${String(++shot).padStart(2, "0")}-${name}.png`, timeout: 8000 }).catch(() => {}); } };
const id = (p, name) => p.getByTestId(name);
// Scores the booking assistant's new conversation while the demo goes on; it takes some minutes and is shown near the end.
let scoring = null; const score = () => { const log = openSync(new URL("../.state/evaluate.log", import.meta.url), "w"), c = spawn(new URL("../infra/amp/setup.sh", import.meta.url).pathname, ["evaluate", "nordvik-booking-assistant"], { stdio: ["ignore", log, log] }); closeSync(log); scoring = { done: false, ok: false }; scoring.end = new Promise((r) => { c.on("exit", (code) => { scoring.done = true; scoring.ok = code === 0; r(); }); c.on("error", () => { scoring.done = true; r(); }); }); };
const seen = async (l, what, ms = 25000) => l.first().waitFor({ timeout: ms }).then(() => true, () => { problem(`${what}: did not appear`); return false; });
async function frame(target) {
  if (!await target.count()) return null;
  return target.first().evaluate((e) => {
    e.scrollIntoView({ block: e.getBoundingClientRect().height > innerHeight * 0.6 ? "nearest" : "center", behavior: "instant" });
    const r = e.getBoundingClientRect(), box = e.closest(".talk")?.getBoundingClientRect(), bar = e.closest("main") ? document.querySelector("header")?.getBoundingClientRect().bottom ?? 0 : 0;
    const top = Math.max(r.top, box?.top ?? 0, bar), bottom = Math.min(r.bottom, box?.bottom ?? innerHeight, innerHeight - 10);
    return bottom - top > 8 && r.width ? { x: r.left, y: top, width: r.width, height: bottom - top } : null;
  }).catch(() => null);
}
async function say(p, name, kicker, title, body, { target = null, where = "br", ms } = {}) {
  let area = target && await frame(target); for (let i = 0; target && !area && i < 20; i++) { await p.waitForTimeout(250); area = await frame(target); }      // the page may still be drawing
  if (target && !area) problem(`${name}: nothing to highlight`);
  if (await p.evaluate((word) => { const w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT); while (w.nextNode()) { const e = w.currentNode.parentElement; if (w.currentNode.data.toUpperCase().includes(word) && !/^(SCRIPT|STYLE)$/.test(e?.tagName) && getComputedStyle(e).visibility !== "hidden") return true; } return false; }, OTHER)) problem(`${name}: the other company name is on screen`);
  await note(p, { kicker, title, body, area, where }); await snap(p, name); await wait(ms ?? Math.max(3200, plain(title + body).length * 48)); await clearNote(p);
}
async function slide(name, c) { const p = front; await p.bringToFront(); const shown = card(p, c, (SHOTS ? 1200 : 0) + Math.max(3000, plain(c.body).length * 42) * SPEED + (c.hold ?? 0)); if (SHOTS) { await p.waitForTimeout(700); await snap(p, name); } await shown; }

// ── The portal: one tab for each person, each with a sign-in of its own ─────────────────────────────────────
const people = {};
async function as(who, path, first = false) {
  let p = people[who];
  if (!p) {
    await context.clearCookies({ domain: "id.nordvik.localhost" }); p = people[who] = await context.newPage(); if (!HEADLESS) await win.place(p); await p.goto(PORTAL);
    await seen(id(p, `persona-${who}`), "the start page"); if (first) await say(p, "landing", "One portal", "Everyone starts here", "Customers and staff use the same app. What they see depends on who they are.", { where: "tr" });
    await id(p, `persona-${who}`).click(); const pw = p.locator("input[type=password]"); await pw.waitFor({ timeout: 30000 });
    if (first) await say(p, "login", "ThunderID", "Sign-in, organizations and roles", "ThunderID knows Erik, his company and his role. The portal and the API get this from his token.", { where: "br" });
    await p.locator("input[name=username], input[type=text]").first().fill(who); await pw.fill(PW); await p.keyboard.press("Enter");
    await p.locator("[data-testid=user], .drive").first().waitFor({ timeout: 30000, state: "attached" }); await wait(700);
  }
  await p.bringToFront(); if (path) await go(p, path); return p;
}
const go = async (p, path) => { await p.evaluate((x) => { history.pushState(null, "", x); dispatchEvent(new PopStateEvent("popstate")); }, path); await wait(1100); };
const close = async (p) => { const x = p.locator(".assistant header .icon-btn"); if (await x.count()) await x.click(); };
const last = (p) => id(p, "msg-agent").last();
/** Lets an agent work; `during` is told meanwhile. A language model can stray, so it gets a second try if the result is not there. */
async function agent(p, start, result, during) {
  for (const n of [1, 2]) {
    const before = await id(p, "msg-agent").count(); await start(n); if (n === 1) await during?.();
    await p.waitForFunction((k) => document.querySelectorAll('[data-testid="msg-agent"]').length > k && !document.querySelector(".thinking"), before, { timeout: 175000 }).catch(() => {}); await wait(600);
    if (await result().first().waitFor({ timeout: 6000 }).then(() => true, () => false)) return true;
    console.log(`  … no usable result (attempt ${n}): ${(await last(p).innerText().catch(() => "")).slice(0, 160)}`);
  }
  problem("the agent did not give the expected result"); return false;
}
const ask = async (p, text) => { if (!await id(p, "assistant").count()) await id(p, "assistant-toggle").click(); await id(p, "ask").click(); await id(p, "ask").pressSequentially(text, { delay: 26 * SPEED }); await id(p, "send").click(); };

// ── Agent Manager ───────────────────────────────────────────────────────────────────────────────────────────
const LOADING = ".MuiSkeleton-root, .MuiCircularProgress-root, .MuiLinearProgress-root"; let amp;
async function settled(p, text) { if (text) await seen(p.getByText(text), `Agent Manager: "${text}"`, 30000); for (let i = 0; i < 24 && await p.locator(LOADING).filter({ visible: true }).count(); i++) await p.waitForTimeout(250); await p.waitForTimeout(500); }
async function warmUp() {
  console.log("… signing in to Agent Manager"); amp = await context.newPage(); await amp.goto(AMP); const user = amp.locator("input#username, input[name=username]").first(); await user.waitFor({ timeout: 45000 });
  await user.fill("admin"); await amp.locator("input[type=password]").fill("admin"); await amp.getByRole("button", { name: /sign in/i }).first().click(); await amp.waitForURL(/console\.amp\.localhost:8080\/org\//, { timeout: 45000 }); await settled(amp);
}

// ── The demo ────────────────────────────────────────────────────────────────────────────────────────────────
let t0 = Date.now(), mark = () => {}, booking = "B-2027-000124", quote, trace;
const PARTS = [
  ["One portal, many roles", "Byggpartner Väst builds a school in Mölndal and needs machines. Nordvik rents them out from Göteborg.", async () => {
    const e = await as("erik", "/catalog", true);
    await say(e, "catalog", "Erik, site worker", "The customer's view", "His company, its prices, and what is free on his dates. Nothing of other customers, and nothing of the depot.", { target: e.locator("main h1"), where: "br" });
    const j = await as("johan", "/dashboard"); await say(j, "dashboard", "Johan, counter and sales", "The depot's view", "The same app, another role: today's rentals, returns and the fleet in Göteborg.", { where: "br" });
  }],
  ["The booking assistant", "Erik writes what he needs, in Swedish. The agent finds it and prepares a request.", async () => {
    const e = await as("erik", "/catalog");
    await agent(e, () => ask(e, "Jag behöver en minigrävare och en saxlift till Mölndal nästa vecka, måndag till fredag, på CC-410."), () => id(last(e), "made-B"), () => say(e, "asking", "Governed agent", "It works for Erik, and only for Erik", "The agent has its own identity. Its token names <b>both</b>: Erik, and the agent acting for him. The <b>API Platform Gateway</b> checks it at every step.", { where: "bl" }));
    await say(e, "prepared", "Result", "A draft, not a booking", "Below the answer is what the agent <b>really did</b>, taken from the audit log, not from what the model says.", { target: last(e), where: "bl" });
    booking = (await id(last(e), "made-B").innerText().catch(() => "")).match(/B-\d{4}-\d{6}/)?.[0] ?? booking; await id(last(e), "made-B").click(); await wait(900); await close(e); await seen(id(e, "submit"), "the request");
    await say(e, "request", "Erik decides", "He checks it and sends it himself", "Machines, dates, project and cost centre are filled in. The price comes from fixed rules, never from the language model.", { target: e.locator(".receipt").first(), where: "bl" });
    await id(e, "submit").click(); await wait(1500); score();
  }],
  ["Quote and upsell", "Johan gets the request. A second agent drafts the quote.", async () => {
    const j = await as("johan", `/requests/${booking}`); await seen(id(j, "agent-quote"), "the request at the depot");
    await agent(j, (n) => n === 1 ? id(j, "agent-quote").click() : ask(j, `Draft a quote for ${booking} with add-ons that suit the job.`), () => id(last(j), "made-Q"), () => say(j, "quoting", "Quote agent", "Extras that fit the job", "It looks at the machines and at what the customer rented before.", { where: "bl" }));
    quote = (await id(last(j), "made-Q").innerText().catch(() => "")).match(/Q-\d{4}-\d{4}/)?.[0]; await go(j, `/quotes/${quote}`); await close(j); await seen(id(j, "send-quote"), "the quote");
    const w = id(j, "extra-waiver").first(), adds = await w.count() && await w.getAttribute("aria-pressed") !== "true"; if (adds) { await w.click(); await wait(1200); }
    await say(j, "quote", "Johan edits", "The agent drafts, Johan owns the quote", `${adds ? "He adds the damage waiver." : "He checks the lines and the extras."} Up to 10 % discount is his to give; more than that goes to the branch manager.`, { where: "br" });
    await id(j, "send-quote").click(); await wait(1500);
    const m = await context.newPage(); await m.goto(MAIL); const mail = m.getByText(new RegExp(quote ?? "Q-")); if (await seen(mail, "the quote email", 15000)) { await mail.first().click(); await wait(900); } await say(m, "mail", "Mailpit", "The quote is on its way", "All mail in this demo stays on this laptop.", { where: "br", ms: 2800 });
    const a = await as("anna", `/quotes/${quote}`); await seen(id(a, "accept"), "the quote for Anna"); await say(a, "anna-quote", "Anna, company admin", "The customer accepts", "Anna sees the price, the extras and why they were suggested.", { where: "br" }); await id(a, "accept").click(); await wait(1300); await m.close();
  }],
  ["Confirm, with a credit check", "Johan confirms bookings. If one goes over the customer's credit limit, his manager decides.", async () => {
    const j = await as("johan", "/requests/B-2027-000125"); await seen(id(j, "confirm"), "the Sjöbris booking"); await id(j, "confirm").click(); await wait(1500);
    await say(j, "credit", "Credit limit", "27 148 kr too much: this one waits", "The rule sits in the backend. No screen and no agent can go around it.", { where: "br" });
    const p = await as("peter", "/approvals"); await seen(p.getByText("B-2027-000125"), "the approval"); await say(p, "approvals", "Peter, branch manager", "Everything that needs a decision", "Each card says who proposes, why, and what changes. Peter allows this one booking; the limit itself stays.", { target: p.locator(".approval", { hasText: "B-2027-000125" }).first(), where: "br" });
    await id(p.locator(".approval", { hasText: "B-2027-000125" }).first(), "ap-approve").click(); await wait(1500);
  }],
  ["Tomorrow's routes", "Seven deliveries and pickups, two drivers, fixed time windows.", async () => {
    const p = await as("peter", "/dispatch"); await seen(id(p, "plan"), "the dispatch board");
    await agent(p, (n) => n === 1 ? id(p, "plan").click() : ask(p, "Plan tomorrow's routes and propose them for dispatch."), () => p.locator("[data-testid^=route-] [data-testid=ap-approve]").nth(1), () => say(p, "planning", "Route planner", "It proposes routes that fit", "Load, driving time and time windows are checked by the backend.", { where: "bl" }));
    await close(p); await say(p, "routes", "Proposed", "Two routes, no conflicts", "Nothing leaves the yard until a person dispatches it.", { where: "br" });
    const route = p.locator("[data-testid^=route-]", { hasText: "Karim Haddad" }).first(), send = route.locator("[data-testid=ap-approve], [data-testid^=dispatch-]").first();
    if (await seen(send, "Karim's route", 8000)) { await say(p, "dispatch", "Peter decides", "He dispatches Karim's route", "He can move stops between drivers first.", { target: send, where: "bl", ms: 3200 }); await send.click(); await wait(1600); }
    const k = await as("karim", "/today"); await seen(k.locator(".drive-stops li").first(), "Karim's stops"); await say(k, "driver", "Karim, driver", "His day, made for a phone", "The route Peter just dispatched: stops in order, with times and what to unload.", { where: "bl" });
    if (await seen(id(k, "sign"), "the signature field")) { await id(k, "sign").fill(/Byggpartner/.test(await k.locator(".drive-stops li").first().innerText()) ? "Erik Sandberg" : "Platschefen"); await wait(500); await id(k, "complete").click(); await wait(1500); await say(k, "signed", "Delivered", "Signed on site", "The booking is on rent from now on.", { where: "bl", ms: 2800 }); }
  }],
  ["Damage after a return", "An excavator comes back with a bent bucket edge and 30 % fuel.", async () => {
    const s = await as("sara", "/damage/DR-2027-0019"); await seen(id(s, "triage"), "the damage report"); await say(s, "damage", "Sara, service technician", "Before and after", "Photos, meter hours and fuel from check-out and check-in, side by side.", { where: "br" });
    await agent(s, (n) => n === 1 ? id(s, "triage").click() : ask(s, "Assess DR-2027-0019, draft the charge and the work order."), () => id(last(s), "made-WO"), () => say(s, "triaging", "Damage agent", "It compares and suggests", "Severity, likely cause, repair estimate, a charge and a work order.", { where: "bl" })); await close(s);
    const p = await as("peter", "/approvals"); const c = p.locator(".approval", { hasText: "DR-2027-0019" }).first();
    if (!await c.waitFor({ timeout: 9000 }).then(() => true, () => false)) {      // a language model can skip a step: ask once more
      console.log("  … no charge yet, asking the damage agent again"); await s.bringToFront(); await agent(s, () => ask(s, "Propose the damage charge for DR-2027-0019."), () => last(s)); await close(s); await p.bringToFront(); await p.reload();
    }
    if (await seen(c, "the damage charge")) { const sum = (await c.locator(".to").first().innerText()).match(/[\d\s\u00a0\u202f]*\d\s*kr/)?.[0].trim(); if (!/2\s?850/.test(sum ?? "")) problem(`the agent proposed ${sum}, not 2 850 kr`);
      await say(p, "charge", "People decide", "Peter decides the charge", `The agent proposed ${sum ?? "a charge"}. Peter knows the customer and says 2 500.`, { target: c, where: "br" }); await id(c, "ap-edit").click(); await id(c, "ap-value").fill("2500"); await wait(700); await snap(p, "edited"); await id(c, "ap-approve").click(); await wait(1600); }
    await go(p, "/invoices/INV-2027-0318"); if (await seen(id(p, "issue"), "the invoice")) { await say(p, "invoice", "Invoice draft", "The lines are already there", "Rent, fuel and the 2 500 kr Peter decided. He issues it.", { where: "bl" }); await id(p, "issue").click(); await wait(1300); }
  }],
  ["Service, and the customer's costs", "Machines past their service hours, and what the customer sees.", async () => {
    const s = await as("sara", "/maintenance"); await seen(id(s, "due-NV-EX-0007"), "the service list"); await say(s, "service", "Maintenance", "Overdue machines stand out", "The same agent can plan the service in a free slot. Taking a machine out of service is up to people.", { target: id(s, "due-NV-EX-0007"), where: "br" });
    const a = await as("anna", "/invoices"); await say(a, "costs", "Anna, company admin", "Costs by project and cost centre", "The invoice Peter issued is here at once.", { where: "br" });
  }],
  ["One ID, all the way", "Who did what? For every agent, at every step.", async () => {
    const p = await as("peter", "/trail"); await seen(id(p, "trail-agent-booking-assistant"), "the ID trail"); await id(p, "trail-agent-booking-assistant").click(); await wait(900);
    await say(p, "trail", "Accountability", "One agent ID, all the way", "The ID that ThunderID gave the agent is in its token, at the gateway, in the audit log and in its traces.", { target: p.locator(".chain, .trail").first(), where: "br" });
    await id(p, "probe").click(); if (await seen(id(p, "verdict"), "the refusal", 60000)) { await p.waitForTimeout(900); await say(p, "probe", "It tries anyway", "403: only a person can do this", "The agent just tried to confirm a booking, with its real token. The backend refused, and logged it.", { target: id(p, "verdict"), where: "bl" }); }
    await amp.bringToFront(); await amp.goto(PROJECT.replace(/\/agents$/, "")); await settled(amp, "Booking assistant"); await say(amp, "amp-agents", "Choreo Labs Agent Manager", "Four agents, built from Git", "Agent Manager builds them, runs them, and puts guardrails and a budget in front of the language model.", { where: "br" });
    await amp.goto(`${PROJECT}/nordvik-booking-assistant/environment/default/observability/traces`); const row = amp.locator("tbody tr").filter({ hasText: /chat/i }).first();
    if (await seen(row, "a trace of the conversation", 45000)) { await settled(amp); await row.click(); await seen(amp.getByText(/invoke_agent/), "the trace"); await settled(amp); await seen(amp.getByText("agent-booking-assistant").last(), "the agent's ID in the trace"); await say(amp, "amp-trace", "Traces", "Every step of Erik's question", "Model calls, tool calls, time and tokens. The trace carries the agent's ID, and its number is the one in Nordvik's audit log.", { target: amp.getByText("agent-booking-assistant").last(), where: "bl" }); }
  }],
  ["Are the answers good? And the kill switch", "Every conversation can be scored, and every agent can be stopped.", async () => {
    const VIEW = `${PROJECT}/nordvik-booking-assistant/environment/default/evaluation/monitor/view/nordvik-booking-assistant-quality`;
    await amp.bringToFront(); if (scoring && !scoring.done) await Promise.race([scoring.end, amp.waitForTimeout(60000)]); if (scoring?.done && !scoring.ok) problem("the evaluation did not finish: see .state/evaluate.log");
    await amp.goto(VIEW); await settled(amp, "Evaluation Summary"); await wait(1200); if (await amp.getByText("No evaluation data").count()) problem("there are no scores yet: run infra/amp/setup.sh evaluate after a conversation");
    await say(amp, "amp-scores", "Evaluators", "Seven checks on every conversation", "<b>Five fixed rules</b>, two of them Nordvik's own: every amount must come from a tool, and an agent never says that something is decided. <b>Two LLM judges</b>: is it grounded in facts, and does it follow its instructions?", { where: "bl" });
    await amp.goto(`${PROJECT}/nordvik-booking-assistant/deployment`); await settled(amp, "Suspend"); const off = amp.getByRole("button", { name: "Suspend", exact: true }).first();
    // Shown and explained, never clicked
    if (await seen(off, "the Suspend switch")) await say(amp, "suspend", "Kill switch", "Suspend stops an agent at once", "If an agent misbehaves, one click here takes it offline. It answers nobody and calls no tool. <b>Nothing else stops:</b> the portal, the other agents and all bookings go on. Its settings and traces stay, and Resume brings it back. We leave it on today.", { target: off, where: "bl" });
  }]];

const start = context.pages()[0] ?? await context.newPage(); await win.place(start); await start.goto(PORTAL); await seen(id(start, "persona-erik"), "the portal");
try {
  await warmUp(); await start.bringToFront(); console.log("● Title card is up."); mark = startChapters(); t0 = Date.now(); mark("intro", "Introduction");
  await slide("opening", { kicker: "Nordvik Maskinuthyrning · Choreo Labs", title: "Four agents that do the legwork. People who decide.", body: "A machine rental company, from request to invoice.<span><b>ThunderID</b> for people and agents. <b>Choreo Labs Agent Manager</b> builds, runs and limits the agents. <b>Choreo Labs API Platform Gateway</b> guards every call. Written in <b>Ballerina</b>.</span><span><b>Nothing here is real:</b> companies, people and machines are made up.</span>", hold: Number(env.DEMO_START_HOLD ?? 15) * 1000 });
  for (const [i, [title, body, run]] of PARTS.entries()) { if (ONLY && !ONLY.includes(i + 1)) continue; mark("part", `Part ${i + 1}: ${title}`); console.log(`▶ ${clock((Date.now() - t0) / 1000)} Part ${i + 1}: ${title}`); await slide(`part-${i + 1}`, { kicker: `Part ${i + 1} of ${PARTS.length}`, title, body }); await run(); }
  mark("closing", "Closing"); await slide("closing", { kicker: "Nordvik Maskinuthyrning · a fictional company", title: "Agents propose. People decide.", body: "<b>The use case:</b> a machine rental company gets requests, quotes, transports and damage to handle every day. Four AI agents do the preparation, so its people can spend their time on customers and decisions.<span><b>For the customer:</b> say what the job is, and get the right machines and a clear price.</span><span><b>For the depot:</b> quotes, routes, damage reports and invoices are ready to check, not to write.</span><span><b>For the business:</b> every agent has its own identity, limits, scores and record, and one switch turns it off.</span><span>All of it ran in Kubernetes on one laptop, except the language model.</span><span><b>Thank you for watching!</b></span>", hold: Number(env.DEMO_HOLD ?? 5) * 1000 });
} catch (e) { problem(`stopped: ${e.stack?.split("\n").slice(0, 3).join(" ") ?? e}`); if (SHOTS) for (const [i, p] of context.pages().entries()) await p.screenshot({ path: `${SHOTS}/error-${i}.png`, timeout: 5000 }).catch(() => {}); }
const took = (Date.now() - t0) / 1000; await win.close(); console.log(`\nLength ${clock(took)}. YouTube chapters: ${LIST}`);
if (problems.length) { console.log(`${problems.length} problem(s):`); problems.forEach((p) => console.log(`  ✗ ${p}`)); process.exit(1); } console.log("✓ The whole demo went through without problems.");
