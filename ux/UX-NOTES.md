# UX notes: Nordvik Maskinuthyrning portal

Pixel (UX), 30 Dec 2026. Wireframes: `ux/wireframes/` (built by a separate worker). Flows: `ux/FLOWS.md`. Sources: `UX_BRIEF.md`, `README.md`, `DOMAIN_MODEL.md`, `DEMO_SCRIPT.md`, `SEEDING_SPEC.md`, `OPEN_ITEMS.md`, `ARCHITECTURE.md`, `BUILD_PLAN.md`, `schemas/rental-api.openapi.yaml`.

Labels: **Assumption** and **Guess** are mine, not research. No user research exists for this demo.

Branding: only the Nordvik brand and Choreo Labs product names appear in this package.

Wireframe status: checked against the rebuilt wireframes (14:30), `tools/src/i18n.py` and the updated `ux/WIREFRAME-SUMMARY.md`. The wireframes replace each `data-i18n` element's text on load, so the copy below follows `i18n.py` where the static HTML fallback differs. Defaults are in §8; §10 lists only the mismatches that remain. Where the wireframes use a reasonable Swedish term, §5 now uses theirs.

## 1. Brand use

Brand proposal (D1, not yet approved by Tommy): **Nordvik Maskinuthyrning**, tagline *Rätt maskin, rätt tid, rätt plats.* / "The right machine, on time, on site."

| Token | Value | Use | Do not use for |
|---|---|---|---|
| Nordvik Navy | `#0F2A43` | Top bar, headings, primary text on light, text on amber | Text on teal or red fills |
| Nordvik Teal | `#0E7C86` | Primary buttons (white label), links, active nav | Text or icons on navy (2.96:1) |
| Safety Amber | `#F2A900` | Pending-approval accents, highlight badges, outer focus outline, logo dot | Text colour on light; white text on amber |
| Mist | `#F3F6F8` | Page background | Text on teal |
| Graphite | `#3B4652` | Body text, secondary text, text on status tints | Text on navy |
| Success | `#2E7D4F` | Available, confirmed, done, paid | Small text on green tints |
| Warning | `#C77700` | Due soon, waiting, held | **Any text.** 3.46:1 on white. Use as icon, border or dot only |
| Danger | `#C0392B` | Overdue, damaged, failed, grounded, errors | Text on navy |

### Contrast (computed from the hex values, WCAG formula)

AA needs 4.5:1 for normal text, 3:1 for large text (24 px, or 18.66 px bold) and 3:1 for UI parts and focus indicators.

| Pair | Ratio | Text? |
|---|---|---|
| Navy on white | 14.66:1 | Yes |
| Navy on mist | 13.51:1 | Yes |
| White on navy | 14.66:1 | Yes |
| Mist on navy | 13.51:1 | Yes |
| Amber on navy | 7.30:1 | Yes (large or small) |
| Navy on amber | 7.30:1 | Yes |
| Graphite on amber | 4.79:1 | Yes |
| Graphite on white | 9.62:1 | Yes |
| Graphite on mist | 8.86:1 | Yes |
| White on teal | 4.95:1 | Yes |
| Teal on white | 4.95:1 | Yes (links) |
| Teal on mist | 4.56:1 | Yes, just passes |
| Green on white | 5.05:1 | Yes |
| Green on mist | 4.65:1 | Yes |
| Red on white | 5.44:1 | Yes |
| Red on mist | 5.01:1 | Yes |
| Warning `#C77700` on white | 3.46:1 | **No.** Large text only; never body or chip text |
| Warning `#C77700` on mist | 3.19:1 | **No** |
| White on amber | 2.01:1 | **No** |
| Amber on white | 2.01:1 | **No** |
| Amber on mist | 1.85:1 | **No** |
| Teal on navy | 2.96:1 | **No**, and fails 3:1 for icons |
| Navy on warning | 4.24:1 | Only large text |

**Rules**
1. **Amber only with dark text:** navy (preferred) or graphite. Never white on amber, never amber text on light backgrounds.
2. **Status chips:** tinted background with dark text, plus a coloured dot or icon and the text label. The wireframes' darker chip colours pass on their tints: warning text `#8A4D00` on `#FEF3D6` 6.05:1, success `#1E603A` on `#E8F5EE` 6.71:1, danger `#A92B1E` on `#FDECEA` 6.02:1. The base status colours as text on their own light tint can fail: green `#2E7D4F` on a 12% green tint is 4.30:1, teal on a 12% teal tint 4.20:1.
3. **Input borders and control outlines:** the wireframes use `--border-strong` `#6B7A88` (4.41:1 on white, 4.06:1 on mist), which passes 3:1. Keep it or darker. Light greys such as `#9AA5B1` (2.50:1) fail.
4. **Focus ring, two-tone:** a 3 px amber `#F2A900` outline with a 2 px navy `#0F2A43` ring, as in the wireframes (`outline: 3px solid var(--amber); outline-offset: 2px; box-shadow: 0 0 0 2px var(--navy)`). On white and mist the navy ring gives 14.66:1 and 13.51:1; on the navy top bar the amber outline gives 7.30:1. One of the two colours always contrasts with the background, so the same ring works everywhere. Never use amber alone on light surfaces (2.01:1 on white).
5. **Top bar:** navy background, white or mist text and icons, amber for the approvals count badge with navy digits.

