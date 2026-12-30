# Nordvik Maskinuthyrning: Choreo Labs machine rental demo

A Swedish machine rental company, from booking request to invoice, with four AI agents that prepare the work and people who decide. Everything runs in Kubernetes on one laptop; only the language model is outside.

```
./up.sh            # start or repair everything
demorun/run.sh     # recorded walkthrough, about 8 minutes
./down.sh          # stop, all data stays
```

Before the first start, copy `.env.example` to `.env` and fill in `OPENROUTER_API_KEY` and the `CL_*` lines. `up.sh` generates all passwords. `.env` is never committed; hooks in `.githooks` refuse a commit or push that contains a secret. More in `docs/RUNBOOK.md`.

| URL | What |
|---|---|
| http://portal.nordvik.localhost:8080 | Nordvik portal: `erik`, `anna`, `maria` (customers), `johan`, `karim`, `sara`, `peter`, `lena` (Nordvik) |
| http://mail.nordvik.localhost:8080 | Mailpit, catches all mail |
| http://console.amp.localhost:8080 | Choreo Labs Agent Manager, project "Nordvik" |
| http://id.nordvik.localhost:8080 | ThunderID |

All companies, people and machines are made up.

## What this is

A fully local demo of a Swedish machine and equipment rental business, **Nordvik Maskinuthyrning AB** (invented brand), running on Tommy's M5 MacBook (24 GB RAM, Colima). It shows:

- a **customer company portal** (company admin and site workers) and the **rental company's staff views** (counter/sales, depot and logistics drivers, service technicians, branch managers) in **one role-based web app**;
- the normal rental business end to end: catalog, depots and availability, quotes, bookings, contracts, delivery and pickup, check-out and check-in with condition photos and meter hours, damage reports, service and downtime, invoicing, and customer accounts with credit limits;
- **ThunderID** organizations: the rental company, its depots, and customer companies;
- the **Choreo Labs API Platform Gateway** (standalone) in front of Ballerina services that serve REST and MCP tools;
- **four AI agents** hosted in **Choreo Labs Agent Manager**, each with its own ThunderID agent identity, guardrails, traces, evaluators, and human approval before any consequential action;
- Swedish example data (Faker `sv_SE`), Mailpit as the local mail catcher, and an English UI with an SV/EN switch.

**Branding rule:** the demo shows only Choreo Labs product names and the Nordvik brand. No former company name appears anywhere in the UI, docs, code, config or scripts.

## Brand (proposal, for Tommy to approve)

| Token | Value | Use |
|---|---|---|
| Name | **Nordvik Maskinuthyrning** (short: **Nordvik**) | Portal name, logo, emails |
| Tagline | *Rätt maskin, rätt tid, rätt plats.* / "The right machine, on time, on site." | Login page, hero |
| Nordvik Navy | `#0F2A43` | Top bar, headings, primary text on light |
| Nordvik Teal | `#0E7C86` | Primary buttons, links, active nav |
| Safety Amber | `#F2A900` | Highlights, "pending approval" accents, machine-card badges |
| Mist | `#F3F6F8` | Page background |
| Graphite | `#3B4652` | Body text, secondary |
| Success / Warning / Danger | `#2E7D4F` / `#C77700` / `#C0392B` | Status chips (available / due soon / overdue, damaged) |
| Font | System stack (Inter if bundled) | Everything |

Logo idea: a rounded square in navy with a teal excavator-arm / "N" monogram and an amber dot. Pixel refines it in `ux/brand/`.

## What is in this repository

| File | What it is |
|---|---|
| `up.sh`, `down.sh` | Start and stop the demo |
| `demorun/` | Recorded walkthrough with notes on screen |
| `web/portal`, `services/`, `agents/` | The portal, `rental-core` with its database, and the agents |
| `infra/`, `tools/`, `scripts/` | Kubernetes, ThunderID, gateway and Agent Manager setup; checks |
| `docs/` | Runbook and verification log |
| `README.md` | This overview |
| `CLAUDE.md` | Build instructions for Claude: reading order, hard rules, phase order |
| `RESEARCH.md` | Short notes on versions and carried-over facts, with sources |
| `BUILD_PLAN.md` | Phased build plan with acceptance checks |
| `ARCHITECTURE.md` | Components, namespaces, hostnames, ports, identity and agent flows, repo layout |
| `DOMAIN_MODEL.md` | Entities, state machines, pricing rules, Postgres schema |
| `schemas/rental-api.openapi.yaml` | OpenAPI 3.1 for the portal REST API, plus the MCP tool list (`x-mcp-tools`) |
| `SEEDING_SPEC.md` | ThunderID org tree, roles, users, agents, and Swedish Postgres seed data |
| `DEMO_SCRIPT.md` | Demo story and run-of-show (about 20 minutes) |
| `MEMORY_BUDGET.md` | Measured memory, and the estimates before the build |
| `OPEN_ITEMS.md` | Unverified items and decisions Tommy may want to change |
| `DIAGRAM_BRIEF.md` | What Drawer should draw (4 diagrams) |
| `UX_BRIEF.md` | Screens and flows Pixel should wireframe |
| `.env.example` | Environment variables, including image placeholders to fill in at build time |
| `ux/` | Placeholder for Pixel's wireframes, UX notes and brand assets |
| `diagrams/` | Placeholder for Drawer's diagrams |
