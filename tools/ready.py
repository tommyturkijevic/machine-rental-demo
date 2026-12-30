#!/usr/bin/env python3
"""Is everything ready for a demo? Quick, changes nothing, calls no language model. Exit code 1 if something is missing."""
import concurrent.futures as cf, datetime, json, sys, zoneinfo
import nordvik as n
def http(url, want=(200,)):
    s, _, b = n.req("GET", url, timeout=15); return s in want, f"HTTP {s}"
def people():
    with cf.ThreadPoolExecutor(1) as ex: names = [n.call("GET", "/me", t)[1]["name"] for t in ex.map(n.user_token, n.PEOPLE)]
    return len(names) == 8, f"{len(names)} of 8"
def tokens():
    ids = [n.claims(n.agent_token(a)) for a in n.AGENTS]; got = [c.get("client_id") or c.get("sub") for c in ids]; return got == list(n.AGENTS), ", ".join(map(str, got))
def agents():
    import subprocess
    r = subprocess.run(["kubectl", "--context", "k3d-" + (n.ENV.get("K3D_CLUSTER") or "amp-local"), "get", "pods", "-A", "-l", "openchoreo.dev/project=nordvik", "-o", "json"], capture_output=True, text=True)
    up = {p["metadata"]["labels"].get("openchoreo.dev/component") for p in json.loads(r.stdout or "{}").get("items", []) if p["metadata"]["namespace"].startswith("dp-") and not p["metadata"].get("deletionTimestamp") and all(c.get("ready") for c in p["status"].get("containerStatuses") or [{}])}
    return len(up) == 4, f"{len(up)} of 4 run"
def reach():
    """Asks each agent for its health with the key that rental-core really holds. Keys are never printed."""
    import base64, subprocess, time, pathlib
    r = subprocess.run(["kubectl", "--context", "k3d-" + (n.ENV.get("K3D_CLUSTER") or "amp-local"), "-n", "rental-core", "get", "secret", "rental-secrets", "-o", "jsonpath={.data.agentKeys}"], capture_output=True, text=True)
    keys = json.loads(base64.b64decode(r.stdout)); got = {}
    for _ in range(20):          # an agent that was just resumed, or got a new key, needs some seconds
        for a in n.AGENTS:
            if got.get(a) != 200: got[a] = n.req("GET", f"http://default-default.am-gateway.localhost:19080/nordvik-{a[6:]}/health", headers={"X-API-Key": keys.get(a, "")}, timeout=8)[0]
        if all(v == 200 for v in got.values()): return True, ""
        time.sleep(3)
    return False, ", ".join(f"{a} HTTP {v}" for a, v in got.items() if v != 200) + ". Repair: infra/amp/setup.sh agents && infra/k8s/deploy.sh core"
def data():
    me = n.call("GET", "/me", n.user_token("peter"))[1]; today = datetime.datetime.now(zoneinfo.ZoneInfo("Europe/Stockholm")).date().isoformat() if hasattr(zoneinfo, "ZoneInfo") else me["today"]
    bid = n.call("GET", "/bookings", n.user_token("peter"))[1]; return bool(bid) and me["today"] == today, f"{len(bid)} bookings at the depot, today is {me['today']}"
CHECKS = [("portal", lambda: http(n.WEB)), ("sign-in (ThunderID)", lambda: http(n.TID + "/.well-known/openid-configuration")), ("mail (Mailpit)", lambda: http("http://mail.nordvik.localhost:8080")), ("Agent Manager", lambda: http("http://console.amp.localhost:8080")),
          ("API gateway asks for a token", lambda: http(n.API + "/bookings", (401,))), ("four agents run in Agent Manager", agents), ("rental-core reaches all four agents", reach), ("each agent gets a token with its own client_id", tokens), ("all eight people can sign in", people), ("example data", data)]
def run(c):
    try: return (*c[1](), c[0])
    except Exception as e: return False, f"{type(e).__name__}: {str(e)[:160]}", c[0]
with cf.ThreadPoolExecutor(8) as ex: first = list(ex.map(run, CHECKS[:8]))
res = first + [run(c) for c in CHECKS[8:]]
for good, got, name in res: print(("\033[32m✓\033[0m " if good else "\033[31m✗\033[0m ") + name + ("" if good else f": {got}"))
sys.exit(not all(r[0] for r in res))
