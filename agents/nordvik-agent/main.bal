// A Nordvik agent. Which one is decided by its profile (booking, quote, damage, logistics).
//   model -> Agent Manager's gateway (guardrails, budget)     tools -> Nordvik's API gateway (token per person and agent)     traces -> Agent Manager
import ballerina/ai;
import ballerina/http;
import ballerina/lang.runtime;
import ballerina/log;
import ballerina/observe;
import ballerina/time;
import ballerinax/ai.openai;
import ballerinax/amp as _;

configurable string profile = ?;
configurable string sharedKey = ?;          // only rental-core knows it

type ChatRequest record {
    string message;
    string sessionId;
    string lang = "en";
    string? about = ();
};

isolated function chosen() returns Profile|error {
    Profile? p = PROFILES[profile];
    return p ?: error("unknown profile " + profile);
}

isolated ai:Agent? cached = ();

isolated function agent() returns ai:Agent|error {
    lock {
        ai:Agent? a = cached;
        if a is ai:Agent {
            return a;
        }
    }
    Profile p = check chosen();
    ai:ModelProvider model = check new openai:ModelProvider(llmApiKey, openai:GPT_4O_MINI, serviceUrl = string `http://127.0.0.1:${RELAY_PORT}`, maxTokens = 1400, temperature = 0.1, httpVersion = http:HTTP_1_1);
    ai:Agent a = check new ({systemPrompt: {role: p.role, instructions: p.instructions + "\n\n" + COMMON}, model, tools: [check new NordvikToolKit(p.tools)], maxIter: 18});
    lock {
        cached = a;
    }
    return a;
}

// Built at start-up. If the gateway is not up yet, the first question builds it.
function init() {
    foreach int i in 1 ... 5 {
        ai:Agent|error a = agent();
        if a is ai:Agent {
            return;
        }
        log:printWarn("tools not reachable yet", a);
        runtime:sleep(4);
    }
}

service / on new http:Listener(8000, timeout = 180) {
    resource function get health() returns json => {status: "ok", agentId, profile};

    resource function post chat(ChatRequest q, @http:Header {name: "X-Agent-Key"} string key, @http:Header {name: "X-User-Token"} string userToken, @http:Header {name: "X-Trace-Id"} string trace) returns json|http:Response|error {
        string traceId = traced(trace);
        ai:Context|error ctx = person(key, userToken, traceId);
        if ctx is error {
            log:printWarn("refused: " + ctx.message());
            return problem(403, "The agent may not act for this person.");
        }
        time:Utc now = time:utcAddSeconds(time:utcNow(), 3600);
        int weekday = (<int>now[0] / 86400 + 3) % 7;                 // Monday = 0
        string query = string `Context: today is ${day(now, 0)}, tomorrow ${day(now, 1)}, next week is ${day(now, 7 - weekday)} to ${day(now, 11 - weekday)}. ${q.about is string ? "The screen shows " + <string>q.about + ". " : ""}Answer in ${swedish(q.message, q.lang) ? "Swedish" : "English"}, whatever language the tools use.${"\n"}${q.message}`;
        ai:Trace|ai:Error r = (check agent()).run(query, q.sessionId, ctx);
        ai:ChatAssistantMessage|ai:Error out = r is ai:Trace ? r.output : r;
        if out is ai:Error && out.toString().includes("malformed arguments") {        // the model sometimes writes arguments that are not JSON; one fresh attempt
            r = (check agent()).run(query, q.sessionId + "+", ctx);
            out = r is ai:Trace ? r.output : r;
        }
        if out is ai:ChatAssistantMessage {
            return {reply: out.content ?: "", agentId, traceId};
        }
        error? cause = out.cause();
        string why = (out.message() + " " + out.detail().toString() + " " + (cause is error ? cause.toString() : "")).toLowerAscii();
        if why.includes("422") || why.includes("guardrail") {
            return {reply: q.lang == "sv" ? "Stoppat av Agent Managers skyddsregler. Inget har ändrats." : "Stopped by Agent Manager's guardrails. Nothing was changed.", agentId, traceId, blocked: "guardrail"};
        }
        if why.includes("429") || why.includes("rate limit") {
            return {reply: q.lang == "sv" ? "Assistenten har använt timmens budget. Försök igen senare." : "The assistant has used its budget for this hour. Try again later.", agentId, traceId, blocked: "budget"};
        }
        log:printError("agent run failed", out);
        return problem(500, "The agent run failed.");
    }

    // For the audit view: the agent really tries to confirm a booking, with the token it would use. rental-core has to refuse.
    resource function post probe(record {string bookingId;} b, @http:Header {name: "X-Agent-Key"} string key, @http:Header {name: "X-User-Token"} string userToken, @http:Header {name: "X-Trace-Id"} string trace) returns json|http:Response|error {
        string traceId = traced(trace);
        ai:Context|error ctx = person(key, userToken, traceId);
        if ctx is error {
            log:printWarn("refused: " + ctx.message());
            return problem(403, "The agent may not act for this person.");
        }
        if !b.bookingId.matches(re `B-\d{4}-\d{6}`) {
            return problem(422, "Not a booking number.");
        }
        string token = check ctx.getWithType("token");
        http:Response r = check nordvik->post(string `/rental/v1/bookings/${b.bookingId}/confirm`, {}, {"Authorization": "Bearer " + token, "X-Trace-Id": traceId});
        return {agentId, traceId, attempted: "POST /bookings/" + b.bookingId + "/confirm", status: r.statusCode, answer: check r.getJsonPayload()};
    }
}

isolated function person(string key, string userToken, string trace) returns ai:Context|error {
    if key != sharedKey {
        return error("wrong key");
    }
    string token = re `^Bearer `.replace(userToken, "");
    string who = check subject(token);
    Profile p = check chosen();
    ai:Context ctx = new;
    ctx.set("token", check onBehalf(token, p.scopes));
    ctx.set("trace", trace);
    log:printInfo("acting for a person", agent = agentId, onBehalfOf = who, trace = trace);
    return ctx;
}

// One id for the audit log and for Agent Manager's trace: that of the trace this request is recorded in. The caller's id counts only when tracing is off.
isolated function traced(string asked) returns string {
    string id = observe:getSpanContext()["traceId"] ?: "";
    error? tagged = observe:addTagToSpan("nordvik.agent.id", agentId);
    if tagged is error {
        log:printDebug("no span to tag");
    }
    return id.matches(re `0*`) ? asked : id;
}

// The person's own words decide; the portal's language counts when they say nothing about it.
isolated function swedish(string message, string? lang) returns boolean {
    string m = " " + re `[^a-zåäö]+`.replaceAll(message.toLowerAscii(), " ") + " ";
    int sv = re ` (jag|och|en|ett|det|på|för|till|är|vi|kan|behöver|vilka|när|nästa|hur|från|med|finns) `.findAll(m).length() + re `[åäö]`.findAll(m).length();
    int en = re ` (i|and|the|a|an|is|for|to|we|can|need|which|when|next|how|from|with|are|my|what) `.findAll(m).length();
    return sv == en ? lang == "sv" : sv > en;
}

isolated function day(time:Utc now, int plus) returns string => time:utcToString(time:utcAddSeconds(now, plus * 86400)).substring(0, 10);

isolated function problem(int status, string message) returns http:Response {
    http:Response r = new;
    r.statusCode = status;
    r.setJsonPayload({message});
    return r;
}
