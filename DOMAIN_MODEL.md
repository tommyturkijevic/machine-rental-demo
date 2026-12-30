# DOMAIN_MODEL.md: Nordvik machine rental demo

Design proposal. All names, prices and rules are invented examples for the demo.

## 1. Entities

| Entity | Meaning |
|---|---|
| `depot` | A Nordvik branch with machines, staff and a service area (Göteborg, Stockholm, Malmö) |
| `customer_company` | A business customer with an organization number, credit limit, payment terms and price agreement |
| `customer_user` | A person in a customer company: company admin or site worker (ordering user) |
| `project` | A customer construction site or job, with address and dates |
| `cost_centre` | Customer-side cost allocation; bookings and invoice lines carry it |
| `category` | Excavators, lifts, compactors, generators, scaffolding, small tools |
| `machine_model` | A rentable model (e.g. "Minigrävare 2,5 t") with specs, rates, deposit, licence/certificate needs |
| `machine_unit` | One physical machine (asset number, serial, depot, status, meter hours) |
| `rate_card` / `price_agreement` | Daily and weekly rates per model; customer-specific discounts |
| `availability_block` | Time ranges when a unit is not free (booking, transport, service, downtime) |
| `quote` / `quote_line` | Offer to a customer: machines, period, delivery, add-ons, discounts |
| `booking` / `booking_line` | Reservation of units for a period, delivery or pickup choice, project and cost centre |
| `rental_contract` | Contract created when a booking is confirmed; terms, deposit, signatures (demo: accepted checkbox) |
| `transport_job` | Delivery or pickup task with address, time window, vehicle and driver |
| `route` / `route_stop` | A driver's day plan of transport jobs |
| `vehicle` | Nordvik truck or trailer used for transport |
| `inspection` | Check-out or check-in record: meter hours, fuel level, checklist, condition |
| `condition_photo` | Photo attached to an inspection or damage report (file on PVC, metadata in DB) |
| `damage_report` | Damage found at check-in or reported by the customer; assessment and proposed charge |
| `maintenance_plan` | Service interval per model (meter hours or months) |
| `work_order` | Service job for a unit: scheduled, in progress, done; causes downtime |
| `downtime` | Period a unit is unavailable for service or repair |
| `invoice` / `invoice_line` | Rental, transport, fuel, cleaning, damage, deposit lines; per project and cost centre |
| `deposit` | Deposit held per contract and released or offset at invoicing |
| `approval_request` | A proposed consequential action waiting for a human decision |
| `agent_registry` | Maps each agent's ThunderID `client_id` to its Agent Manager ID and name |
| `audit_log` | Every state change with actor, agent `client_id`, org, trace ID |
| `notification` | Emails sent to Mailpit |

## 2. State machines

**Quote:** `DRAFT → SENT → ACCEPTED | DECLINED | EXPIRED`. Sending needs a human; a discount above 10% needs the branch manager.

**Booking:** `REQUESTED → RESERVED → CONFIRMED → READY → ON_RENT → RETURN_DUE → RETURNED → CLOSED`, with `CANCELLED` from any state before `ON_RENT`.
- `REQUESTED`: created by a customer or the booking assistant.
- `RESERVED`: units held for 48 hours (proposed).
- `CONFIRMED`: human confirms; contract created; credit check passed or branch manager override.
- `READY`: checked out at the depot or loaded for delivery.
- `ON_RENT`: delivered or collected by the customer.
- `RETURNED`: checked in; damage and fuel assessed.
- `CLOSED`: invoiced.

**Transport job:** `PLANNED → SCHEDULED → DISPATCHED → EN_ROUTE → DONE | FAILED`. Dispatching a route needs a human.

**Machine unit status:** `AVAILABLE`, `RESERVED`, `ON_RENT`, `IN_TRANSIT`, `IN_SERVICE`, `GROUNDED` (unsafe, needs manager decision), `RETIRED`.

**Damage report:** `REPORTED → ASSESSED → CHARGE_PROPOSED → CHARGED | WAIVED | DISPUTED`. Charging needs the branch manager.

**Work order:** `SCHEDULED → IN_PROGRESS → WAITING_PARTS → DONE`.

