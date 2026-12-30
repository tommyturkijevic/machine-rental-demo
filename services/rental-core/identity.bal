// Who is calling, and what may they do. Every REST call and every MCP tool starts here; the gateway in front has checked the token too.
import ballerina/jwt;
import ballerina/log;

configurable string issuer = "http://id.nordvik.localhost:8080";
configurable string audience = "http://api.nordvik.localhost/rental";
configurable string jwksUrl = "http://thunderid-service.rental-identity.svc.cluster.local:8090/oauth2/jwks";

final jwt:ValidatorConfig & readonly tokenConfig = {issuer, audience, signatureConfig: {jwksConfig: {url: jwksUrl}}, cacheConfig: {capacity: 200, defaultMaxAge: 300}};

// ThunderID does not cap an exchanged token at the agent's own role, so the ceiling per agent is enforced here as well.
final readonly & map<string[]> AGENT_SCOPES = {
    "agent-booking-assistant": ["catalog:read", "booking:read", "booking:request"],
    "agent-quote-upsell": ["catalog:read", "booking:read", "quote:read", "quote:draft", "customer:read"],
    "agent-damage-triage": ["booking:read", "damage:read", "damage:assess", "maintenance:read", "maintenance:plan", "invoice:draft"],
    "agent-logistics-planner": ["logistics:read", "logistics:plan"]
};

type Person record {|
    string sub;
    string name;
    string role;                // the first ThunderID role
    string? agent;              // client_id of the agent that acts for this person, or acts alone
    string? depotId;            // null for the parent company: all depots
    string? customerId;         // set for customer companies
    string[] scopes;
    string? orgId;
    string trace;
    boolean alone = false;      // an agent's own token: no person behind it
|};

// The same person, looking at one customer's prices and depots.
isolated function forCustomer(Person p, string customerId) returns Person {
    Person c = p.clone();
    c.customerId = customerId;
    return c;
}

isolated function caller(string authorization, string? trace = ()) returns Person|error {
    string token = authorization.startsWith("Bearer ") ? authorization.substring(7) : authorization;
    jwt:Payload|jwt:Error p = jwt:validate(token, tokenConfig);
    if p is jwt:Error {
        log:printDebug("token refused", p);
        return refuse(401, "UNAUTHENTICATED", "Please sign in.");
    }
    string sub = p.sub ?: "";
    anydata act = p["act"];
    anydata actor = act is map<anydata> ? act["sub"] : ();
    anydata sc = p["scope"];
    string[] scopes = sc is string ? re ` `.split(sc) : [];
    string traceId = trace ?: "";
    if AGENT_SCOPES.hasKey(sub) {
        return {sub, name: sub, role: "agent", agent: sub, depotId: (), customerId: (), scopes, orgId: (), trace: traceId, alone: true};
    }
    Obj? u = check maybe(`SELECT u.display_name, u.org_kind, u.depot_id, u.customer_id, u.roles[1] AS role, coalesce(d.ou_id, c.ou_id, 'ou-nordvik') AS ou_id FROM rental.app_user u
        LEFT JOIN rental.depot d ON d.id = u.depot_id LEFT JOIN rental.customer_company c ON c.id = u.customer_id WHERE u.sub = ${sub}`);
    if u is () || u["ouId"] != p["ouId"] {          // the organisation in the token and the one in our register must agree
        return refuse(403, "NO_ORG", "This sign-in has no organisation in Nordvik.");
    }
    return {sub, name: str(u, "displayName"), role: str(u, "role"), agent: actor is string ? actor : (), depotId: opt(u, "depotId"), customerId: opt(u, "customerId"), scopes, orgId: opt(u, "ouId"), trace: traceId};
}

// Needs one of the scopes. Agents also stay inside their own ceiling. A refusal is written to the audit log.
isolated function need(Person p, string action, string? objectId, string... scopes) returns error? {
    string? agent = p.agent;
    string[] ceiling = agent is string ? AGENT_SCOPES[agent] ?: [] : scopes;
    boolean allowed = false;
    foreach string s in scopes {
        allowed = allowed || (!p.alone && p.scopes.indexOf(s) is int && ceiling.indexOf(s) is int);
    }
    if !allowed {
        check audit(p, action, (), objectId, "DENIED", {needs: scopes});
        return refuse(403, "FORBIDDEN", agent is string ? agent + " may not do this. Agents propose, people decide." : "You don't have permission to do this.");
    }
}

// Consequential actions: only a person with their own token. A token that names an agent is refused, whatever its scopes say.
isolated function human(Person p, string action, string? objectId, string scope) returns error? {
    if p.agent is string {
        check audit(p, action, (), objectId, "DENIED", {needs: "a person", scope});
        return refuse(403, "HUMAN_ONLY", "Only a person can do this. Agents propose, people decide.");
    }
    check need(p, action, objectId, scope);
}

isolated function audit(Person? p, string action, string? objectType, string? objectId, string outcome = "OK", json details = ()) returns error? {
    string kind = p is () ? "SYSTEM" : (p.agent is string ? "AGENT" : "USER");
    string? trace = p is () || p.trace == "" ? () : p.trace;
    string? sub = p is () || p.alone ? () : p.sub;
    _ = check run(`INSERT INTO rental.audit_log (actor_type, actor_sub, agent_client_id, org_id, action, object_type, object_id, outcome, trace_id, details)
        VALUES (${kind}, ${sub}, ${p?.agent}, ${p?.orgId}, ${action}, ${objectType}, ${objectId}, ${outcome}, ${trace}, ${details is () ? () : details.toJsonString()}::jsonb)`);
}

isolated function inScope(Person p, string? depotId, string? customerId, string action, string id) returns error? {
    boolean ok = p.customerId is string ? p.customerId == customerId : (p.depotId is () || depotId is () || p.depotId == depotId);
    if !ok {
        check audit(p, action, (), id, "DENIED", {reason: "outside the caller's organisation"});
        return refuse(404, "NOT_FOUND", id + " not found");
    }
}
