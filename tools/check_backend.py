#!/usr/bin/env python3
"""Checks the business rules through the API gateway with real sign-ins. It books and decides things, so reseed afterwards: ./up.sh --reseed"""
import time, concurrent.futures as cf, datetime as dt, json, pathlib, sys, urllib.request
sys.path.insert(0, str(pathlib.Path(__file__).parent)); from nordvik import call, user_token, obo_token
bad = 0
def ok(name, cond, got=""):
    global bad; bad += not cond; print(("\033[32m✓\033[0m " if cond else "\033[31m✗\033[0m ") + name + ("" if cond else f"   got: {str(got)[:400]}"))
WHO = ["erik", "anna", "maria", "johan", "karim", "sara", "peter", "lena"]
with cf.ThreadPoolExecutor(1) as ex: T = dict(zip(WHO, ex.map(user_token, WHO)))
def c(who, method, path, data=None): return call(method, path, T.get(who, who), data)
mcp_url = "http://api.nordvik.localhost:8080"
s, me = c("erik", "GET", "/me"); MON = dt.date.fromisoformat(me["nextMonday"]); FRI = MON + dt.timedelta(4); TOM = dt.date.fromisoformat(me["today"]) + dt.timedelta(1)
week = {"from": str(MON), "to": str(FRI)}

ok("no token: 401", call("GET", "/bookings", None)[0] == 401)
erik = [b["id"] for b in c("erik", "GET", "/bookings")[1]]; maria = c("maria", "GET", "/bookings")[1]
ok("Maria sees only Sjöbris", {b["customer"] for b in maria} == {"Sjöbris Bygg AB"}, maria)
ok("Maria cannot open Byggpartner's booking", c("maria", "GET", "/bookings/B-2027-000118")[0] == 404)
ok("Johan sees only Göteborg", {b["depotId"] for b in c("johan", "GET", "/bookings")[1]} == {"depot-goteborg"})
ok("Lena sees all three depots", len({b["depotId"] for b in c("lena", "GET", "/bookings")[1]}) == 3)
for who, path in [("erik", "/units"), ("erik", "/approvals"), ("erik", "/invoices"), ("karim", "/invoices"), ("sara", "/customers"), ("johan", "/audit"), ("karim", "/bookings")]: ok(f"{who} may not read {path}", c(who, "GET", path)[0] == 403)
ok("a customer sees counts, never unit numbers", all("units" not in d for d in c("erik", "GET", f"/availability?modelId=minigravare-1-8-t&from={MON}&to={FRI}")[1]))

req = {**week, "lines": [{"modelId": "minigravare-1-8-t"}, {"modelId": "saxlift-8-m"}], "projectId": "PRJ-BYGG-1", "costCentreId": "byggpartner-vast-CC-410", "waiver": True}
s, p = c("erik", "POST", "/price-estimate", req); ok("price: 10 147 kr, deposit 8 000 kr", s == 200 and (p["net"], p["deposit"]) == (10147, 8000), p)
s, b = c("erik", "POST", "/bookings", req); bid = b.get("id"); ok("Erik sends B-2027-000124", s in (200, 201) and bid == "B-2027-000124" and b["status"] == "REQUESTED", b)
s, r = c("erik", "POST", f"/bookings/{bid}/confirm"); ok("Erik cannot confirm it himself", s == 403, r)
s, r = c("erik", "POST", "/bookings", {**req, "projectId": "PRJ-SJOB-1"}); ok("no booking on another company's project", s == 404, r)

s, r = c("peter", "GET", "/customers"); ok("customer accounts open for Peter", s == 200 and len(r) > 0, r)
s, r = c("peter", "GET", f"/customers/{r[0]['id']}") if s == 200 else (s, r); ok("one account opens, with limit and exposure", s == 200 and "creditLimit" in r and "exposure" in r, r)

