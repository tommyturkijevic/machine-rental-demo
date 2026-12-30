# Nordvik Maskinuthyrning: key user flows

Pixel (UX), 30 Dec 2026. Sources: `UX_BRIEF.md` (22 screens, 11 flows), `DOMAIN_MODEL.md` (state machines, pricing, availability), `SEEDING_SPEC.md` (roles, users, seed anchors), `DEMO_SCRIPT.md`, `ARCHITECTURE.md` (org tree, approval flow), `OPEN_ITEMS.md` (D1–D12), `schemas/rental-api.openapi.yaml`.

Labels: **Assumption** = my call, change it if wrong. **Guess** = unverified. Nothing here comes from user research; there has been none.

Wireframe links: the screen map in §1 links each screen to its `wireframes/<file>#<anchor>`. These match `ux/WIREFRAME-SUMMARY.md` §1. Screen names follow `UX_BRIEF.md`. The wireframe index is `wireframes/index.html`.

## 0. Rules that apply to every flow

1. **The agent proposes, a person decides.** Agents read, draft and propose. Anything that confirms, sends, charges, dispatches, grounds, issues or changes credit waits for a person, and runs under that person's identity.
2. **Same approval card in three places:** in the agent panel, on the object it changes (booking, quote, route, damage report, invoice), and in the Approvals queue. One decision updates all three.
3. **Card content, fixed order:** title (the action), What, Why, Now / Proposed, "Proposed by <agent> · Approver <role>", **Approve | Edit | Reject**. The primary button names the effect ("Approve and send", "Approve charge").
4. **Never show a button that will fail.** If the viewer is not the approver, the card still shows, names the real approver, and offers "Request manager approval" or shows "Waiting on <role>".
5. **A customer's own action is not an agent approval.** Submitting a booking request, accepting a quote and accepting contract terms are ordinary buttons the customer presses. The booking assistant only prepares the request.
6. **The backend enforces scope; the UI mirrors it.** The UI hides what a role cannot see, but it is never the control.
7. **English UI by default, EN | SV switch on every screen.** Example data stays Swedish (company, project, cost centre and machine model names).
8. **Status is never colour alone.** Every status chip has a text label, and an icon or shape where chips sit in a dense grid (calendar, boards).

### Approval pattern

```mermaid
sequenceDiagram
  actor U as Person
  participant A as Agent
  participant UI as Portal
  participant B as rental-core
  U->>A: Ask in the agent panel
  A->>B: Read data, create a draft (no side effects)
  A->>UI: Approval card: what, why, Now / Proposed, approver
  UI-->>U: Card in panel, on the object, and in Approvals
  UI-->>U: Badge +1 and one email to the approver (A1)
  alt Approve
    U->>UI: Approve
    UI->>B: Run the action with the approver's identity
    B-->>UI: Done. Audit row: person + proposing agent
    UI-->>U: Card turns green: "Approved by ... at 11:42"
  else Edit
    U->>UI: Edit the proposed values, Save, Approve
    UI-->>U: Result marked "(edited)"
  else Reject
    U->>UI: Reject, optional reason
    UI-->>A: Rejected, nothing changed
  end
```

### Organizations: customer companies sit beside the depots

Customer companies sit directly under the parent, beside the depot OUs, because a customer can rent from several depots (D4). Which depots serve a customer is data (`customer_depot`), not OU nesting.

```mermaid
flowchart TD
  P[Nordvik Maskinuthyrning AB]
  P --> D1[Depot Göteborg]
  P --> D2[Depot Stockholm]
  P --> D3[Depot Malmö]
  P --> C[customers/ container]
  C --> C1[Byggpartner Väst AB]
  C --> C2[Lindqvist Mark & Anläggning AB]
  C --> C3[Sjöbris Bygg AB]
  C --> C4[Kvist El & Installation AB]
  C1 -.served by.-> D1
  C1 -.served by.-> D3
  C2 -.served by.-> D1
  C3 -.served by.-> D2
  C4 -.served by.-> D1
  C4 -.served by.-> D2
```
Dotted lines are `customer_depot` rows from `SEEDING_SPEC.md` §1.

## 1. Screen map (UX_BRIEF numbering)

