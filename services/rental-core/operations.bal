// The yard: inspections, photos, damage, service, transport and invoices. Shared by REST and MCP.
import ballerina/file;
import ballerina/io;
import ballerina/lang.array;
import ballerina/sql;
import ballerina/uuid;
import nordvik/rental_core.pricing;

configurable string photoDir = "/data/photos";
configurable string seedPhotoDir = "/app/photos";

// ── Units and inspections ─────────────────────────────────────────────────────────────────────────────────────────────────
isolated function units(Person p, string? depot, string? status) returns json[]|error => rows(`SELECT u.id, u.model_id, u.depot_id, u.status, u.meter_hours, u.fuel_level_pct, u.next_service_due_hours, u.year, m.name AS model, m.kind, m.scale, m.category_id, m.heavy,
        b.id AS booking_id, c.name AS customer, b.ends_at FROM rental.machine_unit u JOIN rental.machine_model m ON m.id = u.model_id
        LEFT JOIN LATERAL (SELECT k.* FROM rental.booking_line l JOIN rental.booking k ON k.id = l.booking_id WHERE l.unit_id = u.id AND k.status IN ('CONFIRMED','READY','ON_RENT','RETURN_DUE') ORDER BY k.starts_at LIMIT 1) b ON true LEFT JOIN rental.customer_company c ON c.id = b.customer_id
    WHERE (${p.depotId ?: depot}::text IS NULL OR u.depot_id = ${p.depotId ?: depot}) AND (${status}::text IS NULL OR u.status = ${status}) ORDER BY m.category_id, u.id`);

isolated function unit(Person p, string id) returns Obj|error {
    Obj u = check one(`SELECT u.*, m.name AS model, m.kind, m.scale, m.tank_litres, m.service_interval_hours, m.extra_hour_rate FROM rental.machine_unit u JOIN rental.machine_model m ON m.id = u.model_id WHERE u.id = ${id}`, "unit " + id);
    check inScope(p, opt(u, "depotId"), (), "unit.read", id);
    u["damage"] = check rows(`SELECT id, description, severity, status, reported_at, estimated_cost FROM rental.damage_report WHERE unit_id = ${id} ORDER BY reported_at DESC`);
    u["workOrders"] = check rows(`SELECT id, kind, status, priority, scheduled_start, scheduled_end, completed_at, notes, proposed_by_agent FROM rental.work_order WHERE unit_id = ${id} ORDER BY coalesce(scheduled_start, now()) DESC`);
    u["rentals"] = check rows(`SELECT b.id, b.status, b.starts_at, b.ends_at FROM rental.booking b JOIN rental.booking_line l ON l.booking_id = b.id WHERE l.unit_id = ${id} ORDER BY b.starts_at DESC LIMIT 8`);
    return u;
}

isolated function inspection(Person p, string id) returns Obj|error {
    Obj i = check one(`SELECT i.*, b.customer_id, b.depot_id, b.waiver, b.starts_at, b.ends_at, c.name AS customer, pr.name AS project, m.name AS model, m.kind AS machine_kind, m.scale, m.tank_litres, u.display_name AS performed_by,
        (SELECT json_agg(json_build_object('id', f.id, 'side', f.side, 'caption', f.caption, 'takenAt', f.taken_at) ORDER BY f.id) FROM rental.condition_photo f WHERE f.inspection_id = i.id) AS photos
        FROM rental.inspection i JOIN rental.booking b ON b.id = i.booking_id JOIN rental.customer_company c ON c.id = b.customer_id LEFT JOIN rental.project pr ON pr.id = b.project_id JOIN rental.machine_unit n ON n.id = i.unit_id JOIN rental.machine_model m ON m.id = n.model_id
        LEFT JOIN rental.app_user u ON u.sub = i.performed_by_sub WHERE i.id = ${id}`, "inspection " + id);
    check inScope(p, opt(i, "depotId"), opt(i, "customerId"), "inspection.read", id);
    return i;
}

type InspectionIn record {
    string bookingId;
    string unitId;
    string kind;
    decimal meterHours;
    int fuelLevelPct = 100;
    string cleanliness = "OK";
    map<boolean> checklist = {};
    string? notes = ();
    string? damage = ();
};

isolated function inspect(Person p, InspectionIn i) returns Obj|error {
    check need(p, "inspection.record", i.bookingId, "inspection:record");
    Obj b = check booking(p, i.bookingId);
    boolean out = i.kind == "CHECK_OUT";
    string status = str(b, "status");
    if out ? status != "CONFIRMED" : ["ON_RENT", "RETURN_DUE", "RETURNED"].indexOf(status) is () {
        return refuse(409, "STATE", out ? "Only a confirmed booking can be checked out." : "This machine is not out on rent.");
    }
    Obj u = check one(`SELECT u.meter_hours, u.fuel_level_pct FROM rental.machine_unit u JOIN rental.booking_line l ON l.unit_id = u.id WHERE u.id = ${i.unitId} AND l.booking_id = ${i.bookingId}`, i.unitId + " on this booking");
    if i.meterHours < num(u["meterHours"]) {
        return refuse(422, "METER", string `The meter cannot go backwards. Last reading: ${num(u["meterHours"]).round()} h.`);
    }
    if i.fuelLevelPct < 0 || i.fuelLevelPct > 100 {
        return refuse(422, "FUEL", "Fuel is between 0 and 100%.");
    }
    string id = "INS-" + uuid:createType4AsString().substring(0, 8);
    transaction {
        _ = check run(`INSERT INTO rental.inspection (id, booking_id, unit_id, kind, meter_hours, fuel_level_pct, checklist, cleanliness, performed_by_sub, notes)
            VALUES (${id}, ${i.bookingId}, ${i.unitId}, ${out ? "CHECK_OUT" : "CHECK_IN"}, ${i.meterHours}, ${i.fuelLevelPct}, ${i.checklist.toJsonString()}::jsonb, ${i.cleanliness}, ${p.sub}, ${i.notes})`);
        _ = check run(`UPDATE rental.machine_unit SET meter_hours = ${i.meterHours}, fuel_level_pct = CASE WHEN fuel_level_pct IS NULL THEN NULL ELSE ${i.fuelLevelPct}::int END, status = CASE WHEN status IN ('GROUNDED','IN_SERVICE') THEN status WHEN ${out} THEN 'RESERVED' ELSE 'AVAILABLE' END WHERE id = ${i.unitId}`);
        Obj left = check one(`SELECT count(*) AS n FROM rental.booking_line l WHERE l.booking_id = ${i.bookingId} AND NOT EXISTS (SELECT 1 FROM rental.inspection x WHERE x.booking_id = l.booking_id AND x.unit_id = l.unit_id AND x.kind = ${out ? "CHECK_OUT" : "CHECK_IN"})`, "booking");
        if whole(left["n"]) == 0 {
            _ = check run(`UPDATE rental.booking SET status = ${out ? "READY" : "RETURNED"} WHERE id = ${i.bookingId}`);
            if !out {
                _ = check run(`UPDATE rental.availability_block SET ends_at = greatest(starts_at + interval '1 minute', least(ends_at, now())) WHERE ref_id = ${i.bookingId}`);
                check draftInvoice(i.bookingId);
            }
        }
        string? damage = i.damage;
        if damage is string && damage.trim() != "" {
            string dr = check nextId("damage_report", "DR-2027-", 4, 20);
            _ = check run(`INSERT INTO rental.damage_report (id, unit_id, booking_id, inspection_id, reported_by_sub, description, status) VALUES (${dr}, ${i.unitId}, ${i.bookingId}, ${id}, ${p.sub}, ${damage}, 'REPORTED')`);
            check audit(p, "damage.report", "damage_report", dr);
        }
        check audit(p, out ? "inspection.check_out" : "inspection.check_in", "booking", i.bookingId, "OK", {unitId: i.unitId, meterHours: i.meterHours});
        check commit;
    }
    return inspection(p, id);
}

