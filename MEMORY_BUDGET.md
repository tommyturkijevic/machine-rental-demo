# MEMORY_BUDGET.md: Nordvik machine rental demo

## Measured

2026-12-30, on an M1 Pro Mac with 32 GB, during a walkthrough (`kubectl top`).

| What | Memory |
|---|---|
| Nordvik without its agents | 452 MiB (`rental-core` 249, Postgres 68, gateway 83, Mailpit 28, ThunderID 17, portal 7) |
| Four agents | 777 MiB, about 195 each |
| Agent Manager, Kubernetes' own pods and the other demos in the cluster | 6,444 MiB |
| VM: used / available / total | 12,395 / 5,550 / 17,946 MiB |

Nordvik needs about 1.2 GiB, less than the estimate below. A Mac with 24 GB has not been tested.

## Estimates before the build

Carried over from the dental lab partner portal plan (same stack). `*` = estimate.

| Component | Request | Limit | Expected RSS |
|---|---|---|---|
| Choreo Labs Agent Manager 1.0 (all planes, AI Gateway, bundled identity, OpenSearch, own Postgres) | n/a | n/a | 8 GB documented minimum for Agent Manager alone; real RSS unmeasured |
| Traefik ingress | 64Mi | 128Mi | 0.05–0.10 GB* |
| ThunderID 1.1.1 | 256Mi | 512Mi | ~0.3 GB* |
| Postgres 16 (+ photo metadata) | 256Mi | 768Mi | 0.3–0.5 GB* |
| Ballerina `rental-core` (REST + MCP) | 256Mi | 640Mi | 0.3–0.5 GB* |
| Gateway controller | 48Mi | 64Mi | 0.25–0.6 GB* (controller + runtime) |
| Gateway runtime | 128Mi | 192Mi | (counted above) |
| Mailpit | 16Mi | 64Mi | ~0.05 GB* |
| Portal (nginx) | 16Mi | 64Mi | 0.03–0.06 GB* |
| Four agents (Path P or Path E) | ~512Mi | 1.25Gi | 0.4–1.2 GB* |
| Optional OTLP relay | 32Mi | 128Mi | 0.06–0.13 GB |

| Line | Estimate |
|---|---|
| Rental stack + 4 agents, expected RSS | **1.7–3.3 GB\*** |
| Rental stack + 4 agents, limits (worst case) | ~3.7 GiB |
| Agent Manager | 8 GB |
| **Colima VM** | **18 GiB** (Tommy's decision, 2026-12-30; `VM_MEM` changes it) |
| macOS and apps | 5–6 GB* |
| **Mac total** | **18 GB for the VM, about 6 GB for macOS and the browser** on the 24 GB Mac |

Notes:
- Four agents instead of the dental demo's three adds roughly 0.1–0.3 GB.
- Photos live on a PVC; they use disk, not meaningful RAM.
- Keep the gateway observability add-ons off.
- If Agent Manager idles well below 8 GB, a fresh cluster could use a 10–11 GiB VM. An existing VM grows when it starts: `./down.sh --vm`, then `./up.sh`.
