// The assistant panel. It shows what the agent did from the audit log, next to what the agent says.
import { useEffect, useRef, useState, type ReactNode } from "react";
import { about as subject, ApiError, assistant, go, lang, refresh, say, t, useApi, useLang, useMe, usePath, type R } from "./lib";
import { AgentTag, Btn, Chip, Icon, target } from "./ui";

export const agentsFor = (role: string, path: string): string[] => role.startsWith("customer") ? ["agent-booking-assistant"] : role === "service-tech" ? ["agent-damage-triage"] : role === "depot-driver" ? [] : path.startsWith("/dispatch") ? ["agent-logistics-planner", "agent-quote-upsell"] : role === "counter-sales" ? ["agent-quote-upsell", "agent-logistics-planner"] : /damage|maintenance|yard|inspection/.test(path) ? ["agent-damage-triage", "agent-quote-upsell", "agent-logistics-planner"] : ["agent-quote-upsell", "agent-damage-triage", "agent-logistics-planner"];
type Msg = { who: "me" | "agent"; text: string; steps?: R[]; trace?: string; failed?: boolean; blocked?: boolean };
const rich = (s: string): ReactNode => s.split(/\n+/).filter(Boolean).map((l, i) => { const li = /^\s*[-*•]\s+/.test(l), b = l.replace(/^\s*[-*•]\s+/, "").split(/\*\*(.+?)\*\*/g).map((x, k) => (k % 2 ? <b key={k}>{x}</b> : x)); return li ? <p key={i} className="li">{b}</p> : <p key={i}>{b}</p>; });
const talks = new Map<string, { session: string; msgs: Msg[] }>();
const talk = (id: string) => { let x = talks.get(id); if (!x) talks.set(id, (x = { session: crypto.randomUUID?.() ?? String(Math.random()).slice(2), msgs: [] })); return x; };
export const forgetTalks = () => talks.clear();

