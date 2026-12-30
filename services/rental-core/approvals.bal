// Agents propose, people decide. A proposal is only a row here; approving runs the same function a person would call, with the approver's own token.
import ballerina/lang.runtime;
import ballerina/log;
import ballerina/time;

type Text record {|
    string en;
    string sv;
|};

type Proposal record {|
    string action;
    string objectType;
    string objectId;
    string approver;            // role
    string? depotId;
    Text title;
    Text why;
    Text now;
    Text proposed;
    Obj values = {};
    json edit = ();
|};

isolated function propose(Person p, Proposal x) returns Obj|error {
    json proposal = {title: x.title, why: x.why, now: x.now, proposed: x.proposed, values: x.values, edit: x.edit};
    Obj? same = check maybe(`SELECT id FROM rental.approval_request WHERE action = ${x.action} AND object_id = ${x.objectId} AND status = 'PENDING'`);
    string? known = same is Obj ? str(same, "id") : ();
    string? trace = p.trace == "" ? () : p.trace;
    // The number is taken and used in one statement: two proposals at the same moment must never share one.
    string id = check insertId(`INSERT INTO rental.approval_request (id, action, object_type, object_id, proposal, reason, proposed_by_agent, proposed_for_sub, approver_role, approver_depot_id, status, trace_id)
        VALUES (coalesce(${known}::text, rental.next_id('approval_request', 'AP-', 5, 1)), ${x.action}, ${x.objectType}, ${x.objectId}, ${proposal.toJsonString()}::jsonb, ${x.why.en}, ${p.agent}, ${p.sub}, ${x.approver}, ${x.depotId}, 'PENDING', ${trace})
        ON CONFLICT (id) DO UPDATE SET proposal = excluded.proposal, reason = excluded.reason, proposed_by_agent = excluded.proposed_by_agent, proposed_for_sub = excluded.proposed_for_sub, trace_id = excluded.trace_id, created_at = now() RETURNING id`);
    check audit(p, "propose." + x.action.toLowerAscii(), x.objectType, x.objectId, "PENDING_APPROVAL", {approvalId: id, approver: x.approver});
    mail(mailTo(x.approver, x.depotId), "Approval needed: " + x.title.en, "A decision is waiting for you", x.why.en, [["Now", x.now.en], ["Proposed", x.proposed.en], ["Proposed by", p.agent ?: p.name]], "Open approvals", "/approvals/" + id, "approval", id);
    return {approvalId: id, status: "PENDING", decidedBy: x.approver, note: "Nothing has changed yet. A person decides."};
}

isolated function mine(Person p) returns string[] => p.role == "rental-admin" ? ["branch-manager", "counter-sales"] : (p.role == "branch-manager" ? ["branch-manager", "counter-sales"] : [p.role]);

isolated function approvals(Person p, boolean all) returns json[]|error => rows(`SELECT a.*, g.name AS agent_name, f.display_name AS proposed_for, d.display_name AS decided_by FROM rental.approval_request a LEFT JOIN rental.agent_registry g ON g.client_id = a.proposed_by_agent LEFT JOIN rental.app_user f ON f.sub = a.proposed_for_sub LEFT JOIN rental.app_user d ON d.sub = a.decided_by_sub
    WHERE a.approver_role = ANY(${mine(p)}) AND (${p.depotId}::text IS NULL OR a.approver_depot_id = ${p.depotId}) AND (${all} OR a.status = 'PENDING') AND a.status <> 'EXPIRED' ORDER BY (a.status = 'PENDING') DESC, coalesce(a.decided_at, a.created_at) DESC LIMIT 60`);

isolated function approval(Person p, string id) returns Obj|error {
    foreach json a in check approvals(p, true) {
        if check a.id == id {
            return a.ensureType();
        }
    }
    check audit(p, "approval.read", "approval_request", id, "DENIED");
    return refuse(404, "NOT_FOUND", id + " not found");
}

