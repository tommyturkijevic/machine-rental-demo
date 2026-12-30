// The presenter's guide: who to sign in as, and what to show, act by act. It drives nothing by itself.
import { useThunderID } from "@thunderid/react";
import { go, person, store, t, useLang } from "./lib";
import { Btn, Icon } from "./ui";

export const PERSONAS = [
  { user: "erik", name: "Erik Sandberg", role: "customer-orderer", org: "Byggpartner Väst", tone: "teal" }, { user: "anna", name: "Anna Lindberg", role: "customer-admin", org: "Byggpartner Väst", tone: "teal" }, { user: "maria", name: "Maria Ek", role: "customer-admin", org: "Sjöbris Bygg", tone: "teal" },
  { user: "johan", name: "Johan Berg", role: "counter-sales", org: "Depot Göteborg", tone: "amber" }, { user: "karim", name: "Karim Haddad", role: "depot-driver", org: "Depot Göteborg", tone: "amber" }, { user: "sara", name: "Sara Nilsson", role: "service-tech", org: "Depot Göteborg", tone: "amber" }, { user: "peter", name: "Peter Åkesson", role: "branch-manager", org: "Depot Göteborg", tone: "amber" }, { user: "lena", name: "Lena Holm", role: "rental-admin", org: "Nordvik", tone: "amber" }];
const ACTS: [string, string][][] = [[["erik", "/catalog"], ["johan", "/dashboard"]], [["erik", "/catalog"]], [["johan", "/requests"], ["anna", "/quotes"]], [["johan", "/requests"], ["maria", "/catalog"], ["peter", "/approvals"]], [["peter", "/dispatch"], ["karim", "/today"]], [["sara", "/damage/DR-2027-0019"], ["peter", "/approvals"]], [["sara", "/maintenance"], ["anna", "/invoices"]], [["peter", "/trail"]]];
export const guide = store({ open: false, act: 0 });
export function Guide() {
  useLang(); const g = guide.use(), me = person.use(), { signOut } = useThunderID(); if (!g.open) return null; const now = me?.sub?.replace("nordvik-", "");
  const to = (who: string, path: string) => { if (who === now) return go(path); sessionStorage.setItem("nordvik.next", who); sessionStorage.setItem("nordvik.goto", path); if (me) void signOut(); else guide.set({ ...g, open: false }); };
  return <aside className="guide" aria-label={t("guide.title")} data-testid="guide-panel"><header><b>{t("guide.title")}</b><button className="icon-btn" onClick={() => guide.set({ ...g, open: false })} aria-label={t("close")}><Icon n="x" /></button></header><ol>{ACTS.map((who, i) => <li key={i} className={g.act === i ? "on" : ""}><button onClick={() => guide.set({ ...g, act: i })} aria-expanded={g.act === i}><i>{i + 1}</i>{t(`act.${i + 1}`)}</button>{g.act === i && <div><p>{t(`act.${i + 1}.do`)}</p><p className="shows"><b>{t("guide.shows")}</b> {t(`act.${i + 1}.shows`)}</p><div className="row">{who.map(([u, p]) => { const x = PERSONAS.find((q) => q.user === u)!; return <Btn key={u} small kind={u === now ? "primary" : ""} icon={u === now ? "arrow" : "out"} onClick={() => to(u, p)}>{u === now ? t("guide.here") : t("guide.as", { name: x.name.split(" ")[0] })}</Btn>; })}</div></div>}</li>)}</ol></aside>;
}
