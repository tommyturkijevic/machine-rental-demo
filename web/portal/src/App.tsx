import { useEffect, useState } from "react";
import { SignedIn, SignedOut, useThunderID } from "@thunderid/react";
import { A, assistant, ask, can, forget, go, person, setLang, t, useData, useLang, useMe, usePath, setBasket, basket, RESOURCE, type R } from "./lib";
import { Btn, Icon, Load, Logo, Notes } from "./ui";
import { agentsFor, Assistant, forgetTalks } from "./agent";
import { Guide, guide, PERSONAS } from "./guide";
import { Worksite } from "./three/scenes";
import * as C from "./customer";
import * as S from "./staff";
import * as O from "./operations";
import * as M from "./manager";

const NAV: Record<string, [string, string, string][]> = {      // path, label, icon
  "customer-orderer": [["/catalog", "nav.catalog", "grid"], ["/bookings", "nav.mybookings", "list"], ["/quotes", "nav.quotes", "quote"]],
  "customer-admin": [["/catalog", "nav.catalog", "grid"], ["/bookings", "nav.mybookings", "list"], ["/quotes", "nav.quotes", "quote"], ["/invoices", "nav.invoices", "bill"], ["/company", "nav.company", "team"]],
  "counter-sales": [["/dashboard", "nav.dashboard", "gauge"], ["/requests", "nav.requests", "inbox"], ["/quotes", "nav.quotes", "quote"], ["/calendar", "nav.calendar", "cal"], ["/yard", "nav.yard", "yard"], ["/dispatch", "nav.dispatch", "truck"], ["/inspection", "nav.inspection", "scan"], ["/approvals", "nav.approvals", "stamp"]],
  "depot-driver": [["/today", "nav.today", "truck"]],
  "service-tech": [["/maintenance", "nav.maintenance", "wrench"], ["/inspection", "nav.inspection", "scan"], ["/damage", "nav.damage", "crack"], ["/calendar", "nav.calendar", "cal"], ["/yard", "nav.yard", "yard"]],
  "branch-manager": [["/approvals", "nav.approvals", "stamp"], ["/dashboard", "nav.dashboard", "gauge"], ["/accounts", "nav.accounts", "team"], ["/invoices", "nav.invoices", "bill"], ["/dispatch", "nav.dispatch", "truck"], ["/damage", "nav.damage", "crack"], ["/calendar", "nav.calendar", "cal"], ["/yard", "nav.yard", "yard"], ["/audit", "nav.audit", "book"], ["/trail", "nav.trail", "id"]],
  "rental-admin": [["/approvals", "nav.approvals", "stamp"], ["/dashboard", "nav.dashboard", "gauge"], ["/requests", "nav.requests", "inbox"], ["/quotes", "nav.quotes", "quote"], ["/calendar", "nav.calendar", "cal"], ["/yard", "nav.yard", "yard"], ["/dispatch", "nav.dispatch", "truck"], ["/inspection", "nav.inspection", "scan"], ["/damage", "nav.damage", "crack"], ["/maintenance", "nav.maintenance", "wrench"], ["/accounts", "nav.accounts", "team"], ["/invoices", "nav.invoices", "bill"], ["/audit", "nav.audit", "book"], ["/trail", "nav.trail", "id"]],
};
type Screen = (p: { id?: string }) => any;
const SCREENS: [RegExp, (staff: boolean) => Screen][] = [
  [/^\/catalog\/(.+)$/, () => C.Model], [/^\/catalog$/, () => C.Catalog], [/^\/request(?:\/(.+))?$/, () => C.Request], [/^\/(?:bookings|requests)\/(.+)$/, (s) => (s ? S.BookingDesk : C.Booking)], [/^\/bookings$/, (s) => (s ? S.Requests : C.Bookings)], [/^\/requests$/, () => S.Requests],
  [/^\/quotes\/(.+)$/, (s) => (s ? S.QuoteBuilder : C.Quote)], [/^\/quotes$/, () => C.Quotes], [/^\/invoices\/(.+)$/, () => M.Invoice], [/^\/invoices$/, () => M.Invoices], [/^\/company$/, () => C.Company], [/^\/dashboard$/, () => S.Dashboard], [/^\/calendar$/, () => S.Calendar], [/^\/yard(?:\/(.+))?$/, () => S.YardView],
  [/^\/dispatch$/, () => O.Dispatch], [/^\/today$/, () => O.Today], [/^\/inspection(?:\/(.+))?$/, () => O.Inspection], [/^\/damage\/(.+)$/, () => O.Damage], [/^\/damage$/, () => O.Damages], [/^\/maintenance$/, () => O.Maintenance], [/^\/approvals(?:\/(.+))?$/, () => M.Approvals], [/^\/accounts(?:\/(.+))?$/, () => M.Accounts], [/^\/audit$/, () => M.Audit], [/^\/trail$/, () => M.Trail],
];
export const LangSwitch = () => { const l = useLang(); return <div className="lang" role="group" aria-label={t("language")}>{(["en", "sv"] as const).map((x) => <button key={x} aria-pressed={l === x} lang={x} aria-label={x === "en" ? "English" : "Svenska"} onClick={() => setLang(x)}>{x.toUpperCase()}</button>)}</div>; };

