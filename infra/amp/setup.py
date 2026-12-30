#!/usr/bin/env python3
"""Choreo Labs Agent Manager configuration for the Nordvik demo. Safe to repeat. Touches only project "nordvik" and things named nordvik-*.
Agent Manager builds four agents from this repository's folder agents/nordvik-agent on GitHub; only their settings differ.
usage: infra/amp/setup.sh [all|provider|agents|guardrails|ready|restore|pause|resume|evaluators|evaluate|remove]"""
import concurrent.futures as cf, hashlib, json, os, pathlib, re, subprocess, sys, tarfile, tempfile, threading, time, urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]; os.chdir(ROOT); CTX, ENV, STATE = os.environ["CTX"], ROOT / ".env", ROOT / ".state"
AMCTL = ROOT / "infra/amp/bin/amctl"; PROJECT, PROVIDER, FOLDER = "nordvik", "nordvik-openrouter", "agents/nordvik-agent"
AGENTS = {  # name in Agent Manager: (ThunderID client_id, profile, .env name of its secret, title, description)
    "nordvik-booking-assistant": ("agent-booking-assistant", "booking", "AGENT_BOOKING_SECRET", "Booking assistant", "Helps customers find machines and prepares booking requests. Confirms nothing."),
    "nordvik-quote-upsell": ("agent-quote-upsell", "quote", "AGENT_QUOTE_SECRET", "Quote and upsell agent", "Drafts quotes with fitting add-ons for counter staff. Sends nothing."),
    "nordvik-damage-triage": ("agent-damage-triage", "damage", "AGENT_DAMAGE_SECRET", "Damage and maintenance triage", "Assesses damage reports and plans service for technicians. Charges nobody."),
    "nordvik-logistics-planner": ("agent-logistics-planner", "logistics", "AGENT_LOGISTICS_SECRET", "Logistics planner", "Plans delivery routes for the depot. Dispatches nothing.")}
A = lambda name: f"/orgs/{{org}}/projects/{PROJECT}/agents/{name}"

def env(): return dict(l.strip().split("=", 1) for l in ENV.read_text().splitlines() if "=" in l and not l.startswith("#"))
def state(**kv):
    """What this script did, outside Git: builds, marks, agent keys."""
    STATE.mkdir(exist_ok=True); f = STATE / "amp.json"; s = json.loads(f.read_text()) if f.exists() else {}
    if kv: s.update(kv); f.write_text(json.dumps(s, indent=1)); f.chmod(0o600)
    return s
sys.path.insert(0, str(ROOT / "infra/amp")); sys.dont_write_bytecode = True
from evaluators import CUSTOM, EVALUATORS
LOCK = threading.Lock()
def keep(name, s):
    with LOCK: state(**{name: s})
def sh(*a, **k): return subprocess.run(a, capture_output=True, text=True, **k)
def kubectl(*a, **k): return sh("kubectl", "--context", CTX, *a, **k)
def say(s): print(f"\033[32m✓\033[0m {s}", flush=True)
def stop(s): sys.exit("\033[31m✗\033[0m " + s)
def api(path, method="GET", body=None, ok404=False, tries=24):
    for n in range(tries):
        with tempfile.NamedTemporaryFile("w", suffix=".json") as f:
            if body is not None: json.dump(body, f); f.flush()
            r = sh(str(AMCTL), "api", "-X", method, path, *(["--input", f.name] if body is not None else []))
        if r.returncode == 0: return json.loads(r.stdout) if r.stdout.strip() else {}
        text = r.stdout + r.stderr
        if re.search(r"\b404\b|not found", text, re.I) and ok404: return None
        if "INVALID_TOKEN" in text and n < 3: login(); continue      # the session ran out during a long build
        if not re.search(r"\b(500|502|503|504)\b|timeout|EOF|refused|reset", text, re.I): break
        time.sleep(5)
    stop(f"Agent Manager: {method} {path}: {text.strip()[:600]}")