isolated function decide(Person p, string id, boolean yes, string? note, decimal? edited) returns json|error {
    check human(p, "approval.decide", id, "approval:decide");
    Obj a = check approval(p, id);
    if a["status"] != "PENDING" {
        return refuse(409, "STATE", "Someone already decided this.");
    }
    if !yes && (note is () || note.trim() == "") {
        return refuse(422, "NOTE", "Say why you reject it. The person who asked sees the reason.");
    }
    if check run(`UPDATE rental.approval_request SET status = ${yes ? "APPROVED" : "REJECTED"}, decided_by_sub = ${p.sub}, decided_at = now(), decision_note = ${note}, edited = ${edited is decimal} WHERE id = ${id} AND status = 'PENDING'`) == 0 {
        return refuse(409, "STATE", "Someone already decided this.");
    }
    json|error result = yes ? execute(p, a, edited) : decline(p, a);
    if result is error {     // nothing was carried out, so the question stays open
        _ = check run(`UPDATE rental.approval_request SET status = 'PENDING', decided_by_sub = NULL, decided_at = NULL, decision_note = NULL, edited = false WHERE id = ${id}`);
        return result;
    }
    check audit(p, yes ? "approval.approve" : "approval.reject", str(a, "objectType"), str(a, "objectId"), "OK", {approvalId: id, action: a["action"], edited, proposedBy: a["proposedByAgent"]});
    return {approval: check approval(p, id), result};
}

isolated function execute(Person p, Obj a, decimal? edited) returns json|error {
    string oid = str(a, "objectId");
    Obj proposal = check a["proposal"].ensureType();
    Obj v = check (proposal["values"] ?: {}).ensureType();
    match a["action"] {
        "BOOKING_CONFIRM" => { return confirmBooking(p, oid); }
        "CREDIT_OVERRIDE" => {
            check human(p, "credit.override", oid, "credit:change");
            return confirmBooking(p, oid, true);
        }
        "BOOKING_EXTEND" => { return applyExtension(p, oid, str(v, "to")); }
        "QUOTE_SEND" => { return sendQuote(p, oid); }
        "DISCOUNT_OVERRIDE" => {
            check human(p, "discount.override", oid, "credit:change");
            if edited is decimal {
                Obj o = check quote(p, oid);
                _ = check editQuote(p, oid, {discountPct: edited, addons: list(o["addons"]), waiver: o["waiver"] == true});
            }
            _ = check run(`UPDATE rental.quote SET discount_approved_by = ${p.sub} WHERE id = ${oid}`);
            return sendQuote(p, oid);
        }
        "ROUTE_DISPATCH" => { return dispatch(p, oid); }
        "DAMAGE_CHARGE" => {
            decimal sum = edited ?: num(v["amount"]);
            return decideDamage(p, oid, sum > 0d, sum);
        }
        "MACHINE_GROUND" => { return ground(p, oid, str(a, "reason")); }
        "INVOICE_ISSUE" => { return issueInvoice(p, oid); }
        "UNIT_REPLACE" => { return swapUnit(p, oid, str(v, "oldUnit"), str(v, "newUnit")); }
    }
    return refuse(422, "ACTION", "Unknown action.");
}

isolated function decline(Person p, Obj a) returns json|error {
    string oid = str(a, "objectId");
    if a["action"] == "BOOKING_EXTEND" {
        _ = check run(`UPDATE rental.booking SET extension_to = NULL WHERE id = ${oid}`);
    } else if a["action"] == "DAMAGE_CHARGE" {
        _ = check run(`UPDATE rental.damage_report SET status = 'ASSESSED' WHERE id = ${oid} AND status = 'CHARGE_PROPOSED'`);
    }
    return ();
}

// ── Proposals, used by the portal and by the agents' propose* tools ───────────────────────────────────────────────────────
isolated function proposeConfirm(Person p, string id) returns Obj|error {
    check need(p, "propose.booking_confirm", id, "booking:request");
    Obj b = check booking(p, id);
    if b["status"] != "REQUESTED" && b["status"] != "RESERVED" {
        return refuse(409, "STATE", id + " is not waiting for a confirmation.");
    }
    if b["submitted"] != true {
        return refuse(409, "NOT_SENT", "The customer has to review and send the request first.");
    }
    return propose(p, {action: "BOOKING_CONFIRM", objectType: "booking", objectId: id, approver: "counter-sales", depotId: opt(b, "depotId"), title: {en: string `Confirm ${id}, ${str(b, "customer")}`, sv: string `Bekräfta ${id}, ${str(b, "customer")}`},
        why: {en: "The customer asks for a confirmation.", sv: "Kunden ber om bekräftelse."}, now: {en: "Requested", sv: "Förfrågan"}, proposed: {en: "Confirm the booking and create the contract", sv: "Bekräfta bokningen och skapa avtalet"}});
}

