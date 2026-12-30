-- Business data of the Nordvik demo. DOMAIN_MODEL.md section 4, plus the columns the screens need. Runs once, on an empty database.
CREATE EXTENSION IF NOT EXISTS btree_gist;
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
  starts_on date, ends_on date, active boolean NOT NULL DEFAULT true,
  zone int NOT NULL DEFAULT 1 CHECK (zone BETWEEN 1 AND 3), lat double precision, lon double precision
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
  image_path text, service_interval_hours int,
  kind text NOT NULL, scale numeric(4,2) NOT NULL DEFAULT 1,   -- which 3D model the portal builds, and its size
  tank_litres int NOT NULL DEFAULT 0, heavy boolean NOT NULL DEFAULT false, addons text[] NOT NULL DEFAULT '{}'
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
  CHECK (ends_at > starts_at),
  EXCLUDE USING gist (unit_id WITH =, tstzrange(starts_at, ends_at) WITH &&)   -- one unit can never be taken twice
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
  created_at timestamptz NOT NULL DEFAULT now(),
  booking_id text, starts_at timestamptz, ends_at timestamptz, note text, discount_approved_by text, agent_reasons jsonb NOT NULL DEFAULT '[]', addons text[] NOT NULL DEFAULT '{}', waiver boolean NOT NULL DEFAULT false
);