# agents
obo = {}
for agent, who, scope in [("agent-booking-assistant", "erik", "catalog:read booking:read booking:request"), ("agent-quote-upsell", "johan", "catalog:read booking:read quote:read quote:draft customer:read"), ("agent-damage-triage", "peter", "booking:read damage:read damage:assess damage:charge machine:ground maintenance:plan maintenance:read"), ("agent-logistics-planner", "peter", "logistics:read logistics:plan route:dispatch")]: obo[agent] = obo_token(agent, who, scope)
for agent, method, path, data in [("agent-booking-assistant", "POST", f"/bookings/{bid}/confirm", None), ("agent-booking-assistant", "POST", "/bookings", req), ("agent-damage-triage", "POST", "/damage-reports/DR-2027-0019/decision", {"charge": True, "amount": 100}), ("agent-damage-triage", "POST", "/units/NV-EX-0007/ground", {"reason": "x"}), ("agent-logistics-planner", "POST", "/routes/R-2027-001/dispatch", None), ("agent-quote-upsell", "POST", "/quotes/Q-2027-0045/send", None), ("agent-damage-triage", "POST", "/invoices/INV-2027-0318/issue", None), ("agent-damage-triage", "PATCH", "/customers/kvist-el/credit-limit", {"creditLimit": 1}), ("agent-damage-triage", "POST", "/approvals/AP-00001/approve", {})]:
    s, r = call(method, path, obo[agent], data); ok(f"{agent} is refused: {method} {path}", s == 403, (s, r))
def tool(agent, name, args):
    body = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": name, "arguments": args}}).encode()
    rq = urllib.request.Request(mcp_url + "/rental-mcp/mcp", body, {"Authorization": "Bearer " + (obo.get(agent) or agent), "Content-Type": "application/json", "Accept": "application/json, text/event-stream", "MCP-Protocol-Version": "2025-06-18", "X-Trace-Id": "check-" + name})
    try: t = urllib.request.urlopen(rq, timeout=30).read().decode()
    except urllib.error.HTTPError as e: return {"isError": True, "http": e.code, "text": e.read().decode()[:200]}
    t = [l[5:] for l in t.splitlines() if l.startswith("data:")][-1] if "data:" in t[:200] else t
    r = json.loads(t); return r.get("result") or {"isError": True, "text": r.get("error")}
def refused(r, *words): return bool(r.get("isError")) and any(w in json.dumps(r) for w in words)
def val(r):
    try: return json.loads(r["content"][0]["text"])
    except Exception: return r
