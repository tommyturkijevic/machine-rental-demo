# WIREFRAME-SUMMARY.md — Nordvik Maskinuthyrning UX Wireframes

Prepared by Pixel (UX designer) on 30 Dec 2026 (Europe/Stockholm).
All wireframes are self-contained HTML files (inline CSS + vanilla JS, zero external CDN or framework dependencies, relative links for offline use) under `ux/wireframes/`, generated from `ux/tools/build.py`.

## 1. Screen-to-File Map (All 22 Screens + Index)

| # | Screen | Persona | File & Anchor | Screenshot |
|---|---|---|---|---|
| — | Wireframe index & launcher | Shared | `wireframes/index.html` | `screenshots/00-index.png` |
| 1 | Home / Machine catalog | Customer (Site worker / Admin) | `wireframes/customer.html#catalog` | `screenshots/01-customer-catalog.png` |
| 2 | Machine model detail | Customer | `wireframes/customer.html#model-detail` | `screenshots/02-customer-model-detail.png` |
| 3 | Booking request | Customer | `wireframes/customer.html#booking-request` | `screenshots/03-customer-booking-request.png` |
| 4 | My bookings & detail | Customer | `wireframes/customer.html#my-bookings` | `screenshots/04-customer-my-bookings.png` |
| 5 | Received quotes | Customer (Admin) | `wireframes/customer.html#quotes` | `screenshots/05-customer-quotes.png` |
| 6 | Invoices by project & cost centre | Customer (Admin) | `wireframes/customer.html#invoices` | `screenshots/06-customer-invoices.png` |
| 7 | Company admin | Customer (Admin) | `wireframes/customer.html#company-admin` | `screenshots/07-customer-company-admin.png` |
| 8 | Booking assistant | Customer | `wireframes/customer.html#booking-assistant` | `screenshots/08-customer-booking-assistant.png` |
| 9 | Counter dashboard | Counter & Sales | `wireframes/counter.html#dashboard` | `screenshots/09-counter-dashboard.png` |
| 10 | Booking requests queue & credit check | Counter & Sales | `wireframes/counter.html#requests` | `screenshots/10-counter-requests.png` |
| 11 | Quote builder & upsell suggestions | Counter & Sales | `wireframes/counter.html#quote-builder` | `screenshots/11-counter-quote-builder.png` |
| 12 | Depot availability calendar | Counter & Sales | `wireframes/counter.html#availability` | `screenshots/12-counter-availability.png` |
| 13 | Dispatch board | Depot & Driver | `wireframes/depot.html#dispatch` | `screenshots/13-depot-dispatch.png` |
| 14 | Driver today (mobile-ready) | Depot & Driver | `wireframes/depot.html#driver-today` | `screenshots/14-depot-driver-today.png` |
| 15 | Check-out / check-in inspection | Service Technician | `wireframes/service.html#inspection` | `screenshots/15-service-inspection.png` |
| 16 | Damage reports & photo comparison | Service Technician | `wireframes/service.html#damage` | `screenshots/16-service-damage.png` |
| 17 | Maintenance board | Service Technician | `wireframes/service.html#maintenance` | `screenshots/17-service-maintenance.png` |
| 18 | Branch manager approvals queue | Branch Manager | `wireframes/manager.html#approvals` | `screenshots/18-manager-approvals.png` |
| 19 | Customer accounts & credit limits | Branch Manager | `wireframes/manager.html#accounts` | `screenshots/19-manager-accounts.png` |
| 20 | Invoices to issue & agent audit log | Branch Manager | `wireframes/manager.html#invoices-audit` | `screenshots/20-manager-invoices-audit.png` |
| 21 | ThunderID sign-in (Nordvik theme) | Shared | `wireframes/shared.html#signin` | `screenshots/21-shared-signin.png` |
| 22 | Approvals email sample (Mailpit) | Shared | `wireframes/shared.html#mailpit` | `screenshots/22-shared-mailpit.png` |

Additional verification screenshots:
- `screenshots/23-customer-catalog-sv.png` — Swedish UI mode (`lang="sv"`) at 1440 px.
- `screenshots/24-customer-catalog-mobile-390.png` — Customer catalog at 390 px mobile viewport.

## 2. Brand Assets (`ux/brand/`)

