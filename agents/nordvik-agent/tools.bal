// Tools and identity. Tools come from rental-core's MCP server through Nordvik's API gateway. Each call carries a token from ThunderID that
// names two parties: the signed-in person (sub) and this agent (act, client_id). RFC 8693 token exchange; tokens are never logged or shown to the model.
import ballerina/ai;
import ballerina/http;
import ballerina/jwt;
import ballerina/log;
import ballerina/mcp.v2 as mcpv2;
import ballerina/url;

configurable string agentId = ?;            // ThunderID client_id = the agent's one id everywhere
configurable string agentSecret = ?;
configurable string thunderidUrl = "http://thunderid-service.rental-identity.svc.cluster.local:8090";
configurable string issuer = "http://id.nordvik.localhost:8080";
configurable string rentalApi = "http://api.nordvik.localhost/rental";
configurable string gatewayUrl = "http://gateway-runtime.rental-gateway.svc.cluster.local:8080";

const EXCHANGE = "urn:ietf:params:oauth:grant-type:token-exchange";
const ACCESS_TOKEN = "urn:ietf:params:oauth:token-type:access_token";

final http:Client thunderid = check new (thunderidUrl, timeout = 20);
final http:Client nordvik = check new (gatewayUrl, timeout = 60, httpVersion = http:HTTP_1_1);
final jwt:ValidatorConfig & readonly userJwt = {issuer, audience: rentalApi, signatureConfig: {jwksConfig: {url: thunderidUrl + "/oauth2/jwks"}}};

isolated function subject(string token) returns string|error => (check jwt:validate(token, userJwt)).sub ?: error("no subject");

isolated function onBehalf(string userToken, string scope) returns string|error {
    string own = check (check tokenCall({grant_type: "client_credentials", 'resource: rentalApi})).access_token.ensureType();
    map<json> t = check tokenCall({grant_type: EXCHANGE, subject_token: userToken, subject_token_type: ACCESS_TOKEN, actor_token: own, actor_token_type: ACCESS_TOKEN, 'resource: rentalApi, scope});
    return t["access_token"].ensureType();
}

isolated function tokenCall(map<string> form) returns map<json>|error {
    http:Request req = new;
    req.setTextPayload(string:'join("&", ...from [string, string] [k, v] in form.entries() select k + "=" + check url:encode(v, "UTF-8")), "application/x-www-form-urlencoded");
    req.setHeader("Authorization", "Basic " + (agentId + ":" + agentSecret).toBytes().toBase64());
    http:Response res = check thunderid->post("/oauth2/token", req);
    map<json> j = check (check res.getJsonPayload()).ensureType();
    return res.statusCode < 300 ? j : error("Refused by ThunderID: " + (j["error"] ?: res.statusCode).toString());
}

// Only for reading the tool list at start-up; a tool call always needs a person.
isolated function lister() returns mcpv2:StreamableHttpClient|error => new (gatewayUrl + "/rental-mcp/mcp", protocolMode = "legacy", httpConfig = {
    httpVersion: http:HTTP_1_1,
    timeout: 30,
    auth: {tokenUrl: thunderidUrl + "/oauth2/token", clientId: agentId, clientSecret: agentSecret, optionalParams: {"resource": rentalApi}}
});

@ai:AgentTool
isolated function callTool(ai:Context ctx, mcpv2:CallToolParams params) returns string|error {
    string token = check ctx.getWithType("token");
    string trace = check ctx.getWithType("trace");
    http:Response r = check nordvik->post("/rental-mcp/mcp", {jsonrpc: "2.0", id: 1, method: "tools/call", params: {name: params.name, arguments: (params["arguments"] ?: {}).toJson()}},
        {"Authorization": "Bearer " + token, "Accept": "application/json, text/event-stream", "MCP-Protocol-Version": "2025-06-18", "X-Trace-Id": trace});
    string body = check r.getTextPayload();
    if r.statusCode >= 300 {
        log:printWarn("tool call refused", tool = params.name, status = r.statusCode);
        return error(string `Refused by the API gateway (${r.statusCode}). Nothing was done.`);
    }
    int? data = body.indexOf("data:");
    json answer = check (body.startsWith("{") || data is () ? body : re `\r?\n`.split(body.substring(data + 5))[0]).fromJsonString();
    json|error result = answer.result;
    if result !is map<json> {
        return error("The rental system could not answer.");
    }
    json content = result["content"];
    string text = content is json[] ? string:'join("\n", ...from json c in content select (check c.text).toString()) : "";
    return result["isError"] == true ? error("Not done. The rental system answered: " + text) : text;
}

isolated class NordvikToolKit {
    *ai:McpBaseToolKit;
    private final ai:ToolConfig[] & readonly tools;

    isolated function init(string[] names) returns error? {
        map<ai:FunctionTool> offered = {};
        foreach string t in names {
            offered[t] = callTool;
        }
        ai:ToolConfig[] found = check ai:getPermittedMcpToolConfigs(check lister(), {name: agentId, version: "1.0.0"}, offered);
        self.tools = from ai:ToolConfig t in found select {name: t.name, description: t.description, parameters: t.parameters.cloneReadOnly(), caller: t.caller};
    }

    public isolated function getTools() returns ai:ToolConfig[] => self.tools;
}