| # | Screen (UX_BRIEF) | Main persona | Wireframe |
|---|---|---|---|
| 1 | Home / catalog | Site worker, company admin | `wireframes/customer.html#catalog` |
| 2 | Machine model detail | Site worker, company admin | `wireframes/customer.html#model-detail` |
| 3 | Booking request | Site worker, company admin | `wireframes/customer.html#booking-request` |
| 4 | My bookings list and booking detail | Site worker, company admin | `wireframes/customer.html#my-bookings` (detail is on the same screen) |
| 5 | Quotes | Company admin (site worker: read) | `wireframes/customer.html#quotes` |
| 6 | Invoices by project and cost centre | Company admin | `wireframes/customer.html#invoices` |
| 7 | Company admin: users, projects, cost centres, credit | Company admin | `wireframes/customer.html#company-admin` |
| 8 | Booking assistant panel | Site worker, company admin | `wireframes/customer.html#booking-assistant` (also the right panel on every customer screen) |
| 9 | Counter dashboard | Counter / sales | `wireframes/counter.html#dashboard` |
| 10 | Booking requests queue and booking detail | Counter / sales | `wireframes/counter.html#requests` |
| 11 | Quote builder | Counter / sales | `wireframes/counter.html#quote-builder` |
| 12 | Depot availability calendar | Counter / sales, service technician | `wireframes/counter.html#availability` |
| 13 | Dispatch board | Depot (dispatch approver), driver | `wireframes/depot.html#dispatch` |
| 14 | Driver today | Driver | `wireframes/depot.html#driver-today` |
| 15 | Check-out / check-in form | Service technician, counter | `wireframes/service.html#inspection` |
| 16 | Damage reports list and detail | Service technician, branch manager | `wireframes/service.html#damage` |
| 17 | Maintenance board | Service technician | `wireframes/service.html#maintenance` |
| 18 | Approvals queue | Branch manager (and any named approver) | `wireframes/manager.html#approvals` |
| 19 | Customer accounts with credit limits | Branch manager | `wireframes/manager.html#accounts` |
| 20 | Invoices to issue; audit log | Branch manager | `wireframes/manager.html#invoices-audit` |
| 21 | ThunderID sign-in | Everyone | `wireframes/shared.html#signin` |
| 22 | Approvals email sample (Mailpit) | Approvers | `wireframes/shared.html#mailpit` |

## 2. Who sees what

| | Site worker | Company admin | Counter / sales | Driver | Service technician | Branch manager | Rental admin |
|---|---|---|---|---|---|---|---|
| Org context in header | Own company | Own company | Own depot | Own depot | Own depot | Own depot | Nordvik, all depots |
| Catalog and prices | Yes, own agreement prices | Yes | Yes | No | No | Yes | Yes |
| Bookings | Own projects' bookings (Assumption: "own" = projects they requested for) | All company bookings | Own depot's bookings | Stops on own route only | Bookings tied to inspections | Own depot | All |
| Quotes | Read only (Assumption) | Accept / decline | Draft, edit, send | No | No | Approve discounts over 10% | Yes |
| Contract | Read | Accept terms | Read | No | No | Read | Read |
| Invoices | No (Assumption) | Yes, by project and cost centre | Draft | No | Draft lines from check-in | Issue, credit notes | Yes |
| Credit limit and exposure | No | Read only | Shown at confirm | No | No | Change limit | Yes |
| Users, projects, cost centres | No | Manage | Read | No | No | Read | Yes |
| Unit asset numbers and unit status | Model-level counts when booking; unit number on past rentals is OK (wireframes show it on returned bookings) | Same | Yes | Unit on the stop | Yes | Yes | Yes |
| Routes | Delivery window only | Delivery window only | Read | Own route today | No | Yes, dispatch | Yes |
| Inspections, photos | Own booking's photos (Assumption) | Yes | Yes | Delivery / pickup photos they take | Yes | Yes | Yes |
| Damage reports | Status only if reported by them (Assumption) | Charge outcome | Read | No | Assess | Charge, waive, dispute | Yes |
| Internal notes, triage reasoning, audit | No | No | Own depot | No | Own depot | Yes, audit filtered by agent | Yes |
| Approvals | No | Only if the company requires admin approval first (D5, off by default) | Send quote (up to 10%), confirm within limit | No | No | All manager approvals | Yes |
| Agent panel | Booking assistant | Booking assistant | Quote and upsell agent | None (Assumption) | Damage and maintenance triage agent | Triage and logistics proposals in Approvals | All |