def items(d, *keys): return d if isinstance(d, list) else next((d[k] for k in keys if isinstance((d or {}).get(k), list)), [])

def login():
    if not AMCTL.exists():
        url = env().get("CL_AGENT_MANAGER_CLI_URL") or stop("CL_AGENT_MANAGER_CLI_URL is empty in .env")
        AMCTL.parent.mkdir(parents=True, exist_ok=True); t = AMCTL.parent / "amctl.tgz"; arch = "arm64" if os.uname().machine == "arm64" else "amd64"; urllib.request.urlretrieve(f"{url.rstrip('/')}/amctl_{url.rstrip('/').rsplit('/', 1)[1]}_{os.uname().sysname.lower()}_{arch}.tar.gz", t)
        with tarfile.open(t) as z: AMCTL.write_bytes(z.extractfile("amctl").read()); AMCTL.chmod(0o755)
    cm = json.loads(kubectl("-n", "amp-thunder", "get", "configmap", "amp-thunder-bootstrap", "-o", "json", check=True).stdout)
    secret = re.search(r'clientSecret:\s*"?([^"\n]+)', cm["data"]["50-amp-api-client.yaml"]).group(1).strip()
    for _ in range(30):
        r = sh(str(AMCTL), "login", "--url", "http://api.amp.localhost:8080", "--client-id", "amp-api-client", "--client-secret", secret)
        if r.returncode == 0: return
        time.sleep(3)
    stop("cannot sign in to Agent Manager: " + r.stderr[:300])
def gateway(): return next(l.split()[1] for l in sh(str(AMCTL), "gateway", "list").stdout.splitlines() if l.startswith("api-platform-default-default"))

def provider_body(value):
    return {"name": "OpenRouter (Nordvik)", "version": "v1.0", "context": "/nordvik/openrouter", "template": "openai", "description": "The language model of the Nordvik demo, reached only through this gateway",
            "upstream": {"main": {"url": "https://openrouter.ai/api/v1", "auth": {"type": "api-key", "header": "Authorization", "value": value}}},
            "accessControl": {"mode": "allow_all"}, "gateways": [gateway()], "security": {"enabled": True, "apiKey": {"enabled": True, "key": "API-Key", "in": "header"}}, "policies": []}
def provider():
    if PROJECT not in [l.split()[0] for l in sh(str(AMCTL), "project", "list").stdout.splitlines() if l]:
        sh(str(AMCTL), "project", "create", PROJECT, "--display-name", "Nordvik Maskinuthyrning", "--description", "Machine rental agents (fictional company, synthetic data only)", check=True)
    route = f"/orgs/{{org}}/llm-providers"; have = api(f"{route}/{PROVIDER}", ok404=True); key = env()["OPENROUTER_API_KEY"]; mark = hashlib.sha256(key.encode()).hexdigest()[:12]
    # A PUT ends every key issued before, so an existing provider is only touched when the OpenRouter key changed.
    if not have: api(route, "POST", {**provider_body(key), "id": PROVIDER})
    elif state().get("provider") != mark: api(f"{route}/{have['uuid']}", "PUT", provider_body("Bearer " + key)); deploy(have["uuid"])
    uuid = api(f"{route}/{PROVIDER}")["uuid"]
    if not any(str(d.get("status", "")).upper() == "DEPLOYED" for d in items(api(f"{route}/{uuid}/deployments"), "deployments", "list", "items")): deploy(uuid)
    state(provider=mark); say("model provider " + PROVIDER)
def deploy(uuid): api(f"/orgs/{{org}}/llm-providers/{uuid}/deployments", "POST", {"name": f"dep-{int(time.time())}", "base": "current", "gatewayId": gateway()})

