# BUILD_PLAN.md: Nordvik machine rental demo

Implementation brief for Claude. Plan only; nothing has been built. Decisions carried over from the earlier Choreo Labs demos are defaults: one Colima VM with one k3d cluster, ThunderID organizations, standalone Choreo Labs API Platform Gateway, Ballerina REST + MCP, agents in Choreo Labs Agent Manager, Postgres with Faker `sv_SE`, Mailpit, English UI with SV/EN switch, human approval before consequential agent actions.

Labels: `# verify` = confirm in Phase 0. *proposed* = design choice.

## Phase 0: Prerequisites and test first

Tasks:
1. Check tools: Colima, Docker, k3d, kubectl, Helm, mkcert, Ballerina, the gateway CLI, Python 3 + Faker, Node.js, `psql`, `jq`, `curl`, `lsof`.
2. Copy `.env.example` to `.env`; fill secrets and the image placeholders listed in `OPEN_ITEMS.md`.
3. Start one Colima VM: `colima start --profile amp --vm-type=vz --vz-rosetta --network-address --cpu 8 --memory 18 --disk 80` (`# verify`).
4. Create Agent Manager's quick-start cluster with the 7443 mapping; install Traefik in `rental-edge`; mkcert wildcard for `*.nordvik.localhost`.
5. Work through every unverified item in `OPEN_ITEMS.md` and record results in `docs/VERIFICATION_LOG.md`.

Acceptance:
- [ ] `kubectl get nodes` shows the cluster Ready; Agent Manager console answers.
- [ ] `https://portal.nordvik.localhost:7443` reaches Traefik with a trusted mkcert certificate.
- [ ] Every `OPEN_ITEMS.md` verification item has a result and chosen fallback.
- [ ] Versions match `RESEARCH.md`, or differences are reported to Tommy.

## Phase 1: ThunderID, organizations, portal shell

Tasks:
1. Install ThunderID 1.1.1 (or the version decided in OPEN_ITEMS D2) in `rental-identity`.
2. Bootstrap the org tree, roles, demo users and four agents (`SEEDING_SPEC.md` §1–4). Idempotent.
3. Register the portal application (PKCE), redirect `https://portal.nordvik.localhost:7443/callback`.
4. Apply Nordvik branding to the sign-in page from `ux/brand/`.
5. Portal shell: app layout, sign-in, role-based landing, EN | SV switch, language files.

Acceptance:
- [ ] Each demo user signs in and lands on the right view; the header shows the right organization.
- [ ] Four agents exist; their `client_id`s are stored in `agent_registry`.
- [ ] The sign-in page and portal show the Nordvik logo.
- [ ] Running the bootstrap twice changes nothing.

## Phase 2: Postgres, seed data, rental-core REST

Tasks:
1. Postgres 16 StatefulSet + PVC in `rental-data`; photo PVC.
2. Schema from `DOMAIN_MODEL.md` §4; seed from `SEEDING_SPEC.md`.
3. `rental-core` REST per `schemas/rental-api.openapi.yaml`: catalog, availability, pricing, quotes, bookings, contracts, logistics, inspections and photos, damage, maintenance, invoices, customers, approvals, audit.
4. Scope middleware: customer users see only their company; depot staff see their depot; parent sees all. Denials are audited.
5. State machines and pricing rules from `DOMAIN_MODEL.md` §2–3; availability rule §5.
6. Approval engine: consequential actions create `approval_request`; approver role checks; Mailpit emails.

Acceptance:
- [ ] Seed counts match `SEEDING_SPEC.md` within reason; demo story anchors exist.
- [ ] A Byggpartner Väst user cannot read Sjöbris Bygg bookings or invoices (403/404, audited).
- [ ] A Göteborg counter user cannot change Stockholm bookings.
- [ ] Two simultaneous reservations cannot take the same unit.
- [ ] Price estimate for 5 days uses the weekly rate; fuel, transport, deposit lines are correct.
- [ ] Illegal state transitions are refused.
- [ ] Photos are only served with scope checks.

## Phase 3: API Platform Gateway and MCP tools

