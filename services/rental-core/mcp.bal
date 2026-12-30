// The agents' tools over MCP: port 9097. Reached only through the gateway's Mcp proxy, with a token that names both the person and the agent.
// Every tool checks scope and organisation like the REST API does and writes the agent's client_id to the audit log.
import ballerina/http;
import ballerina/mcp.v2 as mcpv2;

listener mcpv2:StreamableHttpListener mcpListener = check new (9097);

// Nordvik's damage catalogue: estimates come from here, not from a model.
final json & readonly REPAIR_GUIDE = [
    {damage: "Dent on bucket cutting edge, up to 10 cm", severity: "MINOR", repair: "Straighten, weld and grind, 3 h x 750 kr + 600 kr material", costKr: 2850, days: 2},
    {damage: "Dent on bucket cutting edge, over 10 cm, or crack", severity: "MAJOR", repair: "New cutting edge", costKr: 6900, days: 3},
    {damage: "Scratches or paint", severity: "COSMETIC", repair: "Touch up at next service", costKr: 0, days: 1},
    {damage: "Broken work light", severity: "MINOR", repair: "Replace lamp", costKr: 900, days: 1},
    {damage: "Hydraulic leak or damaged hose", severity: "UNSAFE", repair: "Replace hose, pressure test", costKr: 4200, days: 2},
    {damage: "Damaged guard rail or safety function", severity: "UNSAFE", repair: "Replace and inspect", costKr: 7800, days: 3}
];

isolated function tool(string? authorization, string? trace, string name, string scope, string? about = ()) returns Person|error {
    Person p = check caller(authorization ?: "", trace);
    if p.agent is () {
        return refuse(403, "AGENTS_ONLY", "These tools are for agents that act for a signed-in person.");
    }
    check need(p, "tool." + name, about, scope);
    check audit(p, "tool." + name, (), about);
    return p;
}

isolated function pick(json row, string... keys) returns json {
    return row is map<json> ? map from string k in keys where row.hasKey(k) select [k, row[k]] : row;
}

isolated function each(json[] all, string... keys) returns json[] => from json r in all select pick(r, ...keys);

