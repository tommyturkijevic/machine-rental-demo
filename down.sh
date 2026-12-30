#!/usr/bin/env bash
# Takes the Nordvik demo down. Works whatever exists: nothing, a stopped VM, half an installation.
#
#   ./down.sh           stops Nordvik and its four agents. All data stays, other demos keep running. ./up.sh continues where it was
#   ./down.sh --vm      also stops the VM, and with it every other demo in it. All data stays
#   ./down.sh --purge   DELETES Nordvik: its namespaces with the database and all sign-ins, and its project in Agent Manager. Asks first
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"; cd "$ROOT"; source infra/lib.sh
MODE=stop
for a in "$@"; do case "$a" in --vm) MODE=vm ;; --purge) MODE=purge ;; *) sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;; esac; done
command -v colima >/dev/null || { ok "Colima is not installed: nothing to stop"; exit 0; }
vm_exists || { ok "VM '$PROFILE' does not exist: nothing to do"; exit 0; }
agents() { K get ns --no-headers -o custom-columns=n:.metadata.name | grep '^dp-default-nordvik-' || true; }      # where Agent Manager runs them

case $MODE in
  stop|vm)
    if cluster_answers; then
      for ns in $SPACES; do K -n "$ns" scale deploy --all --replicas=0 >/dev/null 2>&1 || true; done
      infra/amp/setup.sh pause || note "Agent Manager did not answer: the agents keep running"
      ok "Nordvik is stopped, its data stays"
    else ok "the cluster is not running"; fi
    if [ $MODE = vm ]; then if vm_running; then colima stop --profile "$PROFILE"; fi; ok "VM '$PROFILE' is stopped"; fi ;;
  purge)
    cluster_answers || die "the cluster is not running, so Nordvik cannot be deleted. Start it with ./up.sh first"
    echo "This deletes, for good:"; for ns in $SPACES; do K get ns "$ns" >/dev/null 2>&1 && echo "  - namespace $ns"; done; echo "  - project 'nordvik' with its four agents in Agent Manager"
    echo "Other demos in the cluster are not touched."
    read -r -p "Type nordvik to delete it: " a; [ "$a" = nordvik ] || die "stopped, nothing was deleted"
    infra/amp/setup.sh remove || note "Agent Manager did not answer: its part stays"
    for ns in $SPACES; do K delete ns "$ns" --ignore-not-found --timeout=180s >/dev/null; done
    rm -f .state/amp.json .state/agent-keys.json .state/cluster; ok "Nordvik is deleted" ;;
esac