isolated function addPhoto(Person p, string inspectionId, string side, string data) returns Obj|error {
    check need(p, "photo.add", inspectionId, "inspection:record");
    _ = check inspection(p, inspectionId);
    byte[]|error raw = array:fromBase64(data.includes(",") ? data.substring((data.indexOf(",") ?: -1) + 1) : data);
    if raw is error || raw.length() < 100 || raw.length() > 5000000 || !(raw[0] == 0xFF && raw[1] == 0xD8) {
        return refuse(422, "PHOTO", "Use a JPEG photo of at most 5 MB.");
    }
    string id = "PH-" + uuid:createType4AsString().substring(0, 8);
    check io:fileWriteBytes(string `${photoDir}/${id}.jpg`, raw);
    _ = check run(`INSERT INTO rental.condition_photo (id, inspection_id, file_path, caption, side, uploaded_by_sub) VALUES (${id}, ${inspectionId}, ${"upload/" + id + ".jpg"}, ${side}, ${side}, ${p.sub})`);
    check audit(p, "photo.add", "inspection", inspectionId);
    return {id, side};
}

isolated function photo(Person p, string id) returns byte[]|error {
    Obj f = check one(`SELECT f.file_path, f.inspection_id FROM rental.condition_photo f WHERE f.id = ${id}`, "photo");
    _ = check inspection(p, str(f, "inspectionId"));
    string path = str(f, "filePath");
    string full = path.startsWith("seed/") ? seedPhotoDir + path.substring(4) : photoDir + path.substring(6);
    return check file:test(full, file:EXISTS) ? io:fileReadBytes(full) : refuse(404, "NOT_FOUND", "Photo not found");
}

// ── Damage ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
isolated function damages(Person p, boolean openOnly) returns json[]|error => rows(`SELECT d.*, m.name AS model, m.kind, m.scale, c.name AS customer, pr.name AS project FROM rental.damage_report d JOIN rental.machine_unit u ON u.id = d.unit_id JOIN rental.machine_model m ON m.id = u.model_id
    LEFT JOIN rental.booking b ON b.id = d.booking_id LEFT JOIN rental.customer_company c ON c.id = b.customer_id LEFT JOIN rental.project pr ON pr.id = b.project_id
    WHERE (${p.depotId}::text IS NULL OR u.depot_id = ${p.depotId}) AND (NOT ${openOnly} OR d.status IN ('REPORTED','ASSESSED','CHARGE_PROPOSED','DISPUTED')) ORDER BY d.status IN ('REPORTED','ASSESSED','CHARGE_PROPOSED') DESC, d.reported_at DESC`);

isolated function damage(Person p, string id) returns Obj|error {
    Obj d = check one(`SELECT d.*, u.depot_id, b.customer_id, b.waiver, m.name AS model, m.kind, m.scale, c.name AS customer, pr.name AS project, r.display_name AS reported_by, w.display_name AS decided_by FROM rental.damage_report d JOIN rental.machine_unit u ON u.id = d.unit_id JOIN rental.machine_model m ON m.id = u.model_id
        LEFT JOIN rental.booking b ON b.id = d.booking_id LEFT JOIN rental.customer_company c ON c.id = b.customer_id LEFT JOIN rental.project pr ON pr.id = b.project_id LEFT JOIN rental.app_user r ON r.sub = d.reported_by_sub LEFT JOIN rental.app_user w ON w.sub = d.decided_by_sub WHERE d.id = ${id}`, "damage report " + id);
    check inScope(p, opt(d, "depotId"), (), "damage.read", id);
    string? bid = opt(d, "bookingId");
    d["inspections"] = check rows(`SELECT i.id, i.kind, i.meter_hours, i.fuel_level_pct, i.cleanliness, i.performed_at, i.notes, i.checklist, (SELECT json_agg(json_build_object('id', f.id, 'side', f.side, 'caption', f.caption) ORDER BY f.id) FROM rental.condition_photo f WHERE f.inspection_id = i.id) AS photos
        FROM rental.inspection i WHERE i.booking_id = ${bid} AND i.unit_id = ${str(d, "unitId")} ORDER BY i.performed_at`);
    d["charges"] = bid is string ? check returnCharges(bid) : [];
    d["workOrders"] = check rows(`SELECT id, status, kind, scheduled_start, scheduled_end, notes FROM rental.work_order WHERE damage_report_id = ${id}`);
    d["approvals"] = check rows(`SELECT id, action, status FROM rental.approval_request WHERE object_id = ${id} AND status = 'PENDING'`);
    return d;
}

type Assessment record {
    string severity;
    string cause;
    decimal estimatedCost;
    decimal proposedCharge;
};

isolated function assess(Person p, string id, Assessment a) returns Obj|error {
    check need(p, "damage.assess", id, "damage:assess");
    Obj d = check damage(p, id);
    if ["REPORTED", "ASSESSED"].indexOf(str(d, "status")) is () {
        return refuse(409, "STATE", id + " already has a proposal or a decision.");
    }
    if ["COSMETIC", "MINOR", "MAJOR", "UNSAFE"].indexOf(a.severity) is () || a.estimatedCost < 0d || a.estimatedCost > 200000d || a.proposedCharge < 0d || a.proposedCharge > a.estimatedCost {
        return refuse(422, "ASSESSMENT", "Severity is COSMETIC, MINOR, MAJOR or UNSAFE, and the charge is at most the estimated cost.");
    }
    boolean covered = d["waiver"] == true && a.severity != "UNSAFE";
    _ = check run(`UPDATE rental.damage_report SET severity = ${a.severity}, cause = ${a.cause}, estimated_cost = ${a.estimatedCost}, proposed_charge = ${covered ? 0 : a.proposedCharge}, waiver_covers = ${covered}, status = 'ASSESSED', proposed_by_agent = ${p.agent} WHERE id = ${id}`);
    check audit(p, "damage.assess", "damage_report", id, "OK", {severity: a.severity, estimatedCost: a.estimatedCost});
    return damage(p, id);
}