Logo: `ux/brand/` has `nordvik-lockup-light.svg`, `nordvik-lockup-dark.svg`, `nordvik-icon-light.svg`, `nordvik-icon-dark.svg` and `favicon.svg` (from the wireframe worker). Use the light lockup on white or mist and the dark lockup on navy; keep the tagline out of the lockup.

## 2. Language

- **English UI by default**, with an **EN | SV** switch in the top bar of every screen, including the ThunderID sign-in and the driver phone view. The choice is kept across screens and sign-ins (Assumption: stored per user).
- **Example data stays Swedish** in both languages: company names ("Byggpartner Väst AB"), projects ("Skola Mölndal etapp 2"), cost centres ("CC-410 Mark"), machine model names ("Minigrävare 1,8 t", "Saxlift 8 m"), depots ("Depot Göteborg"), addresses and people's names. Category names are UI labels, so they switch: "Excavators" / "Grävmaskiner".
- All UI strings come from language files from day one. `<html lang>` follows the switch.
- Agents answer in the current UI language, even if the user writes in the other language (Assumption; matches the dental demo rule).
- Formats: money "12 450 kr" (space thousands separator, "kr" after) in both languages; decimals with comma in SV ("22,50 kr/l") and point in EN ("22.50 kr/l"). Dates "Mon 11 Jan 2027" in EN, "mån 11 jan 2027" in SV. 24-hour time. Weeks start on Monday.
- Prices on catalog cards: "1 450 kr/day · 5 200 kr/week" (EN), "1 450 kr/dag · 5 200 kr/vecka" (SV). Say whether prices include VAT; default "excl. VAT" / "exkl. moms" (Assumption).

## 3. Layout and navigation

One app shell for every role, as in `UX_BRIEF.md`:
- **Top bar:** logo, org context ("Byggpartner Väst AB" or "Depot Göteborg"), role badge, user, EN | SV, approvals bell with count, assistant toggle.
- **Left nav:** only the items the role may use.
- **Main:** one main task per screen.
- **Right agent panel** (about 330 px), collapsible; closed by default below about 1100 px, where it opens as a sheet. No agent panel on the driver view (Assumption).
- **Approval card:** title, What, Why, Now / Proposed, "Proposed by <agent> · Approver <role>", **Approve | Edit | Reject**. Same card in the panel, on the object and in Approvals, one shared state. Badge plus Mailpit email.

| Role | Nav (recommended) | Landing screen |
|---|---|---|
| Site worker | Catalog, My bookings, Quotes (read), Assistant | Home / catalog |
| Company admin | Catalog, My bookings, Quotes, Invoices, Company admin | Home / catalog |
| Counter / sales | Dashboard, Requests, Quotes, Calendar, Check-out / check-in | Dashboard |
| Driver | Today (phone: no side nav, single stop list) | Driver today |
| Service technician | Check-out / check-in, Damage reports, Maintenance, Calendar | Maintenance board (Assumption) |
| Branch manager | Approvals, Customer accounts, Invoices, Audit log, Calendar | Approvals queue |
| Rental admin | All staff items, depot filter "All depots" | Approvals queue |

## 4. Per-screen main task and key decisions