## 3. Status lifecycles (DOMAIN_MODEL §2)

### Booking and rental

```mermaid
stateDiagram-v2
  [*] --> REQUESTED: customer, assistant or counter
  REQUESTED --> RESERVED: staff hold units, 48 h
  RESERVED --> CONFIRMED: human confirms, credit OK or manager override
  CONFIRMED --> READY: checked out or loaded
  READY --> ON_RENT: delivered or collected
  ON_RENT --> RETURN_DUE: return date reached
  RETURN_DUE --> RETURNED: checked in
  ON_RENT --> RETURNED: checked in
  RETURNED --> CLOSED: invoiced
  REQUESTED --> CANCELLED
  RESERVED --> CANCELLED
  CONFIRMED --> CANCELLED
  READY --> CANCELLED
  CLOSED --> [*]
  CANCELLED --> [*]
```
- `RETURN_DUE` is in the booking status list but the state machine text does not say when it is set. **Assumption:** set automatically on the return date if not yet checked in.
- The domain model does not say whether `RESERVED` is required before `CONFIRMED`. **Assumption:** the counter may confirm straight from `REQUESTED`.
- A quote acceptance creates a booking in `REQUESTED` (API `/quotes/{id}/accept`), so C3 joins this lifecycle at the start.

### Customer-facing labels

Customers should not have to learn internal states. **Default for Tommy to confirm.** The customer timeline in the wireframes uses the customer labels below; staff screens keep the internal states:

| Booking status | Customer sees (EN) | Customer sees (SV) |
|---|---|---|
| REQUESTED | Request sent | Förfrågan skickad |
| RESERVED | Held for you | Reserverad |
| CONFIRMED | Confirmed | Bekräftad |
| READY | Ready for delivery / pickup | Klar för leverans / hämtning |
| ON_RENT | On rent | Uthyrd |
| RETURN_DUE | Return due | Återlämning idag |
| RETURNED | Returned | Återlämnad |
| CLOSED | Closed | Avslutad |
| CANCELLED | Cancelled | Avbokad |

### Other lifecycles

| Object | States | Human gate |
|---|---|---|
| Quote | DRAFT → SENT → ACCEPTED / DECLINED / EXPIRED | Sending; discount over 10% needs the branch manager |
| Transport job | PLANNED → SCHEDULED → DISPATCHED → EN_ROUTE → DONE / FAILED | Dispatching a route |
| Route | DRAFT → PROPOSED → DISPATCHED → DONE | Dispatch |
| Machine unit | AVAILABLE, RESERVED, ON_RENT, IN_TRANSIT, IN_SERVICE, GROUNDED, RETIRED | Grounding needs the branch manager |
| Damage report | REPORTED → ASSESSED → CHARGE_PROPOSED → CHARGED / WAIVED / DISPUTED | Charging needs the branch manager |
| Work order | SCHEDULED → IN_PROGRESS → WAITING_PARTS → DONE | None stated |
| Invoice | DRAFT → APPROVED → ISSUED → PAID / OVERDUE, plus CREDITED | Issuing and credit notes |
| Approval request | PENDING → APPROVED / REJECTED / EXPIRED | The named approver |

## 4. Customer portal

### C1. Customer books with the booking assistant (request only)

```mermaid
flowchart TD
  A[Site worker opens Home / catalog] --> B[Opens Booking assistant panel]
  B --> C["Asks: minigrävare and saxlift to Mölndal, Monday to Friday"]
  C --> D[Assistant checks availability at Göteborg]
  D --> E{Units free?}
  E -- Yes --> F[Suggests Minigrävare 1,8 t and Saxlift 8 m with price and delivery]
  E -- No --> G[Offers alternatives: other model, Malmö, nearby dates]
  G --> F
  F --> H[Assistant creates booking request draft]
  H --> I[Site worker reviews Booking request: dates, project, cost centre, delivery, address]
  I --> J[Submit request]
  J --> K[Booking REQUESTED. Confirmation: Nordvik will confirm]
  K --> L[Appears in counter Booking requests queue]
```