isolated function decideDamage(Person p, string id, boolean charge, decimal? amount) returns Obj|error {
    check human(p, "damage.charge", id, "damage:charge");
    Obj d = check damage(p, id);
    if ["CHARGED", "WAIVED"].indexOf(str(d, "status")) is int {
        return refuse(409, "STATE", "A decision is already made.");
    }
    decimal sum = charge ? amount ?: num(d["proposedCharge"]) : 0;
    if sum < 0d || sum > 200000d || (charge && sum == 0d) {
        return refuse(422, "AMOUNT", "Enter an amount above 0 kr.");
    }
    string? bid = opt(d, "bookingId");
    transaction {
        _ = check run(`UPDATE rental.damage_report SET status = ${charge ? "CHARGED" : "WAIVED"}, proposed_charge = ${sum}, decided_by_sub = ${p.sub}, decided_at = now() WHERE id = ${id}`);
        if bid is string {
            check draftInvoice(bid);
            check addReturnCharges(bid, p.agent);
            string inv = check openInvoice(bid);
            if charge {
                _ = check run(`INSERT INTO rental.invoice_line (invoice_id, line_type, description, quantity, unit_price, amount, unit_id) VALUES (${inv}, 'DAMAGE', ${id + ": " + str(d, "description")}, 1, ${sum}, ${sum}, ${str(d, "unitId")})`);
            }
            check retotal(inv);
        }
        _ = check run(`UPDATE rental.approval_request SET status = 'EXPIRED' WHERE object_id = ${id} AND status = 'PENDING' AND action = 'DAMAGE_CHARGE'`);
        check audit(p, charge ? "damage.charge" : "damage.waive", "damage_report", id, "OK", {amount: sum});
        check commit;
    }
    return damage(p, id);
}

// ── Return charges and invoices ───────────────────────────────────────────────────────────────────────────────────────────
// Fuel, extra hours and cleaning, from the two inspections. Fixed rules, no model.
isolated function returnCharges(string bookingId) returns json[]|error {
    json[] out = [];
    foreach json x in check rows(`SELECT i.unit_id, m.name, m.tank_litres, m.extra_hour_rate, i.cleanliness, i.meter_hours - o.meter_hours AS used, o.fuel_level_pct AS fuel_out, i.fuel_level_pct AS fuel_in, (b.ends_at::date - b.starts_at::date + 1) * 8 AS included
        FROM rental.inspection i JOIN rental.inspection o ON o.booking_id = i.booking_id AND o.unit_id = i.unit_id AND o.kind = 'CHECK_OUT' JOIN rental.booking b ON b.id = i.booking_id JOIN rental.machine_unit u ON u.id = i.unit_id JOIN rental.machine_model m ON m.id = u.model_id WHERE i.booking_id = ${bookingId} AND i.kind = 'CHECK_IN'`) {
        Obj r = check x.ensureType();
        string uid = str(r, "unitId");
        decimal fuel = pricing:fuelCharge(whole(r["tankLitres"]), whole(r["fuelOut"]), whole(r["fuelIn"]));
        if fuel > 0d {
            int litres = whole(r["tankLitres"]) * (whole(r["fuelOut"]) - whole(r["fuelIn"])) / 100;
            out.push({lineType: "FUEL", unitId: uid, description: string `Bränsle ${litres} l x 22,50 kr + tankning 250 kr (${uid})`, amount: fuel});
        }
        decimal extra = num(r["used"]) - num(r["included"]);
        if extra > 0d && num(r["extraHourRate"]) > 0d {
            out.push({lineType: "EXTRA_HOURS", unitId: uid, description: string `${extra.round()} extra drifttimmar (${uid})`, amount: (extra * num(r["extraHourRate"])).round()});
        }
        if r["cleanliness"] == "SOILED" {
            out.push({lineType: "CLEANING", unitId: uid, description: string `Rengöring (${uid})`, amount: pricing:CLEANING});
        }
    }
    return out;
}

isolated function openInvoice(string bookingId) returns string|error => str(check one(`SELECT id FROM rental.invoice WHERE booking_id = ${bookingId} AND status = 'DRAFT' LIMIT 1`, "open invoice"), "id");

isolated function draftInvoice(string bookingId) returns error? {
    if check maybe(`SELECT id FROM rental.invoice WHERE booking_id = ${bookingId}`) is Obj {
        return;
    }
    string id = check insertId(`INSERT INTO rental.invoice (id, customer_id, booking_id, project_id, cost_centre_id, status) SELECT rental.next_id('invoice', 'INV-2027-', 4, 319), customer_id, id, project_id, cost_centre_id, 'DRAFT' FROM rental.booking WHERE id = ${bookingId} RETURNING id`);
    _ = check run(`INSERT INTO rental.invoice_line (invoice_id, line_type, description, quantity, unit_price, amount) SELECT ${id}, 'RENTAL', 'Hyra enligt avtal ' || 'K-' || substr(b.id, 3), 1, b.net, b.net FROM rental.booking b WHERE b.id = ${bookingId}`);
    check retotal(id);
}

isolated function addReturnCharges(string bookingId, string? agent) returns error? {
    string inv = check openInvoice(bookingId);
    _ = check run(`DELETE FROM rental.invoice_line WHERE invoice_id = ${inv} AND line_type IN ('FUEL','EXTRA_HOURS','CLEANING')`);
    foreach json c in check returnCharges(bookingId) {
        Obj l = check c.ensureType();
        _ = check run(`INSERT INTO rental.invoice_line (invoice_id, line_type, description, quantity, unit_price, amount, unit_id) VALUES (${inv}, ${str(l, "lineType")}, ${str(l, "description")}, 1, ${num(l["amount"])}, ${num(l["amount"])}, ${str(l, "unitId")})`);
    }
    if agent is string {
        _ = check run(`UPDATE rental.invoice SET proposed_by_agent = ${agent} WHERE id = ${inv}`);
    }
    check retotal(inv);
}

isolated function retotal(string id) returns error? {
    _ = check run(`UPDATE rental.invoice i SET net = s.n, vat = round(s.n * 0.25, 2), gross = s.n + round(s.n * 0.25, 2) FROM (SELECT coalesce(sum(amount), 0) AS n FROM rental.invoice_line WHERE invoice_id = ${id}) s WHERE i.id = ${id}`);
}

