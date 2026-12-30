# RESEARCH.md: Nordvik machine rental demo (short)

Checked 30 Dec 2026 (Europe/Stockholm). Most technical facts are carried over from the dental lab partner portal plan (`/workspace/dental-lab-portal-demo/RESEARCH.md` and `BUILD_PLAN.md`, checked 10 Dec 2026), which uses the same stack. Nothing has been run on the Mac.

## Versions

| Component | Planned version | Source / status |
|---|---|---|
| ThunderID | **1.1.1** (same as the dental demo) | Dental plan. The releases page now also lists **v1.1.2** as a stable release and **v2.0.0-m3** as a pre-release (18 Dec 2026): https://github.com/thunder-id/thunderid/releases . Stay on 1.1.1 unless Phase 0 shows 1.1.2 is a compatible patch (OPEN_ITEMS D2) |
| ThunderID agents | first-class agent identities with owner, OU, client credentials, token exchange | https://thunderid.dev/blog/thunderid-1-0/ |
| Choreo Labs Agent Manager | **1.0** (`amp/v1.0.0`) | Dental plan; k3d guide exists for v1.0.0. Product page: https://choreolabs.com/agent-manager/ |
| Choreo Labs API Platform Gateway | **1.2.0** (LTS, 7 Aug 2026), standalone | Dental plan (manifest checked 10 Dec 2026). Helm chart patches exist for app version 1.2.0 |
| `ballerina/ai` | **1.18.0** | Dental plan; Ballerina Central lists 1.18.0: https://central.ballerina.io/ballerina/ai/latest |
| `ballerinax/amp` | 1.2.1 | Dental plan |
| `ballerinax/ai.openrouter` | 1.0.3 | Dental plan |
| `ballerina/mcp` | 1.5.0 (`mcp.v2`) | Dental plan |
| Ballerina distribution | 2201.13.x for the Agent Manager buildpack | Dental plan, `# verify` |
| Postgres | 16 | Dental plan |
| Faker | 40.x, `sv_SE` | Dental plan |
| Mailpit, Traefik, nginx | not pinned | `# verify` in Phase 0 |

## Carried-over runtime facts (dental plan)

- Agent Manager's k3d quick-start cluster `amp-local` disables the k3s Traefik ingress and publishes only Agent Manager's ports. The dental plan adds Traefik in its own namespace and one extra host port, **7443**.
- Agent Manager's documented minimum is **8 GB RAM, 4 CPU, ~10 GB disk** for Agent Manager alone.
- Resizing or restarting Colima can leave the k3d cluster crash-looping. Choose the VM size once; `down.sh` is a soft stop by default.
- The platform-hosted Ballerina buildpack supports only 2201.13.x. Fallback: externally hosted Ballerina agents registered in Agent Manager.
- The standalone gateway proxies MCP; Ballerina is the MCP server.
- Traces go straight to Agent Manager with `ballerinax/amp` over OTLP/HTTP (`x-amp-api-key`). Fallback: a tiny stateless header relay (64–128 MB).

## Naming

The company is now called Choreo Labs, and the agent governance product is called Choreo Agent Manager in public material (https://choreolabs.com/agent-manager/). This package uses **Choreo Labs Agent Manager**, as Tommy's earlier demos do. Some upstream download locations still use older names; those are left as placeholders in `.env.example` (see `OPEN_ITEMS.md`).

## Rental domain

The domain model, pricing rules and personas are design proposals for this demo, not researched market facts. Rates in `SEEDING_SPEC.md` are invented example prices in SEK.