| Step | Persona | Screen | What they see | What happens |
|---|---|---|---|---|
| 1 | Erik, site worker | Home / catalog | Categories, search, machine cards with "1 450 kr/day · 5 200 kr/week" and availability chips | Opens the assistant panel |
| 2 | Erik | Booking assistant panel | First message states the limit: the assistant can prepare a request, Nordvik confirms | Types the request in Swedish |
| 3 | Assistant | Booking assistant panel | Suggested machines, depot, dates, price with delivery | Checks availability and price; creates a draft in REQUESTED |
| 4 | Erik | Booking request | Prefilled dates, project "Skola Mölndal etapp 2", cost centre "CC-410 Mark", delivery or pickup, site address, price summary | Edits anything, submits |
| 5 | Erik | My bookings, booking detail | "Request sent", timeline with the first step done | Waits for Nordvik; can cancel before ON_RENT |
| 6 | Johan, counter | Booking requests queue | New request, source "Booking assistant" | Continues in S1 or S2 |

The assistant never confirms. If the company rule in D5 is turned on, step 4 goes to the company admin first (not the default).

### C2. Company admin manages users, projects and cost centres

```mermaid
flowchart TD
  A[Company admin opens Company admin] --> B{Tab}
  B -- Users --> C[Invite user by email, choose Site worker or Company admin]
  C --> D[Invite email in Mailpit. User shows Invited until first sign-in]
  B -- Projects --> E[Add or edit project: name, site address, dates]
  B -- Cost centres --> F[Add or edit cost centre: code and name]
  B -- Credit --> G[Credit limit and exposure, read only]
  E --> H[Projects appear in Booking request]
  F --> H
```

| Step | Persona | Screen | What they see | What happens |
|---|---|---|---|---|
| 1 | Anna, company admin | Company admin | Tabs: Users, Projects, Cost centres, Credit | Picks a tab |
| 2 | Anna | Company admin, Users | User list with role and status | Invites a user; email lands in Mailpit |
| 3 | Anna | Company admin, Projects | Projects with site address and dates | Adds "Skola Mölndal etapp 2" |
| 4 | Anna | Company admin, Cost centres | Codes such as "CC-410 Mark" | Adds or renames |
| 5 | Anna | Company admin, Credit | Credit limit, open invoices, confirmed bookings, deposits, exposure | Read only; changes go through Nordvik |

### C3. Customer accepts a quote and sees the contract

```mermaid
flowchart TD
  A[Quote email in Mailpit] --> B[Company admin opens Quotes]
  B --> C[Quote detail: lines, add-ons, discount, valid until, total excl. and incl. VAT]
  C --> D{Decision}
  D -- Accept --> E[Booking created as REQUESTED from the quote]
  D -- Decline --> F[Quote DECLINED. Optional reason]
  E --> G[Counter confirms booking, S2]
  G --> H[Contract created]
  H --> I[Company admin opens booking detail, Contract]
  I --> J[Reads terms, ticks accepted, Accept contract]
  C --> K{Valid until passed?}
  K -- Yes --> L[Quote EXPIRED. Accept disabled, ask for a new quote]
```

| Step | Persona | Screen | What they see | What happens |
|---|---|---|---|---|
| 1 | Anna | Quotes | Received quotes with status and valid-until date | Opens the quote from Act 3 |
| 2 | Anna | Quotes, quote detail | Machines, period, delivery, add-ons (tilt bucket, safety kit, damage waiver), discount, totals | Accepts or declines |
| 3 | Anna | My bookings, booking detail | New booking "Requested"; toast "Quote accepted. Booking request created for counter confirmation." | Waits for confirmation |
| 4 | Johan | Booking detail (counter) | Accepted quote linked | Confirms (S2); contract created |
| 5 | Anna | Booking detail, Contract | Terms, deposit, accepted checkbox | Accepts terms. Only the company admin can (SEEDING roles) |

## 5. Counter / sales

### S1. Counter turns a request into a quote with the upsell agent; send approval

```mermaid
flowchart TD
  A[Counter opens Booking requests queue] --> B[Opens the request]
  B --> C[Quote and upsell agent drafts a quote]
  C --> D[Agent suggests tilt bucket, safety kit, damage waiver from customer history]
  D --> E[Counter edits in Quote builder, adds the waiver]
  E --> F[Approval card: Send quote]
  F --> G{Manual discount over 10 percent?}
  G -- No --> H[Counter: Approve and send]
  G -- Yes --> I[Counter: Request manager approval]
  I --> J[Branch manager decides in Approvals]
  J -- Approve --> H
  J -- Reject --> E
  H --> K[Quote SENT. Quote email in Mailpit]
  K --> L[Customer accepts, C3]
```