isolated function invoices(Person p) returns json[]|error => rows(`SELECT i.*, c.name AS customer, pr.name AS project, k.code || ' ' || k.name AS cost_centre, (SELECT count(*) FROM rental.damage_report d WHERE d.booking_id = i.booking_id AND d.status IN ('REPORTED','ASSESSED','CHARGE_PROPOSED')) AS open_damage
    FROM rental.invoice i JOIN rental.customer_company c ON c.id = i.customer_id LEFT JOIN rental.booking b ON b.id = i.booking_id LEFT JOIN rental.project pr ON pr.id = i.project_id LEFT JOIN rental.cost_centre k ON k.id = i.cost_centre_id
    WHERE (${p.customerId}::text IS NULL OR (i.customer_id = ${p.customerId} AND i.status NOT IN ('DRAFT','APPROVED'))) AND (${p.depotId}::text IS NULL OR b.depot_id = ${p.depotId} OR (b.id IS NULL AND EXISTS (SELECT 1 FROM rental.customer_depot x WHERE x.customer_id = i.customer_id AND x.depot_id = ${p.depotId})))
    ORDER BY (i.status = 'DRAFT') DESC, (i.status = 'OVERDUE') DESC, i.issued_on DESC NULLS FIRST, i.id DESC`);

isolated function invoice(Person p, string id) returns Obj|error {
    Obj i = check one(`SELECT i.*, c.name AS customer, c.org_number, c.billing_email, c.payment_terms_days, b.depot_id, pr.name AS project, k.code || ' ' || k.name AS cost_centre, u.display_name AS approved_by FROM rental.invoice i JOIN rental.customer_company c ON c.id = i.customer_id LEFT JOIN rental.booking b ON b.id = i.booking_id
        LEFT JOIN rental.project pr ON pr.id = i.project_id LEFT JOIN rental.cost_centre k ON k.id = i.cost_centre_id LEFT JOIN rental.app_user u ON u.sub = i.approved_by_sub WHERE i.id = ${id}`, "invoice " + id);
    check inScope(p, opt(i, "depotId"), opt(i, "customerId"), "invoice.read", id);
    if p.customerId is string && i["status"] == "DRAFT" {
        return refuse(404, "NOT_FOUND", "Invoice not found");
    }
    i["lines"] = check rows(`SELECT line_type, description, quantity, unit_price, amount, unit_id FROM rental.invoice_line WHERE invoice_id = ${id} ORDER BY id`);
    i["openDamage"] = check rows(`SELECT id, status, proposed_charge FROM rental.damage_report WHERE booking_id = ${opt(i, "bookingId")} AND status IN ('REPORTED','ASSESSED','CHARGE_PROPOSED')`);
    return i;
}

isolated function issueInvoice(Person p, string id) returns Obj|error {
    check human(p, "invoice.issue", id, "invoice:issue");
    Obj i = check invoice(p, id);
    json[] open = check i["openDamage"].ensureType();
    if open.length() > 0 {
        return refuse(409, "DAMAGE_OPEN", "Decide on the damage report first. The charge belongs on this invoice.");
    }
    string? bid = opt(i, "bookingId");
    transaction {
        if check run(`UPDATE rental.invoice i SET status = 'ISSUED', issued_on = current_date, due_on = current_date + c.payment_terms_days, approved_by_sub = ${p.sub} FROM rental.customer_company c WHERE c.id = i.customer_id AND i.id = ${id} AND i.status IN ('DRAFT','APPROVED')`) == 0 {
            fail refuse(409, "STATE", "This invoice is already issued.");
        }
        if bid is string {
            _ = check run(`UPDATE rental.booking SET status = 'CLOSED' WHERE id = ${bid} AND status = 'RETURNED'`);
            _ = check run(`UPDATE rental.deposit SET status = 'RELEASED', settled_at = now() WHERE contract_id = ${"K-" + bid.substring(2)} AND status = 'HELD'`);
        }
        _ = check run(`UPDATE rental.approval_request SET status = 'EXPIRED' WHERE object_id = ${id} AND status = 'PENDING' AND action = 'INVOICE_ISSUE'`);
        check audit(p, "invoice.issue", "invoice", id, "OK", {gross: i["gross"]});
        check commit;
    }
    Obj n = check invoice(p, id);
    mail(opt(n, "billingEmail"), string `Invoice ${id} from Nordvik`, "Invoice " + id, string `For ${str(n, "customer")}, ${str(n, "project")}. The deposit is released.`, [["Total excl. VAT", kr(num(n["net"]))], ["VAT 25%", kr(num(n["vat"]))], ["To pay", kr(num(n["gross"]))], ["Due date", str(n, "dueOn")]], "See the invoice", "/invoices/" + id, "invoice", id);
    return n;
}

isolated function creditNote(Person p, string id, string reason) returns Obj|error {
    check human(p, "invoice.credit", id, "invoice:issue");
    Obj i = check invoice(p, id);
    string cn = "CN-" + id.substring(4);
    transaction {
        if check run(`UPDATE rental.invoice SET status = 'CREDITED' WHERE id = ${id} AND status IN ('ISSUED','OVERDUE')`) == 0 {
            fail refuse(409, "STATE", "Only an unpaid, issued invoice can be credited.");
        }
        _ = check run(`INSERT INTO rental.invoice (id, customer_id, booking_id, project_id, cost_centre_id, status, issued_on, due_on, approved_by_sub) SELECT ${cn}, customer_id, booking_id, project_id, cost_centre_id, 'CREDITED', current_date, current_date, ${p.sub} FROM rental.invoice WHERE id = ${id}`);
        _ = check run(`INSERT INTO rental.invoice_line (invoice_id, line_type, description, quantity, unit_price, amount) VALUES (${cn}, 'CREDIT', ${"Kreditering av " + id + ". " + reason}, 1, ${-num(i["net"])}, ${-num(i["net"])})`);
        check retotal(cn);
        check audit(p, "invoice.credit", "invoice", id, "OK", {creditNote: cn, reason});
        check commit;
    }
    return invoice(p, cn);
}

// ── Maintenance ───────────────────────────────────────────────────────────────────────────────────────────────────────────
isolated function serviceDue(Person p) returns json[]|error => rows(`SELECT u.id, u.depot_id, u.status, u.meter_hours, u.next_service_due_hours, u.meter_hours - u.next_service_due_hours AS overdue_hours, m.name AS model, m.kind, m.scale, (SELECT id FROM rental.work_order w WHERE w.unit_id = u.id AND w.status <> 'DONE' LIMIT 1) AS work_order_id,
        (SELECT min(b.starts_at) FROM rental.availability_block b WHERE b.unit_id = u.id AND b.reason = 'BOOKING' AND b.starts_at > now()) AS next_booking
    FROM rental.machine_unit u JOIN rental.machine_model m ON m.id = u.model_id WHERE (${p.depotId}::text IS NULL OR u.depot_id = ${p.depotId}) AND u.status <> 'RETIRED' AND u.next_service_due_hours - u.meter_hours <= 90 ORDER BY u.next_service_due_hours - u.meter_hours`);