| # | Screen | Main task | Key UX decisions |
|---|---|---|---|
| 1 | Home / catalog | Find a machine for a date range | Date range and depot at the top, so availability chips mean something. Chips: "Available", "2 left", "Not available for these dates". Large image or illustration per card. Customer sees counts, never unit numbers |
| 2 | Machine model detail | Decide if this model fits | Specs, rates, deposit, certificate needs ("Lift licence required") and add-ons in one view. Availability for the chosen dates. One primary action: "Add to booking request" |
| 3 | Booking request | Send a correct request | Project and cost centre are required selects from the company's lists. Delivery or pickup as a radio choice; site address prefilled from the project. Price summary shows rental, transport, add-ons, deposit separately, marked "Estimate". Button: "Send request", with helper text "Nordvik confirms your booking." |
| 4 | My bookings list and detail | See where a booking stands | List with status chip, dates, project. Detail: status timeline in customer labels (FLOWS §3), delivery window, contract, "Request extension", "Cancel booking" (only before ON_RENT). Extension shows as "Extension requested" until staff apply it |
| 5 | Quotes | Accept or decline a quote | Quote lines with add-ons clearly marked as optional extras. Valid-until date visible. Accept and Decline; Decline asks for an optional reason. Expired quotes show "Expired" and disable Accept. Only company admin can accept (SEEDING roles) |
| 6 | Invoices | Check costs per project and cost centre | Group by project, then cost centre, with subtotals. Filters for project, cost centre, status. Invoice detail shows VAT 25% and deposit lines |
| 7 | Company admin | Keep users, projects and cost centres current | Tabs. Invite by email; status "Invited" until first sign-in. Credit limit and exposure read only, with the parts of exposure listed (open invoices, confirmed bookings, deposits) |
| 8 | Booking assistant panel | Prepare a booking request by chat | First message: "I can find machines and prepare a booking request. Nordvik confirms every booking." Suggestion chips from the demo script. The draft request opens in screen 3 for review; the assistant never submits |
| 9 | Counter dashboard | See today's work | Three lists: today's pickups, today's returns, new requests. Each row opens the booking. Counts in headings |
| 10 | Requests queue and booking detail | Turn a request into a confirmed booking | Queue sorted oldest first. Detail shows availability, credit check (limit, exposure, this booking, after) and the next action. If over the limit, "Confirm booking" is replaced by "Request credit override" |
| 11 | Quote builder | Build and send a quote | Lines editable inline; upsell suggestions as a side list with "Add" per suggestion and the reason. Discount field shows when it passes 10%. Send goes through the approval card |
| 12 | Depot availability calendar | See which units are free when | Units as rows grouped by model, days as columns. Blocks labelled by reason (booking, transport, service, downtime, hold) with text or pattern, not colour only. Keyboard: arrow keys move between cells (Assumption) |
| 13 | Dispatch board | Plan and dispatch a day's routes | Date picker, unassigned jobs, one column per driver. Proposed routes marked "Proposed". Drag to move stops, plus a "Move to…" menu for keyboard and touch. Dispatch through the approval card |
| 14 | Driver today | Complete today's stops | Phone layout, tap targets at least 48 px. Ordered stop list with time window, address, delivery or pickup. Stop detail: machines, contact, navigation hint, "Mark delivered" with signature name and photos, "Could not deliver" with reason |
| 15 | Check-out / check-in form | Record machine condition | Check-in shows check-out values beside each field. Meter hours lower than at check-out gives an inline warning. Fuel as a slider or select in steps, with a number. Photo slots by side. Works on a tablet |
| 16 | Damage reports | Assess damage and propose outcome | List with severity and status. Detail: check-out vs check-in photos side by side (stacked on narrow screens), triage assessment, proposed charge, waiver status. The approval card is read-only for the technician: "Sent to Branch Manager · Pending approval", linking to `manager.html#approvals`. Only the branch manager sees Approve, Edit and Reject, in the Approvals queue |
| 17 | Maintenance board | Keep machines serviced | Three areas: service due (overdue first), work orders by status, downtime. Draft work orders from the agent marked "Draft". Overdue service proposes "In service" with a booking lock ("Service lock"); "Propose grounding" is only for unsafe damage |
| 18 | Approvals queue | Decide pending proposals | Pending first, oldest first; filters by type. Same approval card. Decided items move to a "Decided" tab with who and when |
| 19 | Customer accounts | Watch credit | List with limit, exposure, and a "Near limit" / "Over limit" label. Detail: exposure breakdown, bookings, invoices. Change limit through confirmation |
| 20 | Invoices to issue; audit log | Issue correct invoices; prove agent actions | Drafts with lines from check-in and damage. Issue through approval card. Audit log filters: agent, actor type, outcome (OK, denied, pending approval), date; shows agent client_id and trace ID |
| 21 | ThunderID sign-in | Sign in | Nordvik logo, "Sign in to Nordvik", EN / SV. No org name in the subtitle unless ThunderID supports per-org text (unverified) |
| 22 | Approvals email sample | Show the approver email | From "Nordvik Maskinuthyrning", subject "Approval needed: …", one sentence, "Open approval" button, footer explaining why they got it and that Mailpit catches it |

## 5. UX copy and microcopy (EN / SV)

### Navigation and shell

Wireframe nav labels, as in `tools/src/i18n.py`. The wireframes prefix each item with its screen number ("1. Catalog"); the product should drop the numbers.