**Invoice:** `DRAFT → APPROVED → ISSUED → PAID | OVERDUE`, plus `CREDITED`. Issuing and credit notes need a human.

## 3. Pricing rules (proposed)

- **Rates:** each model has a daily rate and a weekly rate (weekly ≈ 4 × daily). For a rental of *n* days, charge the cheapest combination of weeks and days; from 5 days the weekly rate is never worse than daily.
- **Weekend:** a Friday-to-Monday rental counts as 1 day for small tools and lifts (proposed "weekend deal"), not for heavy machines.
- **Deposit:** per model, held at confirmation, released or offset on the final invoice.
- **Transport:** delivery and pickup fee per depot zone (zone 1–3 by distance), or free customer pickup.
- **Fuel:** machines are delivered full. If returned lower, charge missing litres × fuel price + a service fee.
- **Meter hours:** included hours per day (e.g. 8 h). Extra hours charged per hour for heavy machines.
- **Cleaning:** charge if returned heavily soiled (check-in checklist).
- **Damage:** repair cost estimate or fixed fee from the damage catalogue; waived if covered by the optional damage waiver add-on (proposed upsell).
- **Add-ons (upsell):** attachments (buckets, breakers), fuel cans, safety kits, operator training, damage waiver, GPS tracking.
- **Discounts:** customer price agreement first, then manual discount. Above 10% manual discount needs the branch manager.
- **Credit limit:** open invoices + confirmed bookings + deposits must stay within the credit limit. Over the limit: booking stays `RESERVED` and needs branch manager approval.
- **VAT:** 25% shown on invoices. Currency SEK, formatted "12 450 kr".

## 4. Postgres schema (DDL sketch)

