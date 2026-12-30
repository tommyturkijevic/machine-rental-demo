# UX_BRIEF.md: for Pixel

Design clickable HTML wireframes, UX notes, flows and brand assets for the **Nordvik Maskinuthyrning** portal, in the same format as the dental lab portal (`/workspace/dental-lab-portal-demo/ux/`): `ux/wireframes/*.html`, `ux/UX-NOTES.md`, `ux/FLOWS.md`, `ux/brand/`, `ux/screenshots/`.

Tommy's requirements: **nice looking**, and **only Choreo Labs** naming (plus the Nordvik brand). Never the former company name.

## Brand (proposal)
Nordvik Maskinuthyrning. Navy `#0F2A43`, teal `#0E7C86`, safety amber `#F2A900`, mist `#F3F6F8`, graphite `#3B4652`. Status colours: green `#2E7D4F`, amber `#C77700`, red `#C0392B`. Tagline: "Rätt maskin, rätt tid, rätt plats." Please refine the logo (rounded square, excavator-arm / "N" monogram, amber dot) and produce light/dark lockups, icon and favicon, plus a ThunderID sign-in theme.

## Look and feel
- Modern B2B rental site feel: large machine photos/illustrations on catalog cards, clear prices "1 450 kr/day · 5 200 kr/week", availability chips.
- Generous spacing, rounded cards, subtle shadows, consistent icon set.
- Depot availability calendar (units × days) for staff; simple date range picker for customers.
- Driver view works on a phone (large tap targets, stop list, "Mark delivered").
- WCAG 2.2 AA; English default with EN | SV switch on every screen; Swedish example data.

## Shared shell
Top bar: logo, org context (e.g. "Byggpartner Väst AB" or "Depot Göteborg"), role badge, user, EN | SV, approvals bell with count, assistant toggle. Left nav per role. Right agent panel (~330 px), collapsible. Same approval card pattern as the dental demo: title, What, Why, Now / Proposed, "Proposed by <agent> · Approver <role>", Approve | Edit | Reject; badge plus Mailpit email.

## Views and key screens

**Customer portal (company admin, site worker)**
1. Home / catalog with categories (excavators, lifts, compactors, generators, scaffolding, small tools) and search.
2. Machine model detail: specs, rates, deposit, certificate needs, availability for chosen dates, add-ons.
3. Booking request: dates, project, cost centre, delivery or pickup, site address, price summary.
4. My bookings list and booking detail with status timeline, delivery window, contract, extension request.
5. Quotes: received quotes, accept / decline.
6. Invoices by project and cost centre.
7. Company admin: users (invite), projects, cost centres, credit limit and exposure (read-only).
8. Booking assistant panel.

**Counter / sales**
9. Dashboard: today's pickups, returns, requests.
10. Booking requests queue and booking detail with confirm (credit check shown).
11. Quote builder with quote and upsell agent suggestions.
12. Depot availability calendar.

**Depot / driver**
13. Dispatch board: transport jobs and routes for a date, logistics planner proposal.
14. Driver today: stops, navigation hint, complete with signature and photos.

**Service technician**
15. Check-out / check-in form: meter hours, fuel, checklist, condition photos.
16. Damage reports list and detail with photo comparison (check-out vs check-in) and triage agent assessment.
17. Maintenance board: service due, work orders, downtime.

**Branch manager**
18. Approvals queue (discounts, credit overrides, damage charges, grounding, invoices).
19. Customer accounts with credit limits.
20. Invoices to issue; audit log filtered by agent.

**Shared**
21. ThunderID sign-in with Nordvik branding.
22. Approvals email sample (Mailpit).

## Flows to describe in `ux/FLOWS.md`
- C1 Customer books with the booking assistant (request only).
- C2 Company admin manages users, projects, cost centres.
- C3 Customer accepts a quote and sees the contract.
- S1 Counter turns a request into a quote with the upsell agent; send approval.
- S2 Confirm booking, credit limit exceeded → manager approval.
- L1 Logistics planner proposes routes; dispatch approval; driver completes stops.
- T1 Check-out and check-in with photos and meter hours.
- T2 Damage triage: assessment, proposed charge, manager edit and approve, invoice lines.
- T3 Service due → work order; grounding an unsafe machine.
- M1 Manager issues invoice; customer sees it by cost centre.
- A1 Approval notification: badge plus email.
