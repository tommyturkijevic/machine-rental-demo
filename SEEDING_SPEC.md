# SEEDING_SPEC.md: Nordvik machine rental demo

Synthetic data only. Faker `sv_SE` with a fixed seed (proposed `20270101`) so every run gives the same data. Seeding is idempotent: re-running updates rather than duplicates.

## 1. ThunderID organizations

```text
nordvik (Nordvik Maskinuthyrning AB)
├── depot-goteborg   (Depot Göteborg, Ringön)
├── depot-stockholm  (Depot Stockholm, Västberga)
├── depot-malmo      (Depot Malmö, Fosie)
└── customers/
    ├── byggpartner-vast        (Byggpartner Väst AB)
    ├── lindqvist-mark          (Lindqvist Mark & Anläggning AB)
    ├── sjobris-bygg            (Sjöbris Bygg AB)
    ├── kvist-el                (Kvist El & Installation AB)
    ├── norrstrand-fastighet    (Norrstrand Fastighetsservice AB)
    └── alvhem-anlaggning       (Älvhem Anläggning AB)
```

Customer-to-depot service is data in `customer_depot`: Byggpartner Väst → Göteborg, Malmö; Lindqvist Mark → Göteborg; Sjöbris Bygg → Stockholm; Kvist El → Göteborg, Stockholm; Norrstrand → Stockholm; Älvhem → Malmö, Göteborg.

## 2. Roles

| Role | Org | Can |
|---|---|---|
| `customer-admin` | customer company | Manage users, projects, cost centres; accept quotes and contracts; see all company bookings and invoices; approve site worker requests if the company requires it (proposed option) |
| `customer-orderer` | customer company | Browse, ask the booking assistant, create booking requests, see own projects' bookings |
| `counter-sales` | depot | Quotes, bookings, confirm bookings within credit limit, check-out/check-in at the counter, draft invoices |
| `depot-driver` | depot | Today's route, complete stops, delivery/pickup photos |
| `service-tech` | depot | Inspections, damage reports, work orders |
| `branch-manager` | depot (or parent for all) | Discount overrides, credit overrides and limits, damage charges, grounding machines, issuing invoices, credit notes, audit log |
| `rental-admin` | parent | Everything, all depots |

## 3. Demo users (passwords from `.env`, demo-only)

| User | Role | Org |
|---|---|---|
| Anna Lindberg | `customer-admin` | Byggpartner Väst AB |
| Erik Sandberg | `customer-orderer` | Byggpartner Väst AB |
| Maria Ek | `customer-admin` | Sjöbris Bygg AB |
| Johan Berg | `counter-sales` | Depot Göteborg |
| Karim Haddad | `depot-driver` | Depot Göteborg |
| Sara Nilsson | `service-tech` | Depot Göteborg |
| Peter Åkesson | `branch-manager` | Depot Göteborg |
| Lena Holm | `rental-admin` | Nordvik (parent) |

Email addresses use `@nordvik.example` and `@<customer>.example`; all mail lands in Mailpit.

## 4. Agents (ThunderID Identities → Agents)

| Agent | ThunderID name | OU | Owner | Scopes |
|---|---|---|---|---|
| Booking assistant | `agent-booking-assistant` | `customers/` | rental-admin | read + `booking:request` |
| Quote and upsell agent | `agent-quote-upsell` | `nordvik` | counter-sales lead | read + `quote:draft` |
| Damage and maintenance triage agent | `agent-damage-triage` | `depot-goteborg` | service lead | read + `damage:assess`, `maintenance:plan`, `invoice:draft` |
| Logistics planner | `agent-logistics-planner` | `depot-goteborg` | depot lead | read + `logistics:plan` |

Each agent's `client_id` is written to `agent_registry` with the Agent Manager ID.

## 5. Postgres seed volumes (proposed)

| Table | Rows | Notes |
|---|---|---|
| depot | 3 | Göteborg, Stockholm, Malmö |
| customer_company | 6 | Swedish names, synthetic org numbers `556xxx-xxxx` |
| app_user | ~30 | demo users above plus Faker staff and customer users |
| project | ~18 | e.g. "Kv. Älven 4, Hisings Backa", "Skola Mölndal etapp 2" |
| cost_centre | ~15 | e.g. "CC-410 Mark", "CC-520 Betong" |
| category | 6 | Excavators (Grävmaskiner), Lifts (Liftar), Compactors (Vibratorplattor), Generators (Elverk), Scaffolding (Ställningar), Small tools (Handverktyg) |
| machine_model | ~30 | e.g. Minigrävare 1,8 t; Grävmaskin 8 t; Saxlift 8 m; Bomlift 16 m; Vibratorplatta 100 kg; Elverk 20 kVA; Fasdställning; Betongbilningsmaskin |
| machine_unit | ~140 | spread over depots; statuses mixed: available, on rent, in service, one grounded |
| price_agreement | 3 | 5%, 8%, 12% |
| quote | ~25 | all statuses |
| booking | ~90 | spread over the last 60 and next 30 days, all statuses |
| rental_contract | ~60 | |
| transport_job | ~80 | deliveries and pickups |
| route | ~15 | past and tomorrow's draft routes |
| inspection | ~100 | check-out and check-in with meter hours and fuel |
| condition_photo | ~150 | generated placeholder images (simple rendered machine silhouettes with asset number and date), a few showing a "scratch" overlay for the damage story |
| damage_report | ~10 | including the demo case: bucket edge damage on minigrävare NV-EX-0012 |
| work_order | ~20 | scheduled services and repairs |
| invoice | ~50 | issued, paid, overdue, drafts |
| approval_request | ~6 | a few pending for the demo |

## 6. Example rates (SEK, excl. VAT, invented)

| Model | Daily | Weekly | Deposit |
|---|---|---|---|
| Minigrävare 1,8 t | 1 450 | 5 200 | 5 000 |
| Grävmaskin 8 t | 3 200 | 11 500 | 10 000 |
| Saxlift 8 m | 890 | 3 100 | 3 000 |
| Bomlift 16 m | 1 950 | 6 900 | 5 000 |
| Vibratorplatta 100 kg | 350 | 1 200 | 1 000 |
| Elverk 20 kVA | 780 | 2 700 | 2 000 |
| Fasadställning 50 m² (per week) | 420 | 1 450 | 2 000 |
| Betongbilningsmaskin | 290 | 950 | 500 |

Fuel 22,50 kr/l, cleaning 650 kr, transport zone 1/2/3: 650 / 950 / 1 450 kr each way, damage waiver 8% of rental.

## 7. Demo story anchors

Seed these exactly so `DEMO_SCRIPT.md` works:
- Byggpartner Väst AB, project "Skola Mölndal etapp 2", cost centre "CC-410 Mark".
- Minigrävare 1,8 t: 2 units free at Göteborg for the requested week; Saxlift 8 m: 1 free.
- Booking `B-2027-000118`: minigrävare NV-EX-0012 returned yesterday, check-in shows bucket edge damage and 30% fuel.
- Tomorrow: 7 transport jobs at Göteborg for 2 drivers.
- NV-EX-0007 is 15 meter hours past its service interval.
