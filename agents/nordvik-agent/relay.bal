// Loopback relay between the Ballerina model provider and Agent Manager's gateway (127.0.0.1 only):
//  1. the provider sends "Authorization: Bearer <key>"; the gateway wants the bare key in the API-Key header;
//  2. the provider only knows OpenAI model names; the gateway's upstream (OpenRouter) wants "openai/gpt-4o-mini";
//  4. a stopped answer becomes a plain 422;
//  3. privacy: the gateway restores masked names in the arguments of a tool call, so the tool gets the real text. The
//     agent would send those arguments back in the next model call, unmasked. The relay takes them out.
import ballerina/http;

configurable string llmUrl = "";        // injected by Agent Manager, as is the key
configurable string llmApiKey = "";
configurable string llmModel = "openai/gpt-4o-mini";
const RELAY_PORT = 8099;

final http:Client gateway = check new (llmUrl, httpVersion = http:HTTP_1_1, timeout = 120);

final string:RegExp IDENTIFIERS = re `(SE\d{2}( ?\d{4}){5}|(19|20)?\d{6}[-+]?\d{4}|\d{4}-\d{7}|\d([ \-]?\d){14,18}|[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,})`;
final readonly & string[] FREE_TEXT = ["notes"];

isolated function redact(string s) returns string => IDENTIFIERS.replaceAll(s, "[redacted]");

service / on new http:Listener(RELAY_PORT, host = "127.0.0.1") {
    resource function post [string... path](@http:Header string authorization, @http:Payload map<json> body) returns http:Response|error {
        map<json> out = {...body};
        out["model"] = llmModel;
        if body["messages"] is json[] {
            out["messages"] = from json m in <json[]>body["messages"] select cleaned(m);
        }
        http:Response r = check gateway->post("/" + string:'join("/", ...path), out, {"API-Key": re `^Bearer `.replace(authorization, "")});
        // A guardrail that stops an ANSWER sends its report with a status the model client takes for an answer.
        json|error answer = r.getJsonPayload();
        if r.statusCode < 300 && answer is map<json> && !answer.hasKey("choices") {
            r.statusCode = 422;
        }
        return r;
    }
}

isolated function cleaned(json m) returns json {
    if m !is map<json> || m["tool_calls"] !is json[] {
        return m;
    }
    map<json> copy = {...m};
    copy["tool_calls"] = from json call in <json[]>m["tool_calls"] select cleanedCall(call);
    return copy;
}

isolated function cleanedCall(json call) returns json {
    if call !is map<json> || call["function"] !is map<json> {
        return call;
    }
    map<json> fn = {...<map<json>>call["function"]};
    json args = fn["arguments"];
    json|error parsed = args is string ? args.fromJsonString() : args;
    if parsed is map<json> {
        map<json> kept = map from [string, json] [k, v] in parsed.entries() select [k, FREE_TEXT.indexOf(k) is int ? "[omitted]" : v];
        fn["arguments"] = redact(kept.toJsonString());
    }
    map<json> copy = {...call};
    copy["function"] = fn;
    return copy;
}