| Step | Persona | Screen | What they see | What happens |
|---|---|---|---|---|
| 1 | Johan, counter | Booking requests queue | Requests with customer, project, dates, source | Opens Erik's request |
| 2 | Johan | Booking detail (counter) | Request lines, availability, customer agreement discount | Asks the agent to draft a quote |
| 3 | Agent | Agent panel | Draft quote and upsell suggestions with reasons | Draft only |
| 4 | Johan | Quote builder | Lines, add-ons, discount, totals | Adds the damage waiver |
| 5 | Johan | Quote builder, approval card | Send quote: What, Why, Now / Proposed, approver | Approve and send, or request manager approval if over 10% |
| 6 | Anna | Mailpit, then Quotes | Quote email | Continues in C3 |

### S2. Confirm booking; credit limit exceeded leads to manager approval

```mermaid
flowchart TD
  A[Counter opens booking detail] --> B[Credit check panel: limit, exposure, this booking, after]
  B --> C{Within credit limit?}
  C -- Yes --> D[Counter: Confirm booking]
  C -- No --> E[Confirm replaced by Request credit override]
  E --> F[Approval card for branch manager: CREDIT_OVERRIDE]
  F --> G[Manager gets badge +1 and email]
  G --> H{Branch manager}
  H -- Approve --> I[Booking CONFIRMED with override, audited]
  H -- Reject --> J[Booking stays RESERVED. Counter sees reason]
  D --> K[Booking CONFIRMED. Contract created. Confirmation email]
  I --> K
  K --> L[Customer sees Confirmed and the contract]
```

| Step | Persona | Screen | What they see | What happens |
|---|---|---|---|---|
| 1 | Johan | Booking detail (counter) | Booking, credit check: limit, exposure, this booking, total after | Reads the result |
| 2a | Johan | Booking detail (counter) | Within limit: "Confirm booking" | Confirms; contract created |
| 2b | Johan | Booking detail (counter) | Over limit (Sjöbris Bygg variant): amount over, "Request credit override" | Sends to manager |
| 3 | Peter, branch manager | Approvals queue | Credit override card with limit, exposure, amount over | Approves or rejects |
| 4 | Customer | Booking detail | "Confirmed", contract | Accepts terms (C3) |

While waiting, the booking stays `RESERVED` (domain model). Show the 48-hour hold expiry on the booking (D7).

## 6. Depot / driver

### L1. Logistics planner proposes routes; dispatch approval; driver completes stops

```mermaid
flowchart TD
  A[Depot opens Dispatch board for tomorrow] --> B[7 transport jobs, 2 drivers, unassigned list]
  B --> C[Logistics planner proposes routes with time windows]
  C --> D[Proposed routes shown as draft, conflicts flagged]
  D --> E[Dispatcher edits one stop: moves it to the other driver]
  E --> F[Approval card: Dispatch routes]
  F --> G[Dispatcher: Approve and dispatch]
  G --> H[Routes DISPATCHED. Jobs DISPATCHED]
  H --> I[Driver today on phone: stop list]
  I --> J[Driver opens a stop: address, window, machines, navigation hint]
  J --> K[Mark delivered: signature name and photos]
  K --> L{More stops?}
  L -- Yes --> I
  L -- No --> M[Route DONE]
  K --> N[Could not deliver: Mark failed with reason]
```

| Step | Persona | Screen | What they see | What happens |
|---|---|---|---|---|
| 1 | Dispatcher (see gap: no "depot lead" role) | Dispatch board | Tomorrow's jobs, drivers, vehicles | Asks the planner to propose |
| 2 | Logistics planner | Dispatch board, agent panel | Proposed routes per driver, stop order, time windows, conflicts | Draft only; routes PROPOSED |
| 3 | Dispatcher | Dispatch board | Editable stops | Moves one stop |
| 4 | Dispatcher | Dispatch board, approval card | Dispatch routes: Now / Proposed. On the depot page the card is read-only: "Sent to Depot Lead · Pending approval", with "View in approvals queue" | The approver approves and dispatches from the Approvals queue |
| 5 | Karim, driver | Driver today (phone) | Ordered stops, time window, address, delivery or pickup | Opens the next stop |
| 6 | Karim | Driver today, stop | Machines, contact, navigation hint, required "Received by" name, optional signature pad, "Could not deliver" with "Reason if unable to deliver" | Marks delivered with the recipient's name and photos (signature optional), or "Could not deliver" with one of 4 reasons: site gate locked / no access, no recipient on site, access blocked or unsafe ground, wrong site address |