| Screen | EN (wireframes) | SV (wireframes) |
|---|---|---|
| 1 | Catalog | Katalog |
| 2 | Model detail | Modellvy |
| 3 | Booking request | Bokningsförfrågan |
| 4 | My bookings | Mina bokningar |
| 5 | Quotes | Offerter |
| 6 | Invoices | Fakturor |
| 7 | Company admin | Företagsadmin |
| 8 | Booking assistant | Bokningsassistent |
| 9 | Counter dashboard | Disköversikt |
| 10 | Booking requests | Bokningsförfrågningar |
| 11 | Quote builder | Offertbyggare |
| 12 | Depot calendar | Depåkalender |
| 13 | Dispatch board | Körplanering |
| 14 | Driver today | Chaufför idag |
| 15 | Check-out / check-in | Ut- & inlämning |
| 16 | Damage reports | Skaderapporter |
| 17 | Maintenance board | Underhållstavla |
| 18 | Approvals queue | Godkännandekö |
| 19 | Customer accounts | Kundkonton |
| 20 | Invoices & audit log | Fakturor & granskningslogg |
| 21 | ThunderID sign-in | ThunderID-inloggning |
| 22 | Approvals email (Mailpit) | Godkännandemejl (Mailpit) |
| Top bar, counter and manager only | Approvals (counter 3, manager 5) | Godkännanden |
| Top bar, customer | My requests 1, links to My bookings | Mina förfrågningar |
| Top bar, depot, service, shared | No approvals or requests button | – |
| Top bar | Assistant | Assistent |
| Role badge | Site worker / Company admin / Counter & Sales / Depot & Driver / Service Technician / Branch Manager | Platsbeställare / Företagsadmin / Disk & Sälj / Depå & Chaufför / Servicetekniker / Depåchef |

### Statuses

Wireframe labels first. Labels the wireframes do not have are marked "proposed".

| Object | EN | SV |
|---|---|---|
| Quote DRAFT / SENT / ACCEPTED | Draft / Sent / Accepted | Utkast / Skickad / Accepterad |
| Quote DECLINED / EXPIRED (proposed) | Declined / Expired | Avböjd / Utgången |
| Booking REQUESTED | Requested | Förfrågan skickad |
| Booking RESERVED | Reserved (48 h hold) | Reserverad (48 h) |
| Booking CONFIRMED | Confirmed | Bekräftad |
| Booking READY | Ready | Klar för utlämning |
| Booking ON_RENT | On rent | Uthyrd |
| Booking RETURN_DUE (proposed, not in wireframes) | Return due | Återlämning idag |
| Booking RETURNED | Returned | Återlämnad |
| Booking CLOSED | Closed | Avslutad |
| Booking CANCELLED (proposed) | Cancelled | Avbokad |
| Transport PLANNED / EN_ROUTE / DONE | Planned / En route / Done | Planerad / På väg / Klar |
| Transport SCHEDULED / DISPATCHED / FAILED (proposed) | Scheduled / Dispatched / Failed | Schemalagd / Skickad / Misslyckad |
| Unit AVAILABLE | Available | Ledig |
| Unit IN_SERVICE / GROUNDED | In service / Grounded | På service / Avställd (osäker) |
| Unit RESERVED / ON_RENT / IN_TRANSIT / RETIRED (proposed) | Reserved / On rent / In transit / Retired | Reserverad / Uthyrd / Under transport / Utrangerad |
| Catalog low stock | 1 unit free | 1 enhet ledig |
| Damage CHARGE_PROPOSED | Charge proposed | Avgift föreslagen (proposed SV) |
| Damage REPORTED / ASSESSED / CHARGED / WAIVED / DISPUTED (proposed) | Reported / Assessed / Charged / Waived / Disputed | Rapporterad / Bedömd / Debiterad / Efterskänkt / Bestridd |
| Work order SCHEDULED / IN_PROGRESS / WAITING_PARTS / DONE | Scheduled / In progress / Waiting parts / Done | Planerad / Pågår / Väntar på delar / Klar |
| Invoice DRAFT / ISSUED / PAID / OVERDUE | Draft / Issued / Paid / Overdue | Utkast / Utfärdad / Betald / Förfallen |
| Invoice APPROVED / CREDITED (proposed) | Approved / Credited | Godkänd / Krediterad |
| Approval PENDING / APPROVED / REJECTED | Pending approval / Approved / Rejected | Väntar på godkännande / Godkänd / Avvisad |
| Credit check | Within credit limit / Credit limit exceeded | Inom kreditgräns / Kreditgräns överskriden |
| Audit outcome | Denied (403) | Nekad (403) |

### Buttons