function Landing() {
  useLang(); const { signIn } = useThunderID(), [next, setNext] = useState(sessionStorage.getItem("nordvik.next") ?? ""), start = (who?: string) => { if (who) sessionStorage.setItem("nordvik.next", who); void (signIn as any)({ resource: RESOURCE, ...(who ? { login_hint: who } : {}) }); };
  useEffect(() => { person.set(null); forget(); forgetTalks(); if (location.pathname !== "/" && !location.search.includes("code=")) sessionStorage.setItem("nordvik.goto", location.pathname + location.search); }, []);
  return <div className="landing"><a className="skip" href="#people">{t("skip")}</a><Worksite /><div className="landing-shade" /><header><Logo /><div><LangSwitch /><Btn kind="ghost" onClick={() => start()} data-testid="signin-top">{t("signin")}</Btn></div></header>
    <main><p className="eyebrow">{t("land.eyebrow")}</p><h1>{t("land.h1a")}<br />{t("land.h1b")}<br /><em>{t("land.h1c")}</em></h1><p className="lead">{t("land.lead")}</p><div className="row"><Btn kind="amber" icon="arrow" onClick={() => start()} data-testid="signin">{t("signin")}</Btn><Btn kind="ghost" icon="play" onClick={() => guide.set({ ...guide.get(), open: true })}>{t("guide.title")}</Btn></div></main>
    <section id="people" className="people" aria-label={t("land.people")}><h2>{t("land.people")}</h2><div>{PERSONAS.map((p) => <button key={p.user} className={next === p.user ? "next" : ""} onClick={() => { setNext(p.user); start(p.user); }} data-testid={"persona-" + p.user}><span className={"avatar " + p.tone}>{p.name.split(" ").map((x) => x[0]).join("")}</span><span><b>{p.name}</b><small>{t("role." + p.role)}<br />{p.org}</small><code>{p.user}</code></span></button>)}</div></section><footer>{t("land.fiction")}</footer></div>;
}