def bao(*a): return kubectl("-n", "openbao", "exec", "-i", "openbao-0", "--", "env", "BAO_ADDR=http://127.0.0.1:8200", "BAO_TOKEN=root", "bao", "kv", *a)
def stored(key):
    r = bao("get", "-format=json", key); return set() if r.returncode else set((json.loads(r.stdout)["data"].get("data") or {}))
def restore():
    """Agent Manager's secret store is empty after a restart of the VM and is filled again only once an hour. Asks for Nordvik's entries now."""
    asked = {}
    for x in json.loads(kubectl("-n", "openchoreo-kv-default", "get", "pushsecret", "-o", "json").stdout or "{}").get("items", []):
        refs = [d["match"]["remoteRef"] for d in x["spec"]["data"]]; key = refs[0]["remoteKey"]; want = {r["property"] for r in refs}
        if not re.search(r"/generic/nordvik-", key) or want <= stored(key): continue
        kubectl("-n", "openchoreo-kv-default", "annotate", "pushsecret", x["metadata"]["name"], f"nordvik/push-now={int(time.time())}", "--overwrite"); asked[key] = want
    end = time.time() + 45
    while time.time() < end and any(not w <= stored(k) for k, w in asked.items()): time.sleep(2)
    if asked: say(f"{len(asked)} entries are back in Agent Manager's secret store")

def git(*a): return sh("git", *a).stdout.strip()
def builds(name): return items(api(A(name) + "/builds?limit=50"), "builds")
def variables(cid, profile, secret):
    e = env(); return [{"key": "BAL_CONFIG_VAR_PROFILE", "value": profile}, {"key": "BAL_CONFIG_VAR_AGENTID", "value": cid}, {"key": "BAL_CONFIG_VAR_LLMMODEL", "value": e["OPENROUTER_MODEL"]},
                       {"key": "BAL_CONFIG_VAR_AGENTSECRET", "value": e[secret], "isSensitive": True}, {"key": "BAL_CONFIG_VAR_SHAREDKEY", "value": e["AGENT_SHARED_KEY"], "isSensitive": True}]
def source():
    url = re.sub(r"^git@github.com:|^ssh://git@github.com/", "https://github.com/", git("remote", "get-url", "origin")); url = url[:-4] if url.endswith(".git") else url
    branch = git("rev-parse", "--abbrev-ref", "HEAD"); commit = git("log", "-1", "--format=%H", "--", FOLDER); git("fetch", "-q", "origin")
    if not commit or git("status", "--porcelain", "--", FOLDER) or sh("git", "merge-base", "--is-ancestor", commit, f"origin/{branch}").returncode:
        stop(f"{FOLDER} has changes that are not on GitHub. Agent Manager builds from there: commit and push first")
    return url, branch, commit
def finish(name, before, minutes=15):
    end, last, mine = time.time() + minutes * 60, "", None
    while time.time() < end:
        b = next((x for x in builds(name) if x["buildName"] == mine or (not mine and x["buildName"] not in before)), None)
        if b: mine = b["buildName"]
        s = str(b.get("status")) if b else "waiting"
        if s != last: print(f"  {name}: build {s}", flush=True); last = s
        if re.search("fail|error", s, re.I): return None
        if re.search("complet|succe", s, re.I): return mine
        time.sleep(5)
    return None
def free():
    """GB free in the VM; a large number when that cannot be measured."""
    r = sh("docker", "exec", CTX + "-server-0", "df", "-Pk", "/var/lib/kubelet"); return 999 if r.returncode else int(r.stdout.splitlines()[-1].split()[3]) / 1048576
def room(need=12):
    """A build takes about 4 GB for a moment, and Kubernetes evicts pods, of every demo in the VM, when less than 8 GB are free. So wait, or stop."""
    for _ in range(18):
        if free() >= need: return
        time.sleep(10)
    stop(f"only {free():.0f} GB free in the VM, a build needs {need}. docs/RUNBOOK.md, 'Disk', says how to make room")