isolated function workOrders(Person p) returns json[]|error => rows(`SELECT w.*, m.name AS model, m.kind AS machine_kind, m.scale, a.display_name AS assigned_to, u.status AS unit_status FROM rental.work_order w JOIN rental.machine_unit u ON u.id = w.unit_id JOIN rental.machine_model m ON m.id = u.model_id LEFT JOIN rental.app_user a ON a.sub = w.assigned_to_sub
    WHERE (${p.depotId}::text IS NULL OR w.depot_id = ${p.depotId}) ORDER BY w.status = 'DONE', w.scheduled_start`);

type WorkOrderIn record {
    string unitId;
    string kind = "SCHEDULED_SERVICE";
    string notes;
    string? date = ();
    string? damageReportId = ();
    string priority = "NORMAL";
    int days = 1;
};

// The first run of working days with no booking on the unit. An agent's order stays a draft until a person schedules it.
isolated function createWorkOrder(Person p, WorkOrderIn w) returns Obj|error {
    check need(p, "work_order.create", w.unitId, "maintenance:plan");
    Obj u = check unit(p, w.unitId);
    if ["SCHEDULED_SERVICE", "REPAIR", "INSPECTION", "DAMAGE_REPAIR"].indexOf(w.kind) is () {
        return refuse(422, "KIND", "Kind is SCHEDULED_SERVICE, REPAIR, INSPECTION or DAMAGE_REPAIR.");
    }
    string? wish = w.date;
    if wish is string && !isDate(wish) {
        return refuse(422, "DATES", "Date must be YYYY-MM-DD.");
    }
    string? report = w.damageReportId == "" ? () : w.damageReportId;
    if report is string {
        _ = check damage(p, report);
    }
    Obj? same = check maybe(`SELECT id FROM rental.work_order WHERE unit_id = ${w.unitId} AND status = 'DRAFT'`);
    Obj? slot = check maybe(`SELECT to_char(d, 'YYYY-MM-DD') AS d FROM generate_series(greatest(coalesce(${wish}::date, current_date + 1), current_date), current_date + 30, interval '1 day') d
        WHERE extract(isodow FROM d) < 6 AND extract(isodow FROM d) + ${w.days} - 1 < 6 AND NOT EXISTS (SELECT 1 FROM rental.availability_block b WHERE b.unit_id = ${w.unitId} AND b.reason <> 'HOLD' AND tstzrange(b.starts_at, b.ends_at) && tstzrange(d, d + make_interval(days => ${w.days}::int))) LIMIT 1`);
    if slot is () {
        return refuse(409, "NO_SLOT", "The unit has no free slot in the next 30 days.");
    }
    string d = str(slot, "d");
    string id;
    string status = p.agent is string ? "DRAFT" : "SCHEDULED";
    transaction {
        id = same is Obj ? str(same, "id") : check nextId("work_order", "WO-2027-", 4, 85);      // in the transaction: the number stays locked until it is used
        _ = check run(q(`INSERT INTO rental.work_order (id, unit_id, depot_id, kind, status, priority, assigned_to_sub, damage_report_id, scheduled_start, scheduled_end, meter_hours, notes, proposed_by_agent)
            VALUES (${id}, ${w.unitId}, ${str(u, "depotId")}, ${w.kind}, ${status}, ${w.priority}, (SELECT sub FROM rental.app_user WHERE depot_id = ${str(u, "depotId")} AND 'service-tech' = ANY(roles) LIMIT 1), ${report}, `, begin(d), `, `, finish(d), ` + make_interval(days => ${w.days - 1}::int), ${num(u["meterHours"])}, ${w.notes}, ${p.agent})
            ON CONFLICT (id) DO UPDATE SET kind = excluded.kind, notes = excluded.notes, status = excluded.status, damage_report_id = excluded.damage_report_id, scheduled_start = excluded.scheduled_start, scheduled_end = excluded.scheduled_end`));
        if status == "SCHEDULED" {
            check blockForService(id);
        }
        check audit(p, status == "DRAFT" ? "work_order.draft" : "work_order.create", "work_order", id, "OK", {unitId: w.unitId});
        check commit;
    }
    return one(`SELECT * FROM rental.work_order WHERE id = ${id}`, "work order");
}

isolated function blockForService(string id) returns error? {
    _ = check run(`DELETE FROM rental.availability_block b USING rental.work_order w WHERE w.id = ${id} AND b.unit_id = w.unit_id AND (b.reason = 'HOLD' OR b.ref_id = w.id)`);
    int|error n = run(`INSERT INTO rental.availability_block (unit_id, starts_at, ends_at, reason, ref_id) SELECT unit_id, scheduled_start, scheduled_end, 'SERVICE', id FROM rental.work_order WHERE id = ${id}`);
    if n is error {
        return refuse(409, "TAKEN", "The unit is booked in that slot.");
    }
}

isolated function changeWorkOrder(Person p, string id, string status) returns Obj|error {
    check human(p, "work_order.change", id, "maintenance:plan");
    Obj w = check one(`SELECT * FROM rental.work_order WHERE id = ${id}`, "work order " + id);
    check inScope(p, opt(w, "depotId"), (), "work_order.change", id);
    map<string[]> next = {DRAFT: ["SCHEDULED"], SCHEDULED: ["IN_PROGRESS"], IN_PROGRESS: ["WAITING_PARTS", "DONE"], WAITING_PARTS: ["IN_PROGRESS", "DONE"], DONE: []};
    if (next[str(w, "status")] ?: []).indexOf(status) is () {
        return refuse(409, "STATE", string `A work order cannot go from ${str(w, "status")} to ${status}.`);
    }
    string uid = str(w, "unitId");
    transaction {
        _ = check run(`UPDATE rental.work_order SET status = ${status}, completed_at = CASE WHEN ${status} = 'DONE' THEN now() END WHERE id = ${id}`);
        if status == "SCHEDULED" {
            check blockForService(id);
        } else if status == "IN_PROGRESS" {
            _ = check run(`UPDATE rental.machine_unit SET status = 'IN_SERVICE' WHERE id = ${uid} AND status IN ('AVAILABLE','GROUNDED')`);
            _ = check run(`INSERT INTO rental.downtime (unit_id, work_order_id, starts_at, reason) SELECT ${uid}, ${id}, now(), 'Service' WHERE NOT EXISTS (SELECT 1 FROM rental.downtime WHERE work_order_id = ${id})`);
        } else if status == "DONE" {
            _ = check run(`UPDATE rental.machine_unit SET status = 'AVAILABLE', last_service_hours = CASE WHEN ${str(w, "kind")} = 'SCHEDULED_SERVICE' THEN meter_hours ELSE last_service_hours END, next_service_due_hours = CASE WHEN ${str(w, "kind")} = 'SCHEDULED_SERVICE' AND next_service_due_hours IS NOT NULL THEN meter_hours + 500 ELSE next_service_due_hours END WHERE id = ${uid} AND status IN ('IN_SERVICE','GROUNDED')`);
            _ = check run(`UPDATE rental.downtime SET ends_at = now() WHERE work_order_id = ${id}`);
            _ = check run(`DELETE FROM rental.availability_block WHERE ref_id = ${id}`);
        }
        check audit(p, "work_order." + status.toLowerAscii(), "work_order", id);
        check commit;
    }
    return one(`SELECT * FROM rental.work_order WHERE id = ${id}`, "work order");
}

