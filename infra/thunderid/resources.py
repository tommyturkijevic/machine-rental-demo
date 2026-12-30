#!/usr/bin/env python3
"""ThunderID organisations, roles, people, agents and the portal application, as declarative resources (SEEDING_SPEC 1-4).
usage: resources.py <.env> > 50-nordvik.yaml      JSON documents separated by ---, which is valid YAML"""
import json, sys

env = dict(l.strip().split("=", 1) for l in open(sys.argv[1]) if "=" in l and not l.startswith("#"))
PORTAL, API = "http://portal.nordvik.localhost:8080", "http://api.nordvik.localhost/rental"
out = []
def add(kind, **k): out.append({"resource_type": kind, **k})

ORGS = [("nordvik", None, "Nordvik Maskinuthyrning AB"), ("depot-goteborg", "nordvik", "Depot Göteborg"), ("depot-stockholm", "nordvik", "Depot Stockholm"),
        ("depot-malmo", "nordvik", "Depot Malmö"), ("customers", "nordvik", "Customers"), ("byggpartner-vast", "customers", "Byggpartner Väst AB"),
        ("lindqvist-mark", "customers", "Lindqvist Mark & Anläggning AB"), ("sjobris-bygg", "customers", "Sjöbris Bygg AB"), ("kvist-el", "customers", "Kvist El & Installation AB"),
        ("norrstrand-fastighet", "customers", "Norrstrand Fastighetsservice AB"), ("alvhem-anlaggning", "customers", "Älvhem Anläggning AB")]
for handle, parent, name in ORGS:
    add("organization_unit", id=f"ou-{handle}", handle=handle, name=name, description=name, **({"parent": f"ou-{parent}"} if parent else {}))

text = lambda n, **k: {"type": "string", "displayName": n, "required": False, **k}
add("user_type", id="nordvik-person-type", category="user", name="NordvikPerson", ouId="ou-nordvik", allowSelfRegistration=False, systemAttributes={"display": "username"},
    schema={"username": text("Username", required=True, unique=True), "email": text("Email", required=True, unique=True), "given_name": text("First name"), "family_name": text("Last name"),
            "name": text("Full name"), "sub": text("Subject"), "password": text("Password", credential=True)})

SCOPES = {"catalog": ["read"], "booking": ["read", "request", "manage", "confirm"], "quote": ["read", "draft", "send", "accept"], "damage": ["read", "assess", "charge"],
          "maintenance": ["read", "plan"], "machine": ["ground"], "invoice": ["read", "draft", "issue"], "credit": ["change"], "logistics": ["read", "plan", "drive"],
          "route": ["dispatch"], "inspection": ["record"], "customer": ["read", "admin"], "approval": ["decide"], "audit": ["read"]}
add("resource_server", id="rental-api-rs", name="Nordvik rental API", description="rental-core, REST and MCP. Access-token audience.", identifier=API, ouId="ou-nordvik", delimiter=":",
    resources=[{"name": r.title(), "handle": r, "actions": [{"name": a.title(), "handle": a, "description": f"{r}: {a}"} for a in acts]} for r, acts in SCOPES.items()])
ALL = [f"{r}:{a}" for r, acts in SCOPES.items() for a in acts]

node = lambda i, ex, **k: {"id": i, "type": "TASK_EXECUTION", "executor": {"name": ex}, **k}
add("flow", id="019f0000-ba4c-7000-8000-00000a0d1001", name="Nordvik sign-in", handle="nordvik-sign-in", flowType="AUTHENTICATION", nodes=[
    {"id": "start", "type": "START", "onSuccess": "prompt_credentials"},
    {"id": "prompt_credentials", "type": "PROMPT", "meta": {"components": [
        {"align": "center", "type": "TEXT", "id": "heading", "label": "Nordvik Maskinuthyrning", "variant": "HEADING_1"},
        {"align": "center", "type": "TEXT", "id": "sub", "label": "Rätt maskin, rätt tid, rätt plats.", "variant": "BODY_2"},
        {"type": "BLOCK", "id": "block_credentials", "components": [
            {"id": "input_username", "ref": "username", "type": "TEXT_INPUT", "label": "Username", "required": True, "placeholder": "erik"},
            {"id": "input_password", "ref": "password", "type": "PASSWORD_INPUT", "label": "Password", "required": True, "placeholder": "Password"},
            {"type": "ACTION", "id": "action_submit", "label": "Sign in", "variant": "PRIMARY", "eventType": "SUBMIT"}]}]},
     "prompts": [{"inputs": [{"ref": "input_username", "identifier": "username", "type": "TEXT_INPUT", "required": True}, {"ref": "input_password", "identifier": "password", "type": "PASSWORD_INPUT", "required": True}],
                  "action": {"ref": "action_submit", "nextNode": "basic_auth"}}]},
    node("basic_auth", "CredentialsAuthExecutor", onSuccess="authorization", onIncomplete="prompt_credentials"), node("authorization", "AuthorizationExecutor", onSuccess="auth_assert"),
    node("auth_assert", "AuthAssertExecutor", onSuccess="end"), {"id": "end", "type": "END"}])