def accepted(name, key):
    """Does Agent Manager's gateway let this key through to the agent? Only a clear 401 means no."""
    code = ""
    for _ in range(20):
        code = sh("curl", "-s", "-o", "/dev/null", "-m", "8", "-w", "%{http_code}", "-H", "@-", f"http://default-default.am-gateway.localhost:19080/{name}/health", input=f"X-API-Key: {key}").stdout
        if code in ("200", "401"): break
        time.sleep(3)      # a resumed agent needs some seconds to start
    return code != "401"
def agent(name):
    cid, profile, secret, title, about = AGENTS[name]; url, branch, commit = source(); s = state().get(name, {})
    have = api(A(name), ok404=True); done = None
    if not have:
        room(); api(f"/orgs/{{org}}/projects/{PROJECT}/agents", "POST", {"name": name, "displayName": title, "description": f"{about} ThunderID client_id: {cid}",
            "agentType": {"type": "agent-api", "subType": "custom-api"}, "build": {"type": "docker", "docker": {"dockerfilePath": "/Dockerfile"}},
            "provisioning": {"type": "internal", "repository": {"url": url, "branch": branch, "appPath": "/" + FOLDER}},
            "inputInterface": {"type": "HTTP", "port": 8000, "basePath": "/", "schema": {"path": "/openapi.yaml"}}, "configurations": {"env": variables(cid, profile, secret)},
            "modelConfig": [{"providerName": PROVIDER, "environmentVariables": [{"key": "url", "name": "BAL_CONFIG_VAR_LLMURL"}, {"key": "apikey", "name": "BAL_CONFIG_VAR_LLMAPIKEY"}]}]})
        s = {}; done = finish(name, set())
    elif s.get("commit") == commit: done = s["build"]
    else:      # .state was lost, or belongs to another copy of the repository: a finished build of this very commit is as good as a new one
        done = next((b["buildName"] for b in builds(name) if re.search("complet|succe", str(b.get("status")), re.I) and len(b["buildParameters"].get("commitId") or "") >= 7 and commit.startswith(b["buildParameters"]["commitId"])), None)
    for _ in range(2):          # a build can fail on a download: try again
        if done: break
        room()
        before = {b["buildName"] for b in builds(name)}; r = sh(str(AMCTL), "agent", "build", "create", name, "--project", PROJECT, "--commit", commit)
        if r.returncode: stop(f"{name}: " + (r.stderr or r.stdout)[:400])
        done = finish(name, before)
    if not done: stop(f"{name}: the build failed. Log: infra/amp/bin/amctl agent build logs {name} --project {PROJECT}")
    s = {**s, "commit": commit, "build": done}; keep(name, s)      # at once: a problem further on must not cost a new build
    api(A(name) + "/deploy-settings", "PUT", {"environmentName": "default", "resilienceTimeoutSeconds": 170})
    size = {"replicas": 1, "autoScaling": {"enabled": False, "minReplicas": 1, "maxReplicas": 1}, "resources": {"requests": {"cpu": "25m", "memory": "192Mi"}, "limits": {"cpu": "500m", "memory": "512Mi"}}}
    if api(A(name) + "/resource-configs?environment=default").get("resources") != size["resources"]: api(A(name) + "/resource-configs?environment=default", "PUT", size)
    if s.get("key") and not accepted(name, s["key"]): s["key"] = ""      # suspending an agent makes the gateway forget its keys, and resuming does not bring them back
    if not s.get("key"): s["key"] = api(A(name) + "/environments/default/api-keys", "POST", {"displayName": f"rental-core-{int(time.time())}"})["apiKey"]
    keep(name, s)
def agents():
    names = list(AGENTS)
    with cf.ThreadPoolExecutor(2 if free() >= 20 else 1) as ex: list(ex.map(agent, names))      # two together only when the disk has room for both
    keys = STATE / "agent-keys.json"; keys.write_text(json.dumps({AGENTS[n][0]: state()[n]["key"] for n in names})); keys.chmod(0o600)
    egress(); say(f"4 agents built from {FOLDER}@{source()[2][:7]}")
