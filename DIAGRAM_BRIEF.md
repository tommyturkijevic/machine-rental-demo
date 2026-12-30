# DIAGRAM_BRIEF.md: for Drawer

Draw four diagrams, in the same style as the dental lab partner portal set (`/workspace/dental-lab-portal-demo/diagrams/`): `.drawio` source plus PNG (and SVG if easy). Use only Choreo Labs product names and the Nordvik brand. Mark estimates with `*` and unverified items with "UNVERIFIED". Use orange tags for the agent ID (ThunderID agent `client_id`) on every hop.

Brand colours: navy `#0F2A43`, teal `#0E7C86`, amber `#F2A900`, mist `#F3F6F8`.

## 01: Overall architecture
Title: "Nordvik machine rental demo: overall architecture (100% local, one Colima VM, Choreo Labs)".
- Left: personas. Customer company: company admin, site worker. Nordvik staff: counter/sales, driver, service technician, branch manager.
- Inside the Mac: one Colima VM, one k3d cluster with Agent Manager namespaces and `rental-*` namespaces.
- Agent Manager: four platform-hosted Ballerina agents (booking assistant, quote and upsell, damage and maintenance triage, logistics planner), AI Gateway with guardrails, MCP proxy registration, traces and evals, bundled identity (internal handle only).
- Rental stack: portal (role views: customer portal, counter, driver, service, manager), ThunderID 1.1.1 with org tree (Nordvik → depots Göteborg/Stockholm/Malmö, customers/ container), API Platform Gateway (`RestApi`, `Mcp`, `jwt-auth`, claim mappings), `rental-core` REST :9096 / MCP :9097, Postgres 16, photo PVC, Mailpit.
- Outside: OpenRouter (cloud, masked prompts only).
- Bottom strip: agent ID end to end (ThunderID → OBO token → gateway → MCP → audit log → traces). Numbers 1–8 = demo acts.

## 02: Local runtime layout
- Mac, Colima VM 12 GiB, cluster `amp-local`, host port 7443 → ingress.
- Namespaces and pods with requests/limits and RSS estimates from `MEMORY_BUDGET.md`; Mac total ~17–18 GB* of 24 GB.
- Hostnames `*.nordvik.localhost:7443`, in-cluster DNS names, Path P vs Path E agents, `up.sh` / `down.sh` soft stop.

## 03: Identity, organizations and guardrails flow
- Org tree and roles (`SEEDING_SPEC.md` §1–2).
- Sign-in (PKCE), user token, agent token, OBO exchange.
- Gateway checks and scope enforcement in `rental-core`.
- Approval flow: agent proposes → `approval_request` → badge + Mailpit email → human Approve/Edit/Reject → action with approver's OBO token.
- Guardrails on the LLM path; denied path for agent tokens on human-only actions.

## 04: Demo flow sequence
- Lifelines: personas, portal, ThunderID, agents, gateway, `rental-core`, Postgres, Mailpit, Agent Manager AI Gateway, OpenRouter, traces.
- The eight acts from `DEMO_SCRIPT.md`, with approval points marked.