## 7. Service technician

### T1. Check-out and check-in with photos and meter hours

```mermaid
flowchart TD
  A[Technician opens booking, Check-out] --> B[Record meter hours, fuel, checklist]
  B --> C[Add condition photos]
  C --> D[Save check-out]
  D --> E[Booking READY, then ON_RENT when delivered or collected]
  E --> F[Machine returned]
  F --> G[Check-in: meter hours, fuel, checklist, cleanliness]
  G --> H[Add check-in photos]
  H --> I{Damage or low fuel?}
  I -- No --> J[Save check-in. Booking RETURNED]
  I -- Yes --> K[Create damage report from check-in]
  K --> L[Booking RETURNED. Continues in T2]
```

| Step | Persona | Screen | What they see | What happens |
|---|---|---|---|---|
| 1 | Sara, technician (or Johan at the counter) | Check-out / check-in form | Unit NV-EX-0012, last meter reading, checklist | Records check-out |
| 2 | Sara | Check-out / check-in form | Photo slots by side: front, back, left, right, bucket / attachment | Adds photos |
| 3 | Sara | Check-out / check-in form, check-in | Check-out values beside the check-in fields | Records return: bucket edge damage, 30% fuel |
| 4 | Sara | Check-out / check-in form | Warning if meter hours are lower than at check-out | Fixes or confirms |
| 5 | Sara | Damage reports | New report linked to the check-in | Continues in T2 |

### T2. Damage triage: assessment, proposed charge, manager edit and approve, invoice lines

```mermaid
flowchart TD
  A[Damage report REPORTED] --> B[Triage agent compares check-out and check-in photos]
  B --> C[Assessment: severity, cause, repair estimate]
  C --> D{Covered by damage waiver?}
  D -- Yes --> E[Proposes waive, shows waiver on contract]
  D -- No --> F[Proposes damage charge and fuel charge]
  E --> G[Approval card for branch manager]
  F --> G
  G --> H[Manager opens Approvals queue, photo comparison on damage report]
  H --> I{Decision}
  I -- Edit amount --> J[Change amount, Save, Approve edited]
  I -- Approve --> K[CHARGED]
  I -- Waive --> L[WAIVED]
  I -- Dispute --> M[DISPUTED]
  J --> K
  K --> N[Lines added to invoice draft]
  L --> N
  N --> O[Continues in M1]
```

| Step | Persona | Screen | What they see | What happens |
|---|---|---|---|---|
| 1 | Sara | Damage reports list | Reports with unit, booking, severity, status | Opens NV-EX-0012 |
| 2 | Sara | Damage report detail | Check-out vs check-in photos side by side, meter and fuel | Reads the triage assessment |
| 3 | Triage agent | Damage report detail, agent panel | Severity, repair estimate, proposed charge, fuel charge, draft work order | Proposes; status CHARGE_PROPOSED |
| 4 | Peter | Approvals queue (`manager.html#approvals`) | Charge card: Now / Proposed, with Approve, Edit, Reject | Edits the amount, approves. Sara's damage screen shows the same card read-only: "Sent to Branch Manager · Pending approval", with a "View in approvals queue" link to `manager.html#approvals`. Peter edits the charge from 2 850 kr to 2 500 kr |
| 5 | Peter | Invoices to issue | Invoice draft with damage and fuel lines | Continues in M1 |

Only the approver sees Approve, Edit and Reject. The depot dispatch card (`depot.html#dispatch`) is read-only in the same way and reads "Sent to Depot Lead · Pending approval". On the technician's damage screen (`service.html#damage`) the card is read-only and reads "Sent to Branch Manager · Pending approval", with a "View in approvals queue" link to `manager.html#approvals`. The service lock card on `service.html#maintenance` (NV-EX-0007 to In service for the overdue 500 h service) is read-only in the same way. The same rule applies to any card whose approver is someone else: show who it waits on, never buttons that will fail.

### T3. Service due leads to a work order and a service lock; grounding only an unsafe machine

In the wireframes, overdue service on NV-EX-0007 proposes "In service" with a booking lock ("Service lock"), approved by the branch manager. Grounding is kept for unsafe damage, as below.

