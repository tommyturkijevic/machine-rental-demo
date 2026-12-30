#!/usr/bin/env python3
"""One agent ID, all the way. For each agent: its ThunderID token, the exchanged token, the audit log and the trace in Agent Manager must name the same client_id,
and audit log and trace must share one trace ID. Asks each agent one short question (a little model credit); changes no data."""
import concurrent.futures as cf, json, pathlib, subprocess, sys, time, uuid
import nordvik as n
AMCTL = str(pathlib.Path(__file__).resolve().parents[1] / "infra/amp/bin/amctl")
ASK = {"agent-booking-assistant": ("erik", "catalog:read", "Which lifts do you have?"), "agent-quote-upsell": ("johan", "booking:read", "What is the status of booking B-2027-000118?"),
       "agent-damage-triage": ("sara", "maintenance:read", "Which machines are due for service?"), "agent-logistics-planner": ("peter", "logistics:read", "Which drivers and trucks do we have?")}
def spans(agent, trace):      # traces reach Agent Manager some seconds after the answer
    for _ in range(12):
        r = subprocess.run([AMCTL, "agent", "trace", "nordvik-" + agent[6:], trace, "--project", "nordvik", "--env", "default", "--json"], capture_output=True, text=True)
        try: s = (json.loads(r.stdout).get("data") or {}).get("spans") or []
        except ValueError: s = []
        if any((x.get("spanName") or "").startswith("invoke_agent") for x in s): return s
        time.sleep(4)
    return []
def span(agent, trace, sid):
    r = subprocess.run([AMCTL, "agent", "trace", "nordvik-" + agent[6:], trace, "--span", sid, "--project", "nordvik", "--env", "default", "--json"], capture_output=True, text=True)
    try: return json.loads(r.stdout).get("data") or {}
    except ValueError: return {}
def check(agent):
    who, scope, text = ASK[agent]; out = []
    own, obo = n.claims(n.agent_token(agent)), n.claims(n.obo_token(agent, who, scope))
    out.append(("its own ThunderID token", (own.get("client_id") or own.get("sub")) == agent, own.get("client_id")))
    out.append((f"the exchanged token: {who} is the subject, the agent the actor", obo.get("client_id") == agent and (obo.get("act") or {}).get("sub") is not None and who in str(obo.get("sub")), {k: obo.get(k) for k in ("sub", "client_id", "act")}))
    s, a = n.call("POST", f"/agents/{agent}/chat", n.user_token(who), {"message": text, "sessionId": uuid.uuid4().hex, "lang": "en"}, timeout=170); trace = (a or {}).get("traceId", "")
    out.append(("the agent answers", s in (200, 201) and a.get("agentId") == agent, a))
    rows = [r for r in n.call("GET", f"/audit?trace={trace}", n.user_token("lena"))[1] if r.get("traceId") == trace]
    out.append((f"the audit log: {len(rows)} rows with trace {trace[:8]}…", bool(rows) and {r.get("agentClientId") for r in rows} == {agent}, rows[:2]))
    tree = spans(agent, trace); root = [x for x in tree if not x.get("parentSpanId")]
    tag = span(agent, trace, root[0]["spanId"]).get("attributes", {}).get("nordvik.agent.id") if root else None
    out.append((f"Agent Manager: the same trace, {len(tree)} steps, tagged with the ID", tag == agent, {"tag": tag, "root": root[:1]}))
    return agent, out
which = sys.argv[1:] or list(ASK)
if set(which) - set(ASK): sys.exit("agents: " + ", ".join(ASK))
for who in {ASK[a][0] for a in which} | {"lena"}: n.user_token(who)
bad = 0
with cf.ThreadPoolExecutor(4) as ex:
    for agent, out in ex.map(check, which):
        print(f"\n\033[1m{agent}\033[0m")
        for name, good, got in out: bad += not good; print(("  \033[32m✓\033[0m " if good else "  \033[31m✗\033[0m ") + name + ("" if good else f"\n      got: {str(got)[:500]}"))
print(); sys.exit(bool(bad))
