// Catalogue, availability, prices, quotes, bookings and contracts. Shared by REST and MCP.
import ballerina/sql;
import ballerina/time;
import nordvik/rental_core.pricing;

type LineIn record {
    string modelId;
    int quantity = 1;
};

type BookingIn record {
    string 'from;
    string to;
    LineIn[] lines;
    string? projectId = ();
    string? costCentreId = ();
    string? depotId = ();
    string? customerId = ();
    boolean delivery = true;
    string? siteAddress = ();
    string? notes = ();
    string[] addons = [];
    boolean waiver = false;
    decimal discountPct = 0;
};

isolated function isDate(string s) returns boolean => s.matches(re `\d{4}-\d{2}-\d{2}`) && time:utcFromString(s + "T00:00:00Z") is time:Utc;

isolated function span(string 'from, string to) returns [int, boolean]|error {
    if !isDate('from) || !isDate(to) {
        return refuse(422, "DATES", "Choose a start and end date.");
    }
    time:Utc a = check time:utcFromString('from + "T00:00:00Z");
    int days = <int>(time:utcDiffSeconds(check time:utcFromString(to + "T00:00:00Z"), a) / 86400) + 1;
    if days < 1 {
        return refuse(422, "DATES", "The end date must be after the start date.");
    }
    if days > 365 {
        return refuse(422, "DATES", "The longest rental is one year.");
    }
    boolean friday = (a[0] / 86400 + 4) % 7 == 5;       // 1 January 1970 was a Thursday
    return [days, friday && days > 1 && days <= 4];
}

// The working day runs from 07:00 to 15:00, Swedish time.
isolated function begin(string day) returns sql:ParameterizedQuery => `((${day} || ' 07:00')::timestamp AT TIME ZONE 'Europe/Stockholm')`;

isolated function finish(string day) returns sql:ParameterizedQuery => `((${day} || ' 15:00')::timestamp AT TIME ZONE 'Europe/Stockholm')`;

isolated function q(sql:ParameterizedQuery... parts) returns sql:ParameterizedQuery => sql:queryConcat(...parts);

isolated function depotsOf(Person p) returns string[]|error {
    json[] d = check rows(`SELECT d.id FROM rental.depot d WHERE (${p.customerId}::text IS NULL OR EXISTS (SELECT 1 FROM rental.customer_depot x WHERE x.customer_id = ${p.customerId} AND x.depot_id = d.id))
        AND (${p.depotId}::text IS NULL OR d.id = ${p.depotId}) ORDER BY d.id`);
    return from json x in d select str(check x.ensureType(), "id");
}

isolated function models(Person p, string? category, string? depot, string? text, string? 'from, string? to) returns json[]|error {
    string like = "%" + (text ?: "").trim() + "%";
    string[] depots = depot is string && depot != "" ? [depot] : check depotsOf(p);
    sql:ParameterizedQuery free = 'from is string && to is string && isDate('from) && isDate(to)
        ? q(`(SELECT count(*) FROM rental.free_units(m.id, NULL, `, begin('from), `, `, finish(to), `) f WHERE f.depot_id = ANY(${depots}))`)
        : `(SELECT count(*) FROM rental.machine_unit f WHERE f.model_id = m.id AND f.depot_id = ANY(${depots}) AND f.status = 'AVAILABLE')`;
    return rows(q(`SELECT m.*, c.name_en AS category_en, c.name_sv AS category_sv, `, free, ` AS free FROM rental.machine_model m JOIN rental.category c ON c.id = m.category_id
        WHERE (${category}::text IS NULL OR ${category} = '' OR m.category_id = ${category}) AND (m.name ILIKE ${like} OR m.manufacturer ILIKE ${like} OR c.name_en ILIKE ${like} OR c.name_sv ILIKE ${like}) ORDER BY c.sort, m.daily_rate`));
}

isolated function model(string id) returns Obj|error {
    if (check rows(`SELECT 1 AS n FROM rental.machine_model WHERE id = ${id}`)).length() == 0 {
        return refuse(404, "NOT_FOUND", string `There is no model with the id "${id}". This says nothing about availability. Take the id from searchCatalog and try again.`);
    }
    Obj m = check one(`SELECT m.*, c.name_en AS category_en, c.name_sv AS category_sv FROM rental.machine_model m JOIN rental.category c ON c.id = m.category_id WHERE m.id = ${id}`, "model");
    m["addonList"] = check rows(`SELECT * FROM rental.addon WHERE id = ANY(${list(m["addons"])}) ORDER BY price DESC`);
    return m;
}

isolated function availability(Person p, string modelId, string 'from, string to) returns json|error {
    _ = check span('from, to);
    _ = check model(modelId);
    json[] r = [];
    foreach string d in check depotsOf(p) {
        json[] units = check rows(q(`SELECT id, meter_hours FROM rental.free_units(${modelId}, ${d}, `, begin('from), `, `, finish(to), `)`));
        Obj row = {depotId: d, free: units.length()};
        if p.customerId is () {
            row["units"] = units;           // customers see counts, never unit numbers
        }
        r.push(row);
    }
    return r;
}

isolated function alternatives(Person p, string modelId, string 'from, string to) returns json|error {
    Obj m = check model(modelId);
    json[] similar = from json x in check models(p, str(m, "categoryId"), (), (), 'from, to)
        where x is Obj && x["id"] != modelId && num(x["free"]) > 0d && x["kind"] == m["kind"]
        select {modelId: check x.id, name: check x.name, dailyRate: check x.dailyRate, weeklyRate: check x.weeklyRate, free: check x.free};
    json[] later = [];
    [int, boolean] [days, _] = check span('from, to);
    time:Utc a = check time:utcFromString('from + "T00:00:00Z");
    foreach int k in 1 ... 14 {
        string f = time:utcToString(time:utcAddSeconds(a, k * 86400)).substring(0, 10);
        string t = time:utcToString(time:utcAddSeconds(a, (k + days - 1) * 86400)).substring(0, 10);
        json[] free = check rows(q(`SELECT 1 AS x FROM rental.free_units(${modelId}, NULL, `, begin(f), `, `, finish(t), `) u WHERE u.depot_id = ANY(${check depotsOf(p)})`));
        if free.length() > 0 {
            later.push({'from: f, to: t, free: free.length()});
            break;
        }
    }
    return {similarModels: similar.slice(0, int:min(4, similar.length())), nextFreeDates: later};
}

isolated function calendar(Person p, string 'from, int days, string? depot) returns json|error {
    string d = p.depotId ?: depot ?: "depot-goteborg";
    json[] units = check rows(`SELECT u.id, u.status, m.name AS model, m.kind, c.name_en AS category_en, c.name_sv AS category_sv FROM rental.machine_unit u JOIN rental.machine_model m ON m.id = u.model_id JOIN rental.category c ON c.id = m.category_id WHERE u.depot_id = ${d} ORDER BY c.sort, m.daily_rate, u.id`);
    json[] blocks = check rows(q(`SELECT b.unit_id, b.starts_at, b.ends_at, b.reason, b.ref_id, c.name AS customer FROM rental.availability_block b JOIN rental.machine_unit u ON u.id = b.unit_id LEFT JOIN rental.booking k ON k.id = b.ref_id LEFT JOIN rental.customer_company c ON c.id = k.customer_id
        WHERE u.depot_id = ${d} AND b.ends_at > `, begin('from), ` AND b.starts_at < `, begin('from), ` + make_interval(days => ${days}::int) ORDER BY b.starts_at`));
    return {depotId: d, 'from: 'from, days, units, blocks};
}

// ── Prices ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
isolated function estimate(Person p, BookingIn b) returns pricing:Price|error {
    [int, boolean] [days, weekend] = check span(b.'from, b.to);
    if b.lines.length() == 0 || b.lines.length() > 12 {
        return refuse(422, "LINES", "Choose at least one machine.");
    }
    pricing:Machine[] ms = [];
    foreach LineIn l in b.lines {
        Obj m = check model(l.modelId);
        ms.push({id: l.modelId, name: str(m, "name"), category: str(m, "categoryId"), dailyRate: num(m["dailyRate"]), weeklyRate: num(m["weeklyRate"]), deposit: num(m["deposit"]), quantity: int:max(1, int:min(l.quantity, 10))});
    }
    Obj? agreement = check maybe(`SELECT a.discount_pct FROM rental.customer_company c JOIN rental.price_agreement a ON a.id = c.price_agreement_id WHERE c.id = ${p.customerId ?: b.customerId}`);
    int? zone = ();
    if b.delivery {
        Obj? pr = check maybe(`SELECT zone FROM rental.project WHERE id = ${b.projectId}`);
        zone = pr is () ? 1 : whole(pr["zone"]);
    }
    pricing:Extra[] extras = from json a in check rows(`SELECT id, name, price, per FROM rental.addon WHERE id = ANY(${b.addons}) ORDER BY price DESC`)
        let Obj o = check a.ensureType() select {id: str(o, "id"), name: str(o, "name"), price: num(o["price"]), per: str(o, "per")};
    return pricing:price(ms, days, weekend, agreement is () ? 0 : num(agreement["discountPct"]), zone, extras, b.waiver, b.discountPct);
}

// ── Bookings ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
isolated function bookings(Person p, string? status) returns json[]|error => rows(`SELECT b.id, b.customer_id, c.name AS customer, b.depot_id, b.status, b.starts_at, b.ends_at, b.fulfilment, b.source, b.submitted, b.net, b.deposit, b.created_at, b.extension_to, b.quote_id, b.waiver,
        p.name AS project, k.code || ' ' || k.name AS cost_centre, r.display_name AS requested_by, b.proposed_by_agent, q.status AS quote_status,
        (SELECT json_agg(json_build_object('model', m.name, 'kind', m.kind, 'scale', m.scale, 'unitId', l.unit_id, 'modelId', m.id) ORDER BY l.id) FROM rental.booking_line l JOIN rental.machine_model m ON m.id = l.model_id WHERE l.booking_id = b.id) AS lines
    FROM rental.booking b JOIN rental.customer_company c ON c.id = b.customer_id LEFT JOIN rental.project p ON p.id = b.project_id LEFT JOIN rental.cost_centre k ON k.id = b.cost_centre_id LEFT JOIN rental.app_user r ON r.sub = b.requested_by_sub LEFT JOIN rental.quote q ON q.id = b.quote_id
    WHERE (${p.customerId}::text IS NULL OR b.customer_id = ${p.customerId}) AND (${p.depotId}::text IS NULL OR b.depot_id = ${p.depotId}) AND (${status}::text IS NULL OR b.status = ANY(string_to_array(${status}, ',')))
        AND (b.submitted OR ${p.customerId}::text IS NOT NULL) AND (${p.role} <> 'customer-orderer' OR b.requested_by_sub = ${p.sub} OR b.project_id IN (SELECT project_id FROM rental.booking WHERE requested_by_sub = ${p.sub}))
    ORDER BY (b.status = 'REQUESTED') DESC, CASE WHEN b.status = 'REQUESTED' THEN b.created_at END DESC, b.starts_at DESC`);

isolated function booking(Person p, string id) returns Obj|error {
    Obj b = check one(`SELECT b.*, c.name AS customer, c.credit_limit, a.discount_pct AS agreement_pct, p.name AS project, p.zone, p.lat, p.lon, k.code || ' ' || k.name AS cost_centre, u.display_name AS requested_by, d.name AS depot, q.status AS quote_status
        FROM rental.booking b JOIN rental.customer_company c ON c.id = b.customer_id JOIN rental.depot d ON d.id = b.depot_id LEFT JOIN rental.price_agreement a ON a.id = c.price_agreement_id LEFT JOIN rental.project p ON p.id = b.project_id
        LEFT JOIN rental.cost_centre k ON k.id = b.cost_centre_id LEFT JOIN rental.app_user u ON u.sub = b.requested_by_sub LEFT JOIN rental.quote q ON q.id = b.quote_id WHERE b.id = ${id}`, "booking " + id);
    check inScope(p, opt(b, "depotId"), opt(b, "customerId"), "booking.read", id);
    b["lines"] = check rows(`SELECT l.id, l.model_id, l.unit_id, l.quantity, m.name AS model, m.kind, m.scale, m.deposit, u.meter_hours, m.tank_litres FROM rental.booking_line l JOIN rental.machine_model m ON m.id = l.model_id LEFT JOIN rental.machine_unit u ON u.id = l.unit_id WHERE l.booking_id = ${id} ORDER BY l.id`);
    b["transport"] = check rows(`SELECT id, kind, address, window_start, window_end, status, signed_by, completed_at, fail_reason FROM rental.transport_job WHERE booking_id = ${id} ORDER BY window_start`);
    b["contract"] = check maybe(`SELECT k.id, k.terms_version, k.deposit_amount, k.accepted_at, u.display_name AS accepted_by, d.status AS deposit_status FROM rental.rental_contract k LEFT JOIN rental.app_user u ON u.sub = k.accepted_by_sub LEFT JOIN rental.deposit d ON d.contract_id = k.id WHERE k.booking_id = ${id}`);
    b["inspections"] = check rows(`SELECT i.id, i.unit_id, i.kind, i.meter_hours, i.fuel_level_pct, i.performed_at, (SELECT json_agg(json_build_object('id', f.id, 'side', f.side) ORDER BY f.id) FROM rental.condition_photo f WHERE f.inspection_id = i.id) AS photos FROM rental.inspection i WHERE i.booking_id = ${id} ORDER BY i.performed_at`);
    b["invoices"] = p.role == "customer-orderer" ? [] : check rows(`SELECT id, status, gross FROM rental.invoice WHERE booking_id = ${id} AND (status NOT IN ('DRAFT','APPROVED') OR ${p.customerId}::text IS NULL)`);
    if p.customerId is () {
        b["credit"] = check credit(str(b, "customerId"), b);
        b["approvals"] = check rows(`SELECT id, action, status FROM rental.approval_request WHERE object_id = ${id} AND status = 'PENDING'`);
    } else {
        _ = b.removeIfHasKey("creditLimit");
    }
    return b;
}

isolated function credit(string customerId, Obj b) returns Obj|error {
    Obj e = check one(`SELECT c.credit_limit, e.open_invoices, e.confirmed_bookings, e.deposits FROM rental.exposure e JOIN rental.customer_company c ON c.id = e.customer_id WHERE e.customer_id = ${customerId}`, "customer");
    decimal exposure = num(e["openInvoices"]) + num(e["confirmedBookings"]) + num(e["deposits"]);
    boolean counted = ["REQUESTED", "RESERVED", "CANCELLED"].indexOf(str(b, "status")) is ();
    decimal amount = counted ? 0 : num(b["net"]) * 1.25 + num(b["deposit"]);
    decimal after = exposure + amount;
    decimal max = num(e["creditLimit"]);
    return {creditLimit: max, exposure, thisBooking: amount, after, over: decimal:max(0, after - max), ok: after <= max, openInvoices: e["openInvoices"], confirmedBookings: e["confirmedBookings"], deposits: e["deposits"]};
}

isolated function createBooking(Person p, BookingIn b, boolean submitted) returns Obj|error {
    string customer = p.customerId ?: b.customerId ?: "";
    string? projectId = b.projectId;
    if projectId is () || projectId == "" {
        return refuse(422, "PROJECT", "Choose a project.");
    }
    if b.costCentreId is () || b.costCentreId == "" {
        return refuse(422, "COST_CENTRE", "Choose a cost centre.");
    }
    Obj pr = check one(`SELECT * FROM rental.project WHERE id = ${projectId} AND customer_id = ${customer}`, "project");
    _ = check one(`SELECT id FROM rental.cost_centre WHERE id = ${b.costCentreId} AND customer_id = ${customer}`, "cost centre");
    string[] mine = check depotsOf(forCustomer(p, customer));
    string? wanted = b.depotId;
    string depot = wanted is string && mine.indexOf(wanted) is int ? wanted : (mine.length() > 0 ? mine[0] : "");
    pricing:Price price = check estimate(forCustomer(p, customer), b);
    foreach LineIn l in b.lines {
        json[] free = check rows(q(`SELECT id FROM rental.free_units(${l.modelId}, ${depot}, `, begin(b.'from), `, `, finish(b.to), `)`));
        if free.length() < l.quantity {
            return refuse(409, "NOT_AVAILABLE", "This machine is not available for these dates. See alternatives below.");
        }
    }
    string address = b.siteAddress ?: str(pr, "siteAddress");
    string id;
    transaction {
        id = check nextId("booking", "B-2027-", 6, 124);
        _ = check run(q(`INSERT INTO rental.booking (id, customer_id, depot_id, project_id, cost_centre_id, status, starts_at, ends_at, fulfilment, site_address, requested_by_sub, notes, source, submitted, proposed_by_agent, addons, waiver, net, deposit)
            VALUES (${id}, ${customer}, ${depot}, ${projectId}, ${b.costCentreId}, 'REQUESTED', `, begin(b.'from), `, `, finish(b.to), `, ${b.delivery ? "DELIVERY" : "CUSTOMER_PICKUP"}, ${b.delivery ? address : ()}, ${p.sub}, ${b.notes},
            ${p.agent is string ? "ASSISTANT" : (p.customerId is string ? "PORTAL" : "COUNTER")}, ${submitted}, ${p.agent}, ${b.addons}, ${b.waiver}, ${price.net}, ${price.deposit})`));
        foreach LineIn l in b.lines {
            foreach int _ in 1 ... int:max(1, l.quantity) {
                _ = check run(`INSERT INTO rental.booking_line (booking_id, model_id, daily_rate, weekly_rate) SELECT ${id}, id, daily_rate, weekly_rate FROM rental.machine_model WHERE id = ${l.modelId}`);
            }
        }
        check audit(p, submitted ? "booking.request" : "booking.draft", "booking", id, "OK", {net: price.net});
        check commit;
    }
    return booking(p, id);
}

// The customer reviews what the assistant prepared, changes what they like and sends it.
isolated function submitBooking(Person p, string id, BookingIn b) returns Obj|error {
    check human(p, "booking.submit", id, "booking:request");
    Obj old = check booking(p, id);
    if old["status"] != "REQUESTED" || old["submitted"] == true {
        return refuse(409, "STATE", "This request is already sent.");
    }
    pricing:Price price = check estimate(p, b);
    Obj pr = check one(`SELECT site_address FROM rental.project WHERE id = ${b.projectId} AND customer_id = ${p.customerId}`, "project");
    transaction {
        _ = check run(q(`UPDATE rental.booking SET submitted = true, project_id = ${b.projectId}, cost_centre_id = ${b.costCentreId}, starts_at = `, begin(b.'from), `, ends_at = `, finish(b.to), `, fulfilment = ${b.delivery ? "DELIVERY" : "CUSTOMER_PICKUP"},
            site_address = ${b.delivery ? b.siteAddress ?: str(pr, "siteAddress") : ()}, notes = ${b.notes}, addons = ${b.addons}, waiver = ${b.waiver}, net = ${price.net}, deposit = ${price.deposit}, created_at = now() WHERE id = ${id}`));
        _ = check run(`DELETE FROM rental.booking_line WHERE booking_id = ${id}`);
        foreach LineIn l in b.lines {
            foreach int _ in 1 ... int:max(1, l.quantity) {
                _ = check run(`INSERT INTO rental.booking_line (booking_id, model_id, daily_rate, weekly_rate) SELECT ${id}, id, daily_rate, weekly_rate FROM rental.machine_model WHERE id = ${l.modelId}`);
            }
        }
        check audit(p, "booking.request", "booking", id, "OK", {net: price.net});
        check commit;
    }
    return booking(p, id);
}

isolated function reserve(Person p, string id) returns Obj|error {
    Obj b = check booking(p, id);
    if b["status"] == "RESERVED" {
        return b;
    }
    if b["status"] != "REQUESTED" {
        return refuse(409, "STATE", "Only a requested booking can be reserved.");
    }
    transaction {
        check hold(id);
        _ = check run(`UPDATE rental.booking SET status = 'RESERVED', hold_expires_at = now() + interval '48 hours' WHERE id = ${id} AND status = 'REQUESTED'`);
        check audit(p, "booking.reserve", "booking", id);
        check commit;
    }
    return booking(p, id);
}

isolated function hold(string id) returns error? {
    Obj|error n = one(`SELECT rental.reserve_units(${id}) AS n`, "booking");
    if n is error {
        return n.toString().includes("NO_UNIT_FREE") || n.toString().includes("exclusion")
            ? refuse(409, "TAKEN", "Someone just reserved the last unit. Choose other dates or a similar machine.") : n;
    }
}

// A person confirms. Over the credit limit it stays reserved until the branch manager has approved an override.
isolated function confirmBooking(Person p, string id, boolean override = false) returns Obj|error {
    check human(p, "booking.confirm", id, "booking:confirm");
    Obj b = check booking(p, id);
    string status = str(b, "status");
    if ["REQUESTED", "RESERVED"].indexOf(status) is () || b["submitted"] != true {
        return refuse(409, "STATE", "This booking cannot be confirmed from status " + status + ".");
    }
    Obj c = check credit(str(b, "customerId"), b);
    if c["ok"] != true && !override {
        return refuse(409, "CREDIT_LIMIT", string `This booking puts ${str(b, "customer")} ${kr(num(c["over"]))} over the credit limit. Route a credit override to the branch manager.`);
    }
    string k = "K-" + id.substring(2);
    transaction {
        check hold(id);
        if check run(`UPDATE rental.booking SET status = 'CONFIRMED', approved_by_sub = ${p.sub}, hold_expires_at = NULL WHERE id = ${id} AND status IN ('REQUESTED','RESERVED')`) == 0 {
            fail refuse(409, "STATE", "This booking was changed by someone else.");
        }
        _ = check run(`INSERT INTO rental.rental_contract (id, booking_id, terms_version, deposit_amount) VALUES (${k}, ${id}, '2026-1', ${num(b["deposit"])}) ON CONFLICT DO NOTHING`);
        _ = check run(`INSERT INTO rental.deposit (id, contract_id, amount, status) VALUES (${"DEP-" + id.substring(2)}, ${k}, ${num(b["deposit"])}, 'HELD') ON CONFLICT DO NOTHING`);
        if b["fulfilment"] == "DELIVERY" {
            foreach string kind in ["DELIVERY", "PICKUP"] {
                string job = check nextId("transport_job", "TJ-", 5, 100);
                _ = check run(`INSERT INTO rental.transport_job (id, booking_id, kind, address, window_start, window_end, status, km)
                    SELECT ${job}, b.id, ${kind}, b.site_address, CASE WHEN ${kind} = 'DELIVERY' THEN b.starts_at ELSE b.ends_at END, CASE WHEN ${kind} = 'DELIVERY' THEN b.starts_at ELSE b.ends_at END + interval '90 minutes', 'PLANNED', p.zone * 5.2
                    FROM rental.booking b JOIN rental.project p ON p.id = b.project_id WHERE b.id = ${id}`);
            }
        }
        check audit(p, "booking.confirm", "booking", id, "OK", {override});
        check commit;
    }
    Obj? u = check maybe(`SELECT email FROM rental.app_user WHERE sub = ${str(b, "requestedBySub")}`);
    mail(u is Obj ? opt(u, "email") : (), string `Booking ${id} is confirmed`, "Your booking is confirmed", "The contract is ready in the portal.", [["Booking", id], ["Project", str(b, "project")], ["Total excl. VAT", kr(num(b["net"]))], ["Deposit", kr(num(b["deposit"]))]], "See the booking", "/bookings/" + id, "booking", id);
    return booking(p, id);
}

isolated function cancelBooking(Person p, string id) returns Obj|error {
    check human(p, "booking.cancel", id, p.customerId is string ? "booking:request" : "booking:manage");
    _ = check booking(p, id);
    transaction {
        if check run(`UPDATE rental.booking SET status = 'CANCELLED' WHERE id = ${id} AND status IN ('REQUESTED','RESERVED','CONFIRMED','READY')`) == 0 {
            fail refuse(409, "STATE", "A machine that is on site cannot be cancelled.");
        }
        _ = check run(`DELETE FROM rental.availability_block WHERE ref_id = ${id}`);
        _ = check run(`DELETE FROM rental.transport_job WHERE booking_id = ${id} AND status IN ('PLANNED','SCHEDULED')`);
        _ = check run(`UPDATE rental.deposit SET status = 'RELEASED', settled_at = now() WHERE contract_id = ${"K-" + id.substring(2)}`);
        check audit(p, "booking.cancel", "booking", id);
        check commit;
    }
    return booking(p, id);
}

isolated function acceptContract(Person p, string id) returns Obj|error {
    check human(p, "contract.accept", id, "quote:accept");
    Obj b = check booking(p, id);
    if check run(`UPDATE rental.rental_contract SET accepted_by_sub = ${p.sub}, accepted_at = now() WHERE booking_id = ${id} AND accepted_at IS NULL`) == 0 {
        return refuse(409, "STATE", "There is no contract waiting for " + str(b, "id") + ".");
    }
    check audit(p, "contract.accept", "booking", id);
    return booking(p, id);
}

// ── Quotes ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
isolated function quotes(Person p) returns json[]|error => rows(`SELECT q.*, c.name AS customer, p.name AS project, u.display_name AS created_by, (SELECT string_agg(l.description, ' + ' ORDER BY l.id) FROM rental.quote_line l WHERE l.quote_id = q.id AND l.line_type = 'RENTAL') AS machines
    FROM rental.quote q JOIN rental.customer_company c ON c.id = q.customer_id LEFT JOIN rental.project p ON p.id = q.project_id LEFT JOIN rental.app_user u ON u.sub = q.created_by_sub
    WHERE (${p.customerId}::text IS NULL OR (q.customer_id = ${p.customerId} AND q.status <> 'DRAFT')) AND (${p.depotId}::text IS NULL OR q.depot_id = ${p.depotId}) ORDER BY array_position(ARRAY['DRAFT','SENT','ACCEPTED','DECLINED','EXPIRED'], q.status), q.created_at DESC`);

isolated function quote(Person p, string id) returns Obj|error {
    Obj o = check one(`SELECT q.*, c.name AS customer, a.discount_pct AS agreement_pct, p.name AS project, p.zone, u.display_name AS created_by FROM rental.quote q JOIN rental.customer_company c ON c.id = q.customer_id LEFT JOIN rental.price_agreement a ON a.id = c.price_agreement_id
        LEFT JOIN rental.project p ON p.id = q.project_id LEFT JOIN rental.app_user u ON u.sub = q.created_by_sub WHERE q.id = ${id}`, "quote " + id);
    check inScope(p, opt(o, "depotId"), opt(o, "customerId"), "quote.read", id);
    if p.customerId is string && o["status"] == "DRAFT" {
        return refuse(404, "NOT_FOUND", "quote not found");
    }
    o["lines"] = check rows(`SELECT l.*, m.kind, m.scale FROM rental.quote_line l LEFT JOIN rental.machine_model m ON m.id = l.model_id WHERE l.quote_id = ${id} ORDER BY l.id`);
    if p.customerId is () {
        o["suggestions"] = check suggestions(str(o, "customerId"), from json l in check rows(`SELECT model_id FROM rental.quote_line WHERE quote_id = ${id} AND line_type = 'RENTAL'`) select str(check l.ensureType(), "modelId"));
        o["approvals"] = check rows(`SELECT id, action, status FROM rental.approval_request WHERE object_id = ${id} AND status = 'PENDING'`);
    } else {
        _ = o.removeIfHasKey("agentReasons");
        _ = o.removeIfHasKey("note");
    }
    return o;
}

// Add-ons that fit the machines, plus the damage waiver, each with a reason.
isolated function suggestions(string customerId, string[] modelIds) returns json[]|error {
    json[] s = check rows(`SELECT DISTINCT a.id, a.name, a.name_en, a.price, a.per, a.reason_en, a.reason_sv FROM rental.addon a JOIN rental.machine_model m ON a.id = ANY(m.addons) WHERE m.id = ANY(${modelIds}) ORDER BY a.price DESC`);
    Obj h = check one(`SELECT count(*) AS n FROM rental.damage_report d JOIN rental.booking b ON b.id = d.booking_id WHERE b.customer_id = ${customerId} AND NOT b.waiver`, "history");
    int n = whole(h["n"]);
    s.push({id: "waiver", name: "Skadereducering 8 %", nameEn: "Damage waiver 8%", price: (), per: "PCT", reasonEn: n > 0 ? string `${n} damage reports on earlier rentals without a waiver.` : "Covers minor damage on site.", reasonSv: n > 0 ? string `${n} skaderapporter på tidigare hyror utan skadereducering.` : "Täcker mindre skador på plats."});
    return s;
}

isolated function writeQuote(string id, pricing:Price price, string[] addons, boolean waiver, decimal discountPct) returns error? {
    _ = check run(`DELETE FROM rental.quote_line WHERE quote_id = ${id}`);
    foreach pricing:Line l in price.lines {
        _ = check run(`INSERT INTO rental.quote_line (quote_id, line_type, model_id, description, quantity, days, unit_price, amount) VALUES (${id}, ${l.lineType}, ${l.modelId}, ${l.description}, ${l.quantity}, ${l.days}, ${l.unitPrice}, ${l.amount})`);
    }
    _ = check run(`UPDATE rental.quote SET discount_approved_by = CASE WHEN ${discountPct} <= discount_pct THEN discount_approved_by END, addons = ${addons}, waiver = ${waiver}, discount_pct = ${discountPct}, subtotal = ${price.net + price.discount}, total = ${price.net} WHERE id = ${id}`);
}

type QuoteEdit record {
    string[] addons = [];
    boolean waiver = false;
    decimal discountPct = 0;
    string? note = ();
    json[] reasons = [];
};

isolated function draftQuote(Person p, string bookingId, QuoteEdit e) returns Obj|error {
    Obj b = check booking(p, bookingId);
    if ["REQUESTED", "RESERVED"].indexOf(str(b, "status")) is () {
        return refuse(409, "STATE", "A quote is made from an open request.");
    }
    BookingIn input = check inputOf(b, e);
    pricing:Price price = check estimate(forCustomer(p, str(b, "customerId")), input);
    Obj? have = check maybe(`SELECT id, status FROM rental.quote WHERE booking_id = ${bookingId} AND status IN ('DRAFT','SENT') ORDER BY created_at DESC LIMIT 1`);
    if have is Obj && have["status"] == "SENT" {
        return refuse(409, "STATE", str(have, "id") + " is already sent for this request.");
    }
    string id;
    transaction {
        id = have is Obj ? str(have, "id") : check nextId("quote", "Q-2027-", 4, 42);
        _ = check run(`INSERT INTO rental.quote (id, customer_id, depot_id, project_id, status, valid_until, created_by_sub, proposed_by_agent, booking_id, starts_at, ends_at, note, agent_reasons)
            SELECT ${id}, customer_id, depot_id, project_id, 'DRAFT', current_date + 14, ${p.sub}, ${p.agent}, id, starts_at, ends_at, ${e.note}, ${e.reasons.toJsonString()}::jsonb FROM rental.booking WHERE id = ${bookingId}
            ON CONFLICT (id) DO UPDATE SET proposed_by_agent = excluded.proposed_by_agent, note = excluded.note, agent_reasons = excluded.agent_reasons`);
        check writeQuote(id, price, input.addons, input.waiver, input.discountPct);
        _ = check run(`UPDATE rental.booking SET quote_id = ${id} WHERE id = ${bookingId}`);
        check audit(p, "quote.draft", "quote", id, "OK", {total: price.net});
        check commit;
    }
    return quote(p, id);
}

isolated function day(json at) returns string|error => str(check one(`SELECT to_char(${at.toString()}::timestamptz AT TIME ZONE 'Europe/Stockholm', 'YYYY-MM-DD') AS d`, "date"), "d");

isolated function inputOf(Obj b, QuoteEdit e) returns BookingIn|error {
    json[] ls = check b["lines"].ensureType();
    string[] known = from json a in check rows(`SELECT id FROM rental.addon`) select str(check a.ensureType(), "id");
    return {'from: check day(b["startsAt"]), to: check day(b["endsAt"]), lines: from json l in ls let Obj o = check l.ensureType() where opt(o, "modelId") is string select {modelId: str(o, "modelId"), quantity: whole(o["quantity"])},
        projectId: opt(b, "projectId"), delivery: b["fulfilment"] is () ? true : b["fulfilment"] == "DELIVERY", addons: from string a in e.addons where known.indexOf(a) is int select a, waiver: e.waiver || e.addons.indexOf("waiver") is int, discountPct: decimal:max(0, decimal:min(e.discountPct, 40))};
}

isolated function editQuote(Person p, string id, QuoteEdit e) returns Obj|error {
    Obj o = check quote(p, id);
    if o["status"] != "DRAFT" {
        return refuse(409, "STATE", "Only a draft can be changed.");
    }
    BookingIn input = check inputOf(o, e);
    pricing:Price price = check estimate(forCustomer(p, str(o, "customerId")), input);
    transaction {
        check writeQuote(id, price, input.addons, input.waiver, input.discountPct);
        check audit(p, "quote.edit", "quote", id, "OK", {total: price.net, discountPct: input.discountPct});
        check commit;
    }
    return quote(p, id);
}

isolated function sendQuote(Person p, string id) returns Obj|error {
    check human(p, "quote.send", id, "quote:send");
    Obj o = check quote(p, id);
    if num(o["discountPct"]) > pricing:DISCOUNT_LIMIT && o["discountApprovedBy"] is () && p.scopes.indexOf("credit:change") is () {
        return refuse(409, "NEEDS_APPROVAL", "A manual discount above 10% needs the branch manager.");
    }
    if check run(`UPDATE rental.quote SET status = 'SENT', valid_until = current_date + 14, discount_approved_by = CASE WHEN discount_pct > 10 THEN coalesce(discount_approved_by, ${p.sub}) END WHERE id = ${id} AND status = 'DRAFT'`) == 0 {
        return refuse(409, "STATE", "Only a draft can be sent.");
    }
    _ = check run(`UPDATE rental.approval_request SET status = 'EXPIRED' WHERE object_id = ${id} AND status = 'PENDING' AND action = 'QUOTE_SEND'`);
    check audit(p, "quote.send", "quote", id, "OK", {total: o["total"]});
    Obj? u = check maybe(`SELECT email FROM rental.app_user WHERE customer_id = ${str(o, "customerId")} AND 'customer-admin' = ANY(roles) ORDER BY (sub LIKE 'nordvik-%') DESC LIMIT 1`);
    json[] ls = check o["lines"].ensureType();
    mail(u is Obj ? opt(u, "email") : (), string `Quote ${id} from Nordvik`, "Your quote is ready", string `${str(o, "createdBy")} at Depot Göteborg has prepared a quote for ${str(o, "project")}.`, [...from json l in ls let Obj x = check l.ensureType() select [str(x, "description"), kr(num(x["amount"]))], ["Total excl. VAT", kr(num(o["total"]))]], "Open the quote", "/quotes/" + id, "quote", id);
    return quote(p, id);
}

isolated function answerQuote(Person p, string id, boolean accept) returns Obj|error {
    check human(p, accept ? "quote.accept" : "quote.decline", id, "quote:accept");
    Obj o = check quote(p, id);
    string? bid = opt(o, "bookingId");
    transaction {
        if check run(`UPDATE rental.quote SET status = ${accept ? "ACCEPTED" : "DECLINED"} WHERE id = ${id} AND status = 'SENT' AND valid_until >= current_date`) == 0 {
            fail refuse(409, "STATE", "This quote can no longer be answered.");
        }
        if accept {
            Obj sum = check one(`SELECT q.total, coalesce(sum(m.deposit * l.quantity), 0) AS deposit FROM rental.quote q JOIN rental.quote_line l ON l.quote_id = q.id LEFT JOIN rental.machine_model m ON m.id = l.model_id WHERE q.id = ${id} GROUP BY q.total`, "quote");
            if bid is () {
                bid = check nextId("booking", "B-2027-", 6, 124);
                _ = check run(`INSERT INTO rental.booking (id, customer_id, depot_id, project_id, cost_centre_id, quote_id, status, starts_at, ends_at, fulfilment, site_address, requested_by_sub, source, net, deposit)
                    SELECT ${bid}, q.customer_id, q.depot_id, q.project_id, (SELECT id FROM rental.cost_centre c WHERE c.customer_id = q.customer_id ORDER BY code LIMIT 1), q.id, 'REQUESTED', q.starts_at, q.ends_at, 'DELIVERY', p.site_address, ${p.sub}, 'QUOTE', ${num(sum["total"])}, ${num(sum["deposit"])}
                    FROM rental.quote q LEFT JOIN rental.project p ON p.id = q.project_id WHERE q.id = ${id}`);
                _ = check run(`INSERT INTO rental.booking_line (booking_id, model_id, daily_rate, weekly_rate) SELECT ${bid}, m.id, m.daily_rate, m.weekly_rate FROM rental.quote_line l JOIN rental.machine_model m ON m.id = l.model_id WHERE l.quote_id = ${id}`);
                _ = check run(`UPDATE rental.quote SET booking_id = ${bid} WHERE id = ${id}`);
            } else {
                _ = check run(`UPDATE rental.booking b SET net = ${num(sum["total"])}, waiver = q.waiver, addons = q.addons, quote_id = q.id FROM rental.quote q WHERE q.id = ${id} AND b.id = ${bid}`);
            }
        }
        check audit(p, accept ? "quote.accept" : "quote.decline", "quote", id, "OK", {bookingId: bid});
        check commit;
    }
    return quote(p, id);
}