export function Assistant() {
  useLang(); const a = assistant.use(), me = useMe(), path = usePath(), about = subject.use(), list = agentsFor(me.role, path), id = a.agent && list.includes(a.agent) ? a.agent : list[0], api = useApi(), [text, setText] = useState(""), [, draw] = useState(0), [waiting, wait] = useState<{ id: string; since: number } | null>(null), end = useRef<HTMLDivElement>(null), asked = useRef(0);
  const c = id ? talk(id) : { session: "", msgs: [] as Msg[] };
  const send = async (s: string, on = a.about ?? about) => { const m = s.trim(); if (!m || waiting || !id) return; setText(""); c.msgs.push({ who: "me", text: m }); wait({ id, since: Date.now() }); try { const r = await api.send("POST", `/agents/${id}/chat`, { message: m, sessionId: c.session, lang: lang(), about: on || null }); c.msgs.push({ who: "agent", text: r.reply, steps: r.steps, trace: r.traceId, blocked: r.blocked }); refresh(); } catch (e) { c.msgs.push({ who: "agent", text: say(e), failed: true, blocked: e instanceof ApiError && e.code === "AGENT_REFUSED" }); } finally { wait(null); } };
  useEffect(() => { if (a.prompt && a.n !== asked.current) { asked.current = a.n; void send(a.prompt, a.about); } }, [a.n]);
  useEffect(() => { end.current?.scrollIntoView({ block: "end", behavior: "smooth" }); }, [c.msgs.length, waiting]);
  useEffect(() => { if (!waiting) return; const i = setInterval(() => draw((n) => n + 1), 700); return () => clearInterval(i); }, [waiting]);
  if (!a.open || !id) return null; const seconds = waiting ? (Date.now() - waiting.since) / 1000 : 0;
  return <aside className="assistant" aria-label={t("as.title")} data-testid="assistant">
    <header><span className="orb" data-live={waiting ? "" : undefined}><Icon n="spark" s={18} /></span><div><b>{t("agent." + id)}</b><code>{id}</code></div><button className="icon-btn" onClick={() => assistant.set({ ...a, open: false })} aria-label={t("as.close")}><Icon n="x" /></button></header>
    {list.length > 1 && <div className="tabs tight" role="group" aria-label={t("as.which")}>{list.map((x) => <button key={x} aria-pressed={x === id} onClick={() => assistant.set({ ...a, agent: x, prompt: undefined })}>{t("agentshort." + x)}</button>)}</div>}
    <div className="talk" role="log" aria-live="polite" tabIndex={0} aria-label={t("as.title")}>
      <div className="msg agent"><p>{t("hello." + id)}</p></div>
      {c.msgs.map((m, i) => <div key={i} className={`msg ${m.who} ${m.failed ? "failed" : ""}`} data-testid={"msg-" + m.who}>{m.who === "agent" ? rich(m.text) : <p>{m.text}</p>}{m.blocked && <Chip tone="bad">{t("as.blocked")}</Chip>}{!!m.steps?.length && <Steps steps={m.steps} trace={m.trace!} />}</div>)}
      {waiting && <div className="msg agent thinking"><span className="dots"><i /><i /><i /></span>{t(seconds < 4 ? "as.t1" : seconds < 12 ? "as.t2" : "as.t3")}</div>}<div ref={end} /></div>
    <div className="suggest">{(t("try." + id)).split("|").map((s) => <button key={s} disabled={!!waiting} onClick={() => void send(s)}>{s}</button>)}</div>
    <form onSubmit={(e) => { e.preventDefault(); void send(text); }}>{(a.about || about) && <small className="ctx"><Icon n="pin" s={13} />{t("as.about", { id: a.about || about })}</small>}<div><textarea rows={2} value={text} onChange={(e) => setText(e.target.value)} onKeyDown={(e) => { if (e.key === "Enter" && !e.shiftKey) { e.preventDefault(); void send(text); } }} aria-label={t("as.ask")} placeholder={t("as.ask")} data-testid="ask" /><Btn kind="primary" icon="send" type="submit" disabled={!text.trim() || !!waiting} aria-label={t("as.send")} data-testid="send" /></div></form><p className="fine">{t("as.fine")}</p>
  </aside>;
}
function Steps({ steps, trace }: { steps: R[]; trace: string }) {
  const made = [...new Map(steps.flatMap((s) => String(s.objectId ?? "").split(",").map((o): R => ({ ...s, objectId: o }))).filter((s) => s.outcome !== "DENIED" && s.objectId && !s.action.startsWith("tool.") && /^(B|Q|DR|R|AP|WO|INV)-/.test(s.objectId)).map((s) => [s.objectId, s])).values()], tools = steps.filter((s) => s.action.startsWith("tool."));
  return <div className="steps">{made.map((s) => { const draft = /^B-/.test(s.objectId) && s.action === "booking.request"; return <button key={s.objectId} className={"made " + (draft ? "big" : "")} onClick={() => go(draft ? "/request/" + s.objectId : target(s.objectType, s.objectId))} data-testid={"made-" + s.objectId.split("-")[0]}><Icon n={/^AP-/.test(s.objectId) ? "stamp" : "quote"} s={17} /><span><b>{draft ? t("as.review") : s.objectId}</b><small>{draft ? s.objectId : t("made." + s.objectId.split("-")[0])}</small></span><Icon n="arrow" s={16} /></button>; })}
    {tools.length > 0 && <details><summary>{t("as.did", { n: tools.length })}</summary><ol>{tools.map((s, i) => <li key={i} className={s.outcome === "DENIED" ? "denied" : ""}><code>{s.action.slice(5)}</code>{s.objectId && <span>{s.objectId}</span>}<Chip s={s.outcome} /></li>)}</ol><button className="link" onClick={() => go("/trail?trace=" + trace)}>{t("as.trace")} <code>{trace.slice(0, 12)}…</code></button></details>}</div>;
}
