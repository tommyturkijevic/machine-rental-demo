#!/usr/bin/env bash
# Brings the whole Nordvik demo up in Kubernetes, from nothing or from a stopped state. Safe to run again.
#
#   ./up.sh             VM -> Agent Manager -> identity, database, API gateway, rental-core, portal -> four agents, built and run by Agent Manager
#   ./up.sh --reseed    also puts the example data back to the start (deletes what was booked, decided and invoiced in the demo)
#   ./up.sh --verify    also runs the end-to-end checks, with live model calls, and then reseeds
#
# First run: about 25 minutes for the agents and images (20 more if Agent Manager is not installed yet). Later: 1 to 3 minutes.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"; cd "$ROOT"; source infra/lib.sh
RESEED=0; VERIFY=0
for a in "$@"; do case "$a" in --reseed) RESEED=1 ;; --verify) VERIFY=1 ;; *) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;; esac; done

step "Tools and settings"
missing=(); for t in git colima docker kubectl k3d helm python3 curl openssl; do command -v "$t" >/dev/null || missing+=("$t"); done
[ ${#missing[@]} -eq 0 ] || die "missing: ${missing[*]}. Install with: brew install ${missing[*]}"
[ -f .env ] || { cp .env.example .env; echo "Created .env"; }; chmod 600 .env; mkdir -p .state; chmod 700 .state
git config core.hooksPath .githooks 2>/dev/null || true          # the hooks refuse to commit or push a secret
[ -n "$(envval OPENROUTER_API_KEY)" ] || die "Put your OpenRouter key in .env (OPENROUTER_API_KEY=...), then run ./up.sh again"
for k in $(grep -oE '^[A-Z_0-9]+' .env.example); do
  [ -z "$(envval "$k")" ] || continue
  case $k in
    GITHUB_PAT) ;;                                                 # only for a private repository
    CL_*) die "$k is empty in .env. OPEN_ITEMS.md says what belongs there" ;;
    *_PASSWORD|*_SECRET|*_KEY) setenv "$k" "$(python3 -I -c 'import secrets; print(secrets.token_urlsafe(18))')" ;;
    *) setenv "$k" "$(grep -E "^$k=" .env.example | cut -d= -f2-)" ;;
  esac
done
ok "tools and .env"

infra/cluster.sh
free="$(docker exec "$CTX-server-0" df -Pk /var/lib/kubelet | awk 'NR==2{print int($4/1048576)}')"
[ "$free" -ge 10 ] || note "only $free GB free in the VM: Kubernetes starts to evict pods below 8 GB. See docs/RUNBOOK.md"
# Kubernetes reserves CPU for every pod. When nothing is left, Nordvik's pods wait for a place and the start ends in a timeout.
cpu="$(python3 tools/cpu_room.py "$CTX")" || die "$cpu"
# What .state remembers belongs to one installation of Agent Manager; for another one the agents are set up again.
id="$(K get ns kube-system -o jsonpath='{.metadata.uid}')"
[ "$(cat .state/cluster 2>/dev/null || true)" = "$id" ] || { rm -f .state/amp.json .state/agent-keys.json; echo "$id" > .state/cluster; }

step "Nordvik: identity, database, API gateway, rental-core, portal"
infra/k8s/deploy.sh all
step "Agent Manager: builds the four agents from GitHub and runs them, with guardrails"
before="$(cat .state/agent-keys.json 2>/dev/null || true)"
infra/amp/setup.sh all
[ "$before" = "$(cat .state/agent-keys.json)" ] || infra/k8s/deploy.sh core      # rental-core gets the keys to the agents' endpoints
[ $VERIFY = 0 ] || { step "End-to-end checks"; tools/verify.sh || FAILED=1; RESEED=1; }
[ $RESEED = 0 ] || { step "Example data"; infra/k8s/deploy.sh reseed; }
step "Ready?"
python3 tools/ready.py
cat <<TXT

  Nordvik is up.

  Portal            http://portal.nordvik.localhost:8080     erik, anna, maria (customers) · johan, karim, sara, peter, lena (Nordvik)
  Mail (Mailpit)    http://mail.nordvik.localhost:8080
  Agent Manager     http://console.amp.localhost:8080        admin / admin, project "Nordvik"
  ThunderID         http://id.nordvik.localhost:8080/console admin

  The password of all demo users: grep DEMO_USER_PASSWORD .env
  Recorded walkthrough: demorun/run.sh      Stop: ./down.sh
TXT
[ -z "${FAILED:-}" ] || die "some checks failed, see above"
