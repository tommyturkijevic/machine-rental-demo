"""Headless ThunderID sign-in and API calls, for checks and scripts. Synthetic users only; tokens are never printed."""
import base64, functools, hashlib, json, pathlib, secrets, time, urllib.error, urllib.parse, urllib.request

TID, WEB, RESOURCE = "http://id.nordvik.localhost:8080", "http://portal.nordvik.localhost:8080", "http://api.nordvik.localhost/rental"
API = "http://api.nordvik.localhost:8080/rental/v1"
ENV = dict(l.strip().split("=", 1) for l in (pathlib.Path(__file__).resolve().parents[1] / ".env").read_text().splitlines() if "=" in l and not l.startswith("#"))
PEOPLE = ["erik", "anna", "maria", "johan", "karim", "sara", "peter", "lena"]
AGENTS = {"agent-booking-assistant": "AGENT_BOOKING_SECRET", "agent-quote-upsell": "AGENT_QUOTE_SECRET", "agent-damage-triage": "AGENT_DAMAGE_SECRET", "agent-logistics-planner": "AGENT_LOGISTICS_SECRET"}
SCOPES = "catalog:read booking:read booking:request booking:manage booking:confirm quote:read quote:draft quote:send quote:accept damage:read damage:assess damage:charge maintenance:read maintenance:plan machine:ground invoice:read invoice:draft invoice:issue credit:change logistics:read logistics:plan logistics:drive route:dispatch inspection:record customer:read customer:admin approval:decide audit:read"
TOKEN_TYPE = "urn:ietf:params:oauth:token-type:access_token"

class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k): return None

def req(method, url, data=None, form=False, headers=None, timeout=60):
    h, body = dict(headers or {}), None
    if data is not None:
        body = urllib.parse.urlencode(data).encode() if form else json.dumps(data).encode()
        h["content-type"] = "application/x-www-form-urlencoded" if form else "application/json"
    try:
        with urllib.request.build_opener(_NoRedirect).open(urllib.request.Request(url, data=body, headers=h, method=method), timeout=timeout) as r: return r.status, r.headers, r.read().decode()
    except urllib.error.HTTPError as e: return e.code, e.headers, e.read().decode()

def claims(tok):
    p = tok.split(".")[1]; return json.loads(base64.urlsafe_b64decode(p + "=" * (-len(p) % 4)))

def _flow(ex, action=None, inputs=None, challenge=None):
    body = {"executionId": ex, **({"challengeToken": challenge} if challenge else {}), **({"action": action} if action else {}), **({"inputs": inputs} if inputs else {})}
    return json.loads(req("POST", f"{TID}/flow/execute", body)[2])

@functools.lru_cache(None)
def user_token(who):
    for n in range(6):      # parallel sign-ins sometimes lose their code in ThunderID's SQLite
        try: return _sign_in(who)
        except (RuntimeError, KeyError):
            if n == 5: raise
            time.sleep(1 + n)

def _sign_in(who):
    v = secrets.token_urlsafe(48); back = WEB + "/callback"
    q = dict(client_id="nordvik-portal", response_type="code", redirect_uri=back, scope="openid profile " + SCOPES, resource=RESOURCE, state="st",
             code_challenge=base64.urlsafe_b64encode(hashlib.sha256(v.encode()).digest()).rstrip(b"=").decode(), code_challenge_method="S256")
    loc = urllib.parse.parse_qs(urllib.parse.urlparse(req("GET", f"{TID}/oauth2/authorize?" + urllib.parse.urlencode(q))[1]["location"]).query)
    step = _flow(loc["executionId"][0]); acts = step.get("data", {}).get("actions")
    res = _flow(loc["executionId"][0], acts[0]["ref"] if acts else None, {"username": who, "password": ENV["DEMO_USER_PASSWORD"]}, step.get("challengeToken"))
    if res.get("flowStatus") != "COMPLETE": raise RuntimeError(f"sign-in of {who} failed: {json.dumps(res)[:300]}")
    ru = json.loads(req("POST", f"{TID}/oauth2/auth/callback", {"authId": loc["authId"][0], "assertion": res["assertion"]})[2])["redirect_uri"]
    code = urllib.parse.parse_qs(urllib.parse.urlparse(ru).query)["code"][0]
    j = json.loads(req("POST", f"{TID}/oauth2/token", dict(grant_type="authorization_code", code=code, client_id="nordvik-portal", redirect_uri=back, code_verifier=v), form=True)[2])
    if "access_token" not in j: raise RuntimeError(f"token error: {j}")
    return j["access_token"]

def _token(agent, **form):
    basic = {"authorization": "Basic " + base64.b64encode(f"{agent}:{ENV[AGENTS[agent]]}".encode()).decode()}
    j = json.loads(req("POST", f"{TID}/oauth2/token", {**form, "resource": RESOURCE}, form=True, headers=basic)[2])
    if "access_token" not in j: raise RuntimeError(f"token error for {agent}: {j}")
    return j["access_token"]

def agent_token(agent, scope=None): return _token(agent, grant_type="client_credentials", **({"scope": scope} if scope else {}))
def obo_token(agent, who, scope):
    return _token(agent, grant_type="urn:ietf:params:oauth:grant-type:token-exchange", subject_token=user_token(who), subject_token_type=TOKEN_TYPE,
                  actor_token=agent_token(agent), actor_token_type=TOKEN_TYPE, scope=scope)

def call(method, path, token=None, data=None, timeout=60):
    s, _, b = req(method, API + path, data, headers={"authorization": f"Bearer {token}"} if token else {}, timeout=timeout)
    try: return s, json.loads(b) if b else None
    except ValueError: return s, b
