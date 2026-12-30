#!/usr/bin/env bash
# Every end-to-end check, on the running demo. It books, decides and invoices, and calls the language model: reseed afterwards.
#   tools/verify.sh       (./up.sh --verify runs this and then reseeds)
set -uo pipefail
cd "$(dirname "$0")/.."; rc=0; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
infra/k8s/deploy.sh reseed || exit 1
python3 tools/check_backend.py > "$T/backend" 2>&1 || rc=1           # changes the data the agents work on, so these two run one after another
grep -E "✗|passed|failed" "$T/backend"
infra/k8s/deploy.sh reseed && python3 tools/check_agents.py && scripts/check-agent-id.sh || rc=1
exit $rc
