// The way to the agents. They run in Agent Manager; its gateway needs a key per agent, and the person's own token travels along for the exchange.
import ballerina/http;
import ballerina/log;
import ballerina/uuid;

configurable string agentUrl = "http://gateway-default.openchoreo-data-plane.svc.cluster.local:19080";
configurable string agentHost = "default-default.am-gateway.localhost";
configurable string agentKeys = "{}";       // {"agent-booking-assistant": "..."}
configurable string agentSharedKey = "";

final readonly & map<string[]> AGENT_USERS = {
    "agent-booking-assistant": ["customer-orderer", "customer-admin"],
    "agent-quote-upsell": ["counter-sales", "branch-manager", "rental-admin"],
    "agent-damage-triage": ["service-tech", "branch-manager", "rental-admin"],
    "agent-logistics-planner": ["counter-sales", "branch-manager", "rental-admin"]
};

isolated function askAgent(Person p, string token, string id, string path, map<json> body) returns json|error {
    string[]? users = AGENT_USERS[id];
    if users is () || (users.indexOf(p.role) is () && path != "/probe") {
        check audit(p, "agent.use", "agent", id, "DENIED");
        return refuse(403, "FORBIDDEN", "This agent is not for your role.");
    }
    map<json> keys = check (check agentKeys.fromJsonString()).ensureType();
    string asked = re `-`.replaceAll(uuid:createType4AsString(), "");
    string name = "nordvik-" + id.substring(6);
    string base = re `\{agent\}`.replaceAll(agentUrl, name);
    http:Client 'client = check new (base, timeout = 170, httpVersion = http:HTTP_1_1);
    http:Response|error r = 'client->post((agentUrl.includes("{agent}") ? "" : "/" + name) + path, body, {"Host": agentHost, "X-API-Key": str(keys, id), "X-Agent-Key": agentSharedKey, "X-User-Token": token, "X-Trace-Id": asked});
    if r is error || r.statusCode >= 500 || r.statusCode == 404 || r.statusCode == 401 {
        log:printWarn(string `${id} did not answer: ${r is error ? r.message() : r.statusCode.toString()}`);
        return refuse(503, "AGENT_AWAY", "The assistant is not available right now. Everything else works, and nothing was changed.");
    }
    json|error answer = r.getJsonPayload();
    if answer is error || r.statusCode >= 400 {
        return refuse(422, "AGENT_REFUSED", answer is map<json> && answer["message"] is string ? str(answer, "message") : "The assistant could not answer that.");
    }
    Obj out = check answer.ensureType();
    // The id of the agent's own trace in Agent Manager; its tool calls carry the same one into the audit log
    string trace = out["traceId"] is string ? str(out, "traceId") : asked;
    out["traceId"] = trace;
    out["agentId"] = id;
    // What the agent really did, from the audit log and not from what the model says it did
    out["steps"] = check rows(`SELECT at, action, object_type, object_id, outcome, details FROM rental.audit_log WHERE trace_id = ${trace} ORDER BY id`);
    return out;
}