Tasks:
1. Install the standalone gateway in `rental-gateway` with tight limits, images from the `.env` placeholders.
2. `RestApi` for the portal API; `jwt-auth` with ThunderID issuer and in-cluster JWKS; claim mappings to `X-Agent-Id`, `X-Subject`, `X-Org-Id`.
3. `rental-core` MCP server on :9097 with the tools in `x-mcp-tools`; gateway `Mcp` proxy.
4. Scope checks per tool; approval-marked tools only create proposals.

Acceptance:
- [ ] Portal calls succeed through `api.nordvik.localhost:7443`; direct calls without a token fail.
- [ ] Tool list through the gateway proxy shows all 32 tools.
- [ ] An agent token calling a human-only action gets 403 and an audit row.
- [ ] Gateway memory stays near the budget.

## Phase 4: Portal role views

Read `ux/` first. Build the shared shell, then customer portal, counter/sales, driver, service, branch manager views, approvals, audit (`UX_BRIEF.md`).

Acceptance:
- [ ] Every screen in `UX_BRIEF.md` exists and matches Pixel's wireframes.
- [ ] Approval card appears in chat, on the object and in the Approvals queue, with one shared state.
- [ ] Driver view works at phone width.
- [ ] EN | SV switch works on every screen; Swedish data stays Swedish.
- [ ] WCAG 2.2 AA checks pass (contrast, keyboard, labels, focus).
- [ ] Polished empty, loading and error states.

## Phase 5: Agent Manager, identity, traces, booking assistant

Tasks:
1. Register OpenRouter as the LLM provider in Agent Manager with the key from `.env`.
2. Register the gateway MCP proxy in Agent Manager.
3. Build the booking assistant (Ballerina); deploy platform-hosted (Path P) or as a Deployment (Path E).
4. OBO token exchange; trace tags `gen_ai.agent.id` = `client_id`, `enduser.id`.
5. Guardrails: masking of contact details, topic limits (rental only).
6. Portal chat panel for customers.

Acceptance:
- [ ] Acts 1–2 of `DEMO_SCRIPT.md` work: availability, alternatives, price, booking request.
- [ ] The assistant cannot confirm a booking.
- [ ] Traces reach Agent Manager with the agent `client_id`.

## Phase 6: Quote and upsell agent, damage and maintenance triage agent

Tasks:
1. Quote and upsell agent: drafts quotes, suggests add-ons; sending needs approval; discount above 10% needs the branch manager.
2. Damage and maintenance triage agent: compares check-out/check-in, drafts assessment, proposes charge, drafts work orders and invoice lines; grounding needs the manager.
3. Approval cards with Edit.

Acceptance:
- [ ] Acts 3, 6 and 7 work end to end, including Edit on the damage charge.
- [ ] Approved actions run with the approver's identity and are audited with the proposing agent's `client_id`.

## Phase 7: Logistics planner, notifications

Tasks:
1. Logistics planner: draft routes for a depot and date, conflict checks, dispatch proposal.
2. Driver view updates after dispatch.
3. Notification emails: approvals, quote sent, booking confirmed, delivery planned.

Acceptance:
- [ ] Act 5 works; dispatch requires a human.
- [ ] Emails land only in Mailpit.

## Phase 8: Observe, evaluate, prove the agent ID

Tasks:
1. `scripts/check-agent-id.sh`: for each agent, compare ThunderID `client_id`, gateway `X-Agent-Id`, `audit_log.agent_client_id` and trace tag.
2. Show traces and evals in Agent Manager; optional rule-based monitor.

Acceptance:
- [ ] Act 8 works; all four IDs match per agent.
- [ ] Denied agent attempts are visible in the audit log.

## Phase 9: up.sh, down.sh, memory, rehearsal

Tasks: finish scripts per `ops/` outlines; measure memory; rehearse `DEMO_SCRIPT.md`; update README run instructions.

Acceptance:
- [ ] `./up.sh` brings everything up and passes the smoke test; a second run changes nothing.
- [ ] `./down.sh` keeps data; destructive flags ask first.
- [ ] Measured Mac total within 24 GB, target 15–18 GB, recorded in `docs/RESOURCES.md`.
- [ ] Full demo script runs in about 20 minutes.
- [ ] A search of the repo for the former company name finds nothing.

## Out of scope
Real payments, real email/SMS, e-signature, GPS telematics integration, full API Manager, native mobile apps.