| Action | EN (wireframes) | SV (wireframes) |
|---|---|---|
| Catalog card | View details / Request booking | Visa detaljer / Begär bokning |
| Catalog | Ask booking assistant | Fråga bokningsassistenten |
| Assistant draft | Review & submit request | Granska & skicka förfrågan |
| Booking request | Submit booking request | Skicka bokningsförfrågan |
| Booking detail | View contract / Request extension | Visa avtal / Begär förlängning |
| Quote | Accept / Decline | Acceptera / Avböj |
| Counter confirm | Confirm booking | Bekräfta bokning |
| Counter, over limit | Route credit override to Branch Manager | Skicka kreditundantag till depåchef |
| Quote builder | Propose & send quote | Föreslå och skicka offert |
| Dispatch | Approve & dispatch route | Godkänn och skicka rutt |
| Driver | Mark delivered | Markera levererad |
| Driver, failed stop | Could not deliver | Kunde inte leverera |
| Driver, failed stop | Reason if unable to deliver: Site gate locked / no access · No recipient on site · Access blocked or unsafe ground · Wrong site address | Orsak om leverans ej kan utföras: Grind låst / ingen åtkomst · Ingen mottagare på plats · Blockerad infart eller osäker mark · Fel arbetsplatsadress |
| Inspection | Save inspection | Spara besiktning |
| Maintenance | Create work order / Propose grounding | Skapa arbetsorder / Föreslå avställning |
| Invoice | Issue invoice | Utfärda faktura |
| Company admin | Invite user | Bjud in användare |
| Approval card | Approve / Edit / Reject | Godkänn / Ändra / Avvisa |
| Approval email | Open approval in portal | Öppna godkännande i portalen |

Proposed, not in the wireframes: "Cancel booking" / "Avboka", "Mark picked up" / "Markera som hämtad", "Waive charge" / "Efterskänk avgift", "Mark as disputed" / "Markera som bestridd", "Request manager approval" / "Begär godkännande från depåchef".

### Empty states

| Screen | EN | SV |
|---|---|---|
| My bookings | No bookings yet. Find a machine in the catalog. | Inga bokningar än. Hitta en maskin i katalogen. |
| Quotes | No quotes yet. Quotes from Nordvik appear here. | Inga offerter än. Offerter från Nordvik visas här. |
| Invoices | No invoices yet. Invoices appear here after a rental is closed. | Inga fakturor än. Fakturor visas här när en uthyrning är avslutad. |
| Requests queue | No open requests. | Inga öppna förfrågningar. |
| Approvals | Nothing waiting for you. | Inget väntar på dig. |
| Driver today | No stops today. | Inga stopp idag. |
| Dispatch board | No transport jobs for this date. | Inga transportuppdrag för detta datum. |
| Damage reports | No open damage reports. | Inga öppna skaderapporter. |
| Catalog search | No machines match "{q}". Try another word or category. | Inga maskiner matchar "{q}". Prova ett annat ord eller en annan kategori. |

### Errors

| Case | EN | SV |
|---|---|---|
| Dates missing | Choose a start and end date. | Välj start- och slutdatum. |
| End before start | The end date must be after the start date. | Slutdatumet måste vara efter startdatumet. |
| Not available | This machine is not available for these dates. See alternatives below. | Maskinen är inte tillgänglig för dessa datum. Se alternativen nedan. |
| Unit taken meanwhile | Someone just reserved the last unit. Choose other dates or a similar machine. | Någon reserverade just den sista enheten. Välj andra datum eller en liknande maskin. |
| Project missing | Choose a project. | Välj ett projekt. |
| Cost centre missing | Choose a cost centre. | Välj ett kostnadsställe. |
| Over credit limit (counter) | This booking puts {customer} {amount} over the credit limit. Route a credit override to the branch manager. | Bokningen gör att {customer} överskrider kreditgränsen med {amount}. Skicka kreditundantag till depåchefen. |
| Service error (wireframe preview) | Could not reach rental-core through the Choreo Labs API Platform Gateway (HTTP 503). Retry in a moment. | Kunde inte nå rental-core via Choreo Labs API Platform Gateway (HTTP 503). Försök igen om en stund. |
| Hold expired | The 48-hour hold has expired. Check availability again before confirming. | 48-timmarsreservationen har gått ut. Kontrollera tillgängligheten igen innan du bekräftar. |
| Meter lower | Meter hours are lower than at check-out ({n} h). Check the reading. | Mätarställningen är lägre än vid utlämning ({n} h). Kontrollera avläsningen. |
| Photo upload failed | The photo did not upload. Try again. | Fotot laddades inte upp. Försök igen. |
| Not allowed | You don't have permission to do this. | Du har inte behörighet att göra detta. |
| Extension not possible | The machine is booked after this date. Contact Nordvik for alternatives. | Maskinen är bokad efter detta datum. Kontakta Nordvik för alternativ. |
| Generic | Something went wrong. Try again. | Något gick fel. Försök igen. |

### Confirmations and approvals

