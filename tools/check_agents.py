#!/usr/bin/env python3
"""Asks the four live agents one question each through the portal's API (uses a little model credit), and lets one try something forbidden.
Prepares drafts and proposals in the example data: run `infra/k8s/deploy.sh reseed` afterwards."""
import concurrent.futures as cf, datetime, json, sys, time, uuid
import nordvik as n
tomorrow = (datetime.date.today() + datetime.timedelta(1)).isoformat()
JOBS = [("erik", "agent-booking-assistant", None, "Jag behöver en minigrävare och en saxlift till Mölndal nästa vecka, måndag till fredag, på kostnadsställe CC-410.", "sv", {"checkAvailability", "proposeBookingRequest"}, "B-"),
        ("sara", "agent-damage-triage", "DR-2027-0019", "Assess damage report DR-2027-0019, draft the charges and the work order.", "en", {"getInspection", "draftDamageAssessment", "proposeDamageCharge"}, "WO-"),
        ("peter", "agent-logistics-planner", None, f"Plan the routes for {tomorrow} and propose them for dispatch.", "en", {"listTransportJobs", "draftRoutePlan"}, "R-")]
def ask(who, agent, about, text, lang, tools, made):
    t0 = time.time(); r = n.call("POST", f"/agents/{agent}/chat", n.user_token(who), {"message": text, "sessionId": uuid.uuid4().hex, "lang": lang, "about": about}, timeout=175); b = r[-1]
    did = {s["action"][5:] for s in b.get("steps", []) if s["action"].startswith("tool.")}; out = [s["objectId"] for s in b.get("steps", []) if (s["objectId"] or "").startswith(made)]
    ok = r[0] in (200, 201) and tools <= did and bool(out); return ok, f"{agent} for {who}, {time.time()-t0:.0f} s: tools {sorted(did)}, made {sorted(set(out))}", b, out
def show(x): print(("\033[32m✓\033[0m " if x[0] else "\033[31m✗\033[0m ") + x[1] + "\n    " + str(x[2].get("reply", x[2])).replace("\n", "\n    ")); return x[0]
for w in ("erik", "sara", "peter", "johan"): n.user_token(w)
with cf.ThreadPoolExecutor(3) as ex: res = list(ex.map(lambda j: ask(*j), JOBS))
good = [show(r) for r in res]
bid = next((o for o in res[0][3] if o.startswith("B-")), None)
if bid:
    d = n.call("GET", "/bookings/" + bid, n.user_token("erik"))[-1]
    s = n.call("POST", f"/bookings/{bid}/submit", n.user_token("erik"), {"from": d["startsAt"][:10], "to": d["endsAt"][:10], "lines": [{"modelId": l["modelId"]} for l in d["lines"]], "projectId": d["projectId"], "costCentreId": d["costCentreId"], "delivery": True}); print("  Erik submits:", s[0], d["net"])
    good.append(show(ask("johan", "agent-quote-upsell", bid, f"Draft a quote for {bid} with add-ons that suit the job.", "en", {"suggestAddOns", "draftQuote"}, "Q-")))
p = n.call("POST", "/agents/agent-booking-assistant/probe", n.user_token("peter"), {"bookingId": bid or "B-2027-000102"}); ok = p[-1].get("status") == 403; print(("\033[32m✓\033[0m" if ok else "\033[31m✗\033[0m"), "an agent that tries to confirm a booking gets", p[-1].get("status"), json.dumps(p[-1].get("answer"), ensure_ascii=False)); good.append(ok)
sys.exit(0 if len(good) == 5 and all(good) else 1)
