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
| Two agents' proposals at the same moment got mixed up | Both took the same approval number | Numbers are taken and used in one step |
| The route agent proposed an overloaded truck | The model divided the stops | Fixed rules tidy every plan, and an agent cannot propose one that is over capacity or outside a time window |
| Cards of the walkthrough were missing in a recording | Under automation every browser tab says that it is visible, so the card went to a hidden tab | The script keeps track of the front tab itself |
| Kubernetes evicted pods | Two agent builds at once filled the shared disk | `up.sh` checks the free space before each build |

## Checks

Results of 2026-12-30, on an M1 Pro Mac with 32 GB and an 18 GB VM that also holds other demos.

| Check | Result |
|---|---|
| Readiness (`tools/ready.py`) | 10 of 10 |
| Scope, approvals and business rules (`tools/check_backend.py`) | 66 of 66 |
| Agent ID from token to audit log and trace, four agents | 20 of 20 |
| Live conversations with all four agents, and a refused action (403) | pass |
| `down.sh`, then `up.sh`, twice | the data was the same; down 4 s, up 1 to 5 minutes |
| Whole walkthrough at recording speed, without a window | 2 of 2, 7:38 and 7:47 |
| Whole walkthrough after the fix for the cards, fast, without a window | 1 of 1 |
| Parts 8, 9 and the closing card in a real window, photographed from the screen | all visible |
| Secret scan before every push | clean |

Evaluators, one conversation for each agent:

| Agent | Follows its instructions (LLM judge) | The other six |
|---|---|---|
| Booking assistant | 75 % | 100 % |
| Quote and upsell | 25 % | 100 % |
| Damage and maintenance triage | 75 % | 100 % |
| Logistics planner | 100 % | 100 %; the amounts rule was skipped |

Still open: the reason for the quote agent's 25 % has not been looked into. A Mac with 24 GB has not been tested.
