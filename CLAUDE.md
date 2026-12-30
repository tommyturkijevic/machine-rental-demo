# CLAUDE.md: build instructions for the Nordvik machine rental demo

You are building a **fully local demo** of a Swedish machine rental business, **Nordvik Maskinuthyrning**, for Tommy Turkijevic (Choreo Labs). It has a customer company portal and the rental company's staff views in one role-based web app, with AI agents governed by Choreo Labs products.

Target: **Apple Silicon M5 MacBook, 24 GB RAM, Colima**. One Colima VM, one k3d cluster. Native `linux/arm64` images only.

## 1. Read these before writing any code

1. `README.md`: scope, brand and package map.
2. `RESEARCH.md`: versions and carried-over facts.
3. `ARCHITECTURE.md`: components, namespaces, hostnames, ports, identity flows, repo layout.
4. `BUILD_PLAN.md`: phases and acceptance checks. Work phase by phase.
5. `DOMAIN_MODEL.md` and `schemas/rental-api.openapi.yaml` (REST plus the MCP tool list in `x-mcp-tools`).
6. `SEEDING_SPEC.md`: identity tree, roles, users, agents, seed data.
7. `MEMORY_BUDGET.md`, `DEMO_SCRIPT.md`, `OPEN_ITEMS.md`.
8. **`ux/` (Pixel's wireframes, `ux/UX-NOTES.md`, `ux/FLOWS.md`, `ux/brand/`)**: read these **before building the web app**. Follow Pixel's layout, navigation, copy, states and accessibility notes. If `ux/` is still empty, build from `UX_BRIEF.md` and say so in your summary.
9. **`diagrams/`** (Drawer's `.drawio` files and PNG renders): read these **before building** and keep component names, flows and boundaries consistent with them. If `diagrams/` is still empty, use `DIAGRAM_BRIEF.md` and `ARCHITECTURE.md`.

If the UX notes or diagrams conflict with this plan on a technical fact (endpoint, version, port, scope), the technical facts in this plan win; flag the conflict. If they conflict on layout or interaction, the UX notes win. Tommy's decisions always win.

## 2. Hard rules

1. **Branding:** show only **Choreo Labs** product names (Choreo Labs Agent Manager, Choreo Labs API Platform Gateway, ThunderID, Ballerina) and the **Nordvik** brand. The former company name must not appear in any UI text, doc, code, comment, env var, log message or script you write. Where a real image or registry reference would contain it, use the placeholder variables in `.env.example` (`CL_GATEWAY_CONTROLLER_IMAGE`, `CL_GATEWAY_RUNTIME_IMAGE`, `CL_AGENT_MANAGER_INSTALL_URL`, and so on). Tommy fills them in at build time. Never hard-code those references.
2. **Do not build the app before Phase 0 is done.** Verify every version in `RESEARCH.md` and every item in `OPEN_ITEMS.md`. Log results in `docs/VERIFICATION_LOG.md`. If something differs from this plan, stop and report to Tommy instead of silently substituting.
3. **One cluster, no host services.** Everything runs in the single k3d cluster (Agent Manager's quick-start cluster). Pods use cluster DNS (`<service>.<namespace>.svc.cluster.local`), never `localhost`.
4. **Standalone gateway only.** Use the Choreo Labs API Platform Gateway. Do not add the full API Manager.
5. **Backend enforces scope.** `rental-core` checks organization, depot and customer-company scope on every REST call and every MCP tool. The UI only mirrors it.
6. **Canonical agent ID = the agent's ThunderID `client_id`.** Carry it in tokens and OBO exchanges, gateway headers, MCP calls, `audit_log`, and Agent Manager trace tags.
7. **Agents propose, people decide.** Any consequential action (confirming a booking, sending a quote, giving a discount above the threshold, dispatching a route, charging for damage, taking a machine out of service, issuing an invoice or credit note, changing a credit limit) needs a human approval. An agent token must never be able to perform these.
8. **Secrets:** `OPENROUTER_API_KEY` and all passwords and client secrets come from a git-ignored `.env`. Never commit, print or bake them into images. `up.sh` fails fast if the key is missing.
9. **Synthetic data only.** Faker `sv_SE`. No real companies, people, personnummer or customer data. Emails go only to Mailpit.
10. **Nice looking.** Follow the brand tokens in `README.md` and Pixel's design system. Polished empty, loading and error states; consistent spacing; accessible to WCAG 2.2 AA.
11. **Language:** English UI by default, SV/EN switch on every screen. Example data stays Swedish. All UI strings come from language files.
12. **Do not draw diagrams.** Drawer supplies `diagrams/`.
13. **Never delete data without asking.** `down.sh` keeps volumes by default; destructive flags ask for confirmation.

## 3. Build order

0. Prerequisites and test-first checks.
1. Cluster, ingress, ThunderID organizations, roles, users, agents, portal shell and sign-in.
2. Postgres schema, Swedish seed data, `rental-core` REST with scope enforcement.
3. API Platform Gateway (REST and MCP proxy) and `rental-core` MCP tools.
4. Portal role views from Pixel's UX.
5. Agent Manager, agent identity, traces, and the booking assistant.
6. Quote and upsell agent, damage and maintenance triage agent.
7. Logistics planning agent, approvals, notifications.
8. Observe, evaluate, and prove the agent ID end to end.
9. `up.sh`, `down.sh`, memory measurement, demo rehearsal.

Details and acceptance checks: `BUILD_PLAN.md`.