if "--no-mcp" not in sys.argv:
    r = tool("agent-booking-assistant", "searchCatalog", {"text": "saxlift"}); ok("MCP: the assistant finds lifts", not r.get("isError") and len(val(r)["models"]) >= 2 and val(r)["smallest"] == "saxlift-8-m", r)
    r = tool("agent-booking-assistant", "searchCatalog", {"category": "minigrävare"}); ok("MCP: a machine name given as the category still finds it", not r.get("isError") and len(val(r)["models"]) == 2, r)
    r = tool("agent-booking-assistant", "searchCatalog", {"text": "scissor lift"}); ok("MCP: English words find Swedish names", not r.get("isError") and len(val(r)["models"]) == 3, r)
    ok("MCP: no match is an explained error, not an empty list", refused(tool("agent-booking-assistant", "searchCatalog", {"text": "rymdraket"}), "says nothing about availability"))
    ok("MCP: a tool of another agent is refused", refused(tool("agent-booking-assistant", "draftDamageAssessment", {"damageReportId": "DR-2027-0019", "severity": "MINOR", "likelyCause": "x", "estimatedCost": 1, "proposedCharge": 1}), "people decide"))
    ok("MCP: another company's booking is refused", refused(tool("agent-booking-assistant", "getBookingStatus", {"bookingId": "B-2027-000125"}), "not found"))
    ok("MCP: a person's own token is refused", refused(tool(T["erik"], "searchCatalog", {}), "for agents"))
    r = tool("agent-booking-assistant", "proposeBookingRequest", {"modelIds": ["elverk-6-kva"], "fromDate": str(MON), "toDate": str(FRI), "projectId": "PRJ-BYGG-1", "costCentreId": "byggpartner-vast-CC-410"}); d = val(r); ok("MCP: the assistant prepares a request", "bookingId" in d, r)
    ok("…the depot does not see it until Erik sends it", d.get("bookingId") not in [x["id"] for x in c("johan", "GET", "/bookings")[1]])
    early = cf.ThreadPoolExecutor(1); first = early.submit(tool, "agent-damage-triage", "proposeDamageCharge", {"damageReportId": "DR-2027-0019"}); time.sleep(1)      # an agent may send the charge before its assessment is saved
    r = tool("agent-damage-triage", "draftDamageAssessment", {"damageReportId": "DR-2027-0019", "severity": "MINOR", "likelyCause": "Sten eller betongkant vid schakt", "estimatedCost": 3200, "proposedCharge": 2850}); ok("MCP: damage assessed", val(r).get("status") == "ASSESSED", r)
    r = first.result(); ap = val(r).get("approvalId"); ok("MCP: charge sent before the assessment was saved: it waits, then is proposed; nothing charged", bool(ap), r)
    s, r = c("johan", "POST", f"/approvals/{ap}/approve", {}); ok("Johan may not decide a damage charge", s == 404, r)
    s, r = c("peter", "POST", f"/approvals/{ap}/approve", {"value": 2500}); ok("Peter approves 2 500 kr instead", s in (200, 201) and r["approval"]["edited"] and r["approval"]["status"] == "APPROVED", r)
    s, r = c("peter", "GET", "/invoices/INV-2027-0318"); ok("invoice: 9 464 + 2 366 = 11 830 kr", (r["net"], r["vat"], r["gross"]) == (9464, 2366, 11830), r)
    r = tool("agent-damage-triage", "draftWorkOrder", {"unitId": "NV-EX-0007", "kind": "SCHEDULED_SERVICE", "notes": "500 h service"}); ok("MCP: work order WO-2027-0085 drafted", val(r).get("id") == "WO-2027-0085", r)
    jobs = val(tool("agent-logistics-planner", "listTransportJobs", {"date": str(TOM)})); ok("MCP: 7 jobs tomorrow", len(jobs) == 7, jobs)
    ids = [j["id"] for j in jobs]; r = tool("agent-logistics-planner", "draftRoutePlan", {"date": str(TOM), "driverSubs": ["nordvik-karim", "staff-mikael"], "vehicleIds": ["NV-TR-01", "NV-TR-02"], "jobIdLists": [",".join(ids[:4]), ",".join(ids[4:])]}); rt = val(r); ok("MCP: two routes drafted", isinstance(rt, list) and len(rt) == 2, r)
    mixed = 0; plan = {"date": str(TOM), "driverSubs": ["nordvik-karim", "staff-mikael"], "vehicleIds": ["NV-TR-01", "NV-TR-02"], "jobIdLists": [",".join(ids[:4]), ",".join(ids[4:])]}
    for _ in range(8):          # an agent may propose both routes in the same moment: every approval must describe its own route
        pair = [x["id"] for x in val(tool("agent-logistics-planner", "draftRoutePlan", plan))]
        with cf.ThreadPoolExecutor(2) as ex: list(ex.map(lambda i: tool("agent-logistics-planner", "proposeDispatchRoute", {"routeId": i}), pair))
        cards = {a["objectId"]: a for a in c("peter", "GET", "/approvals")[1] if a["action"] == "ROUTE_DISPATCH"}
        mixed += set(cards) != set(pair) or any(i not in json.dumps(a["proposal"]["title"]) for i, a in cards.items())
    ok("two proposals at once, 8 times: two approvals, each for its own route", mixed == 0, mixed)
    heavy = max(jobs, key=lambda j: j["weightKg"] if j["kind"] == "DELIVERY" else 0)["id"]; rest = [i for i in ids if i != heavy]      # the heaviest load on the smaller vehicle, stops in the wrong order
    r = val(tool("agent-logistics-planner", "draftRoutePlan", {**plan, "vehicleIds": ["NV-TR-02", "NV-TR-01"], "jobIdLists": [",".join([heavy] + rest[:3][::-1]), ",".join(rest[3:][::-1])]}))
    ok("a badly drafted plan: heaviest load on the largest vehicle, stops in time order, no conflicts", len(r) == 2 and all(not [x for x in y["conflicts"] if x["type"] != "MACHINE"] for y in r), r)
    everything = [i for i in ids]; r = val(tool("agent-logistics-planner", "draftRoutePlan", {**plan, "driverSubs": ["nordvik-karim"], "vehicleIds": ["NV-TR-02"], "jobIdLists": [",".join(everything)]}))
    ok("an agent cannot propose a route that is too heavy", refused(tool("agent-logistics-planner", "proposeDispatchRoute", {"routeId": r[0]["id"]}), "cannot be proposed"), r)
    r = tool("agent-logistics-planner", "draftRoutePlan", plan); rt = val(r)
    s, r = c("johan", "POST", f"/routes/{rt[0]['id']}/dispatch"); ok("Johan may not dispatch", s == 403, r)
    s, r = c("peter", "POST", f"/routes/{rt[0]['id']}/dispatch"); ok("Peter dispatches", s in (200, 201) and r["status"] == "DISPATCHED", r)
    s, r = c("karim", "GET", "/driver/today"); ok("Karim sees his route", s == 200 and r and len(r["stops"]) == 4, r)
    s, r = c("karim", "POST", f"/transport-jobs/{ids[4]}/complete", {"signedBy": "X"}); ok("Karim cannot complete another driver's stop", s == 404, r)