CREATE TABLE rental.quote_line (
  id bigserial PRIMARY KEY, quote_id text NOT NULL REFERENCES rental.quote,
  line_type text NOT NULL CHECK (line_type IN ('RENTAL','TRANSPORT','ADDON','DEPOSIT','WAIVER','DISCOUNT')),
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
  source text NOT NULL DEFAULT 'PORTAL' CHECK (source IN ('PORTAL','ASSISTANT','COUNTER','QUOTE')), submitted boolean NOT NULL DEFAULT true,
  proposed_by_agent text, addons text[] NOT NULL DEFAULT '{}', waiver boolean NOT NULL DEFAULT false,
  net numeric(12,2) NOT NULL DEFAULT 0, deposit numeric(12,2) NOT NULL DEFAULT 0, extension_to timestamptz,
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
  completed_at timestamptz, signed_by text, fail_reason text, km numeric(6,1)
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
  decided_by_sub text, decided_at timestamptz,
  cause text, fuel_charge numeric(10,2), waiver_covers boolean NOT NULL DEFAULT false, reported_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE rental.condition_photo (
  id text PRIMARY KEY, inspection_id text REFERENCES rental.inspection,
  damage_report_id text REFERENCES rental.damage_report,
  file_path text NOT NULL, caption text, taken_at timestamptz NOT NULL DEFAULT now(),
  uploaded_by_sub text, side text
);

CREATE TABLE rental.maintenance_plan (
  model_id text PRIMARY KEY REFERENCES rental.machine_model,
  interval_hours int, interval_months int, checklist jsonb NOT NULL DEFAULT '[]'
);

CREATE TABLE rental.work_order (
  id text PRIMARY KEY, unit_id text NOT NULL REFERENCES rental.machine_unit,
  depot_id text NOT NULL REFERENCES rental.depot,
  kind text NOT NULL CHECK (kind IN ('SCHEDULED_SERVICE','REPAIR','INSPECTION','DAMAGE_REPAIR')),
  status text NOT NULL CHECK (status IN ('DRAFT','SCHEDULED','IN_PROGRESS','WAITING_PARTS','DONE')),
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

CREATE TABLE rental.addon (
  id text PRIMARY KEY, name text NOT NULL, name_en text NOT NULL, price numeric(10,2) NOT NULL, per text NOT NULL CHECK (per IN ('RENTAL','WEEK')), reason_en text, reason_sv text
);
CREATE TABLE rental.meta (key text PRIMARY KEY, value text NOT NULL);
CREATE INDEX ON rental.booking (customer_id); CREATE INDEX ON rental.booking (depot_id, status);
CREATE INDEX ON rental.audit_log (at DESC); CREATE INDEX ON rental.approval_request (status);

-- The next free number of a series: B-2027-000124, Q-2027-0042 ...
CREATE FUNCTION rental.next_id(tab text, prefix text, width int, start int) RETURNS text LANGUAGE plpgsql AS $$
DECLARE n int := start; taken boolean;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtext(tab));
  LOOP
    EXECUTE format('SELECT EXISTS (SELECT 1 FROM rental.%I WHERE id = $1)', tab) INTO taken USING prefix || lpad(n::text, width, '0');
    EXIT WHEN NOT taken; n := n + 1;
  END LOOP;
  RETURN prefix || lpad(n::text, width, '0');
END $$;

-- Free units of a model for a period: not grounded, retired or in service, and no block within 2 hours of transport on either side.
CREATE FUNCTION rental.free_units(p_model text, p_depot text, p_from timestamptz, p_to timestamptz) RETURNS SETOF rental.machine_unit LANGUAGE sql STABLE AS $$
  SELECT u.* FROM rental.machine_unit u WHERE u.model_id = p_model AND (p_depot IS NULL OR u.depot_id = p_depot) AND u.status NOT IN ('GROUNDED','RETIRED','IN_SERVICE')
    AND NOT EXISTS (SELECT 1 FROM rental.availability_block b WHERE b.unit_id = u.id AND tstzrange(b.starts_at, b.ends_at) && tstzrange(p_from - interval '2 hours', p_to + interval '2 hours'))
  ORDER BY u.id
$$;

-- Holds units for every line of a booking, all or nothing. Row locks and the exclusion constraint stop two requests from taking the same unit.
CREATE FUNCTION rental.reserve_units(p_booking text) RETURNS int LANGUAGE plpgsql AS $$
DECLARE b rental.booking; l record; u text; n int := 0;
BEGIN
  SELECT * INTO b FROM rental.booking WHERE id = p_booking FOR UPDATE;
  FOR l IN SELECT * FROM rental.booking_line WHERE booking_id = p_booking AND unit_id IS NULL ORDER BY id LOOP
    SELECT id INTO u FROM rental.machine_unit WHERE id IN (SELECT id FROM rental.free_units(l.model_id, b.depot_id, b.starts_at, b.ends_at)) ORDER BY id LIMIT 1 FOR UPDATE SKIP LOCKED;
    IF u IS NULL THEN RAISE EXCEPTION 'NO_UNIT_FREE %', l.model_id USING ERRCODE = 'P0001'; END IF;
    INSERT INTO rental.availability_block (unit_id, starts_at, ends_at, reason, ref_id) VALUES (u, b.starts_at, b.ends_at, 'BOOKING', p_booking);
    UPDATE rental.booking_line SET unit_id = u WHERE id = l.id; n := n + 1;
  END LOOP;
  RETURN n;
END $$;

-- What a customer owes or has committed: open invoices, confirmed rentals not yet invoiced, deposits held.
CREATE VIEW rental.exposure AS
SELECT c.id AS customer_id,
  coalesce((SELECT sum(gross) FROM rental.invoice i WHERE i.customer_id = c.id AND i.status IN ('ISSUED','OVERDUE')), 0) AS open_invoices,
  coalesce((SELECT sum(net * 1.25) FROM rental.booking b WHERE b.customer_id = c.id AND b.status IN ('CONFIRMED','READY','ON_RENT','RETURN_DUE','RETURNED')), 0) AS confirmed_bookings,
  coalesce((SELECT sum(d.amount) FROM rental.deposit d JOIN rental.rental_contract k ON k.id = d.contract_id JOIN rental.booking b ON b.id = k.booking_id WHERE b.customer_id = c.id AND d.status = 'HELD'), 0) AS deposits
FROM rental.customer_company c;
