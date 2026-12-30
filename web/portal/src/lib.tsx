// Shared plumbing: language, formats, routes, data and messages.
import { useCallback, useEffect, useMemo, useRef, useState, useSyncExternalStore, type ReactNode, type MouseEvent } from "react";
import { useThunderID } from "@thunderid/react";
import en from "./lang/en.json";
import sv from "./lang/sv.json";

export const RESOURCE = "http://api.nordvik.localhost/rental";      // audience of the access token (RFC 8707)
export type R = Record<string, any>;
export type Lang = "en" | "sv";
export function store<T>(initial: T) { let v = initial; const l = new Set<() => void>(); return { get: () => v, set: (n: T) => { v = n; l.forEach((f) => f()); }, use: () => useSyncExternalStore((f) => { l.add(f); return () => { l.delete(f); }; }, () => v) }; }

// ── Language ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
const TEXT: Record<Lang, Record<string, string>> = { en, sv };
const language = store<Lang>((localStorage.getItem("nordvik.lang") as Lang) || "en");
document.documentElement.lang = language.get();
export const setLang = (l: Lang) => { localStorage.setItem("nordvik.lang", l); document.documentElement.lang = l; language.set(l); };
export const useLang = () => language.use();
export const lang = () => language.get();
export const has = (k: string) => k in en;
export function t(k: string, v: R = {}) { if (v.n === 1 && k + ".1" in en) k += ".1"; return (TEXT[language.get()][k] ?? (en as Record<string, string>)[k] ?? k).replace(/\{(\w+)\}/g, (_, n) => String(v[n] ?? "")); }
export const two = (o: R | undefined | null, k = "") => (k ? o?.[k + (lang() === "sv" ? "Sv" : "En")] : o?.[lang()]) ?? "";

// ── Formats: Swedish time, spaces between thousands ───────────────────────────────────────────────────────────────────────
const TZ = "Europe/Stockholm", loc = () => (lang() === "sv" ? "sv-SE" : "en-GB");
export const num = (n: any, d = 0) => Number(n ?? 0).toLocaleString("sv-SE", { minimumFractionDigits: 0, maximumFractionDigits: d }).replace(/\u00a0/g, "\u202f").replace(",", lang() === "sv" ? "," : ".");
export const kr = (n: any) => num(n) + "\u00a0kr";
export const day = (s: any, year = false) => s ? new Date(String(s).length === 10 ? s + "T12:00:00" : s).toLocaleDateString(loc(), { weekday: "short", day: "numeric", month: "short", ...(year ? { year: "numeric" } : {}), timeZone: TZ }).replace(",", "") : "–";
export const time = (s: any) => new Date(s).toLocaleTimeString("sv-SE", { hour: "2-digit", minute: "2-digit", timeZone: TZ });
export const stamp = (s: any) => s ? `${day(s)} ${time(s)}` : "–";
export const iso = (s: any) => new Date(s).toLocaleDateString("sv-SE", { timeZone: TZ });
export const addDays = (d: string, n: number) => { const x = new Date(d + "T12:00:00Z"); x.setUTCDate(x.getUTCDate() + n); return x.toISOString().slice(0, 10); };
export const span = (a: any, b: any) => `${day(a)} – ${day(b)}`;

// ── Routes ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
const place = store(location.pathname + location.search);
addEventListener("popstate", () => place.set(location.pathname + location.search));
export const go = (to: string, replace = false) => { if (to === location.pathname + location.search) return; const move = () => { history[replace ? "replaceState" : "pushState"](null, "", to); place.set(location.pathname + location.search); scrollTo(0, 0); }; const d = document as any; if (d.startViewTransition && !matchMedia("(prefers-reduced-motion: reduce)").matches) { const v = d.startViewTransition(move); v.finished?.catch(() => {}); v.ready?.catch(() => {}); } else move(); };
export const usePath = () => place.use().split("?")[0];
export const useQuery = (k: string) => new URLSearchParams(place.use().split("?")[1] ?? "").get(k) ?? "";
export function A({ to, children, ...rest }: { to: string; children: ReactNode; [k: string]: any }) { return <a href={to} onClick={(e: MouseEvent) => { if (e.metaKey || e.ctrlKey || e.shiftKey) return; e.preventDefault(); rest.onGo?.(); go(to); }} {...{ ...rest, onGo: undefined }}>{children}</a>; }

