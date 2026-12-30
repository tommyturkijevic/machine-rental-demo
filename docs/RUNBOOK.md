# Runbook

| I want to | Command |
|---|---|
| Start everything, or repair it | `./up.sh` |
| Put the example data back to the start | `./up.sh --reseed` |
| Run every check, with live model calls | `./up.sh --verify` (reseeds afterwards) |
| Play the recorded walkthrough | `demorun/run.sh` |
| Score the agents' latest conversations | `infra/amp/setup.sh evaluate`, or with one agent's name |
| Check quickly before a demo | `python3 tools/ready.py` |
| Stop Nordvik, keep its data | `./down.sh` |
| Also stop the VM, and every demo in it | `./down.sh --vm` |
| Delete Nordvik for good | `./down.sh --purge` (asks first) |

## Evaluators

Every agent has the monitor "Quality and rules" in Agent Manager, with seven evaluators. Two are Nordvik's own and use no language model: amounts come from the tools, and an agent never says that something is decided. Three are built-in rules: no personal ID numbers, an answer within 60 seconds, no endless loops. Two are LLM judges: grounded in facts, and follows its instructions. They are defined in `infra/amp/evaluators.py`.

A monitor runs only while `setup.sh evaluate` runs, so "Suspended" is its normal state. A run covers the last few minutes and takes about four, so start it soon after a conversation. The reason for a score is in Agent Manager: open the monitor, then "View all traces".

## Another laptop

1. Clone the repository, copy `.env.example` to `.env`, and fill in `OPENROUTER_API_KEY` and the `CL_*` lines. Never commit `.env`.
2. `./up.sh`. On an empty machine it also installs Agent Manager.

The VM gets 18 GB, which leaves about 6 GB for macOS and the browser on a 24 GB Mac. Another size: `VM_MEM=16 ./up.sh`. An existing VM grows when it starts, so run `./down.sh --vm` first.

## Disk

An agent build takes some GB for a moment. Below about 8 GB free, Kubernetes evicts pods of every demo in the VM and starts nothing new until the space has been back for five minutes. So `up.sh` waits for 12 GB before each build, and builds two agents at a time only with 20 GB or more.

See what is there:

    docker --context colima-agent-manager system df

Images without a name are left over from earlier builds, also of other demos. `docker --context colima-agent-manager image prune` removes those that no container uses.

## When something is wrong

| Symptom | What to do |
|---|---|
| "The assistant is not available right now" | The agent is starting, or suspended in Agent Manager: open its Deploy page and select Resume, or run `./up.sh` |
| "The assistant is not available" after an agent was suspended and resumed by hand | The gateway forgets an agent's key when it is suspended. `./up.sh` tests the keys and issues new ones |
| Agents answer 503 after a restart of the VM | `infra/amp/setup.sh restore`. Agent Manager's secret store is empty after a restart; `up.sh` fills Nordvik's part again |
| Dates in the example data look old | `./up.sh --reseed`. They count from the day of the seed |
| `up.sh` stops with "only …m CPU is free" (CPU is full) | Other demos have reserved the CPU. After a restart of the VM their evaluation runs wait for a login that Agent Manager puts back within an hour; the runs then finish by themselves, up to 17 minutes later. Wait and run `./up.sh` again |
| A pod does not start | `infra/k8s/deploy.sh status`, then see "Disk" |