| Case | EN | SV |
|---|---|---|
| Request sent | Request sent. Nordvik will confirm your booking. | Förfrågan skickad. Nordvik bekräftar din bokning. |
| Quote accepted (wireframes) | Quote accepted. Booking request created for counter confirmation. | Offert accepterad. Bokningsförfrågan skapad för bekräftelse av disken. |
| Request submitted (wireframes) | Booking request submitted (status: REQUESTED). | Bokningsförfrågan skickad (status: FÖRFRÅGAN). |
| Quotes subtitle (wireframes) | Review offers from Nordvik Maskinuthyrning. Accepting a quote creates a booking request for counter confirmation. | Granska offerter från Nordvik Maskinuthyrning. När du accepterar skapas en bokningsförfrågan som bekräftas av disken. |
| Booking request subtitle (wireframes) | Units are held for 48 hours while a booking is RESERVED, until Nordvik counter staff confirms it. | Maskiner hålls reserverade i 48 timmar medan bokningen har status RESERVERAD, tills Nordviks diskpersonal bekräftar den. |
| Contract box, before confirmation (wireframes) | Created when Nordvik counter confirms the booking · Estimated deposit 8 000 kr. | Skapas när Nordviks diskpersonal bekräftar bokningen · Beräknad deposition 8 000 kr. |
| Delivery failed (wireframes) | Delivery marked failed with reason logged to dispatch. | Leverans markerad som misslyckad och orsak loggad till körplanering. |
| Sent to manager (read-only card, wireframes) | Sent to Branch Manager · Pending approval | Skickad till depåchef · Väntar på godkännande |
| Sent to dispatch approver (read-only card, wireframes) | Sent to Depot Lead · Pending approval | Skickad till depåansvarig · Väntar på godkännande |
| Link on read-only card (wireframes) | View in approvals queue | Visa i godkännandekön |
| Cancel booking | Cancel booking {id}? This cannot be undone. | Avboka {id}? Det går inte att ångra. |
| Booking confirmed | Booking confirmed. The contract is ready. | Bokningen är bekräftad. Avtalet är klart. |
| Waiting for manager | Waiting for branch manager approval. | Väntar på godkännande från depåchefen. |
| Approved (wireframes) | Approval recorded. Notification logged in Mailpit. | Godkännande sparat. Avisering loggad i Mailpit. |
| Rejected (wireframes) | Proposal rejected. Agent action was not executed. | Förslaget avvisades. Ingen åtgärd utfördes. |
| Card footer | Proposed by {agent} · Approver {role} | Föreslaget av {agent} · Godkännare {role} |
| Approved | Approved by {name} at {time} | Godkänd av {name} kl. {time} |
| Approved edited | Approved by {name} at {time} (edited) | Godkänd av {name} kl. {time} (ändrad) |
| Rejected | Rejected by {name} at {time} | Avvisad av {name} kl. {time} |
| Reject reason | Reason (optional) | Orsak (valfritt) |
| Delivered | Stop marked as delivered. | Stoppet är markerat som levererat. |
| Invoice issued | Invoice {id} issued. | Faktura {id} utfärdad. |
| Email subject | Approval needed: {action} | Godkännande behövs: {action} |
| Email footer | You get this email because you are the approver. The bell in the portal shows the same count. Demo: this email is caught by Mailpit. | Du får detta mejl eftersom du är godkännare. Klockan i portalen visar samma antal. Demo: mejlet fångas av Mailpit. |

## 6. Spec gaps and risks, ranked

| # | Where | Why it hurts | Fix |
|---|---|---|---|
| 1 | Dispatch approver. DEMO_SCRIPT Act 5 and the logistics agent owner say "depot lead"; SEEDING_SPEC roles have no depot lead | Nobody in the role list clearly owns "Approve and dispatch", so the demo has to improvise who clicks | Default: the branch manager dispatches, and counter / sales can edit routes but not dispatch. Alternative: add a `depot-lead` role |
| 2 | Contract acceptance. `rental_contract` has `accepted_by_sub`; API lets the customer admin accept; DOMAIN_MODEL says "demo: accepted checkbox" | Unclear when the checkbox appears, who ticks it, and whether READY or ON_RENT can happen before acceptance | Show the contract on booking detail after CONFIRMED; company admin accepts. Do not block delivery on acceptance in the demo (Assumption) |
| 3 | Quote acceptance vs booking confirmation. API: accepting a quote "creates a booking request" | The customer may think accepting confirms the rental | Resolved in the wireframes: "Quote accepted. Booking request created for counter confirmation." Keep that wording |
| 4 | Customer labels for internal statuses (RESERVED, READY, RETURN_DUE) | Internal words confuse customers | Use the customer-facing labels in FLOWS §3 |
| 5 | RETURN_DUE trigger is not defined | Timeline and dashboard "returns" lists may disagree | Set RETURN_DUE automatically on the return date if not checked in (Assumption) |
| 6 | Extension request: booking detail offers it (UX_BRIEF), API `/extend` says "request or apply", no status for a pending extension | Customer cannot see whether the extension was accepted | Add an extension request state (pending / applied / declined) or show it as an approval for counter staff. Default: pending until counter applies |
| 7 | Site worker scope: "see own projects' bookings" | Unclear what "own" means | Default: bookings the site worker requested, plus bookings on projects they are assigned to if assignment exists |
| 8 | Customer-side approval (D5) | Optional rule adds a step and an approvals view for company admins | Off by default; requests go straight to Nordvik |
| 9 | Damage waiver and charges | Customer sees a damage charge without knowing if the waiver applies | Show waiver status on the booking and on the invoice line ("Covered by damage waiver") |
| 10 | Warning colour `#C77700` | Fails AA for text (3.46:1) | The wireframes already fix this: warning chips use `#8A4D00` text on `#FEF3D6`. Keep that; use `#C77700` only for icons, dots and borders |
| 11 | Photos: customers may see condition photos (not stated) | Disputes need evidence; staff photos may show internal notes | Default: customer sees check-out and check-in photos for their own bookings, no internal notes (Assumption) |
| 12 | Driver signature: "signature name" in API | A typed name is weaker proof, a drawn signature is harder on phones and for accessibility | Default: typed name plus photos |
| 13 | Prices excl. or incl. VAT on catalog | B2B expects excl. VAT; mixed display causes distrust | Label "excl. VAT" on catalog and quotes; invoices show VAT 25% |
| 14 | Swedish category and status wording not specified | Inconsistent SV labels across screens | Use the copy table in §5 as the source |