function Shell() {
  useLang(); const me = useMe(), path = usePath(), a = assistant.use(), b = basket.use(), { signOut } = useThunderID(), [menu, setMenu] = useState(false), nav = NAV[me.role] ?? [], staff = me.orgKind === "RENTAL", driver = me.role === "depot-driver", count = useData<R>(can("approval:decide") ? "/approvals/count" : null, 20000), dash = useData<R>(staff ? null : "/dashboard");
  const home = driver ? "/today" : nav[0]?.[0] ?? "/catalog"; useEffect(() => { if (path === "/" || path === "/callback") go(sessionStorage.getItem("nordvik.goto") ?? home, true); sessionStorage.removeItem("nordvik.goto"); setMenu(false); }, [path]);
  useEffect(() => { if (!basket.get().from) setBasket({ from: me.nextMonday, to: new Date(Date.parse(me.nextMonday) + 4 * 864e5).toISOString().slice(0, 10) }); }, [me]);
  const hit = SCREENS.map(([r, f]) => ({ m: path.match(r), f })).find((x) => x.m), View = hit?.f(staff), allowed = nav.some(([p]) => path.startsWith(p)) || /^\/(request|bookings|quotes|invoices|damage|approvals)\b/.test(path), agents = agentsFor(me.role, path);
  useEffect(() => { const k = Object.values(NAV).flat().find(([p]) => path.startsWith(p)); document.title = (k ? t(k[1]) + " · " : "") + "Nordvik"; document.getElementById("main")?.focus({ preventScroll: true }); }, [path]);
  const leave = () => { sessionStorage.removeItem("nordvik.next"); void signOut(); };
  return <div className={"shell " + (driver ? "driver " : "") + (a.open && agents.length ? "with-assistant" : "")}><a className="skip" href="#main">{t("skip")}</a>
    <header className="top">{!driver && <button className="icon-btn burger" onClick={() => setMenu(!menu)} aria-expanded={menu} aria-label={t("menu")}><Icon n="menu" /></button>}<A to={home} className="home" aria-label="Nordvik"><Logo /></A><span className="org"><b>{me.customer ?? me.depot ?? t("alldepots")}</b><small>{t("role." + me.role)}</small></span><div className="top-act"><LangSwitch />
      {!staff && b.lines.length > 0 && <Btn small kind="amber" icon="list" onClick={() => go("/request")} data-testid="basket">{t("basket", { n: b.lines.reduce((s, l) => s + l.quantity, 0) })}</Btn>}
      {!staff && !!dash.data?.requested && <A to="/bookings" className="bell" aria-label={t("myrequests", { n: dash.data.requested })}><Icon n="inbox" /><i>{dash.data.requested}</i></A>}
      {can("approval:decide") && <A to="/approvals" className="bell" aria-label={t("approvals.n", { n: count.data?.count ?? 0 })} data-testid="bell"><Icon n="bell" />{!!count.data?.count && <i>{count.data.count}</i>}</A>}
      {agents.length > 0 && <Btn small kind="glow" icon="spark" aria-pressed={a.open} onClick={() => ask({ open: !a.open, agent: undefined, about: undefined })} data-testid="assistant-toggle">{t("assistant")}</Btn>}
      <span className="who" data-testid="user"><span className={"avatar " + (PERSONAS.find((p) => p.name === me.name)?.tone ?? "")}>{me.name.split(" ").map((x: string) => x[0]).slice(0, 2).join("")}</span><span>{me.name}</span></span><button className="icon-btn" onClick={leave} aria-label={t("signout")} title={t("signout")} data-testid="signout"><Icon n="out" /></button></div></header>
    {!driver && <nav className={"side " + (menu ? "open" : "")} aria-label={t("menu")}>{nav.map(([p, l, i]) => <A key={p} to={p} aria-current={path.startsWith(p) || (p === "/requests" && path.startsWith("/bookings")) ? "page" : undefined}><Icon n={i} />{t(l)}{p === "/approvals" && !!count.data?.count && <i>{count.data.count}</i>}</A>)}<button className="guide-btn" onClick={() => guide.set({ ...guide.get(), open: true })} data-testid="guide"><Icon n="play" s={16} />{t("guide.title")}</button></nav>}
    <main id="main" tabIndex={-1} key={path}>{View && allowed ? <View id={hit?.m?.[1] ? decodeURIComponent(hit.m[1]) : undefined} /> : path === "/" || path === "/callback" ? null : <div className="empty bad"><span><Icon n="lock" s={28} /></span><p>{t("err.FORBIDDEN")}</p><A to={home} className="btn">{t("home")}</A></div>}</main><Assistant /></div>;
}
function Inside() { const { signOut } = useThunderID(), q = useData<R>("/me"), me = person.use(); useEffect(() => { if (q.data) person.set(q.data as R); }, [q.data]); useEffect(() => { const f = () => void signOut(); addEventListener("nordvik:signin", f); return () => removeEventListener("nordvik:signin", f); }, []); return me ? <Shell /> : <div className="boot"><Logo /><Load q={q} rows={3}>{() => null}</Load></div>; }
export function App() { useLang(); return <><SignedIn><Inside /></SignedIn><SignedOut><Landing /></SignedOut><Guide /><Notes /></>; }