Original geometric Nordvik Maskinuthyrning logo (rounded Navy square, stylized Teal "N" / excavator boom, Safety Amber pivot dot):
- `brand/nordvik-lockup-light.svg`
- `brand/nordvik-lockup-dark.svg`
- `brand/nordvik-icon-light.svg`
- `brand/nordvik-icon-dark.svg`
- `brand/favicon.svg`

### Color Contrast Pairings (WCAG 2.2 AA verified)
- Primary Navy `#0F2A43` on White `#FFFFFF` (~14.7:1) and Mist `#F3F6F8` (~13.5:1).
- Primary Teal `#0E7C86` buttons with White `#FFFFFF` text (~4.82:1, hover `#0B646C` >6.4:1).
- Safety Amber `#F2A900` is used exclusively with Navy `#0F2A43` text (~7.0:1) or as border/dot accents — never as text on white.
- Warning chips use dark amber text `#8A4D00` on soft amber `#FEF3D6` (~6.3:1) instead of `#C77700` on white (which fails AA for normal text).
- Success chips use `#1E603A` on `#E8F5EE` (>6.8:1); Danger chips use `#A92B1E` on `#FDECEA` (~6.2:1).
- Focus indicator (WCAG 1.4.11): two-tone ring — inner 2 px Navy `#0F2A43` (14.66:1 on white, 13.51:1 on Mist) + outer 3 px Safety Amber `#F2A900` (7.30:1 on Navy topbar).
- Input & secondary button borders (WCAG 1.4.11): `--border-strong: #6B7A88` (4.41:1 on white, 4.06:1 on Mist).

## 3. Example Data Used (All Synthetic Swedish Data from `SEEDING_SPEC.md` & `DEMO_SCRIPT.md`)

Every screen displays an explicit `Example data (synthetic Swedish demo dataset)` badge in the top meta bar.
- **Customer companies:** Byggpartner Väst AB (`556812-4019`, 250 000 kr limit, 142 500 kr exposure, 8% agreement), Sjöbris Bygg AB (`556744-9102`, 200 000 kr limit, 212 500 kr exposure — credit override demo), Lindqvist Mark & Anläggning AB (`556903-2281`, 400 000 kr, 12%), Kvist El & Installation AB (`556619-7734`, 150 000 kr, 5%), Älvhem Anläggning AB.
- **Demo cast:** Erik Sandberg (site worker), Anna Lindberg (company admin), Johan Berg (counter/sales), Karim Haddad (driver), Sara Nilsson (service tech), Peter Åkesson (branch manager).
- **Anchors:** Project `Skola Mölndal etapp 2` (`Kvarnbygatan 14, 431 34 Mölndal`, `CC-410 Mark`), `Kv. Älven 4, Hisings Backa`, Booking `B-2027-000124` (new request), `B-2027-000125` (Sjöbris credit override), `B-2027-000118` (returned `NV-EX-0012` with ~8 cm bucket edge dent & 30% fuel), Quote `Q-2027-0042`, Damage report `DR-2027-0019`, Work orders `WO-2027-0084` / `WO-2027-0085`, Overdue unit `NV-EX-0007` (+15 h past 500 h service → proposed `IN SERVICE` + booking lock, not Grounded), Invoice `INV-2027-0318`, 7 transport jobs across 2 trucks (`NV-TR-01`, `NV-TR-02`).
- **Agents:** `agent-booking-assistant`, `agent-quote-upsell`, `agent-damage-triage`, `agent-logistics-planner`.

## 4. Preview States & Status Labels

- **Preview states bar** (on every page): `Default`, `Empty`, `Error` (HTTP 503 via Choreo Labs API Platform Gateway), and `Approval pending`.
- **Interactive controls:** Live EN/SV toggle, collapsible right Agent Panel (~330 px), catalog category filter pills, approval card `Approve | Edit | Reject` actions (shown only to the approver role; non-approver screens `service.html#damage`, `service.html#maintenance`, and `depot.html#dispatch` render read-only status + `View in approvals queue` link), ThunderID org branding switcher (Screen 21), and Mailpit inbox message switcher (Screen 22).
- **Customer timeline labels (Screen 4):** `Request sent` → `Confirmed` → `On its way` → `On site` → `Due back` → `Returned` → `Invoiced` (SV: `Förfrågan skickad` → `Bekräftad` → `På väg` → `På plats` → `Retur närmar sig` → `Återlämnad` → `Fakturerad`). Staff screens retain internal status labels.
- **Driver delivery proof (Screen 14):** Required `Received by` typed name + photos; signature pad is optional (`Signature optional, name and photos required`).
- **Open role question (Screen 13):** `Depot Lead` approver carries a `Role to confirm` chip for Tommy.
- **Status chips:** `Available`, `1 unit free`, `Requested`, `Reserved (48 h hold)`, `Confirmed`, `Ready`, `On rent`, `Returned`, `Closed`, `Pending approval`, `Approved`, `Rejected`, `Draft`, `Sent`, `Accepted`, `Issued`, `Paid`, `Overdue`, `In service`, `Grounded`, `Scheduled`, `In progress`, `Waiting parts`, `Done`, `Within credit limit`, `Credit limit exceeded`, `Denied (403)`.