def egress():
    """The agents' sandbox reaches only Agent Manager's own gateways and ThunderID. This adds Nordvik's API gateway, and nothing else."""
    ns = kubectl("get", "ns", "-l", f"openchoreo.dev/project={PROJECT},openchoreo.dev/environment=default", "-o", "jsonpath={.items[0].metadata.name}").stdout or stop("Agent Manager has no namespace for project nordvik yet")
    kubectl("apply", "-f", "-", check=True, input=json.dumps({"apiVersion": "networking.k8s.io/v1", "kind": "NetworkPolicy", "metadata": {"name": "nordvik-agents-to-gateway", "namespace": ns}, "spec": {"podSelector": {}, "policyTypes": ["Egress"], "egress": [
        {"to": [{"namespaceSelector": {"matchLabels": {"kubernetes.io/metadata.name": "rental-gateway"}}, "podSelector": {"matchLabels": {"app": "gateway-runtime"}}}], "ports": [{"port": 8080, "protocol": "TCP"}]}]}}))
def guardrails():
    policies = json.loads((ROOT / "infra/amp/guardrails.json").read_text())["policies"]; names = []
    for name in AGENTS:
        c = next(x for x in items(api(A(name) + "/model-configs"), "configs") if x["type"] == "llm"); path = f"{A(name)}/model-configs/{c['uuid']}"
        api(path, "PUT", {"envMappings": {"default": {"providerName": PROVIDER, "configuration": {"policies": policies, "resilience": {"timeout": "120s"}}}}})
        names = [p["name"] for p in api(path)["envMappings"]["default"]["configuration"]["policies"]]
    say("guardrails on every agent's model route: " + ", ".join(names))
def evaluators():
    have = {e["identifier"] for e in items(api("/orgs/{org}/evaluators?limit=100"), "evaluators")}
    for ident, name, about, src in CUSTOM:
        b = {"displayName": name, "description": about, "source": src.strip() + "\n", "configSchema": [], "tags": ["nordvik", "rule-based"]}
        api(f"/orgs/{{org}}/evaluators/custom/{ident}", "PUT", b) if ident in have else api("/orgs/{org}/evaluators/custom", "POST", {**b, "identifier": ident, "type": "code", "level": "trace"})
    for n in AGENTS:
        if api(M(n), ok404=True) is None:
            api(A(n) + "/monitors", "POST", {"name": n + "-quality", "displayName": "Quality and rules", "description": "Fixed rules and two LLM judges on every conversation. Runs on demand.", "type": "future", "environmentName": "default", "samplingRate": 1.0,
                "intervalMinutes": 5, "llmProvider": {"providerName": PROVIDER}, "evaluators": EVALUATORS})
            api(M(n) + "/stop", "POST")
    say(f"{len(EVALUATORS)} evaluators for every agent, two of them Nordvik's own")
M = lambda name: f"{A(name)}/monitors/{name}-quality"
def runs(name): return items(api(M(name) + "/runs?limit=20"), "runs")
def evaluate():
    """Scores the conversations since the last time: `setup.sh evaluate [agent]`. The monitors run only while this command runs, so nothing is spent when nobody asks."""
    names = [n for n in AGENTS if len(sys.argv) < 3 or n == sys.argv[2]] or stop("no such agent"); old = {n: {r["id"] for r in runs(n)} for n in names}; left = set(names); tries = dict.fromkeys(names, 0)
    try:
        for n in names: api(M(n) + "/start", "POST")
        end = time.time() + 900
        while left and time.time() < end:
            time.sleep(5)
            for n in sorted(left):
                new = [r for r in runs(n) if r["id"] not in old[n]]
                if any(r["status"] in ("success", "succeeded", "completed") for r in new): left.discard(n); say(f"{n} is scored")
                elif len([r for r in new if r["status"] in ("failed", "error")]) > tries[n]:      # a run sometimes fails to start; the next one takes over
                    tries[n] += 1; api(M(n) + "/stop", "POST"); api(M(n) + "/start", "POST")
    finally:
        for n in names: api(M(n) + "/stop", "POST")
    if left: stop("not scored: " + ", ".join(sorted(left)))