isolated function ground(Person p, string id, string reason) returns Obj|error {
    check human(p, "machine.ground", id, "machine:ground");
    Obj u = check unit(p, id);
    if u["status"] == "ON_RENT" {
        return refuse(409, "STATE", "The machine is on a customer's site. Arrange a pickup first.");
    }
    _ = check run(`UPDATE rental.machine_unit SET status = 'GROUNDED' WHERE id = ${id}`);
    check audit(p, "machine.ground", "machine_unit", id, "OK", {reason});
    return unit(p, id);
}

// ── Transport ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
isolated function jobs(Person p, string date, string? depot) returns json[]|error => rows(q(`SELECT j.*, b.depot_id, c.name AS customer, pr.name AS project, pr.zone, pr.lat, pr.lon, coalesce(l.kg, 0) AS weight_kg, l.machines, l.kind AS machine_kind, l.unit_ids, l.blocked
    FROM rental.transport_job j JOIN rental.booking b ON b.id = j.booking_id JOIN rental.customer_company c ON c.id = b.customer_id LEFT JOIN rental.project pr ON pr.id = b.project_id
    LEFT JOIN LATERAL (SELECT sum(coalesce((m.specs->>'weightKg')::numeric, CASE m.kind WHEN 'boom' THEN 6800 WHEN 'scissor' THEN 2200 WHEN 'dumper' THEN 2300 WHEN 'generator' THEN 1400 WHEN 'lighttower' THEN 900 ELSE 300 END)) AS kg, string_agg(m.name, ', ') AS machines, min(m.kind) AS kind, json_agg(x.unit_id) AS unit_ids,
        string_agg(CASE WHEN u.status IN ('GROUNDED','IN_SERVICE') THEN u.id END, ', ') AS blocked FROM rental.booking_line x JOIN rental.machine_model m ON m.id = x.model_id LEFT JOIN rental.machine_unit u ON u.id = x.unit_id WHERE x.booking_id = b.id) l ON true
    WHERE (${p.depotId ?: depot}::text IS NULL OR b.depot_id = ${p.depotId ?: depot}) AND j.window_start >= `, begin(date), ` - interval '7 hours' AND j.window_start < `, begin(date), ` + interval '17 hours' ORDER BY j.window_start, j.id`));

isolated function fleet(Person p, string? depot) returns json|error {
    string d = p.depotId ?: depot ?: "depot-goteborg";
    return {depotId: d, drivers: check rows(`SELECT sub AS driver_sub, display_name AS name FROM rental.app_user WHERE depot_id = ${d} AND 'depot-driver' = ANY(roles) ORDER BY display_name`), vehicles: check rows(`SELECT id AS vehicle_id, name, capacity_kg, has_crane FROM rental.vehicle WHERE depot_id = ${d} ORDER BY id`)};
}

isolated function routes(Person p, string? date, string? depot) returns json[]|error {
    json[] rs = check rows(`SELECT r.*, u.display_name AS driver, v.name AS vehicle, v.capacity_kg, d.lat, d.lon FROM rental.route r LEFT JOIN rental.app_user u ON u.sub = r.driver_sub LEFT JOIN rental.vehicle v ON v.id = r.vehicle_id JOIN rental.depot d ON d.id = r.depot_id
        WHERE (${p.depotId ?: depot}::text IS NULL OR r.depot_id = ${p.depotId ?: depot}) AND (${date}::text IS NULL OR r.route_date = ${date}::date) AND (${p.role} <> 'depot-driver' OR r.driver_sub = ${p.sub}) ORDER BY r.route_date DESC, r.id LIMIT 60`);
    json[] out = [];
    foreach json x in rs {
        out.push(check withStops(check x.ensureType()));
    }
    return out;
}

isolated function route(Person p, string id) returns Obj|error {
    Obj r = check one(`SELECT r.*, u.display_name AS driver, v.name AS vehicle, v.capacity_kg, d.lat, d.lon FROM rental.route r LEFT JOIN rental.app_user u ON u.sub = r.driver_sub LEFT JOIN rental.vehicle v ON v.id = r.vehicle_id JOIN rental.depot d ON d.id = r.depot_id WHERE r.id = ${id}`, "route " + id);
    check inScope(p, opt(r, "depotId"), (), "route.read", id);
    if p.role == "depot-driver" && r["driverSub"] != p.sub {
        return refuse(404, "NOT_FOUND", id + " not found");
    }
    return withStops(r);
}