## 7. Accessibility requirements for the build (WCAG 2.2 AA)

These are requirements, not results. The wireframe worker runs the checks.

- **Contrast:** follow §1. Text 4.5:1, large text 3:1, control borders, icons that carry meaning and focus rings 3:1.
- **Focus ring:** keep the two-tone ring from §1 rule 4 (3 px amber outline plus 2 px navy ring) on every focusable element, including on the navy top bar.
- **Not colour alone (1.4.1):** status chips, calendar blocks and route states always carry text; calendar blocks also use a pattern or icon.
- **Keyboard (2.1.1):** every action works by keyboard, including moving stops on the dispatch board ("Move to…" menu), calendar navigation, photo comparison and the agent panel toggle.
- **No keyboard trap (2.1.2)** in the agent panel, sheets, dialogs and the photo viewer.
- **Focus visible and not obscured (2.4.7, 2.4.11):** sticky top bar and bottom sheets must not cover the focused element.
- **Focus order (2.4.3):** top bar, left nav, main, agent panel. Opening a dialog moves focus into it; closing returns focus to the trigger.
- **Skip link** to main content.
- **Target size (2.5.8):** at least 24 × 24 px everywhere; driver view at least 48 × 48 px.
- **Dragging (2.5.7):** any drag action has a single-pointer alternative.
- **Labels and names (1.3.1, 3.3.2, 4.1.2):** visible labels on all inputs; icon buttons have accessible names ("Approvals, 3 pending"); EN | SV switch is a group with the current language marked (`aria-pressed` or `lang`).
- **Language (3.1.1, 3.1.2):** `<html lang>` matches the UI; Swedish data inside English UI does not need marking unless read wrongly (optional `lang="sv"` on data values).
- **Errors (3.3.1, 3.3.3):** inline, in text, linked to the field with `aria-describedby`, saying how to fix it.
- **Status messages (4.1.3):** approval decisions, request sent, live updates announced through `aria-live="polite"`; new approval cards never steal focus.
- **Consistent help (3.2.6)** and **redundant entry (3.3.7):** project address reused as site address.
- **Accessible authentication (3.3.8):** no cognitive test; allow paste in password fields.
- **Reflow (1.4.10):** usable at 320 px wide without horizontal scrolling, except the calendar grid, which scrolls inside its own labelled region. Text spacing (1.4.12) and 200% zoom (1.4.4) must not clip.
- **Motion (2.3.3):** respect `prefers-reduced-motion`.
- **Images:** machine images have alt text with the model name; condition photos have captions with side and date.
- **Tables:** calendar, invoices and audit log use proper table headers.

## 8. Open questions and UX defaults for Tommy

Defaults are what this package assumes until Tommy decides. Duplicates between my list and the wireframe worker's list are merged.