PEOPLE = [("erik", "Erik", "Sandberg", "byggpartner-vast", "customer-orderer"), ("anna", "Anna", "Lindberg", "byggpartner-vast", "customer-admin"), ("maria", "Maria", "Ek", "sjobris-bygg", "customer-admin"),
          ("johan", "Johan", "Berg", "depot-goteborg", "counter-sales"), ("karim", "Karim", "Haddad", "depot-goteborg", "depot-driver"), ("sara", "Sara", "Nilsson", "depot-goteborg", "service-tech"),
          ("peter", "Peter", "Åkesson", "depot-goteborg", "branch-manager"), ("lena", "Lena", "Holm", "nordvik", "rental-admin")]
for u, first, last, org, _ in PEOPLE:
    dom = "nordvik" if org.startswith(("depot", "nordvik")) else org
    add("user", id=f"nordvik-{u}", type="NordvikPerson", ouId=f"ou-{org}", credentials={"password": env["DEMO_USER_PASSWORD"]},
        attributes={"username": u, "sub": u, "email": f"{u}@{dom}.example", "name": f"{first} {last}", "given_name": first, "family_name": last})

ROLES = {
    "customer-orderer": "catalog:read booking:read booking:request quote:read",
    "customer-admin": "catalog:read booking:read booking:request quote:read quote:accept invoice:read customer:admin",
    "counter-sales": "catalog:read booking:read booking:request booking:manage booking:confirm quote:read quote:draft quote:send invoice:read invoice:draft customer:read inspection:record logistics:read logistics:plan approval:decide damage:read maintenance:read",
    "depot-driver": "logistics:drive logistics:read",
    "service-tech": "catalog:read booking:read damage:read damage:assess maintenance:read maintenance:plan invoice:draft inspection:record logistics:read",
    "branch-manager": " ".join(s for s in ALL if s not in ("customer:admin", "quote:accept", "logistics:drive")),
    "rental-admin": " ".join(s for s in ALL if s not in ("customer:admin", "quote:accept", "logistics:drive"))}
AGENTS = [("agent-booking-assistant", "Booking assistant", "AGENT_BOOKING_SECRET", "customers", "catalog:read booking:read booking:request"),
          ("agent-quote-upsell", "Quote and upsell agent", "AGENT_QUOTE_SECRET", "nordvik", "catalog:read booking:read quote:read quote:draft customer:read"),
          ("agent-damage-triage", "Damage and maintenance triage agent", "AGENT_DAMAGE_SECRET", "depot-goteborg", "booking:read damage:read damage:assess maintenance:read maintenance:plan invoice:draft"),
          ("agent-logistics-planner", "Logistics planner", "AGENT_LOGISTICS_SECRET", "depot-goteborg", "logistics:read logistics:plan")]
for r, scopes in ROLES.items():
    add("role", id=f"role-{r}", name=r, description=r, ouId="ou-nordvik", permissions=[{"resourceServerId": "rental-api-rs", "permissions": scopes.split()}],
        assignments=[{"id": f"nordvik-{p[0]}", "type": "user"} for p in PEOPLE if p[4] == r])
# The agent's ThunderID id and client_id are the same text: one canonical agent ID in every hop.
for cid, name, secret, org, scopes in AGENTS:
    add("agent", id=cid, name=name, description=f"{name}. Proposes; people decide.", ouId=f"ou-{org}", type="default", logoUrl="emoji:🏗️", allowedUserTypes=["NordvikPerson"],
        attributes={"modelProvider": "custom", "model": env["OPENROUTER_MODEL"], "function": "assistant"},
        inboundAuthConfig=[{"type": "oauth2", "config": {"clientId": cid, "clientSecret": env[secret], "grantTypes": ["client_credentials", "urn:ietf:params:oauth:grant-type:token-exchange"],
            "tokenEndpointAuthMethod": "client_secret_basic", "publicClient": False,
            "token": {"accessToken": {"clientConfig": {"validityPeriod": 900, "attributes": ["name"]}, "userConfig": {"validityPeriod": 600, "attributes": ["name", "username", "roles", "ouId"]}}}}}])
    add("role", id=f"role-{cid}", name=cid, description=f"What {name} may ask for", ouId="ou-nordvik", permissions=[{"resourceServerId": "rental-api-rs", "permissions": scopes.split()}], assignments=[{"id": cid, "type": "agent"}])

claims = ["name", "username", "roles", "ouId", "ouHandle", "ouName"]
add("application", id="nordvik-portal", name="Nordvik portal", description="Customer portal and staff views", type="browser", ouId="ou-nordvik", url=PORTAL, logoUrl=PORTAL + "/brand/nordvik-icon-light.svg",
    authFlowHandle="nordvik-sign-in", signOutFlowId="01900000-0000-7000-8000-00000000006a", allowedUserTypes=["NordvikPerson"],
    inboundAuthConfig=[{"type": "oauth2", "config": {"clientId": "nordvik-portal", "redirectUris": [PORTAL + "/callback", PORTAL + "/"], "postLogoutRedirectUris": [PORTAL + "/"],
        "grantTypes": ["authorization_code", "refresh_token"], "responseTypes": ["code"], "pkceRequired": True, "publicClient": True, "tokenEndpointAuthMethod": "none",
        "token": {"accessToken": {"userConfig": {"validityPeriod": 7200, "attributes": claims}}, "idToken": {"validityPeriod": 7200, "userAttributes": claims}}}}])
add("server_config", name="cors", value={"allowedOrigins": [PORTAL]})
print("\n---\n".join(json.dumps(d, ensure_ascii=False, indent=1) for d in out))