// ── Data ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────
export class ApiError extends Error { constructor(public status: number, public code: string, message: string, public data: R = {}) { super(message); } }
export const say = (e: any) => (e instanceof ApiError && has("err." + e.code) ? t("err." + e.code) : e?.message || t("err.generic"));
const version = store(0); export const refresh = () => version.set(version.get() + 1);
const cache = new Map<string, any>(); export const forget = () => cache.clear();
export function useApi() {
  const { getAccessToken } = useThunderID(); const g = useRef(getAccessToken); g.current = getAccessToken;
  return useMemo(() => {
    const raw = async (method: string, path: string, body?: any) => {
      const token = await g.current(); let r: Response; try { r = await fetch("/rental/v1" + path, { method, headers: { Authorization: "Bearer " + token, ...(body === undefined ? {} : { "Content-Type": "application/json" }) }, body: body === undefined ? undefined : JSON.stringify(body) }); } catch { throw new ApiError(0, "OFFLINE", t("err.OFFLINE")); }
      if (r.ok) return r; const j = await r.json().catch(() => ({})); if (r.status === 401) dispatchEvent(new Event("nordvik:signin")); throw new ApiError(r.status, j.code ?? (r.status >= 502 ? "OFFLINE" : "generic"), j.message ?? t("err.generic"), j);
    };
    return { get: async (p: string) => (await raw("GET", p)).json(), send: async (m: string, p: string, b: any = {}) => { const r = await raw(m, p, b); const j = await r.json().catch(() => ({})); refresh(); return { ...(Array.isArray(j) ? { rows: j } : j), httpStatus: r.status } as R; }, estimate: async (b: any): Promise<R> => (await raw("POST", "/price-estimate", b)).json(), blob: async (p: string) => (await raw("GET", p)).blob() };
  }, []);
}
export function useData<T = any>(path: string | null, every = 0) {
  const api = useApi(), v = version.use(); const [s, set] = useState<{ path: string | null; data?: T; error?: any }>({ path, data: path ? cache.get(path) : undefined });
  const load = useCallback(() => { if (!path) return; let live = true; api.get(path).then((d) => { cache.set(path, d); if (live) set({ path, data: d }); }, (e) => live && set((o) => ({ path, data: o.path === path ? o.data : undefined, error: e }))); return () => { live = false; }; }, [api, path]);
  useEffect(load, [load, v]); useEffect(() => { if (!every) return; const i = setInterval(() => document.visibilityState === "visible" && load(), every); return () => clearInterval(i); }, [load, every]);
  const data = s.path === path ? s.data : path ? cache.get(path) : undefined; return { data: data as T | undefined, error: s.path === path ? s.error : undefined, loading: !!path && data === undefined && !(s.path === path && s.error), reload: load };
}
export function usePhoto(id?: string) { const api = useApi(); const [u, set] = useState<string>(); useEffect(() => { if (!id) return; let url = "", live = true; api.blob("/photos/" + id).then((b) => { url = URL.createObjectURL(b); if (live) set(url); }, () => live && set("")); return () => { live = false; if (url) URL.revokeObjectURL(url); }; }, [api, id]); return u; }

// ── Messages ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
export type Note = { id: number; text: string; kind: "ok" | "bad" | "wait" }; const notes = store<Note[]>([]); export const useNotes = () => notes.use();
export const drop = (id: number) => notes.set(notes.get().filter((n) => n.id !== id));
export const toast = (text: string, kind: Note["kind"] = "ok") => { const id = Date.now() + Math.random(); notes.set([...notes.get().slice(-2), { id, text, kind }]); setTimeout(() => drop(id), kind === "bad" ? 9000 : 6000); };
/** Run one action: shows progress on the button, and the outcome as a message. */
export function useAct() { const [busy, set] = useState(""); const act = async (name: string, f: () => Promise<any>, done?: string | ((r: any) => string | void)) => { if (busy) return; set(name); try { const r = await f(); const m = typeof done === "function" ? done(r) : done; if (m) toast(m, r?.httpStatus === 202 ? "wait" : "ok"); return r; } catch (e) { toast(say(e), "bad"); refresh(); } finally { set(""); } }; return { busy, act }; }

// ── The signed-in person, the request basket, the assistant panel ─────────────────────────────────────────────────────────
export const person = store<R | null>(null); export const useMe = () => person.use() as R; export const can = (scope: string) => (person.get()?.scopes ?? []).includes(scope);
export type Basket = { from: string; to: string; lines: { modelId: string; quantity: number }[] }; const saved = sessionStorage.getItem("nordvik.basket"); export const basket = store<Basket>(saved ? JSON.parse(saved) : { from: "", to: "", lines: [] });
export const setBasket = (b: Partial<Basket>) => { const n = { ...basket.get(), ...b }; sessionStorage.setItem("nordvik.basket", JSON.stringify(n)); basket.set(n); };
export type Ask = { open: boolean; agent?: string; about?: string; prompt?: string; n: number }; export const assistant = store<Ask>({ open: false, n: 0 });
export const ask = (a: Partial<Ask>) => assistant.set({ ...assistant.get(), prompt: undefined, ...a, open: a.open ?? true, n: assistant.get().n + 1 });
/** The object the current screen is about, so that the assistant knows what "this booking" means. */
export const about = store<string>(""); export const useAbout = (id?: string) => useEffect(() => { about.set(id ?? ""); return () => about.set(""); }, [id]);