| # | Question | Default |
|---|---|---|
| 1 | Who dispatches routes? There is no "depot lead" role in SEEDING_SPEC | Branch manager dispatches; counter can edit routes. The wireframes still name "Depot Lead (Depot Göteborg)" as approver |
| 2 | Do site worker requests go straight to Nordvik? (D5) | Yes, straight to Nordvik; admin pre-approval off |
| 3 | Can a site worker accept quotes? | No. Read only for the site worker; company admin accepts |
| 4 | Does contract acceptance block delivery? | No. Contract appears after confirmation, accepted by the company admin, not blocking |
| 5 | Customer labels for statuses? | Customer-friendly labels in FLOWS §3, as the wireframes now show (Request sent, Confirmed, On its way, On site, Due back, Returned, Invoiced). Staff keep internal labels |
| 6 | Who applies an extension request? | Counter applies; customer sees "Extension requested" until then |
| 7 | Can customers see condition photos? | Yes, for their own bookings |
| 8 | Are catalog prices shown excl. VAT? | Yes, labelled "excl. VAT" |
| 9 | Driver signature | Typed recipient name (required) plus photos; the signature pad is optional, as the wireframes now show |
| 10 | Discount threshold and hold time (D6, D7) | 10% and 48 hours |
| 11 | Brand name and palette (D1) | Nordvik Maskinuthyrning and the proposed palette |
| 12 | Warning chip colour | `#8A4D00` text on `#FEF3D6` |
| 13 | Customer persona in the wireframes | Opens as Erik (site worker) with all 8 customer screens. In the product, hide quote actions, Invoices and Company admin from site workers |
| 14 | Booking assistant placement | Right panel on every customer screen, plus screen 8 |
| 15 | Tables with the agent panel open | Stack tables vertically so no columns clip at 1440 px |
| 16 | Damage charge Edit | Manager edits 2 850 kr to 2 500 kr; INV-2027-0318 becomes 9 464 kr excl. VAT, 2 366 kr VAT, 11 830 kr total |
| 17 | ThunderID sign-in preview | Org pills for parent, customer and depot, plus demo account buttons |

Resolved since the last round: quote acceptance wording, the 48-hour hold copy, B-2027-000124 status, WO-2027-0085 status, approvals bell visibility, "Could not deliver", focus ring and border contrast.

## 9. Handoff checklist for the coding agent

- [ ] Build the shared shell once: top bar with logo, org context, role badge, EN | SV, approvals bell, assistant toggle; role-based left nav; agent panel.
- [ ] One `ApprovalCard` component used in the panel, on the object and in Approvals, with one shared state and Edit / Reject flows.
- [ ] Never render an action button the current role cannot complete; show the approver instead.
- [ ] Cards waiting on someone else are read-only, e.g. the technician's damage card "Sent to Branch Manager · Pending approval" and the depot dispatch card "Sent to Depot Lead · Pending approval", each with "View in approvals queue".
- [ ] Approvals button only for roles that approve (counter, branch manager). Customers get "My requests"; depot, driver and service get neither.
- [ ] Use the two-tone focus ring and `--border-strong` `#6B7A88` from §1.
- [ ] All UI strings in EN and SV language files; data stays Swedish; formats per §2.
- [ ] Status chips use the §5 labels and the §1 colour rules; warning colour never as text.
- [ ] Customer booking timeline uses customer labels.
- [ ] Credit check on counter booking detail; over limit replaces Confirm with Request credit override.
- [ ] Driver view works at phone width with 48 px targets and a non-drag way to do everything.
- [ ] Check-in shows check-out values beside inputs; meter warning.
- [ ] Damage detail shows check-out vs check-in photos side by side, stacked on narrow screens.
- [ ] Meet §7 accessibility requirements; run axe and keyboard checks.
- [ ] Branding: only Nordvik and Choreo Labs names anywhere.

## 10. Mismatches with the wireframes

Checked against the rebuilt wireframes (14:38), `tools/src/i18n.py` and `ux/WIREFRAME-SUMMARY.md`. Only what remains is listed, ranked by user impact.

Fixed in the rebuild and removed from this list: the 2 500 kr damage charge and INV-2027-0318 totals (9 464 kr excl. VAT, 2 366 kr VAT, 11 830 kr), including the manager's damage card "Proposed" line; B-2027-000124 "Requested" in both views; the 48-hour hold copy; WO-2027-0085 "Scheduled"; approvals bell visibility; "Could not deliver"; quote acceptance wording; focus ring; border contrast; "1 unit free" on the Saxlift card. Fixed at 14:38: overdue service on NV-EX-0007 now proposes "In service" with a booking lock (filter chip "Service lock" / "Servicespärr"), not grounding; the driver enters a required typed "Received by" name, with the signature pad optional; the customer timeline uses customer labels (Request sent, Confirmed, On its way, On site, Due back, Returned, Invoiced); the static HTML fallbacks in `customer.html` match `i18n.py`.

| # | Where | What the wireframes show | Recommendation |
|---|---|---|---|
| 1 | Dispatch card and logistics panel (`depot.html#dispatch`) | Approver "Depot Lead (Depot Göteborg)" with a "Role to confirm" chip; read-only label "Sent to Depot Lead · Pending approval" | No depot lead role exists (spec gap §6 item 1). Open question 1: switch to "Branch manager" if Tommy picks the default |
| 2 | Customer My bookings | Unit numbers on returned and closed bookings (NV-EX-0012, NV-GN-0004) | Acceptable for past rentals; keep unit numbers off catalog and availability |
| 3 | Index | "Nordvik brand tokens (WCAG 2.2 AA checked)" | Fine if it refers to the wireframe worker's checks; keep the caveat that `#C77700` is never used as text |
| 4 | Every wireframe page | "Preview state: Default / Empty / Error / Approval pending" bar | Fine for review; must not ship in the product |
