// E-mails. They go to Mailpit in the cluster and nowhere else.
import ballerina/http;
import ballerina/log;

configurable string mailUrl = "http://mailpit.rental-support.svc.cluster.local:8025";
configurable string portalUrl = "http://portal.nordvik.localhost:8080";
final http:Client mailpit = check new (mailUrl, timeout = 5);

isolated function esc(string s) returns string => re `>`.replaceAll(re `<`.replaceAll(re `&`.replaceAll(s, "&amp;"), "&lt;"), "&gt;");

isolated function mail(string? to, string subject, string heading, string text, string[][] facts, string button, string path, string template, string? refId) {
    if to is () || to == "" {
        return;
    }
    string cells = string:'join("", ...from string[] f in facts select string `<tr><td style="padding:8px 20px 8px 0;color:#5a6875">${esc(f[0])}</td><td style="padding:8px 0;font-weight:600;color:#0F2A43">${esc(f[1])}</td></tr>`);
    string html = string `<div style="background:#F3F6F8;padding:32px 12px;font-family:Helvetica,Arial,sans-serif;color:#3B4652"><div style="max-width:560px;margin:auto;background:#fff;border-radius:14px;overflow:hidden">
<div style="background:#0F2A43;color:#fff;padding:22px 32px;font-size:21px;font-weight:800;letter-spacing:.5px">NORDVIK<span style="color:#F2A900"> ●</span></div><div style="height:6px;background:repeating-linear-gradient(-45deg,#F2A900 0 14px,#0F2A43 14px 28px)"></div>
<div style="padding:30px 32px"><h1 style="font-size:23px;margin:0 0 12px;color:#0F2A43">${esc(heading)}</h1><p style="line-height:1.55;margin:0 0 18px">${esc(text)}</p><table style="border-collapse:collapse;font-size:14px;margin-bottom:26px">${cells}</table>
<a href="${portalUrl}${path}" style="background:#0E7C86;color:#fff;text-decoration:none;font-weight:700;padding:13px 22px;border-radius:9px;display:inline-block">${esc(button)}</a></div>
<div style="padding:16px 32px 24px;font-size:12px;color:#5a6875">Nordvik Maskinuthyrning AB · Rätt maskin, rätt tid, rätt plats.<br>Demo: this e-mail is caught by Mailpit. No one outside this computer receives it.</div></div></div>`;
    json|error r = mailpit->post("/api/v1/send", {From: {Email: "no-reply@nordvik.example", Name: "Nordvik Maskinuthyrning"}, To: [{Email: to}], Subject: subject, HTML: html, Text: heading + "\n\n" + text});
    if r is error {
        log:printWarn("e-mail not sent", r);
        return;
    }
    int|error n = run(`INSERT INTO rental.notification (to_email, subject, template, ref_type, ref_id) VALUES (${to}, ${subject}, ${template}, ${template}, ${refId})`);
    if n is error {
        log:printWarn("notification not logged", n);
    }
}

isolated function mailTo(string role, string? depot) returns string? {
    Obj?|error u = maybe(`SELECT email FROM rental.app_user WHERE ${role} = ANY(roles) AND (depot_id = ${depot} OR ${depot}::text IS NULL) ORDER BY (sub LIKE 'nordvik-%') DESC LIMIT 1`);
    return u is Obj ? opt(u, "email") : ();
}
