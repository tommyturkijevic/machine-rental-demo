// The portal's API: port 9096, base path /rental/v1. The gateway in front checks the token and the rate; every rule is enforced here again.
import ballerina/http;
import ballerina/http.httpscerr;
import ballerina/log;
import ballerina/random;

type Problem record {|
    *http:DefaultStatusCodeResponse;
    record {|string code; string message;|} body;
|};

service class Errors {
    *http:ResponseErrorInterceptor;

    remote isolated function interceptResponseError(error err) returns Problem {
        if err is Refused {
            return {status: new (err.detail().status), body: {code: err.detail().code, message: err.message()}};
        }
        if err is http:RequestDispatchingError|http:QueryParameterBindingError|http:PayloadBindingError|httpscerr:BadRequestError {
            return {status: new (400), body: {code: "BAD_REQUEST", message: "The request is not valid."}};
        }
        log:printError("request failed", err);
        return {status: new (500), body: {code: "ERROR", message: "Something went wrong."}};
    }
}

// Puts the caller in the request context, so no resource can forget to ask who it is.
service class SignedIn {
    *http:RequestInterceptor;

    isolated resource function 'default [string... path](http:RequestContext ctx, http:Request req) returns http:NextService|error? {
        if path.length() > 0 && path[path.length() - 1] == "health" {
            return ctx.next();
        }
        string|http:HeaderNotFoundError auth = req.getHeader("Authorization");
        if auth is error {
            return refuse(401, "UNAUTHENTICATED", "Please sign in.");
        }
        string|http:HeaderNotFoundError trace = req.getHeader("X-Trace-Id");
        ctx.set("person", check caller(auth, trace is string ? trace : ()));
        ctx.set("token", auth);
        return ctx.next();
    }
}

isolated function who(http:RequestContext ctx, string scope = "", string... orElse) returns Person|error {
    Person p = check ctx.getWithType("person");
    if scope != "" {
        check need(p, "read", (), scope, ...orElse);
    }
    return p;
}

type Decision record {
    string? note = ();
    decimal? value = ();
};