// Stops with an estimated arrival: straight-line distance x 1.35 at 38 km/h, 25 minutes per stop, leaving the depot at 06:30.
isolated function withStops(Obj r) returns Obj|error {
    Person system = {sub: "system", name: "system", role: "system", agent: (), depotId: str(r, "depotId"), customerId: (), scopes: [], orgId: (), trace: ""};
    json[] stops = from json j in check jobs(system, str(r, "routeDate"), ()) let Obj o = check j.ensureType() where o["routeId"] == r["id"] order by whole(o["stopOrder"]) select o;
    float lat = <float>num(r["lat"]);
    float lon = <float>num(r["lon"]);
    int minutes = 390;
    float total = 0;
    decimal kg = 0;
    json[] conflicts = [];
    json[] out = [];
    foreach json s in stops {
        Obj o = check s.ensureType();
        float la = <float>num(o["lat"]);
        float lo = <float>num(o["lon"]);
        float km = distance(lat, lon, la, lo) * 1.35;
        total += km;
        [lat, lon] = [la, lo];
        int earliest = whole((check one(`SELECT extract(hour FROM t) * 60 + extract(minute FROM t) AS m FROM (SELECT ${str(o, "windowStart")}::timestamptz AT TIME ZONE 'Europe/Stockholm' AS t) x`, "time"))["m"]);
        minutes = int:max(minutes + <int>(km / 38.0 * 60.0).round(), earliest);
        o["eta"] = string `${(minutes / 60).toString().padZero(2)}:${(minutes % 60).toString().padZero(2)}`;
        o["legKm"] = <decimal>km.round(1);
        if minutes > earliest + 90 {
            conflicts.push({jobId: o["id"], 'type: "TIME_WINDOW", message: string `${str(o, "id")}: arrives ${str(o, "eta")}, after the time window.`});
        }
        if opt(o, "blocked") is string {
            conflicts.push({jobId: o["id"], 'type: "MACHINE", message: string `${str(o, "blocked")} is not ready for ${str(o, "id")}.`});
        }
        if o["kind"] == "DELIVERY" {
            kg += num(o["weightKg"]);
        }
        minutes += 25;
        out.push(o);
    }
    if kg > num(r["capacityKg"]) && num(r["capacityKg"]) > 0d {
        conflicts.push({'type: "CAPACITY", message: string `${kg.round()} kg on a vehicle for ${num(r["capacityKg"]).round()} kg.`});
    }
    total += distance(lat, lon, <float>num(r["lat"]), <float>num(r["lon"])) * 1.35;
    r["stops"] = out;
    r["totalKm"] = <decimal>total.round(1);
    r["loadKg"] = kg;
    r["conflicts"] = conflicts;
    return r;
}

isolated function distance(float a, float b, float c, float d) returns float {
    float rad = float:PI / 180.0;
    float x = (d - b) * rad * float:cos((a + c) / 2.0 * rad);
    float y = (c - a) * rad;
    return 6371.0 * float:sqrt(x * x + y * y);
}

type RoutePlan record {
    string driverSub;
    string vehicleId;
    string[] jobIds;
};

isolated function planRoutes(Person p, string date, RoutePlan[] plan, string? depot) returns json|error {
    check need(p, "route.plan", date, "logistics:plan");
    if !isDate(date) {
        return refuse(422, "DATES", "Date must be YYYY-MM-DD.");
    }
    string d = p.depotId ?: depot ?: "depot-goteborg";
    string[] open = from json j in check jobs(p, date, d) let Obj o = check j.ensureType() where ["PLANNED", "SCHEDULED"].indexOf(str(o, "status")) is int select str(o, "id");
    string[] seen = [];
    foreach RoutePlan r in plan {
        _ = check one(`SELECT sub FROM rental.app_user WHERE sub = ${r.driverSub} AND depot_id = ${d} AND 'depot-driver' = ANY(roles)`, "driver " + r.driverSub);
        _ = check one(`SELECT id FROM rental.vehicle WHERE id = ${r.vehicleId} AND depot_id = ${d}`, "vehicle " + r.vehicleId);
        foreach string j in r.jobIds {
            if open.indexOf(j) is () || seen.indexOf(j) is int {
                return refuse(422, "JOB", string `${j} is not an open job for ${date}, or it is used twice. Open jobs: ${string:'join(", ", ...open)}.`);
            }
            seen.push(j);
        }
    }
    string[] missing = from string j in open where seen.indexOf(j) is () select j;
    if missing.length() > 0 {
        return refuse(422, "JOB", string `Every job must be on a route. Missing: ${string:'join(", ", ...missing)}.`);
    }
    string[] ids = [];
    transaction {
        _ = check run(`UPDATE rental.approval_request SET status = 'EXPIRED' WHERE status = 'PENDING' AND action = 'ROUTE_DISPATCH' AND object_id IN (SELECT id FROM rental.route WHERE depot_id = ${d} AND route_date = ${date}::date)`);
        _ = check run(`UPDATE rental.transport_job SET route_id = NULL, stop_order = NULL, status = 'PLANNED' WHERE route_id IN (SELECT id FROM rental.route WHERE depot_id = ${d} AND route_date = ${date}::date AND status IN ('DRAFT','PROPOSED'))`);
        _ = check run(`DELETE FROM rental.route WHERE depot_id = ${d} AND route_date = ${date}::date AND status IN ('DRAFT','PROPOSED')`);
        foreach RoutePlan r in plan {
            string id = check nextId("route", "R-2027-", 3, 14);
            ids.push(id);
            _ = check run(`INSERT INTO rental.route (id, depot_id, route_date, driver_sub, vehicle_id, status, proposed_by_agent) VALUES (${id}, ${d}, ${date}::date, ${r.driverSub}, ${r.vehicleId}, ${p.agent is string ? "PROPOSED" : "DRAFT"}, ${p.agent})`);
            check putStops(id, r.jobIds);
        }
        check audit(p, "route.plan", "route", string:'join(",", ...ids), "OK", {date, jobs: seen.length()});
        check commit;
    }
    json[] out = [];
    foreach string id in ids {
        out.push(check route(p, id));
    }
    return out;
}

// Fixed rules for what a language model gets wrong now and then: stops in the order of their time windows, and the heaviest load on the largest vehicle.
isolated function tidy(Person p, string date, RoutePlan[] plan) returns RoutePlan[]|error {
    if !isDate(date) {
        return plan;
    }
    map<Obj> known = {};
    foreach json j in check jobs(p, date, ()) {
        Obj o = check j.ensureType();
        known[str(o, "id")] = o;
    }
    map<decimal> capacity = {};
    foreach json v in check rows(`SELECT id, capacity_kg FROM rental.vehicle`) {
        Obj o = check v.ensureType();
        capacity[str(o, "id")] = num(o["capacityKg"]);
    }
    [decimal, int][] loads = [];
    foreach int k in 0 ..< plan.length() {
        decimal kg = 0;
        foreach string id in plan[k].jobIds {
            Obj o = known[id] ?: {};
            kg += o["kind"] == "DELIVERY" ? num(o["weightKg"]) : 0d;
        }
        loads.push([kg, k]);
    }
    string[] vehicles = from RoutePlan r in plan let decimal c = capacity[r.vehicleId] ?: 0d order by c descending select r.vehicleId;
    int[] heaviest = from [decimal, int] [kg, k] in loads order by kg descending select k;
    RoutePlan[] out = from RoutePlan r in plan select {driverSub: r.driverSub, vehicleId: r.vehicleId, jobIds: from string id in r.jobIds let string at = str(known[id] ?: {}, "windowStart") order by at select id};
    foreach int n in 0 ..< heaviest.length() {
        out[heaviest[n]].vehicleId = vehicles[n];
    }
    return out;
}

isolated function putStops(string id, string[] jobIds) returns error? {
    foreach int k in 0 ..< jobIds.length() {
        _ = check run(`UPDATE rental.transport_job SET route_id = ${id}, stop_order = ${k + 1}, status = 'SCHEDULED' WHERE id = ${jobIds[k]}`);
    }
}

type RouteEdit record {
    string[] jobIds?;
    string? driverSub = ();
    string? vehicleId = ();
};

isolated function editRoute(Person p, string id, RouteEdit e) returns Obj|error {
    check human(p, "route.edit", id, "logistics:plan");
    Obj r = check route(p, id);
    if ["DRAFT", "PROPOSED"].indexOf(str(r, "status")) is () {
        return refuse(409, "STATE", "This route is already dispatched.");
    }
    string[]? ids = e?.jobIds;
    transaction {
        if ids is string[] {
            Obj n = check one(`SELECT count(*) AS n FROM rental.transport_job j JOIN rental.booking b ON b.id = j.booking_id WHERE j.id = ANY(${ids}) AND b.depot_id = ${str(r, "depotId")} AND j.status IN ('PLANNED','SCHEDULED')`, "jobs");
            if whole(n["n"]) != ids.length() {
                fail refuse(422, "JOB", "One of the jobs cannot be on this route.");
            }
            _ = check run(`UPDATE rental.transport_job SET route_id = NULL, stop_order = NULL, status = 'PLANNED' WHERE route_id = ${id}`);
            check putStops(id, ids);
        }
        _ = check run(`UPDATE rental.route SET driver_sub = coalesce((SELECT sub FROM rental.app_user WHERE sub = ${e.driverSub} AND depot_id = ${str(r, "depotId")}), driver_sub), vehicle_id = coalesce((SELECT v.id FROM rental.vehicle v WHERE v.id = ${e.vehicleId} AND v.depot_id = ${str(r, "depotId")}), vehicle_id) WHERE id = ${id}`);
        check audit(p, "route.edit", "route", id);
        check commit;
    }
    return route(p, id);
}

isolated function dispatch(Person p, string id) returns Obj|error {
    check human(p, "route.dispatch", id, "route:dispatch");
    Obj r = check route(p, id);
    foreach json c in <json[]>check r["conflicts"].ensureType() {
        if check c.'type == "MACHINE" {
            return refuse(409, "CONFLICT", (check c.message).toString() + " Swap the machine first.");
        }
    }
    transaction {
        if check run(`UPDATE rental.route SET status = 'DISPATCHED' WHERE id = ${id} AND status IN ('DRAFT','PROPOSED')`) == 0 {
            fail refuse(409, "STATE", "This route is already dispatched.");
        }
        _ = check run(`UPDATE rental.transport_job SET status = 'DISPATCHED' WHERE route_id = ${id}`);
        _ = check run(`UPDATE rental.approval_request SET status = 'EXPIRED' WHERE object_id = ${id} AND status = 'PENDING'`);
        check audit(p, "route.dispatch", "route", id);
        check commit;
    }
    Obj? u = check maybe(`SELECT email FROM rental.app_user WHERE sub = ${str(r, "driverSub")}`);
    json[] stops = check r["stops"].ensureType();
    mail(u is Obj ? opt(u, "email") : (), string `Route ${id} for ${str(r, "routeDate")}`, "Your route is ready", string `${stops.length()} stops, ${num(r["totalKm"])} km with ${str(r, "vehicle")}.`, from json s in stops let Obj o = check s.ensureType() select [str(o, "eta"), str(o, "address")], "Open today's route", "/today", "route", id);
    return route(p, id);
}

isolated function completeJob(Person p, string id, string signedBy, boolean failed, string? reason) returns Obj|error {
    check human(p, "job.complete", id, "logistics:drive");
    Obj j = check one(`SELECT j.*, r.driver_sub FROM rental.transport_job j LEFT JOIN rental.route r ON r.id = j.route_id WHERE j.id = ${id}`, "job " + id);
    if j["driverSub"] != p.sub {
        check audit(p, "job.complete", "transport_job", id, "DENIED", {reason: "another driver's job"});
        return refuse(404, "NOT_FOUND", id + " not found");
    }
    if signedBy.trim() == "" && !failed {
        return refuse(422, "SIGNATURE", "Enter the name of the person who signs.");
    }
    string bid = str(j, "bookingId");
    transaction {
        if check run(`UPDATE rental.transport_job SET status = ${failed ? "FAILED" : "DONE"}, completed_at = now(), signed_by = ${failed ? () : signedBy}, fail_reason = ${failed ? reason : ()} WHERE id = ${id} AND status IN ('DISPATCHED','EN_ROUTE')`) == 0 {
            fail refuse(409, "STATE", "This stop is already done.");
        }
        if !failed && j["kind"] == "DELIVERY" {
            _ = check run(`UPDATE rental.booking SET status = 'ON_RENT' WHERE id = ${bid} AND status IN ('CONFIRMED','READY')`);
            _ = check run(`UPDATE rental.machine_unit SET status = 'ON_RENT' WHERE id IN (SELECT unit_id FROM rental.booking_line WHERE booking_id = ${bid})`);
        } else if !failed {
            _ = check run(`UPDATE rental.booking SET status = 'RETURN_DUE' WHERE id = ${bid} AND status = 'ON_RENT'`);
        }
        _ = check run(`UPDATE rental.route r SET status = 'DONE' WHERE id = ${str(j, "routeId")} AND NOT EXISTS (SELECT 1 FROM rental.transport_job x WHERE x.route_id = r.id AND x.status NOT IN ('DONE','FAILED'))`);
        check audit(p, failed ? "job.fail" : "job.complete", "transport_job", id, "OK", {signedBy, reason});
        check commit;
    }
    return one(`SELECT * FROM rental.transport_job WHERE id = ${id}`, "job");
}

isolated function swapUnit(Person p, string bookingId, string oldUnit, string newUnit) returns Obj|error {
    check human(p, "booking.swap_unit", bookingId, "booking:manage");
    Obj b = check booking(p, bookingId);
    sql:ParameterizedQuery free = `SELECT f.id FROM rental.booking k, rental.machine_unit o, rental.free_units(o.model_id, k.depot_id, k.starts_at, k.ends_at) f WHERE k.id = ${str(b, "id")} AND o.id = ${oldUnit} AND f.id = ${newUnit}`;
    transaction {
        if check maybe(free) is () || ["CONFIRMED", "READY", "RESERVED"].indexOf(str(b, "status")) is () {
            fail refuse(409, "TAKEN", newUnit + " is not free for these dates.");
        }
        _ = check run(`UPDATE rental.availability_block SET unit_id = ${newUnit} WHERE ref_id = ${bookingId} AND unit_id = ${oldUnit}`);
        _ = check run(`UPDATE rental.booking_line SET unit_id = ${newUnit} WHERE booking_id = ${bookingId} AND unit_id = ${oldUnit}`);
        check audit(p, "booking.swap_unit", "booking", bookingId, "OK", {oldUnit, newUnit});
        check commit;
    }
    return booking(p, bookingId);
}