def ready():
    for n in range(240):      # up to 12 minutes: Kubernetes hands out the agents' secrets one by one, and other demos can have thousands in the queue
        if n == 20: print("  the agents wait for their secrets from Agent Manager; this can take some minutes", flush=True)
        pods = [p for p in json.loads(kubectl("get", "pods", "-A", "-l", f"openchoreo.dev/project={PROJECT}", "-o", "json").stdout or "{}").get("items", []) if not p["metadata"].get("deletionTimestamp") and p["metadata"]["namespace"].startswith("dp-")]
        up = {p["metadata"]["labels"].get("openchoreo.dev/component") for p in pods if all(c.get("ready") for c in p["status"].get("containerStatuses") or [{}])}
        if set(AGENTS) <= up: say("4 agents run in Agent Manager (http://console.amp.localhost:8080)"); return
        time.sleep(3)
    stop("not running: " + ", ".join(sorted(set(AGENTS) - up)))
def status(name):
    r = sh(str(AMCTL), "agent", "status", name, "--project", PROJECT, "--json")
    try: return next((e["status"] for e in json.loads(r.stdout)["data"]["environments"] if e["name"] == "default"), "")
    except (ValueError, KeyError): return ""
def switch(state_, unless, word):
    done = 0
    for n in AGENTS:
        now = status(n)
        if now and now not in unless: api(A(n) + "/deployments/state", "POST", {"environment": "default", "state": state_}); done += 1
    if done: say(f"{done} agents {word} in Agent Manager")
def pause():
    """What the Suspend switch on an agent's Deploy page does: the agent stops, its settings, keys and traces stay."""
    for n in AGENTS:
        if (api(M(n), ok404=True) or {}).get("status") == "Active": api(M(n) + "/stop", "POST")      # left running by an interrupted `evaluate`
    switch("Undeploy", ("suspended", "not-deployed"), "suspended")
def resume(): switch("Active", ("active", "in-progress", "not-deployed", "failed"), "resumed")
def remove():
    """Deletes what this script created in Agent Manager."""
    restore()
    for n in AGENTS: api(M(n), "DELETE", ok404=True); api(A(n), "DELETE", ok404=True)
    for e in CUSTOM: api("/orgs/{org}/evaluators/custom/" + e[0], "DELETE", ok404=True)
    p = api(f"/orgs/{{org}}/llm-providers/{PROVIDER}", ok404=True)      # what the gateway still holds of a deleted provider blocks the next one, so it stays, without the key
    if p: api(f"/orgs/{{org}}/llm-providers/{p['uuid']}", "PUT", provider_body("removed")); print(f"  the model provider {PROVIDER} stays, without the OpenRouter key")
    for _ in range(40):
        r = sh(str(AMCTL), "api", "-X", "DELETE", f"/orgs/{{org}}/projects/{PROJECT}")
        if r.returncode == 0 or "404" in r.stdout + r.stderr: break
        time.sleep(3)
    for f in ("amp.json", "agent-keys.json"): (STATE / f).unlink(missing_ok=True)
    say("removed from Agent Manager")

what = sys.argv[1] if len(sys.argv) > 1 else "all"
if what in AGENTS: login(); agent(what); sys.exit()
if what not in ("all", "provider", "agents", "guardrails", "ready", "restore", "pause", "resume", "remove", "egress", "evaluators", "evaluate"): sys.exit(__doc__)
login()
if what == "all": restore(); provider(); resume(); agents(); guardrails(); evaluators(); ready()
else: globals()[what]()