isolated function proposeCredit(Person p, string id) returns Obj|error {
    check need(p, "propose.credit_override", id, "booking:confirm");
    Obj b = check booking(p, id);
    Obj c = check credit(str(b, "customerId"), b);
    if c["ok"] == true {
        return refuse(409, "STATE", "The booking is inside the credit limit. Confirm it directly.");
    }
    if b["status"] == "REQUESTED" {
        _ = check reserve(p, id);
    }
    string over = kr(num(c["over"]));
    return propose(p, {action: "CREDIT_OVERRIDE", objectType: "booking", objectId: id, approver: "branch-manager", depotId: opt(b, "depotId"), title: {en: string `Credit override: ${id}, ${str(b, "customer")}`, sv: string `Kreditundantag: ${id}, ${str(b, "customer")}`},
        why: {en: string `The booking takes the customer ${over} over the credit limit.`, sv: string `Bokningen gör att kunden överskrider kreditgränsen med ${over}.`}, now: {en: "Reserved, 48 h hold", sv: "Reserverad, 48 h"},
        proposed: {en: "Confirm the booking once, limit unchanged", sv: "Bekräfta bokningen en gång, gränsen ändras inte"}, values: {over: c["over"]}});
}

isolated function proposeSend(Person p, string id, string? why = ()) returns Obj|error {
    check need(p, "propose.quote_send", id, "quote:draft");
    Obj o = check quote(p, id);
    if o["status"] != "DRAFT" {
        return refuse(409, "STATE", id + " is not a draft.");
    }
    decimal pct = num(o["discountPct"]);
    boolean big = pct > 10d && o["discountApprovedBy"] is ();
    string total = kr(num(o["total"]));
    string p100 = pct.round().toString();
    return propose(p, {action: big ? "DISCOUNT_OVERRIDE" : "QUOTE_SEND", objectType: "quote", objectId: id, approver: big ? "branch-manager" : "counter-sales", depotId: opt(o, "depotId"),
        title: big ? {en: string `${p100}% manual discount: ${id}, ${str(o, "customer")}`, sv: string `${p100} % manuell rabatt: ${id}, ${str(o, "customer")}`} : {en: string `Send ${id}, ${str(o, "customer")}`, sv: string `Skicka ${id}, ${str(o, "customer")}`},
        why: {en: why ?: opt(o, "note") ?: "The quote is ready.", sv: why ?: opt(o, "note") ?: "Offerten är klar."}, now: big ? {en: "Draft, above the 10% limit", sv: "Utkast, över gränsen på 10 %"} : {en: "Draft", sv: "Utkast"},
        proposed: big ? {en: string `Allow ${p100}% and send the quote, ${total}`, sv: string `Tillåt ${p100} % och skicka offerten, ${total}`} : {en: string `Send the quote, ${total}`, sv: string `Skicka offerten, ${total}`},
        values: {discountPct: pct, total: o["total"]}, edit: big ? {'field: "discountPct", unit: "%", value: pct, max: 25} : ()});
}

isolated function proposeCharge(Person p, string id) returns Obj|error {
    check need(p, "propose.damage_charge", id, "damage:assess");
    Obj d = check damage(p, id);
    // An agent can call several tools in the same moment. Its assessment may still be on the way: give it some seconds.
    foreach int _ in 0 ..< 20 {
        if p.agent is () || d["status"] != "REPORTED" {
            break;
        }
        runtime:sleep(0.4);
        d = check damage(p, id);
    }
    if d["status"] != "ASSESSED" && d["status"] != "CHARGE_PROPOSED" {
        return refuse(409, "STATE", "Assess the damage first.");
    }
    decimal sum = num(d["proposedCharge"]);
    _ = check run(`UPDATE rental.damage_report SET status = 'CHARGE_PROPOSED' WHERE id = ${id}`);
    boolean covered = d["waiverCovers"] == true;
    return propose(p, {action: "DAMAGE_CHARGE", objectType: "damage_report", objectId: id, approver: "branch-manager", depotId: opt(d, "depotId"),
        title: {en: string `Damage charge: ${str(d, "unitId")}, ${str(d, "customer")}`, sv: string `Skadedebitering: ${str(d, "unitId")}, ${str(d, "customer")}`}, why: {en: opt(d, "cause") ?: str(d, "description"), sv: opt(d, "cause") ?: str(d, "description")},
        now: {en: covered ? "Covered by the damage waiver" : "No charge yet, no damage waiver", sv: covered ? "Täcks av skadereduceringen" : "Ingen debitering ännu, ingen skadereducering"}, proposed: {en: string `Charge ${kr(sum)}`, sv: string `Debitera ${kr(sum)}`},
        values: {amount: sum}, edit: {'field: "amount", unit: "kr", value: sum, max: num(d["estimatedCost"])}});
}

isolated function proposeGround(Person p, string id, string reason) returns Obj|error {
    check need(p, "propose.machine_ground", id, "maintenance:plan");
    Obj u = check unit(p, id);
    if u["status"] == "GROUNDED" {
        return refuse(409, "STATE", id + " is already out of service.");
    }
    string hours = string `${num(u["meterHours"]).round()} h`;
    return propose(p, {action: "MACHINE_GROUND", objectType: "machine_unit", objectId: id, approver: "branch-manager", depotId: opt(u, "depotId"), title: {en: string `Take ${id} out of service`, sv: string `Ta ${id} ur drift`}, why: {en: reason, sv: reason},
        now: {en: string `${str(u, "model")}, ${hours}, can be booked`, sv: string `${str(u, "model")}, ${hours}, går att boka`}, proposed: {en: "Out of service until the work order is done", sv: "Ur drift tills arbetsordern är klar"}});
}

isolated function proposeDispatch(Person p, string id) returns Obj|error {
    check need(p, "propose.route_dispatch", id, "logistics:plan");
    Obj r = check route(p, id);
    if ["DRAFT", "PROPOSED"].indexOf(str(r, "status")) is () {
        return refuse(409, "STATE", id + " is already dispatched.");
    }
    // An agent may not even propose a route that is too heavy or too late. A machine that is not ready is for people to solve.
    string[] broken = from json c in <json[]>check r["conflicts"].ensureType() let json kind = check c.'type where p.agent is string && kind != "MACHINE" select (check c.message).toString();
    if broken.length() > 0 {
        return refuse(409, "CONFLICT", string `${id} cannot be proposed: ${string:'join(" ", ...broken)} Move jobs to the other route with draftRoutePlan, then propose the new routes.`);
    }
    _ = check run(`UPDATE rental.route SET status = 'PROPOSED' WHERE id = ${id}`);
    json[] stops = check r["stops"].ensureType();
    json[] bad = check r["conflicts"].ensureType();
    return propose(p, {action: "ROUTE_DISPATCH", objectType: "route", objectId: id, approver: "branch-manager", depotId: opt(r, "depotId"), title: {en: string `Dispatch ${id}, ${str(r, "driver")}`, sv: string `Skicka ut ${id}, ${str(r, "driver")}`},
        why: {en: string `${stops.length()} stops, ${num(r["totalKm"])} km, ${bad.length() == 0 ? "no conflicts" : bad.length().toString() + " to check"}.`, sv: string `${stops.length()} stopp, ${num(r["totalKm"])} km, ${bad.length() == 0 ? "inga konflikter" : bad.length().toString() + " att kontrollera"}.`},
        now: {en: "Planned for " + str(r, "routeDate"), sv: "Planerad till " + str(r, "routeDate")}, proposed: {en: string `Send ${str(r, "vehicle")} with ${str(r, "driver")}`, sv: string `Skicka ${str(r, "vehicle")} med ${str(r, "driver")}`}, values: {conflicts: bad}});
}

isolated function proposeReplace(Person p, string bookingId, string oldUnit) returns Obj|error {
    check need(p, "propose.unit_replace", bookingId, "logistics:plan", "maintenance:plan");
    Obj b = check booking(p, bookingId);
    Obj f = check one(`SELECT f.id FROM rental.booking k JOIN rental.booking_line l ON l.booking_id = k.id AND l.unit_id = ${oldUnit}, rental.free_units(l.model_id, k.depot_id, k.starts_at, k.ends_at) f WHERE k.id = ${bookingId} LIMIT 1`, "a free unit of the same model");
    string n = str(f, "id");
    return propose(p, {action: "UNIT_REPLACE", objectType: "booking", objectId: bookingId, approver: "counter-sales", depotId: opt(b, "depotId"), title: {en: string `Swap ${oldUnit} for ${n} on ${bookingId}`, sv: string `Byt ${oldUnit} mot ${n} på ${bookingId}`}, why: {en: oldUnit + " is not ready for this rental.", sv: oldUnit + " är inte klar för den här hyran."},
        now: {en: oldUnit, sv: oldUnit}, proposed: {en: n + ", same model", sv: n + ", samma modell"}, values: {oldUnit, newUnit: n}});
}

// ── Extensions ────────────────────────────────────────────────────────────────────────────────────────────────────────────
isolated function requestExtension(Person p, string id, string to) returns Obj|error {
    check need(p, "propose.booking_extend", id, "booking:request");
    Obj b = check booking(p, id);
    if !isDate(to) || to <= check day(b["endsAt"]) || ["CONFIRMED", "READY", "ON_RENT", "RETURN_DUE"].indexOf(str(b, "status")) is () {
        return refuse(422, "DATES", "Choose a new end date after " + check day(b["endsAt"]) + " on a rental that is running.");
    }
    if check extensionBlocked(id, to) {
        return refuse(409, "TAKEN", "The machine is booked by someone else before that date.");
    }
    if p.agent is () && p.customerId is () {
        return applyExtension(p, id, to);
    }
    _ = check run(q(`UPDATE rental.booking SET extension_to = `, finish(to), ` WHERE id = ${id}`));
    string old = check day(b["endsAt"]);
    return propose(p, {action: "BOOKING_EXTEND", objectType: "booking", objectId: id, approver: "counter-sales", depotId: opt(b, "depotId"), title: {en: string `Extend ${id} to ${to}`, sv: string `Förläng ${id} till ${to}`}, why: {en: "The customer needs the machine longer. It is free.", sv: "Kunden behöver maskinen längre. Den är ledig."},
        now: {en: "Ends " + old, sv: "Slutar " + old}, proposed: {en: "Ends " + to, sv: "Slutar " + to}, values: {to}});
}

isolated function extensionBlocked(string id, string to) returns boolean|error => (check maybe(q(`SELECT 1 AS x FROM rental.availability_block o JOIN rental.booking_line l ON l.unit_id = o.unit_id JOIN rental.booking b ON b.id = l.booking_id
    WHERE b.id = ${id} AND coalesce(o.ref_id, '') <> ${id} AND tstzrange(o.starts_at, o.ends_at) && tstzrange(b.ends_at, `, finish(to), ` + interval '2 hours') LIMIT 1`))) is Obj;

isolated function applyExtension(Person p, string id, string to) returns Obj|error {
    check human(p, "booking.extend", id, "booking:manage");
    Obj b = check booking(p, id);
    if !isDate(to) || check extensionBlocked(id, to) {
        return refuse(409, "TAKEN", "The machine is booked by someone else before that date.");
    }
    json[] ls = check b["lines"].ensureType();
    BookingIn input = {'from: check day(b["startsAt"]), to, lines: from json l in ls let Obj o = check l.ensureType() select {modelId: str(o, "modelId")}, projectId: opt(b, "projectId"), delivery: b["fulfilment"] == "DELIVERY", addons: list(b["addons"]), waiver: b["waiver"] == true};
    decimal net = (check estimate(forCustomer(p, str(b, "customerId")), input)).net;
    transaction {
        _ = check run(q(`UPDATE rental.availability_block SET ends_at = `, finish(to), ` WHERE ref_id = ${id}`));
        _ = check run(q(`UPDATE rental.booking SET ends_at = `, finish(to), `, extension_to = NULL, net = ${net}, status = CASE WHEN status = 'RETURN_DUE' THEN 'ON_RENT' ELSE status END WHERE id = ${id}`));
        _ = check run(q(`UPDATE rental.transport_job SET window_start = `, finish(to), `, window_end = `, finish(to), ` + interval '90 minutes', route_id = NULL, stop_order = NULL, status = 'PLANNED' WHERE booking_id = ${id} AND kind = 'PICKUP' AND status IN ('PLANNED','SCHEDULED')`));
        check audit(p, "booking.extend", "booking", id, "OK", {to, net});
        check commit;
    }
    return booking(p, id);
}

// ── Housekeeping: holds run out after 48 hours ────────────────────────────────────────────────────────────────────────────
function init() returns error? {
    _ = start housekeeping();
}

isolated function housekeeping() {
    while true {
        do {
            foreach json x in check rows(`SELECT id FROM rental.booking WHERE status = 'RESERVED' AND hold_expires_at < now()`) {
                string id = str(check x.ensureType(), "id");
                transaction {
                    _ = check run(`UPDATE rental.booking SET status = 'REQUESTED', hold_expires_at = NULL WHERE id = ${id} AND status = 'RESERVED'`);
                    _ = check run(`DELETE FROM rental.availability_block WHERE ref_id = ${id}`);
                    _ = check run(`UPDATE rental.booking_line SET unit_id = NULL WHERE booking_id = ${id}`);
                    check audit((), "booking.hold_expired", "booking", id);
                    check commit;
                }
            }
            _ = check run(`UPDATE rental.booking SET status = 'RETURN_DUE' WHERE status = 'ON_RENT' AND ends_at < now()`);
            _ = check run(`UPDATE rental.invoice SET status = 'OVERDUE' WHERE status = 'ISSUED' AND due_on < current_date`);
        } on fail error e {
            log:printWarn("housekeeping, trying again: " + e.message());
        }
        runtime:sleep(60);
    }
}

isolated function today() returns string => time:utcToString(time:utcAddSeconds(time:utcNow(), 3600)).substring(0, 10);
