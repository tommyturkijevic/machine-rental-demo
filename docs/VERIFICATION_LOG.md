# Verification log

30 December 2026, Europe/Stockholm. Machine: Apple Silicon Mac with 32 GB, Colima VM `agent-manager` with 8 CPU, 18 GB and an 80 GB disk that other demos share.

## Versions in use

| Component | Planned | In use | Why |
|---|---|---|---|
| ThunderID | 1.1.1 | 1.1.2 | Stable release; Tommy's decision |
| `ballerina/ai` | 1.18.0 | 1.19.0 | Tommy's decision |
| Model provider | `ballerinax/ai.openrouter` 1.0.3 | `ballerinax/ai.openai` 1.6.0 through Agent Manager's gateway to OpenRouter | Tommy's decision |
| Ballerina | 2201.13.x | 2201.14.1 | Agent Manager builds the agents from a Dockerfile, so its buildpack limit does not apply |
| API Platform Gateway | 1.2.0 | 1.2.0 | |
| Agent Manager | 1.0 | 1.0.0 | |
| Postgres | 16 | 16 | |

## Open items

| Item | Result |
|---|---|
| Agent Manager builds the Ballerina agents (Path P) | Yes, from this repository, with a Dockerfile |
| OpenRouter through Agent Manager's model provider | Yes |
| Traces straight from Ballerina agents | Yes, with `ballerinax/amp` |
| Gateway MCP proxy with `ballerina/mcp` | Yes, protocol 2025-06-18 |
| ThunderID over HTTP in the cluster | Yes |
| Traefik and port 7443 | Not needed: Agent Manager's ingress on 8080 is used |
| `*.nordvik.localhost` on macOS | Resolves in browsers and in the scripts |
| Masking of phone numbers and e-mail addresses | Agent Manager's `pii-masking-regex` on every agent's model route |
| Approval rules in Agent Manager for the discount threshold | Not used: `rental-core` enforces the threshold |

## Other differences from the plan

- `ops/up.sh` and `ops/down.sh` were outlines. The working scripts are `up.sh` and `down.sh` in the root.
- Photos of machines are rendered from the portal's 3D models, so no real pictures are used.
- Inviting a user in the customer's company page stores the invitation only. It does not create a ThunderID account.
- An approval runs with the approver's own token, never with the agent's.
- Sjöbris Bygg is also a customer of Depot Göteborg, for the credit scene.
- The sign-in page is ThunderID's own, with Nordvik's name and tagline but without its logo.

## Problems found and solved

| Problem | Cause | Solution |
|---|---|---|
| Chats were missing in Agent Manager's trace list | `rental-core` sent a made-up parent span, so the traces had no root | The agent reports its own trace ID, and the audit log uses it |
| The booking assistant said that nothing was free | The model gave a machine name as the category and got an empty list | The search accepts that, and "no match" is an explained error |
| Kubernetes evicted pods | Two agent builds at once filled the shared disk | `up.sh` checks the free space before each build |

## Checks
