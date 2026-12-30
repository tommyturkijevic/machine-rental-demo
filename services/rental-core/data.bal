// Data access. Postgres answers with JSON rows; column names become camelCase.
import ballerina/sql;
import ballerinax/postgresql;
import ballerinax/postgresql.driver as _;

configurable string dbHost = "postgres.rental-data.svc.cluster.local";
configurable string dbPassword = ?;

final postgresql:Client db = check new (dbHost, "rental", dbPassword, "rental", 5432, options = {connectTimeout: 20}, connectionPool = {maxOpenConnections: 12});

public type Refused distinct error<record {|int status; string code;|}>;

isolated function refuse(int status, string code, string message) returns Refused => error Refused(message, status = status, code = code);

type Obj map<json>;

type JsonRow record {|string j;|};

isolated function camel(string s) returns string {
    string[] parts = re `_`.split(s);
    return parts[0] + string:'join("", ...from string p in parts.slice(1) select p.length() == 0 ? "" : p[0].toUpperAscii() + p.substring(1));
}

isolated function camelRow(json row) returns json {
    return row is map<json> ? map from [string, json] [k, v] in row.entries() select [camel(k), v] : row;
}

isolated function rows(sql:ParameterizedQuery q) returns json[]|error {
    stream<JsonRow, sql:Error?> s = db->query(sql:queryConcat(`SELECT row_to_json(t)::text AS j FROM (`, q, `) t`));
    json[] out = [];
    check from JsonRow r in s do {
        out.push(camelRow(check r.j.fromJsonString()));
    };
    return out;
}

isolated function maybe(sql:ParameterizedQuery q) returns Obj?|error {
    json[] r = check rows(q);
    return r.length() == 0 ? () : check r[0].ensureType();
}

isolated function one(sql:ParameterizedQuery q, string what) returns Obj|error {
    Obj? r = check maybe(q);
    return r ?: refuse(404, "NOT_FOUND", what.substring(0, 1).toUpperAscii() + what.substring(1) + " not found");
}

// For INSERT ... RETURNING id: the new row's id.
isolated function insertId(sql:ParameterizedQuery q) returns string|error {
    string id = check db->queryRow(q);
    return id;
}

isolated function run(sql:ParameterizedQuery q) returns int|error {
    sql:ExecutionResult r = check db->execute(q);
    return r.affectedRowCount ?: 0;
}

isolated function nextId(string tab, string prefix, int width, int 'start) returns string|error =>
    str(check one(`SELECT rental.next_id(${tab}, ${prefix}, ${width}::int, ${'start}::int) AS id`, "id"), "id");

isolated function str(Obj o, string k) returns string {
    json v = o[k];
    return v is string ? v : (v is () ? "" : v.toString());
}

isolated function opt(Obj o, string k) returns string? {
    json v = o[k];
    return v is string ? v : ();
}

isolated function num(json v) returns decimal => v is int|float|decimal ? <decimal>v : 0;

isolated function whole(json v) returns int => v is int ? v : (v is float|decimal ? <int>v : 0);

isolated function list(json v) returns string[] => v is json[] ? from json x in v select x.toString() : [];

// 12450 -> "12 450 kr"
isolated function kr(decimal v) returns string {
    string digits = (<int>v.abs().round()).toString();
    string out = "";
    foreach int i in 0 ..< digits.length() {
        out += (i > 0 && (digits.length() - i) % 3 == 0 ? " " : "") + digits[i];
    }
    return (v < 0d ? "-" : "") + out + " kr";
}