@mcpv2:StreamableHttpServiceConfig {info: {name: "rental-core", version: "1.0.0"}, protocolMode: "auto", sessionMode: mcpv2:STATELESS}
service mcpv2:StreamableHttpService /mcp on mcpListener {

    // ── Catalogue ─────────────────────────────────────────────────────────────────────────────────────────────────────────
    # Search machine models. category: excavators, lifts, compactors, generators, scaffolding, small-tools, or empty for all. Swedish names: minigrävare, saxlift, bomlift, vibratorplatta, elverk. Returns the ids the other tools need.
    remote isolated function searchCatalog(string text = "", string category = "", @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Person p = check tool(auth, trace, "searchCatalog", "catalog:read");
        json[] found = check search(p, text, category);
        if found.length() == 0 {
            return refuse(404, "NO_MATCH", string `No model matches "${(text + " " + category).trim()}". This says nothing about availability. Search again with text = one Swedish word (minigrävare, saxlift, vibratorplatta, elverk), or category = one of excavators, lifts, compactors, generators, scaffolding, small-tools.`);
        }
        return {smallest: check found[0].id, hint: "Sorted smallest first. Take the smallest, unless the person asked for a bigger one or named a size.", models: each(found, "id", "name", "manufacturer", "categoryId", "dailyRate", "weeklyRate", "requiredCertificate", "specs")};
    }

    # Specifications, rates, deposit, required certificate and add-ons of one model.
    remote isolated function getModelDetails(string modelId, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        _ = check tool(auth, trace, "getModelDetails", "catalog:read", modelId);
        return pick(check model(modelId), "id", "name", "manufacturer", "specs", "dailyRate", "weeklyRate", "deposit", "requiredCertificate", "addonList");
    }

    # Free units of a model per depot for a period. Dates as YYYY-MM-DD, both days included.
    remote isolated function checkAvailability(string modelId, string fromDate, string toDate, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Person p = check tool(auth, trace, "checkAvailability", "catalog:read", modelId);
        return each(check (check availability(p, modelId, fromDate, toDate)).ensureType(), "depotId", "free");
    }

    # Similar models that are free, and the next free dates, when a model is taken.
    remote isolated function findAlternatives(string modelId, string fromDate, string toDate, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error => alternatives(check tool(auth, trace, "findAlternatives", "catalog:read", modelId), modelId, fromDate, toDate);

    # Price for a period, calculated by fixed rules. Use these figures exactly. projectId sets the transport zone; customerId only when a member of staff asks.
    remote isolated function estimatePrice(string[] modelIds, string fromDate, string toDate, string projectId = "", boolean delivery = true, string[] addOnIds = [], boolean damageWaiver = false, string customerId = "", @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Person p = check tool(auth, trace, "estimatePrice", "catalog:read");
        return (check estimate(p, {'from: fromDate, to: toDate, lines: lines(modelIds), projectId, delivery, addons: addOnIds, waiver: damageWaiver, customerId})).toJson();
    }

    // ── The customer's own ────────────────────────────────────────────────────────────────────────────────────────────────
    # The customer's projects and cost centres, with their ids.
    remote isolated function listMyProjects(@http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Person p = check tool(auth, trace, "listMyProjects", "booking:read");
        return projects(p, p.customerId ?: "");
    }

    # Bookings of the customer's company, newest first.
    remote isolated function listMyBookings(@http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        json[] all = check bookings(check tool(auth, trace, "listMyBookings", "booking:read"), ());
        return each(all.slice(0, int:min(15, all.length())), "id", "status", "submitted", "startsAt", "endsAt", "project", "lines", "net");
    }

    # Status, delivery and dates of one booking (B-...).
    remote isolated function getBookingStatus(string bookingId, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error => pick(check booking(check tool(auth, trace, "getBookingStatus", "booking:read", bookingId), bookingId), "id", "status", "submitted", "startsAt", "endsAt", "extensionTo", "project", "siteAddress", "transport", "net", "deposit", "quoteId", "quoteStatus");

    # Prepares a booking request that the customer reviews and sends. Nothing is reserved. Ask for project and cost centre first; never guess them.
    remote isolated function proposeBookingRequest(string[] modelIds, string fromDate, string toDate, string projectId, string costCentreId, boolean delivery = true, string[] addOnIds = [], boolean damageWaiver = false, string notes = "", @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Person p = check tool(auth, trace, "proposeBookingRequest", "booking:request");
        Obj b = check createBooking(p, {'from: fromDate, to: toDate, lines: lines(modelIds), projectId, costCentreId, delivery, addons: addOnIds, waiver: damageWaiver, notes: notes == "" ? () : notes}, false);
        return {bookingId: b["id"], machines: from string id in modelIds select str(check model(id), "name"), netExclVat: b["net"], deposit: b["deposit"], project: b["project"], costCentre: b["costCentre"], note: "Prepared. The customer has to review and send it. Tell them exactly these machines and this total."};
    }

    # Asks the depot to confirm a request that the customer has already sent.
    remote isolated function proposeBookingConfirmation(string bookingId, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error => proposeConfirm(check tool(auth, trace, "proposeBookingConfirmation", "booking:request", bookingId), bookingId);

    # Asks the depot to extend a rental to a new end date (YYYY-MM-DD).
    remote isolated function proposeExtension(string bookingId, string newEndDate, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error => requestExtension(check tool(auth, trace, "proposeExtension", "booking:request", bookingId), bookingId, newEndDate);

    // ── Quotes ────────────────────────────────────────────────────────────────────────────────────────────────────────────
    # Account of the customer behind a booking request (B-...): agreement discount, credit limit and exposure, and what they asked for.
    remote isolated function getCustomerAccount(string bookingId, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error => pick(check booking(check tool(auth, trace, "getCustomerAccount", "quote:read", bookingId), bookingId), "id", "customerId", "customer", "agreementPct", "credit", "project", "startsAt", "endsAt", "lines", "net", "waiver", "addons", "notes");

    # Earlier rentals of a customer: machines, add-ons, damage waiver and damage reports.
    remote isolated function listCustomerHistory(string customerId, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Person p = check tool(auth, trace, "listCustomerHistory", "quote:read", customerId);
        return rows(`SELECT b.id, b.status, to_char(b.starts_at, 'YYYY-MM-DD') AS starts, m.name AS machine, b.waiver, b.addons, (SELECT count(*) FROM rental.damage_report d WHERE d.booking_id = b.id) AS damage_reports FROM rental.booking b JOIN rental.booking_line l ON l.booking_id = b.id JOIN rental.machine_model m ON m.id = l.model_id
            WHERE b.customer_id = ${customerId} AND b.status <> 'CANCELLED' AND (${p.depotId}::text IS NULL OR EXISTS (SELECT 1 FROM rental.customer_depot x WHERE x.customer_id = b.customer_id AND x.depot_id = ${p.depotId})) ORDER BY b.starts_at DESC LIMIT 12`);
    }

    # Add-ons that fit the machines on a booking request, with prices and reasons.
    remote isolated function suggestAddOns(string bookingId, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Obj b = check booking(check tool(auth, trace, "suggestAddOns", "catalog:read", bookingId), bookingId);
        json[] ls = check b["lines"].ensureType();
        return suggestions(str(b, "customerId"), from json l in ls select str(check l.ensureType(), "modelId"));
    }

    # Creates or updates the draft quote for a booking request. addOnIds from suggestAddOns ("waiver" for the damage waiver). reasons: one short sentence per add-on or discount.
    remote isolated function draftQuote(string bookingId, string[] addOnIds = [], decimal manualDiscountPct = 0, string note = "", string[] reasons = [], @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Person p = check tool(auth, trace, "draftQuote", "quote:draft", bookingId);
        return pick(check draftQuote(p, bookingId, {addons: addOnIds, discountPct: manualDiscountPct, note, reasons}), "id", "status", "customer", "lines", "subtotal", "total", "discountPct", "validUntil");
    }

    # Asks a person to send a draft quote (Q-...). Above 10 % manual discount the branch manager decides.
    remote isolated function proposeSendQuote(string quoteId, string reason = "", @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error => proposeSend(check tool(auth, trace, "proposeSendQuote", "quote:draft", quoteId), quoteId, reason == "" ? () : reason);

    // ── Damage and service ────────────────────────────────────────────────────────────────────────────────────────────────
    # Open damage reports at the depot.
    remote isolated function listDamageReports(@http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error => each(check damages(check tool(auth, trace, "listDamageReports", "damage:read"), true), "id", "unitId", "bookingId", "inspectionId", "description", "status", "severity", "model", "customer", "reportedAt");

    # Check-out and check-in for a damage report (DR-...): meter hours, fuel, checklist, notes, damage waiver, the fixed return charges, and Nordvik's repair price guide.
    remote isolated function getInspection(string damageReportId, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Obj d = check damage(check tool(auth, trace, "getInspection", "damage:read", damageReportId), damageReportId);
        d["repairGuide"] = REPAIR_GUIDE;
        return pick(d, "id", "unitId", "model", "bookingId", "customer", "description", "status", "waiver", "inspections", "charges", "repairGuide");
    }

    # Photo captions at check-out and check-in for a damage report. You read captions and notes; you do not see the pictures.
    remote isolated function listConditionPhotos(string damageReportId, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Obj d = check damage(check tool(auth, trace, "listConditionPhotos", "damage:read", damageReportId), damageReportId);
        json[] i = check d["inspections"].ensureType();
        return each(i, "kind", "performedAt", "photos", "notes");
    }

    # Saves severity (COSMETIC, MINOR, MAJOR, UNSAFE), likely cause, repair estimate and proposed charge in kr. The charge is at most the estimate.
    remote isolated function draftDamageAssessment(string damageReportId, string severity, string likelyCause, decimal estimatedCost, decimal proposedCharge, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error =>
        pick(check assess(check tool(auth, trace, "draftDamageAssessment", "damage:assess", damageReportId), damageReportId, {severity, cause: likelyCause, estimatedCost, proposedCharge}), "id", "status", "severity", "cause", "estimatedCost", "proposedCharge", "waiverCovers");

    # Asks the branch manager to charge or waive an assessed damage.
    remote isolated function proposeDamageCharge(string damageReportId, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error => proposeCharge(check tool(auth, trace, "proposeDamageCharge", "damage:assess", damageReportId), damageReportId);

    # Machines due or overdue for service, most overdue first.
    remote isolated function listServiceDue(@http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error => serviceDue(check tool(auth, trace, "listServiceDue", "maintenance:read"));

    # Service, damage and rental history of one machine (NV-...).
    remote isolated function getUnitHistory(string unitId, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error => unit(check tool(auth, trace, "getUnitHistory", "maintenance:read", unitId), unitId);

    # Drafts a work order in the first free slot. kind: SCHEDULED_SERVICE, REPAIR, INSPECTION or DAMAGE_REPAIR. A technician schedules it.
    remote isolated function draftWorkOrder(string unitId, string kind, string notes, string damageReportId = "", int days = 1, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error =>
        pick(check createWorkOrder(check tool(auth, trace, "draftWorkOrder", "maintenance:plan", unitId), {unitId, kind, notes, damageReportId, days: int:min(int:max(days, 1), 5)}), "id", "unitId", "kind", "status", "scheduledStart", "scheduledEnd", "notes");

    # Asks the branch manager to take a machine out of service. Use for unsafe damage or overdue service.
    remote isolated function proposeGroundMachine(string unitId, string reason, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error => proposeGround(check tool(auth, trace, "proposeGroundMachine", "maintenance:plan", unitId), unitId, reason);

    # Adds fuel, extra hours and cleaning to the draft invoice of a returned booking, by fixed rules.
    remote isolated function draftInvoiceLines(string bookingId, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Person p = check tool(auth, trace, "draftInvoiceLines", "invoice:draft", bookingId);
        _ = check booking(p, bookingId);
        check draftInvoice(bookingId);
        check addReturnCharges(bookingId, p.agent);
        string id = check openInvoice(bookingId);
        check audit(p, "invoice.draft_lines", "invoice", id);
        return pick(check invoice(p, id), "id", "status", "lines", "net");
    }

    // ── Transport ─────────────────────────────────────────────────────────────────────────────────────────────────────────
    # Deliveries and pickups at the depot on a date (YYYY-MM-DD), with time windows, zone, position and weight.
    remote isolated function listTransportJobs(string date, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Person p = check tool(auth, trace, "listTransportJobs", "logistics:read", date);
        return isDate(date) ? each(check jobs(p, date, ()), "id", "kind", "status", "address", "windowStart", "windowEnd", "zone", "lat", "lon", "weightKg", "machines", "routeId", "blocked") : refuse(422, "DATES", "Date must be YYYY-MM-DD.");
    }

    # Drivers and vehicles at the depot, with capacity.
    remote isolated function listDriversAndVehicles(@http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error => fleet(check tool(auth, trace, "listDriversAndVehicles", "logistics:read"), ());

    # Saves proposed routes for a date, replacing earlier drafts. The stops are put in the order of their time windows, and the heaviest load gets the largest of the chosen vehicles. Give one entry per route in driverSubs, vehicleIds and jobIdLists; a job id list is the ids in stop order, separated by commas. Every open job must be on exactly one route. Returns arrival times and conflicts.
    remote isolated function draftRoutePlan(string date, string[] driverSubs, string[] vehicleIds, string[] jobIdLists, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Person p = check tool(auth, trace, "draftRoutePlan", "logistics:plan", date);
        if driverSubs.length() != vehicleIds.length() || driverSubs.length() != jobIdLists.length() || driverSubs.length() == 0 {
            return refuse(422, "ROUTES", "Give the same number of drivers, vehicles and job lists.");
        }
        RoutePlan[] plan = from int k in 0 ..< driverSubs.length() select {driverSub: driverSubs[k], vehicleId: vehicleIds[k], jobIds: from string j in re `\s*,\s*`.split(jobIdLists[k].trim()) where j != "" select j};
        json[] saved = check (check planRoutes(p, date, check tidy(p, date, plan), ())).ensureType();
        return briefs(saved);
    }

    # Arrival times, distance, load and conflicts of the routes on a date.
    remote isolated function checkRouteConflicts(string date, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Person p = check tool(auth, trace, "checkRouteConflicts", "logistics:read", date);
        return isDate(date) ? briefs(check routes(p, date, ())) : refuse(422, "DATES", "Date must be YYYY-MM-DD.");
    }

    # Asks the branch manager to dispatch a route (R-...).
    remote isolated function proposeDispatchRoute(string routeId, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error => proposeDispatch(check tool(auth, trace, "proposeDispatchRoute", "logistics:plan", routeId), routeId);

    # Asks counter staff to swap a machine that is not ready for a free one of the same model.
    remote isolated function proposeReplacementUnit(string bookingId, string unitId, @http:Header {name: "Authorization"} string? auth = (), @http:Header {name: "X-Trace-Id"} string? trace = ()) returns json|error {
        Person p = check caller(auth ?: "", trace);
        return proposeReplace(check tool(auth, trace, "proposeReplacementUnit", p.agent == "agent-damage-triage" ? "maintenance:plan" : "logistics:plan", bookingId), bookingId, unitId);
    }
}

isolated function lines(string[] modelIds) returns LineIn[] => from string id in modelIds select {modelId: id};

isolated function brief(Obj r) returns json|error => {id: r["id"], driver: r["driver"], vehicle: r["vehicle"], status: r["status"], totalKm: r["totalKm"], loadKg: r["loadKg"], capacityKg: r["capacityKg"], conflicts: r["conflicts"], stops: each(check r["stops"].ensureType(), "id", "kind", "address", "eta", "windowStart", "legKm")};

isolated function briefs(json[] all) returns json|error {
    json[] out = [];
    foreach json r in all {
        out.push(check brief(check r.ensureType()));
    }
    return out;
}

final readonly & string[] CATEGORIES = ["excavators", "lifts", "compactors", "generators", "scaffolding", "small-tools"];
// What people and language models say in English, and what the catalogue calls it. Longer names first.
final readonly & [string, string][] WORDS = [["mini excavator", "minigrävare"], ["mini digger", "minigrävare"], ["excavator", "grävmaskin"], ["digger", "grävmaskin"], ["scissor", "saxlift"], ["boom", "bomlift"], ["plate compactor", "vibratorplatta"], ["roller", "vält"], ["generator", "elverk"], ["dumper", "dumper"], ["scaffold", "ställning"], ["dehumidifier", "avfuktare"], ["fan", "byggfläkt"], ["light", "ljusmast"]];

// Forgiving on purpose: a machine name given as the category is a search word, and a phrase is tried word by word.
isolated function search(Person p, string text, string category) returns json[]|error {
    string kind = category.trim().toLowerAscii();
    boolean known = CATEGORIES.indexOf(kind) is int;
    string words = (text + (known ? "" : " " + category)).trim();
    foreach [string, string] [english, swedish] in WORDS {
        if words.toLowerAscii().includes(english) {
            words = swedish;
            break;
        }
    }
    json[] found = check models(p, known ? kind : (), (), words, (), ());
    foreach string w in re `\s+`.split(words) {
        if found.length() > 0 {
            break;
        }
        if w.length() > 3 {
            found = check models(p, known ? kind : (), (), w, (), ());
        }
    }
    return found;
}