```sql
CREATE SCHEMA rental;

CREATE TABLE rental.depot (
  id            text PRIMARY KEY,            -- 'depot-goteborg'
  ou_id         text NOT NULL UNIQUE,        -- ThunderID OU id
  name          text NOT NULL,
  city          text NOT NULL,
  address       text NOT NULL,
  lat double precision, lon double precision
);

CREATE TABLE rental.customer_company (
  id              text PRIMARY KEY,
  ou_id           text UNIQUE,
  name            text NOT NULL,
  org_number      text NOT NULL,             -- synthetic
  credit_limit    numeric(12,2) NOT NULL,
  payment_terms_days int NOT NULL DEFAULT 30,
  price_agreement_id text,
  billing_email   text,
  status          text NOT NULL DEFAULT 'ACTIVE'
);

CREATE TABLE rental.customer_depot (
  customer_id text REFERENCES rental.customer_company,
  depot_id    text REFERENCES rental.depot,
  PRIMARY KEY (customer_id, depot_id)
);

CREATE TABLE rental.app_user (
  sub           text PRIMARY KEY,            -- ThunderID subject
  display_name  text NOT NULL,
  email         text NOT NULL,
  org_kind      text NOT NULL CHECK (org_kind IN ('RENTAL','CUSTOMER')),
  depot_id      text REFERENCES rental.depot,
  customer_id   text REFERENCES rental.customer_company,
  roles         text[] NOT NULL
);

CREATE TABLE rental.project (
  id text PRIMARY KEY, customer_id text NOT NULL REFERENCES rental.customer_company,
  name text NOT NULL, site_address text NOT NULL, city text,
  starts_on date, ends_on date, active boolean NOT NULL DEFAULT true
);

CREATE TABLE rental.cost_centre (
  id text PRIMARY KEY, customer_id text NOT NULL REFERENCES rental.customer_company,
  code text NOT NULL, name text NOT NULL, UNIQUE (customer_id, code)
);

CREATE TABLE rental.category (
  id text PRIMARY KEY, name_en text NOT NULL, name_sv text NOT NULL, icon text, sort int
);

CREATE TABLE rental.machine_model (
  id text PRIMARY KEY, category_id text NOT NULL REFERENCES rental.category,
  name text NOT NULL, manufacturer text, specs jsonb NOT NULL DEFAULT '{}',
  daily_rate numeric(10,2) NOT NULL, weekly_rate numeric(10,2) NOT NULL,
  deposit numeric(10,2) NOT NULL DEFAULT 0,
  included_hours_per_day numeric(4,1) DEFAULT 8, extra_hour_rate numeric(10,2),
  required_certificate text,                 -- e.g. 'Lift licence', NULL if none
  image_path text, service_interval_hours int
);

CREATE TABLE rental.machine_unit (
  id text PRIMARY KEY,                       -- asset no, 'NV-EX-0042'
  model_id text NOT NULL REFERENCES rental.machine_model,
  depot_id text NOT NULL REFERENCES rental.depot,
  serial_no text, year int,
  status text NOT NULL CHECK (status IN ('AVAILABLE','RESERVED','ON_RENT','IN_TRANSIT','IN_SERVICE','GROUNDED','RETIRED')),
  meter_hours numeric(10,1) NOT NULL DEFAULT 0,
  fuel_level_pct int, last_service_hours numeric(10,1), next_service_due_hours numeric(10,1)
);

CREATE TABLE rental.availability_block (
  id bigserial PRIMARY KEY, unit_id text NOT NULL REFERENCES rental.machine_unit,
  starts_at timestamptz NOT NULL, ends_at timestamptz NOT NULL,
  reason text NOT NULL CHECK (reason IN ('BOOKING','TRANSPORT','SERVICE','DOWNTIME','HOLD')),
  ref_id text,
  CHECK (ends_at > starts_at)
);
CREATE INDEX ON rental.availability_block (unit_id, starts_at, ends_at);

CREATE TABLE rental.price_agreement (
  id text PRIMARY KEY, name text NOT NULL, discount_pct numeric(5,2) NOT NULL DEFAULT 0
);

CREATE TABLE rental.quote (
  id text PRIMARY KEY, customer_id text NOT NULL REFERENCES rental.customer_company,
  depot_id text NOT NULL REFERENCES rental.depot, project_id text REFERENCES rental.project,
  status text NOT NULL CHECK (status IN ('DRAFT','SENT','ACCEPTED','DECLINED','EXPIRED')),
  valid_until date, discount_pct numeric(5,2) NOT NULL DEFAULT 0,
  subtotal numeric(12,2), total numeric(12,2),
  created_by_sub text, proposed_by_agent text,       -- agent client_id if drafted by an agent
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE rental.quote_line (
  id bigserial PRIMARY KEY, quote_id text NOT NULL REFERENCES rental.quote,
  line_type text NOT NULL CHECK (line_type IN ('RENTAL','TRANSPORT','ADDON','DEPOSIT','WAIVER')),
  model_id text REFERENCES rental.machine_model, description text NOT NULL,
  quantity int NOT NULL DEFAULT 1, days int, unit_price numeric(10,2) NOT NULL, amount numeric(12,2) NOT NULL
);

CREATE TABLE rental.booking (
  id text PRIMARY KEY,                       -- 'B-2027-000123'
  customer_id text NOT NULL REFERENCES rental.customer_company,
  depot_id text NOT NULL REFERENCES rental.depot,
  project_id text REFERENCES rental.project, cost_centre_id text REFERENCES rental.cost_centre,
  quote_id text REFERENCES rental.quote,
  status text NOT NULL CHECK (status IN ('REQUESTED','RESERVED','CONFIRMED','READY','ON_RENT','RETURN_DUE','RETURNED','CLOSED','CANCELLED')),
  starts_at timestamptz NOT NULL, ends_at timestamptz NOT NULL,
  fulfilment text NOT NULL CHECK (fulfilment IN ('DELIVERY','CUSTOMER_PICKUP')),
  site_address text, requested_by_sub text, approved_by_sub text,
  hold_expires_at timestamptz, notes text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE rental.booking_line (
  id bigserial PRIMARY KEY, booking_id text NOT NULL REFERENCES rental.booking,
  model_id text NOT NULL REFERENCES rental.machine_model,
  unit_id text REFERENCES rental.machine_unit,       -- assigned at RESERVED/CONFIRMED
  quantity int NOT NULL DEFAULT 1,
  daily_rate numeric(10,2) NOT NULL, weekly_rate numeric(10,2) NOT NULL
);

CREATE TABLE rental.rental_contract (
  id text PRIMARY KEY, booking_id text NOT NULL UNIQUE REFERENCES rental.booking,
  terms_version text NOT NULL, deposit_amount numeric(10,2) NOT NULL DEFAULT 0,
  accepted_by_sub text, accepted_at timestamptz, created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE rental.vehicle (
  id text PRIMARY KEY, depot_id text NOT NULL REFERENCES rental.depot,
  name text NOT NULL, capacity_kg int, has_crane boolean DEFAULT false
);

CREATE TABLE rental.route (
  id text PRIMARY KEY, depot_id text NOT NULL REFERENCES rental.depot,
  route_date date NOT NULL, driver_sub text REFERENCES rental.app_user,
  vehicle_id text REFERENCES rental.vehicle,
  status text NOT NULL CHECK (status IN ('DRAFT','PROPOSED','DISPATCHED','DONE')),
  proposed_by_agent text
);

CREATE TABLE rental.transport_job (
  id text PRIMARY KEY, booking_id text NOT NULL REFERENCES rental.booking,
  kind text NOT NULL CHECK (kind IN ('DELIVERY','PICKUP')),
  address text NOT NULL, window_start timestamptz NOT NULL, window_end timestamptz NOT NULL,
  status text NOT NULL CHECK (status IN ('PLANNED','SCHEDULED','DISPATCHED','EN_ROUTE','DONE','FAILED')),
  route_id text REFERENCES rental.route, stop_order int,
  completed_at timestamptz, signed_by text
);

CREATE TABLE rental.inspection (
  id text PRIMARY KEY, booking_id text NOT NULL REFERENCES rental.booking,
  unit_id text NOT NULL REFERENCES rental.machine_unit,
  kind text NOT NULL CHECK (kind IN ('CHECK_OUT','CHECK_IN')),
  meter_hours numeric(10,1) NOT NULL, fuel_level_pct int,
  checklist jsonb NOT NULL DEFAULT '{}', cleanliness text CHECK (cleanliness IN ('CLEAN','OK','SOILED')),
  performed_by_sub text, performed_at timestamptz NOT NULL DEFAULT now(), notes text
);

CREATE TABLE rental.damage_report (
  id text PRIMARY KEY, unit_id text NOT NULL REFERENCES rental.machine_unit,
  booking_id text REFERENCES rental.booking, inspection_id text REFERENCES rental.inspection,
  reported_by_sub text, description text NOT NULL,
  severity text CHECK (severity IN ('COSMETIC','MINOR','MAJOR','UNSAFE')),
  status text NOT NULL CHECK (status IN ('REPORTED','ASSESSED','CHARGE_PROPOSED','CHARGED','WAIVED','DISPUTED')),
  estimated_cost numeric(10,2), proposed_charge numeric(10,2), proposed_by_agent text,
  decided_by_sub text, decided_at timestamptz
);

CREATE TABLE rental.condition_photo (
  id text PRIMARY KEY, inspection_id text REFERENCES rental.inspection,
  damage_report_id text REFERENCES rental.damage_report,
  file_path text NOT NULL, caption text, taken_at timestamptz NOT NULL DEFAULT now(),
  uploaded_by_sub text
);

CREATE TABLE rental.maintenance_plan (
  model_id text PRIMARY KEY REFERENCES rental.machine_model,
  interval_hours int, interval_months int, checklist jsonb NOT NULL DEFAULT '[]'
);

CREATE TABLE rental.work_order (
  id text PRIMARY KEY, unit_id text NOT NULL REFERENCES rental.machine_unit,
  depot_id text NOT NULL REFERENCES rental.depot,
  kind text NOT NULL CHECK (kind IN ('SCHEDULED_SERVICE','REPAIR','INSPECTION','DAMAGE_REPAIR')),
  status text NOT NULL CHECK (status IN ('SCHEDULED','IN_PROGRESS','WAITING_PARTS','DONE')),
  priority text NOT NULL DEFAULT 'NORMAL',
  assigned_to_sub text, damage_report_id text REFERENCES rental.damage_report,
  scheduled_start timestamptz, scheduled_end timestamptz, completed_at timestamptz,
  meter_hours numeric(10,1), notes text, proposed_by_agent text
);

CREATE TABLE rental.downtime (
  id bigserial PRIMARY KEY, unit_id text NOT NULL REFERENCES rental.machine_unit,
  work_order_id text REFERENCES rental.work_order,
  starts_at timestamptz NOT NULL, ends_at timestamptz, reason text
);

CREATE TABLE rental.deposit (
  id text PRIMARY KEY, contract_id text NOT NULL REFERENCES rental.rental_contract,
  amount numeric(10,2) NOT NULL, status text NOT NULL CHECK (status IN ('HELD','RELEASED','OFFSET')),
  settled_at timestamptz
);

CREATE TABLE rental.invoice (
  id text PRIMARY KEY, customer_id text NOT NULL REFERENCES rental.customer_company,
  booking_id text REFERENCES rental.booking, project_id text REFERENCES rental.project,
  cost_centre_id text REFERENCES rental.cost_centre,
  status text NOT NULL CHECK (status IN ('DRAFT','APPROVED','ISSUED','PAID','OVERDUE','CREDITED')),
  issued_on date, due_on date,
  net numeric(12,2), vat numeric(12,2), gross numeric(12,2),
  proposed_by_agent text, approved_by_sub text
);

CREATE TABLE rental.invoice_line (
  id bigserial PRIMARY KEY, invoice_id text NOT NULL REFERENCES rental.invoice,
  line_type text NOT NULL CHECK (line_type IN ('RENTAL','TRANSPORT','FUEL','EXTRA_HOURS','CLEANING','DAMAGE','ADDON','DEPOSIT','DISCOUNT','CREDIT')),
  description text NOT NULL, quantity numeric(10,2) NOT NULL, unit_price numeric(10,2) NOT NULL,
  amount numeric(12,2) NOT NULL, unit_id text REFERENCES rental.machine_unit
);

CREATE TABLE rental.approval_request (
  id text PRIMARY KEY,
  action text NOT NULL,                      -- BOOKING_CONFIRM, QUOTE_SEND, DISCOUNT_OVERRIDE, CREDIT_OVERRIDE, ROUTE_DISPATCH, DAMAGE_CHARGE, MACHINE_GROUND, INVOICE_ISSUE, CREDIT_NOTE, CREDIT_LIMIT_CHANGE
  object_type text NOT NULL, object_id text NOT NULL,
  proposal jsonb NOT NULL,                   -- now / proposed values
  reason text,
  proposed_by_agent text,                    -- ThunderID client_id
  proposed_for_sub text,                     -- user the agent worked for
  approver_role text NOT NULL, approver_depot_id text, approver_customer_id text,
  status text NOT NULL CHECK (status IN ('PENDING','APPROVED','REJECTED','EXPIRED')),
  decided_by_sub text, decided_at timestamptz, decision_note text, edited boolean NOT NULL DEFAULT false,
  trace_id text, created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE rental.agent_registry (
  client_id text PRIMARY KEY,                -- canonical agent ID
  name text NOT NULL, thunderid_agent_id text, amp_agent_id text,
  owner_sub text, ou_id text, hosting text CHECK (hosting IN ('AMP','EXTERNAL'))
);

CREATE TABLE rental.audit_log (
  id bigserial PRIMARY KEY, at timestamptz NOT NULL DEFAULT now(),
  actor_type text NOT NULL CHECK (actor_type IN ('USER','AGENT','SYSTEM')),
  actor_sub text, agent_client_id text, org_id text,
  action text NOT NULL, object_type text, object_id text,
  outcome text NOT NULL CHECK (outcome IN ('OK','DENIED','PENDING_APPROVAL')),
  trace_id text, details jsonb
);

CREATE TABLE rental.notification (
  id bigserial PRIMARY KEY, to_email text NOT NULL, subject text NOT NULL,
  template text NOT NULL, ref_type text, ref_id text, sent_at timestamptz NOT NULL DEFAULT now()
);
```

## 5. Availability rule

A unit is free for `[start, end)` when it is not `GROUNDED`, `RETIRED` or `IN_SERVICE`, and no `availability_block` overlaps the period plus a transport buffer (proposed 2 hours before delivery and after pickup). Model-level availability = count of free units of that model at depots serving the customer. Enforce with a transaction and row lock when reserving, so two requests cannot take the same unit.