## 5. SV/EN Bilingual Mechanism

- Every UI string is bound via `data-i18n` / `data-i18n-placeholder` / `data-i18n-aria` to `window.NORDVIK_I18N` (491 EN/SV keys, 100% build-time parity verified).
- Switching `EN | SV` updates `<html lang="en|sv">`, persists to `localStorage.nordvik_lang`, and carries across all page navigations. URL parameter `?lang=sv` or `?lang=en` overrides for direct deep links.
- Swedish example data (company names, machine names, projects, cost centres, addresses, people) intentionally stays Swedish in both modes.

## 6. UX Defaults & Assumptions (for Tommy to Confirm)

Each default below is implemented in the wireframes and should be confirmed or adjusted by Tommy:

1. **Warning chip color token (Default):** Used dark amber text `#8A4D00` on `#FEF3D6` instead of `#C77700` on white so normal-size chip text passes WCAG 2.2 AA (4.5:1). *Alternative:* keep `#C77700` only as a border/icon accent with Navy text.
2. **Customer persona user switch (Default):** Customer portal opens as Erik Sandberg (Site worker) with access to all 8 customer screens in the wireframe nav, while Company Admin (Screen 7) and Quote Accept (Screen 5) represent Anna Lindberg's permissions. *Alternative:* split Site worker and Company admin into two separate HTML files.
3. **Site worker booking approval rule (Default):** Matches `OPEN_ITEMS.md` D5 — site worker requests go directly to Nordvik; the optional company-admin pre-approval toggle is shown as off on Screen 7.
4. **Booking Assistant placement (Default):** Shown both as the collapsible 330 px right panel across all customer screens AND as a dedicated full-screen anchor (`customer.html#booking-assistant`, Screen 8) for presenter clarity.
5. **Stacked tables on narrow-main staff views (Default):** On screens with two multi-column tables (Company Admin, Counter Dashboard, Dispatch Board), tables stack vertically when the 330 px agent panel is open so no columns clip at 1440 px. *Alternative:* collapse the agent panel by default on table-heavy screens.
6. **Damage charge editing (Default):** Clicking `Edit` on the Branch Manager approval card represents adjusting the proposed damage charge from 2 850 kr to 2 500 kr (yielding 9 464 kr excl. VAT / 2 366 kr VAT / 11 830 kr total on `INV-2027-0318`) before approving.
7. **ThunderID hosted sign-in org switcher (Default):** Screen 21 includes top pills to preview Parent / Customer / Depot branding on the same wireframe, plus demo quick-switch account buttons for live presenting.

## 7. Automated Verification Results

Run via Playwright + headless Chrome + axe-core 4.14.1 across all 23 views (index + 22 screens):
- **JS / console errors:** 0 (0 console errors, 0 page errors)
- **Internal links & anchors:** 157 checked, 0 broken
- **EN/SV key parity:** 491 keys in EN and SV, 0 missing
- **SV mode persistence & leftover-English check:** `localStorage` + `<html lang="sv">` persisted across all 23 screens; 0 leftover English UI strings
- **Keyboard reachability & focus:** 23/23 screens passed Tab focus check with visible 3 px amber focus ring; all `.table-wrap` regions have `tabindex="0"`
- **axe-core WCAG 2.2 AA:** 46 runs (23 EN + 23 SV), **0 violations**
- **Horizontal overflow:** 0 screens overflowing at 320 px, 0 screens overflowing at 390 px
- **Brand hard-rule check:** 0 occurrences of the forbidden former company name across `ux/` and `/tmp/rental-ux-build/`