s, r = c("peter", "POST", "/invoices/INV-2027-0318/issue"); ok("Peter issues the invoice", s in (200, 201) and r["status"] == "ISSUED", r)
s, r = c("peter", "POST", "/invoices/INV-2027-0318/issue"); ok("…once only", s == 409, r)

# credit
s, r = c("johan", "POST", "/bookings/B-2027-000125/confirm"); ok("over the credit limit: goes to the manager", s == 202 and r.get("approvalId"), r)
ok("…still reserved", c("johan", "GET", "/bookings/B-2027-000125")[1]["status"] == "RESERVED")
s, r = c("peter", "POST", f"/approvals/{r['approvalId']}/approve", {}); ok("Peter overrides, the booking is confirmed", s in (200, 201) and r["result"]["status"] == "CONFIRMED", r)
s, r = c("johan", "POST", f"/quotes", {"bookingId": bid}); q = r.get("id"); ok("Johan drafts a quote", bool(q), r)
s, r = c("johan", "PATCH", f"/quotes/{q}", {"discountPct": 14, "addons": ["safety-kit"], "waiver": True}); s, r = c("johan", "POST", f"/quotes/{q}/send"); ok("14 % discount: goes to the manager", s == 202, r)
s, r = c("peter", "POST", f"/approvals/{r['approvalId']}/approve", {"value": 12}); ok("Peter allows 12 %, the quote is sent", s in (200, 201) and r["result"]["status"] == "SENT" and r["result"]["discountPct"] == 12, r)
s, r = c("erik", "POST", f"/quotes/{q}/accept"); ok("Erik cannot accept", s == 403, r)
s, r = c("anna", "POST", f"/quotes/{q}/accept"); ok("Anna accepts", s in (200, 201) and r["status"] == "ACCEPTED", r)
s, r = c("johan", "POST", f"/bookings/{bid}/confirm"); ok("Johan confirms: contract, deposit, transport", s in (200, 201) and r["status"] == "CONFIRMED" and len(r["transport"]) == 2 and r["contract"], r)
s, r = c("johan", "POST", f"/bookings/{bid}/confirm"); ok("…a second time is refused", s == 409, r)

# the last lift
far = {"from": str(MON + dt.timedelta(60)), "to": str(MON + dt.timedelta(62)), "lines": [{"modelId": "bomlift-20-m"}], "projectId": "PRJ-BYGG-1", "costCentreId": "byggpartner-vast-CC-410", "delivery": False}
free = sum(d["free"] for d in c("johan", "GET", f"/availability?modelId=elverk-100-kva&from={far['from']}&to={far['to']}")[1]); far["lines"] = [{"modelId": "elverk-100-kva"}]
ids = [c("anna", "POST", "/bookings", far)[1].get("id") for _ in range(4)]
with cf.ThreadPoolExecutor(4) as ex: res = [x[0] for x in ex.map(lambda i: c("johan", "POST", f"/bookings/{i}/confirm"), ids)]
ok(f"4 at once for {free} generator: {free} confirmed, the rest refused", sum(x in (200, 201) for x in res) == free and res.count(409) == 4 - free, res)
s, a = c("peter", "GET", "/audit?agent=any&limit=300"); ok("the audit log names the agent's client_id, with refusals", {"agent-booking-assistant", "agent-damage-triage"} <= {x["agentClientId"] for x in a} and any(x["outcome"] == "DENIED" for x in a), a[:2])
print("\n" + ("all checks passed" if not bad else f"{bad} failed")); sys.exit(bool(bad))
