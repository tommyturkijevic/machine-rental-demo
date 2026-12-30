# OPEN_ITEMS.md: Nordvik machine rental demo

## Image and installer placeholders

Some upstream image and download references still use the former company name. They are **not written in this package**. Fill them in at build time in `.env` (see `.env.example`):

| Variable | What to fill in |
|---|---|
| `CL_GATEWAY_CONTROLLER_IMAGE` | API Platform Gateway controller image, version 1.2.0, arm64 |
| `CL_GATEWAY_RUNTIME_IMAGE` | API Platform Gateway runtime image, version 1.2.0, arm64 |
| `CL_GATEWAY_CHART` | Gateway Helm chart reference |
| `CL_AGENT_MANAGER_INSTALL_URL` | Agent Manager 1.0 k3d installer URL |
| `CL_AGENT_MANAGER_K3D_CONFIG_URL` | Agent Manager k3d config URL |

Build scripts must reference these variables only. After the build, search the repo for the former company name and confirm there are no matches.

## Decisions Tommy may want to change

| # | Decision | Default in this plan |
|---|---|---|
| D1 | Brand name and palette | **Nordvik Maskinuthyrning**, navy `#0F2A43`, teal `#0E7C86`, amber `#F2A900` |
| D2 | ThunderID version | 1.1.1 as in the dental demo; 1.1.2 is now available as a stable release |
| D3 | Number of agents | 4: booking assistant, quote and upsell, damage and maintenance triage, logistics planner. Could drop to 3 by merging logistics into triage-side staff tools |
| D4 | Customer companies in the org tree | Beside depots under the parent (a customer can use several depots) |
| D5 | Customer-side approval | Site worker requests go straight to Nordvik; optional company rule that the customer admin approves first |
| D6 | Discount threshold for manager approval | 10% |
| D7 | Hold time for reserved units | 48 hours |
| D8 | Damage waiver add-on | Included as an upsell |
| D9 | Depots | Göteborg, Stockholm, Malmö |
| D10 | Agent hosting | Platform-hosted in Agent Manager, fallback externally hosted |
| D11 | Product naming | "Choreo Labs Agent Manager" (public name: "Choreo Agent Manager") |
| D12 | Photo handling | Generated placeholder photos; real uploads allowed in the demo but stored locally |

## Unverified technical items (Phase 0)

- Agent Manager buildpack builds the Ballerina agents (Path P).
- OpenRouter through the Agent Manager LLM provider (`openai` template), header format.
- Direct traces from Ballerina agents to Agent Manager.
- Gateway Helm value keys for tight memory limits; gateway `Mcp` proxy protocol version vs `ballerina/mcp` 1.5.0.
- ThunderID Helm chart publishes an OCI chart for the chosen version; HTTP-only in-cluster serving.
- Traefik chart and the extra 7443 port mapping on Agent Manager's cluster.
- macOS resolves `*.nordvik.localhost` to loopback.
- `@thunderid/react` version compatible with the chosen ThunderID.
- Agent Manager MCP registration of the gateway-proxied MCP and its security mode.
- Guardrail configuration for masking phone numbers and emails.
- Whether `requiresApproval` predicates can express the discount threshold.
