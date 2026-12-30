# ARCHITECTURE.md: Nordvik machine rental demo

> **As built (30 Dec 2026).** The plan below differs from the running demo in these points; `docs/VERIFICATION_LOG.md` has the reasons.
> - One entry point: `http://*.nordvik.localhost:8080`, through Agent Manager's own ingress. No Traefik, no mkcert, no port 7443.
> - The browser calls `http://api.nordvik.localhost:8080/rental/v1`; agents call the gateway inside the cluster.
> - The agents run where Agent Manager puts them (`dp-default-nordvik-…`), not in `rental-agents`.
> - An agent's own trace ID in Agent Manager is also the trace ID in `audit_log`.

Design proposal. Versions from `RESEARCH.md`. `# verify` marks anything not yet confirmed on the Mac.

## 1. Components

| Component | Role | Namespace (proposed) |
|---|---|---|
| Traefik ingress | HTTPS entry on host port 7443, mkcert wildcard `*.nordvik.localhost` | `rental-edge` |
| ThunderID 1.1.1 | Sign-in (PKCE), organizations, roles, agent identities, OBO token exchange (RFC 8693) | `rental-identity` |
| Postgres 16 | Business data, approvals, audit log, photo metadata (photos on a PVC) | `rental-data` |
| `rental-core` (Ballerina) | REST on :9096 and MCP on :9097; scope enforcement, pricing, state machines, approvals, audit, mail | `rental-core` |
| Choreo Labs API Platform Gateway 1.2.0 | `RestApi` for the portal, `Mcp` proxy for agents; `jwt-auth` trusts ThunderID; maps `client_id` → `X-Agent-Id`, `sub` → `X-Subject`, `ouId` → `X-Org-Id` | `rental-gateway` |
| Nordvik portal (React + TypeScript + Vite, `@thunderid/react`, served by nginx) | One SPA, role-based views | `rental-portal` |
| Mailpit | Local mail catcher for approvals, quotes, booking confirmations | `rental-support` |
| Optional OTLP header relay | Only if direct traces to Agent Manager fail | `rental-support` |
| Choreo Labs Agent Manager 1.0 | Hosts the four agents (platform-hosted), AI Gateway with guardrails, MCP proxy registration, traces and evals | Agent Manager's own namespaces |
| Four Ballerina agents | Booking assistant, quote and upsell agent, damage and maintenance triage agent, logistics planner | Agent Manager-managed (Path P) or `rental-agents` (Path E fallback) |
| OpenRouter | The only cloud dependency; LLM calls go through the Agent Manager AI Gateway | outside the Mac |

Agent hosting: **Path P** (platform-hosted in Agent Manager) is primary. If the buildpack cannot build the agents, **Path E** runs them as Deployments in `rental-agents`, registered in Agent Manager as externally hosted, with the same identity, tools, guardrails and traces.

## 2. Request and agent flow

1. A user opens the portal and signs in at ThunderID (authorization code + PKCE). The token carries roles and the organization.
2. The portal calls `https://api.nordvik.localhost:7443`. The gateway verifies the JWT and forwards to `rental-core` REST with identity headers.
3. `rental-core` applies scope (rental company, depot, customer company, role) and writes `audit_log`.
4. When a user asks an agent, the portal calls the agent's invoke URL with the user's token. The agent gets its own ThunderID token and exchanges the user's token for an **OBO token** (`sub` = user, `client_id` = agent).
5. The agent calls MCP tools through the gateway `Mcp` proxy with the OBO token, so tools see both the user and the agent and apply the user's scope.
6. A consequential action is only **proposed**: the tool writes an `approval_request`, the agent run pauses (`requiresApproval` → `ApprovalRequiredError`), and the approver gets a badge and a Mailpit email.
7. On Approve, the action runs with the **approver's** OBO token. On Reject, nothing changes and the agent is told.
8. Agents send traces straight to Agent Manager, tagged `gen_ai.agent.id = <client_id>` and `enduser.id = <user sub>`.

## 3. Hostnames and ports

| Host port | Purpose |
|---|---|
| 7443 | Nordvik ingress (HTTPS) |
| 8080, 8443, 19080, 19443, 6550, 10082, 11080, 11082, 11085 | Agent Manager (unchanged) |
| 5173 | Optional `npm run dev` only |

| Hostname (`https://…:7443`) | Backend |
|---|---|
| `portal.nordvik.localhost` | `portal.rental-portal.svc:80` (app, `/brand/*`, `/config.json`, photo thumbnails via API) |
| `id.nordvik.localhost` | `thunderid.rental-identity.svc:8090` |
| `api.nordvik.localhost` | gateway runtime in `rental-gateway` |
| `agents.nordvik.localhost` | Path E only: `agents.rental-agents.svc` |
| `mail.nordvik.localhost` | `mailpit.rental-support.svc:8025` |

In-cluster only: Postgres `postgres.rental-data.svc:5432`, `rental-core` REST `:9096` and MCP `:9097`, Mailpit SMTP `:1025`, ThunderID token and JWKS at `thunderid.rental-identity.svc:8090`. Issuer: `https://id.nordvik.localhost:7443`. Pods never use `*.localhost` names for service calls.

## 4. Organizations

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
  C --> C4[other customer companies]
```

Customer companies sit **beside** the depots, directly under the parent, because a customer can rent from several depots. Which depots serve a customer is data (`customer_depot`), enforced by `rental-core`. Same pattern as clinics beside labs in the dental demo.

## 5. Repository layout (created by Claude)

```text
nordvik-rental-demo/
├── README.md  CLAUDE.md  .env.example
├── up.sh  down.sh
├── infra/
│   ├── k3d/k3d-config.yaml          # Agent Manager config + 7443:443
│   ├── certs/                      # mkcert output (git-ignored)
│   ├── k8s/{edge,data,core,gateway,portal,support,agents}/
│   ├── thunderid/                  # bootstrap: OUs, roles, users, agents, branding
│   └── gateway/                    # rest-portal.yaml, mcp-rental.yaml, jwt-auth config
├── services/
│   ├── postgres/                   # schema/*.sql, seed.py (Faker sv_SE), photos/
│   └── rental-core/                # Ballerina REST + MCP, Dockerfile
├── agents/
│   ├── booking-assistant/
│   ├── quote-upsell/
│   ├── damage-triage/
│   └── logistics-planner/
├── portal/                         # React app, Dockerfile (build -> nginx)
├── backups/                        # pg_dump from down.sh (git-ignored)
├── scripts/                        # smoke tests, check-agent-id.sh
├── ux/  diagrams/                  # from Pixel and Drawer
└── docs/                           # PORTS.md, RESOURCES.md, RUNBOOK.md, VERIFICATION_LOG.md
```

## 6. Security posture

- Gateway validates every token; `rental-core` re-checks scope and role for each operation.
- Agent-only tokens hold read and draft scopes. Human-only scopes (`booking:confirm`, `quote:send`, `damage:charge`, `invoice:issue`, `credit:change`, `route:dispatch`, `machine:ground`) are granted only to human roles and are used through the approver's OBO token.
- Photos are served only through `rental-core` with scope checks, never as public static files.
- LLM prompts carry no personal contact details beyond what the task needs; a masking guardrail removes phone numbers, emails and personnummer-like strings before OpenRouter (`# verify` guardrail config).