service http:InterceptableService /rental/v1 on new http:Listener(9096, timeout = 180) {
    public function createInterceptors() returns [Errors, SignedIn] => [new Errors(), new SignedIn()];

    resource function get health() returns json|error => one(`SELECT 'ok' AS status, count(*) AS depots FROM rental.depot`, "health");

    resource function get me(http:RequestContext ctx) returns json|error {
        Person p = check who(ctx);
        Obj m = check one(`SELECT u.sub, u.display_name AS name, u.email, u.org_kind, u.depot_id, d.name AS depot, u.customer_id, c.name AS customer, u.roles[1] AS role FROM rental.app_user u LEFT JOIN rental.depot d ON d.id = u.depot_id LEFT JOIN rental.customer_company c ON c.id = u.customer_id WHERE u.sub = ${p.sub}`, "user");
        m["scopes"] = p.scopes;
        m["nextMonday"] = (check one(`SELECT to_char(current_date + (8 - extract(isodow FROM current_date))::int, 'YYYY-MM-DD') AS d`, "date"))["d"];
        m["today"] = today();
        return m;
    }

    resource function get dashboard(http:RequestContext ctx) returns json|error {
        Person p = check who(ctx);
        Obj d = check one(`SELECT count(*) FILTER (WHERE b.status = 'REQUESTED' AND b.submitted) AS requested, count(*) FILTER (WHERE b.status = 'RESERVED') AS reserved, count(*) FILTER (WHERE b.status IN ('ON_RENT','RETURN_DUE')) AS on_rent, count(*) FILTER (WHERE b.status = 'RETURN_DUE') AS return_due,
            count(*) FILTER (WHERE b.status IN ('CONFIRMED','READY') AND b.starts_at < now() + interval '8 days') AS starting, count(*) FILTER (WHERE b.status = 'RETURNED') AS returned
            FROM rental.booking b WHERE (${p.customerId}::text IS NULL OR b.customer_id = ${p.customerId}) AND (${p.depotId}::text IS NULL OR b.depot_id = ${p.depotId})`, "dashboard");
        if p.customerId is string {
            return d;
        }
        d["units"] = check rows(`SELECT status, count(*) AS n FROM rental.machine_unit WHERE (${p.depotId}::text IS NULL OR depot_id = ${p.depotId}) GROUP BY status`);
        d["categories"] = check rows(`SELECT c.id, c.name_en, c.name_sv, count(*) AS total, count(*) FILTER (WHERE u.status IN ('ON_RENT','RESERVED')) AS busy FROM rental.machine_unit u JOIN rental.machine_model m ON m.id = u.model_id JOIN rental.category c ON c.id = m.category_id WHERE (${p.depotId}::text IS NULL OR u.depot_id = ${p.depotId}) GROUP BY c.id ORDER BY c.sort`);
        d["jobsTomorrow"] = (check jobs(p, str(check one(`SELECT to_char(current_date + 1, 'YYYY-MM-DD') AS d`, "date"), "d"), ())).length();
        d["approvals"] = (check approvals(p, false)).length();
        d["damage"] = (check damages(p, true)).length();
        d["serviceOverdue"] = (check rows(`SELECT id FROM rental.machine_unit WHERE (${p.depotId}::text IS NULL OR depot_id = ${p.depotId}) AND meter_hours > next_service_due_hours AND status <> 'GROUNDED'`)).length();
        d["agents"] = check rows(`SELECT agent_client_id AS id, count(*) AS n FROM rental.audit_log WHERE agent_client_id IS NOT NULL AND at > now() - interval '7 days' GROUP BY 1`);
        return d;
    }

    // ── Catalogue ─────────────────────────────────────────────────────────────────────────────────────────────────────────
    resource function get categories(http:RequestContext ctx) returns json|error {
        _ = check who(ctx, "catalog:read");
        return rows(`SELECT c.*, (SELECT count(*) FROM rental.machine_model m WHERE m.category_id = c.id) AS models FROM rental.category c ORDER BY c.sort`);
    }

    resource function get models(http:RequestContext ctx, string? category, string? depot, string? q, string? 'from, string? to) returns json|error => models(check who(ctx, "catalog:read"), category, depot, q, 'from, to);

    resource function get models/[string id](http:RequestContext ctx) returns json|error {
        _ = check who(ctx, "catalog:read");
        return model(id);
    }

    resource function get units(http:RequestContext ctx, string? depot, string? status) returns json|error => units(check who(ctx, "maintenance:read"), depot, status);

    resource function get units/[string id](http:RequestContext ctx) returns json|error => unit(check who(ctx, "maintenance:read"), id);

    resource function get availability(http:RequestContext ctx, string modelId, string 'from, string to) returns json|error => availability(check who(ctx, "catalog:read"), modelId, 'from, to);

    resource function get availability/alternatives(http:RequestContext ctx, string modelId, string 'from, string to) returns json|error => alternatives(check who(ctx, "catalog:read"), modelId, 'from, to);

    resource function get availability/calendar(http:RequestContext ctx, string 'from, int days = 14, string? depot = ()) returns json|error {
        Person p = check who(ctx, "maintenance:read");
        return isDate('from) ? calendar(p, 'from, int:min(int:max(days, 1), 45), depot) : refuse(422, "DATES", "Choose a start date.");
    }

    resource function post price\-estimate(http:RequestContext ctx, BookingIn b) returns http:Ok|error => {body: (check estimate(check who(ctx, "catalog:read"), b)).toJson()};

    // ── Quotes ────────────────────────────────────────────────────────────────────────────────────────────────────────────
    resource function get quotes(http:RequestContext ctx) returns json|error => quotes(check who(ctx, "quote:read"));

    resource function get quotes/[string id](http:RequestContext ctx) returns json|error => quote(check who(ctx, "quote:read"), id);

    resource function post quotes(http:RequestContext ctx, record {string bookingId;} b) returns json|error => draftQuote(check who(ctx, "quote:draft"), b.bookingId, {});

    resource function patch quotes/[string id](http:RequestContext ctx, QuoteEdit e) returns json|error => editQuote(check who(ctx, "quote:draft"), id, e);

    resource function post quotes/[string id]/send(http:RequestContext ctx) returns http:Ok|http:Accepted|error {
        Person p = check who(ctx);
        Obj|error r = sendQuote(p, id);
        if r is Refused && r.detail().code == "NEEDS_APPROVAL" {
            return <http:Accepted>{body: check proposeSend(p, id)};
        }
        return <http:Ok>{body: check r};
    }

    resource function post quotes/[string id]/accept(http:RequestContext ctx) returns json|error => answerQuote(check who(ctx), id, true);

    resource function post quotes/[string id]/decline(http:RequestContext ctx) returns json|error => answerQuote(check who(ctx), id, false);

    // ── Bookings and contracts ────────────────────────────────────────────────────────────────────────────────────────────
    resource function get bookings(http:RequestContext ctx, string? status) returns json|error => bookings(check who(ctx, "booking:read"), status);

    resource function post bookings(http:RequestContext ctx, BookingIn b) returns json|error {
        Person p = check who(ctx, "booking:request");
        check human(p, "booking.request", (), "booking:request");
        return createBooking(p, b, true);
    }

    resource function get bookings/[string id](http:RequestContext ctx) returns json|error => booking(check who(ctx, "booking:read"), id);

    resource function get bookings/[string id]/timeline(http:RequestContext ctx) returns json|error {
        _ = check booking(check who(ctx, "booking:read"), id);
        return rows(`SELECT * FROM (SELECT created_at AS at, 'requested' AS step, u.display_name AS by, b.proposed_by_agent AS agent, NULL::text AS ref FROM rental.booking b LEFT JOIN rental.app_user u ON u.sub = b.requested_by_sub WHERE b.id = ${id}
            UNION ALL SELECT a.at, a.action, u.display_name, a.agent_client_id, a.object_id FROM rental.audit_log a LEFT JOIN rental.app_user u ON u.sub = a.actor_sub WHERE a.outcome = 'OK' AND a.action IN ('booking.reserve','booking.confirm','booking.cancel','booking.extend','contract.accept','quote.send','quote.accept','quote.decline','damage.charge','damage.waive','invoice.issue')
                AND a.object_id IN (SELECT ${id} UNION SELECT id FROM rental.quote WHERE booking_id = ${id} UNION SELECT id FROM rental.damage_report WHERE booking_id = ${id} UNION SELECT id FROM rental.invoice WHERE booking_id = ${id})
            UNION ALL SELECT completed_at, CASE kind WHEN 'DELIVERY' THEN 'delivered' ELSE 'picked_up' END, signed_by, NULL, id FROM rental.transport_job WHERE booking_id = ${id} AND status = 'DONE'
            UNION ALL SELECT performed_at, CASE kind WHEN 'CHECK_OUT' THEN 'checked_out' ELSE 'checked_in' END, u.display_name, NULL, i.id FROM rental.inspection i LEFT JOIN rental.app_user u ON u.sub = i.performed_by_sub WHERE booking_id = ${id}) t ORDER BY at`);
    }

    resource function post bookings/[string id]/submit(http:RequestContext ctx, BookingIn b) returns json|error => submitBooking(check who(ctx), id, b);

    resource function post bookings/[string id]/reserve(http:RequestContext ctx) returns json|error {
        Person p = check who(ctx);
        check human(p, "booking.reserve", id, "booking:manage");
        return reserve(p, id);
    }

    resource function post bookings/[string id]/confirm(http:RequestContext ctx) returns http:Ok|http:Accepted|error {
        Person p = check who(ctx);
        Obj|error r = confirmBooking(p, id);
        if r is Refused && r.detail().code == "CREDIT_LIMIT" {
            return <http:Accepted>{body: check proposeCredit(p, id)};
        }
        return <http:Ok>{body: check r};
    }

    resource function post bookings/[string id]/extend(http:RequestContext ctx, record {string to;} b) returns json|error => requestExtension(check who(ctx), id, b.to);

    resource function post bookings/[string id]/cancel(http:RequestContext ctx) returns json|error => cancelBooking(check who(ctx), id);

    resource function post contracts/[string id]/accept(http:RequestContext ctx) returns json|error => acceptContract(check who(ctx), "B-" + id.substring(2));

    // ── Transport ─────────────────────────────────────────────────────────────────────────────────────────────────────────
    resource function get transport\-jobs(http:RequestContext ctx, string date, string? depot) returns json|error {
        Person p = check who(ctx, "logistics:read");
        return isDate(date) ? jobs(p, date, depot) : refuse(422, "DATES", "Choose a date.");
    }

    resource function get fleet(http:RequestContext ctx, string? depot) returns json|error => fleet(check who(ctx, "logistics:plan"), depot);

    resource function get routes(http:RequestContext ctx, string? date, string? depot) returns json|error => routes(check who(ctx, "logistics:read"), date, depot);

    resource function post routes(http:RequestContext ctx, record {string date; RoutePlan[] routes; string? depot = ();} b) returns json|error {
        Person p = check who(ctx);
        check human(p, "route.plan", b.date, "logistics:plan");
        return planRoutes(p, b.date, b.routes, b.depot);
    }

    resource function get routes/[string id](http:RequestContext ctx) returns json|error => route(check who(ctx, "logistics:read"), id);

    resource function patch routes/[string id](http:RequestContext ctx, RouteEdit e) returns json|error => editRoute(check who(ctx), id, e);

    resource function post routes/[string id]/dispatch(http:RequestContext ctx) returns json|error => dispatch(check who(ctx), id);

    resource function get driver/today(http:RequestContext ctx) returns json|error {
        Person p = check who(ctx, "logistics:drive");
        json[] mine = (check routes(p, (), ())).reverse();
        foreach string status in ["DISPATCHED", "DONE"] {
            foreach json r in mine {
                Obj o = check r.ensureType();
                if str(o, "routeDate") >= today() && o["status"] == status {
                    return o;
                }
            }
        }
        return ();
    }

    resource function post transport\-jobs/[string id]/complete(http:RequestContext ctx, record {string signedBy = ""; boolean failed = false; string? reason = ();} b) returns json|error => completeJob(check who(ctx), id, b.signedBy, b.failed, b.reason);

    // ── Inspections, damage, service ──────────────────────────────────────────────────────────────────────────────────────
    resource function post inspections(http:RequestContext ctx, InspectionIn i) returns json|error {
        Person p = check who(ctx);
        check human(p, "inspection.record", i.bookingId, "inspection:record");
        return inspect(p, i);
    }

    resource function get inspections/[string id](http:RequestContext ctx) returns json|error => inspection(check who(ctx, "booking:read"), id);

    resource function post inspections/[string id]/photos(http:RequestContext ctx, record {string side; string data;} b) returns json|error => addPhoto(check who(ctx), id, b.side, b.data);

    resource function get photos/[string id](http:RequestContext ctx) returns http:Response|error {
        byte[] bytes = check photo(check who(ctx, "booking:read"), id);
        http:Response r = new;
        r.setBinaryPayload(bytes, "image/jpeg");
        r.setHeader("Cache-Control", "private, max-age=3600");
        return r;
    }

    resource function get damage\-reports(http:RequestContext ctx) returns json|error => damages(check who(ctx, "damage:read"), false);

    resource function get damage\-reports/[string id](http:RequestContext ctx) returns json|error => damage(check who(ctx, "damage:read"), id);

    resource function post damage\-reports/[string id]/assess(http:RequestContext ctx, Assessment a) returns json|error => assess(check who(ctx), id, a);

    resource function post damage\-reports/[string id]/propose(http:RequestContext ctx) returns json|error => proposeCharge(check who(ctx), id);

    resource function post damage\-reports/[string id]/decision(http:RequestContext ctx, record {boolean charge; decimal? amount = ();} b) returns json|error => decideDamage(check who(ctx), id, b.charge, b.amount);

    resource function get work\-orders(http:RequestContext ctx) returns json|error => workOrders(check who(ctx, "maintenance:read"));

    resource function post work\-orders(http:RequestContext ctx, WorkOrderIn w) returns json|error {
        Person p = check who(ctx);
        check human(p, "work_order.create", w.unitId, "maintenance:plan");
        return createWorkOrder(p, w);
    }

    resource function patch work\-orders/[string id](http:RequestContext ctx, record {string status;} b) returns json|error => changeWorkOrder(check who(ctx), id, b.status);

    resource function get maintenance/due(http:RequestContext ctx) returns json|error => serviceDue(check who(ctx, "maintenance:read"));

    resource function post units/[string id]/ground(http:RequestContext ctx, record {string reason;} b) returns http:Ok|http:Accepted|error {
        Person p = check who(ctx);
        if p.scopes.indexOf("machine:ground") is () && p.agent is () {
            return <http:Accepted>{body: check proposeGround(p, id, b.reason)};
        }
        return <http:Ok>{body: check ground(p, id, b.reason)};
    }

    // ── Invoices, customers ───────────────────────────────────────────────────────────────────────────────────────────────
    resource function get invoices(http:RequestContext ctx) returns json|error => invoices(check who(ctx, "invoice:read"));

    resource function get invoices/[string id](http:RequestContext ctx) returns json|error => invoice(check who(ctx, "invoice:read"), id);

    resource function post invoices/[string id]/issue(http:RequestContext ctx) returns json|error => issueInvoice(check who(ctx), id);

    resource function post invoices/[string id]/credit\-note(http:RequestContext ctx, record {string reason;} b) returns json|error => creditNote(check who(ctx), id, b.reason);

    resource function get customers(http:RequestContext ctx) returns json|error => customers(check who(ctx, "customer:read"));

    resource function get customers/[string id](http:RequestContext ctx) returns json|error => customer(check who(ctx, "customer:read", "customer:admin"), id);

    resource function patch customers/[string id]/credit\-limit(http:RequestContext ctx, record {decimal creditLimit;} b) returns json|error {
        Person p = check who(ctx);
        check human(p, "credit.change", id, "credit:change");
        Obj c = check customer(p, id);
        if b.creditLimit < 0d || b.creditLimit > 5000000d {
            return refuse(422, "AMOUNT", "The limit is between 0 kr and 5 000 000 kr.");
        }
        _ = check run(`UPDATE rental.customer_company SET credit_limit = ${b.creditLimit} WHERE id = ${id}`);
        check audit(p, "credit.change", "customer", id, "OK", {'from: c["creditLimit"], to: b.creditLimit});
        return customer(p, id);
    }

    resource function get customers/[string id]/projects(http:RequestContext ctx) returns json|error => projects(check who(ctx, "booking:read"), id);

    resource function post customers/[string id]/projects(http:RequestContext ctx, record {string name; string siteAddress; string city = "Göteborg"; int zone = 1;} b) returns json|error {
        Person p = check own(check who(ctx), id);
        if b.name.trim().length() < 3 || b.siteAddress.trim().length() < 5 {
            return refuse(422, "PROJECT", "Enter a project name and a site address.");
        }
        string pid = "PRJ-" + id.substring(0, 4).toUpperAscii() + "-" + (check random:createIntInRange(100, 99999)).toString();
        _ = check run(`INSERT INTO rental.project (id, customer_id, name, site_address, city, zone, lat, lon, starts_on) VALUES (${pid}, ${id}, ${b.name.trim()}, ${b.siteAddress.trim()}, ${b.city}, ${int:min(3, int:max(1, b.zone))}, 57.70, 11.97, current_date)`);
        check audit(p, "project.create", "project", pid);
        return projects(p, id);
    }

    resource function post customers/[string id]/cost\-centres(http:RequestContext ctx, record {string code; string name;} b) returns json|error {
        Person p = check own(check who(ctx), id);
        if !b.code.matches(re `[A-Z0-9\-]{2,12}`) || b.name.trim() == "" {
            return refuse(422, "COST_CENTRE", "Use a code such as CC-430 and a name.");
        }
        if check run(`INSERT INTO rental.cost_centre (id, customer_id, code, name) VALUES (${id + "-" + b.code}, ${id}, ${b.code}, ${b.name.trim()}) ON CONFLICT DO NOTHING`) == 0 {
            return refuse(409, "EXISTS", b.code + " is already in use.");
        }
        check audit(p, "cost_centre.create", "cost_centre", b.code);
        return projects(p, id);
    }

    // Company admins invite colleagues. The demo records the invitation and mails it to Mailpit; it does not create a ThunderID account.
    resource function post customers/[string id]/users(http:RequestContext ctx, record {string name; string email; string role;} b) returns json|error {
        Person p = check own(check who(ctx), id);
        if !b.email.matches(re `[^@\s]+@[^@\s]+\.example`) || b.name.trim().length() < 2 || ["customer-orderer", "customer-admin"].indexOf(b.role) is () {
            return refuse(422, "USER", "Enter a name, a role and an e-mail address that ends with .example.");
        }
        string sub = "invited-" + (check random:createIntInRange(10000, 99999)).toString();
        _ = check run(`INSERT INTO rental.app_user (sub, display_name, email, org_kind, customer_id, roles) VALUES (${sub}, ${b.name.trim()}, ${b.email}, 'CUSTOMER', ${id}, ARRAY[${b.role}])`);
        check audit(p, "user.invite", "app_user", sub, "OK", {role: b.role});
        mail(b.email, "Welcome to Nordvik", "You are invited to Nordvik", p.name + " has invited you to order machines for your company.", [["Company", id], ["Role", b.role]], "Open the portal", "/", "user", sub);
        return customer(p, id);
    }

    // ── Approvals and audit ───────────────────────────────────────────────────────────────────────────────────────────────
    resource function get approvals(http:RequestContext ctx, boolean all = false) returns json|error => approvals(check who(ctx, "approval:decide"), all);

    resource function get approvals/count(http:RequestContext ctx) returns json|error => {count: (check approvals(check who(ctx, "approval:decide"), false)).length()};

    resource function get approvals/[string id](http:RequestContext ctx) returns json|error => approval(check who(ctx, "approval:decide"), id);

    resource function post approvals/[string id]/approve(http:RequestContext ctx, Decision d) returns json|error => decide(check who(ctx), id, true, d.note, d.value);

    resource function post approvals/[string id]/reject(http:RequestContext ctx, Decision d) returns json|error => decide(check who(ctx), id, false, d.note, ());

    resource function get audit(http:RequestContext ctx, string? agent, string? trace, string? objectId, string? outcome, int 'limit = 100) returns json|error {
        Person p = check who(ctx, "audit:read");
        return rows(`SELECT a.id, a.at, a.actor_type, a.actor_sub, u.display_name AS actor, a.agent_client_id, g.name AS agent_name, a.org_id, a.action, a.object_type, a.object_id, a.outcome, a.trace_id, a.details FROM rental.audit_log a LEFT JOIN rental.app_user u ON u.sub = a.actor_sub LEFT JOIN rental.agent_registry g ON g.client_id = a.agent_client_id
            WHERE (${agent}::text IS NULL OR (${agent} = 'any' AND a.agent_client_id IS NOT NULL) OR a.agent_client_id = ${agent}) AND (${trace}::text IS NULL OR a.trace_id = ${trace}) AND (${objectId}::text IS NULL OR a.object_id = ${objectId}) AND (${outcome}::text IS NULL OR a.outcome = ${outcome})
                AND (${p.depotId}::text IS NULL OR a.org_id IS NULL OR a.org_id = ${p.orgId} OR a.org_id IN (SELECT c.ou_id FROM rental.customer_company c JOIN rental.customer_depot x ON x.customer_id = c.id WHERE x.depot_id = ${p.depotId}))
            ORDER BY a.id DESC LIMIT ${int:min(int:max('limit, 1), 300)}`);
    }

    // ── Agents ────────────────────────────────────────────────────────────────────────────────────────────────────────────
    resource function get agents(http:RequestContext ctx) returns json|error {
        _ = check who(ctx);
        return rows(`SELECT g.client_id, g.name, g.amp_agent_id, g.ou_id, g.hosting, u.display_name AS owner, (SELECT count(*) FROM rental.audit_log a WHERE a.agent_client_id = g.client_id) AS events, (SELECT count(*) FROM rental.audit_log a WHERE a.agent_client_id = g.client_id AND a.outcome = 'DENIED') AS denied,
            (SELECT max(at) FROM rental.audit_log a WHERE a.agent_client_id = g.client_id) AS last_seen FROM rental.agent_registry g LEFT JOIN rental.app_user u ON u.sub = g.owner_sub ORDER BY g.client_id`);
    }

    resource function post agents/[string id]/chat(http:RequestContext ctx, record {string message; string sessionId; string lang = "en"; string? about = ();} b) returns json|error {
        Person p = check who(ctx);
        if b.message.trim() == "" || b.message.length() > 1500 {
            return refuse(422, "MESSAGE", "Write a message of at most 1500 characters.");
        }
        return askAgent(p, check ctx.getWithType("token"), id, "/chat", {message: b.message, sessionId: p.sub + ":" + b.sessionId, lang: b.lang, about: b.about});
    }

    // Lets the agent itself try to confirm a booking with its own token. The answer has to be 403.
    resource function post agents/[string id]/probe(http:RequestContext ctx, record {string bookingId;} b) returns json|error {
        Person p = check who(ctx, "audit:read");
        return askAgent(p, check ctx.getWithType("token"), id, "/probe", {bookingId: b.bookingId});
    }
}

isolated function own(Person p, string customerId) returns Person|error {
    check human(p, "customer.admin", customerId, "customer:admin");
    return p.customerId == customerId ? p : refuse(404, "NOT_FOUND", customerId + " not found");
}

isolated function customers(Person p) returns json[]|error => rows(`SELECT c.id, c.name, c.org_number, c.credit_limit, a.discount_pct, e.open_invoices, e.confirmed_bookings, e.deposits, e.open_invoices + e.confirmed_bookings + e.deposits AS exposure, (SELECT count(*) FROM rental.booking b WHERE b.customer_id = c.id AND b.status IN ('ON_RENT','RETURN_DUE')) AS on_rent,
        (SELECT count(*) FROM rental.invoice i WHERE i.customer_id = c.id AND i.status = 'OVERDUE') AS overdue FROM rental.customer_company c JOIN rental.exposure e ON e.customer_id = c.id LEFT JOIN rental.price_agreement a ON a.id = c.price_agreement_id
    WHERE (${p.depotId}::text IS NULL OR EXISTS (SELECT 1 FROM rental.customer_depot d WHERE d.customer_id = c.id AND d.depot_id = ${p.depotId})) ORDER BY (e.open_invoices + e.confirmed_bookings + e.deposits) / c.credit_limit DESC`);

isolated function customer(Person p, string id) returns Obj|error {
    if p.customerId is string && p.customerId != id {
        check audit(p, "customer.read", "customer", id, "DENIED");
        return refuse(404, "NOT_FOUND", id + " not found");
    }
    Obj c = {};
    if p.customerId is string {
        c = check one(`SELECT c.id, c.name, c.org_number, c.billing_email, c.payment_terms_days, c.credit_limit, a.discount_pct, e.open_invoices, e.confirmed_bookings, e.deposits, e.open_invoices + e.confirmed_bookings + e.deposits AS exposure FROM rental.customer_company c JOIN rental.exposure e ON e.customer_id = c.id LEFT JOIN rental.price_agreement a ON a.id = c.price_agreement_id WHERE c.id = ${id}`, "customer");
    } else {
        foreach json x in check customers(p) {
            if check x.id == id {
                c = check x.ensureType();
            }
        }
        if c.length() == 0 {
            return refuse(404, "NOT_FOUND", id + " not found");
        }
    }
    c["users"] = check rows(`SELECT sub, display_name AS name, email, roles[1] AS role FROM rental.app_user WHERE customer_id = ${id} ORDER BY display_name`);
    Obj pc = check (check projects(p, id)).ensureType();
    c["projects"] = pc["projects"];
    c["costCentres"] = pc["costCentres"];
    return c;
}

isolated function projects(Person p, string id) returns json|error {
    if p.customerId is string && p.customerId != id {
        check audit(p, "project.read", "customer", id, "DENIED");
        return refuse(404, "NOT_FOUND", id + " not found");
    }
    return {projects: check rows(`SELECT id, name, site_address, city, zone FROM rental.project WHERE customer_id = ${id} AND active ORDER BY id`), costCentres: check rows(`SELECT id, code, name FROM rental.cost_centre WHERE customer_id = ${id} ORDER BY code`)};
}