```mermaid
flowchart TD
  A[Maintenance board: service due list] --> B[NV-EX-0007 overdue by 15 meter hours]
  B --> C[Triage agent drafts a work order in a free slot]
  C --> D[Technician reviews draft: slot, checklist]
  D --> E[Technician schedules work order]
  E --> F[Unit IN_SERVICE during the slot, downtime block]
  F --> G[Work order IN_PROGRESS, then DONE]
  G --> H[Unit AVAILABLE]
  B --> I{Unsafe?}
  I -- Yes --> J[Triage agent or technician proposes grounding]
  J --> K[Approval card for branch manager]
  K --> L{Branch manager}
  L -- Approve --> M[Unit GROUNDED, removed from availability]
  L -- Reject --> N[Unit stays as is]
  M --> O{Booked in the downtime?}
  O -- Yes --> P[Affected bookings flagged, replacement proposed]
```

| Step | Persona | Screen | What they see | What happens |
|---|---|---|---|---|
| 1 | Sara | Maintenance board | Service due, work orders, downtime | Sees NV-EX-0007 overdue |
| 2 | Triage agent | Maintenance board, agent panel | Draft work order in a free slot | Draft only |
| 3 | Sara | Maintenance board | Draft with slot and checklist | Schedules it (Assumption: scheduling a drafted work order is a normal staff action, not an approval) |
| 4 | Sara or agent | Maintenance board or unit | "Propose grounding" with reason | Creates approval for the manager |
| 5 | Peter | Approvals queue | Grounding card, affected bookings | Approves; unit GROUNDED |

## 8. Branch manager and customer

### M1. Manager issues invoice; customer sees it by cost centre

```mermaid
flowchart TD
  A[Booking RETURNED, invoice draft exists] --> B[Manager opens Invoices to issue]
  B --> C[Draft: rental, transport, fuel, extra hours, cleaning, damage, deposit offset]
  C --> D{Lines correct?}
  D -- No --> E[Edit draft lines]
  E --> C
  D -- Yes --> F[Approval card: Issue invoice]
  F --> G[Manager: Approve and issue]
  G --> H[Invoice ISSUED, booking CLOSED, invoice email]
  H --> I[Company admin opens Invoices]
  I --> J[Filter by project and cost centre]
  J --> K[Invoice detail with lines, VAT 25 percent, deposit]
```

| Step | Persona | Screen | What they see | What happens |
|---|---|---|---|---|
| 1 | Peter | Invoices to issue | Draft invoices with customer, booking, total | Opens the draft for B-2027-000118 |
| 2 | Peter | Invoices to issue, draft | Lines including damage and fuel from T2, deposit | Checks or edits |
| 3 | Peter | Approval card | Issue invoice | Approve and issue |
| 4 | Anna | Invoices | Invoices grouped by project and cost centre | Filters "Skola Mölndal etapp 2", "CC-410 Mark" |
| 5 | Peter | Audit log | Entries filtered by agent | Shows which agent proposed which lines (Act 8) |

## 9. Shared

### A1. Approval notification: badge plus email

```mermaid
flowchart LR
  R[Approval request created] --> Q[Card in Approvals queue]
  Q --> B[Bell badge +1 in the top bar]
  Q --> M[One email to the named approver]
  M --> C[Mailpit, local mail catcher]
  B --> O[Approver opens Approvals]
  C -.link: Open approval.-> O
  O --> D[Decision on the card]
  D --> Z[Badge -1. No further email]
```

| Step | Persona | Screen | What they see | What happens |
|---|---|---|---|---|
| 1 | Agent or staff | Any | Approval card appears | Request created, PENDING |
| 2 | Approver | Top bar, any screen | Bell with count | Notices |
| 3 | Approver | Mailpit, approvals email sample | Subject "Approval needed: ...", one sentence, "Open approval" | Opens the card |
| 4 | Approver | Approvals queue | Pending cards, oldest first | Decides |
| 5 | Requester | Object screen | Card shows the decision | Continues |

- **Recipients:** only the approver role named on the card, at the right depot. Others get nothing.
- **Bell visibility (wireframes):** the Approvals button shows only for counter (3) and branch manager (5). The customer sees "My requests 1", linking to My bookings. Depot, service and shared pages show no bell.
- **Not approvals:** booking status changes, delivery windows and invoices issued are customer emails (BUILD_PLAN Phase 7), not approval emails.
