#!/usr/bin/env bash
# The VM and Choreo Labs Agent Manager 1.0.0 in it: installs what is missing, starts what is stopped, repairs what a restart breaks.
#   infra/cluster.sh          (called by up.sh)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"; source infra/lib.sh
VM_CPU="${VM_CPU:-8}" VM_MEM="${VM_MEM:-18}" SRV="$CTX-server-0" LB="$CTX-serverlb"
INSTALLER="$(envval CL_AGENT_MANAGER_INSTALL_URL)"; AMP_NS="$(envval CL_AGENT_MANAGER_NAMESPACE)"

# 18 GB leave 6 GB for macOS and the browser on a 24 GB Mac. A VM grows when it starts; one that already has more keeps it.
vm_memory() { awk '/^memory:/{print int($2)}' "$HOME/.colima/$PROFILE/colima.yaml" 2>/dev/null || true; }
more_memory() { local m; m="$(vm_memory)"; [ "${m:-0}" -gt "$VM_MEM" ] && echo "$m" || echo "$VM_MEM"; }
start_vm() {
  local log; log="$(mktemp)"
  if vm_exists; then echo "Starting it"; colima start --profile "$PROFILE" --memory "$(more_memory)" >"$log" 2>&1 || { tail -15 "$log"; die "the VM did not start"; }
  else echo "Creating it with $VM_CPU CPU and $VM_MEM GB"; colima start --profile "$PROFILE" --vm-type=vz --vz-rosetta --network-address --cpu "$VM_CPU" --memory "$VM_MEM" --disk 80 >"$log" 2>&1 || { tail -15 "$log"; die "the VM could not be created"; }; fi
  rm -f "$log"
}
# Only one VM can own port 8080. Another one that has it is stopped (its data stays), or this Mac would talk to the wrong cluster.
free_port() {
  local p ports
  for p in $(colima list 2>/dev/null | awk 'NR>1 && $2=="Running"{print $1}'); do
    [ "$p" != "$PROFILE" ] || continue
    ports="$(docker --context "$([ "$p" = default ] && echo colima || echo "colima-$p")" ps --format '{{.Ports}}' 2>/dev/null || true)"
    grep -q ':8080->' <<<"$ports" || continue
    echo "VM '$p' uses port 8080: stopping it. Its data stays; start it again with: colima start -p $p"
    colima stop --profile "$p" >/dev/null 2>&1 || die "could not stop VM '$p'"; FREED=1
  done
  vm_running && return 0
  local who; who="$(lsof -nP -iTCP:8080 -sTCP:LISTEN 2>/dev/null | awk 'NR==2{print $1" (process "$2")"}' || true)"
  [ -z "$who" ] || die "port 8080 is used by $who. Close that program, then run this again"
}
FREED=0
step "Virtual machine '$PROFILE'"
free_port
if vm_running && [ $FREED = 1 ]; then echo "Restarting it, to get port 8080 back"; colima stop --profile "$PROFILE" >/dev/null 2>&1 || true; fi
if vm_running; then ok "running"; [ "$(vm_memory)" -ge "$VM_MEM" ] || note "it has $(vm_memory) GB; for $VM_MEM GB: ./down.sh --vm, then ./up.sh"; else start_vm; ok "started"; fi
docker info >/dev/null 2>&1 || die "Docker in VM '$PROFILE' does not answer"

step "Choreo Labs Agent Manager 1.0.0 (k3d cluster $CLUSTER)"
start_cluster() {
  # k3d's containers restart with the VM in no fixed order and can swap addresses; k3s then refuses to start. Pin both once.
  ip_of() { docker inspect -f "{{with index .NetworkSettings.Networks \"$CTX\"}}{{with .IPAMConfig}}{{.IPv4Address}}{{end}}{{end}}" "$1" 2>/dev/null || true; }
  if [ -z "$(ip_of "$SRV")" ] || [ -z "$(ip_of "$LB")" ]; then
    want="$(K --request-timeout=5s get node "$SRV" -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}' 2>/dev/null || true)"
    [ -n "$want" ] || want="$(docker logs "$SRV" 2>&1 | awk '
      /Starting k3s v/ { if (cur != "" && good) last = cur; cur = ""; good = 1 }
      /--node-ip=/ { if (cur == "" && match($0, /--node-ip=[0-9.]+/)) cur = substr($0, RSTART + 10, RLENGTH - 10) }
      /failed to find interface with specified node ip/ { good = 0 }
      END { if (cur != "" && good) last = cur; print last }')"
    [ -n "$want" ] || die "cannot tell which address k3s expects: docker logs $SRV | grep node-ip="
    docker stop "$LB" "$SRV" >/dev/null 2>&1 || true
    for c in "$SRV $want" "$LB ${want%.*}.250"; do set -- $c; docker network disconnect -f "$CTX" "$1" >/dev/null 2>&1 || true; docker network connect --ip "$2" "$CTX" "$1"; done
    ok "node addresses pinned"
  fi
  docker start "$SRV" "$LB" >/dev/null
  k3d kubeconfig merge "$CLUSTER" --kubeconfig-merge-default --kubeconfig-switch-context=false >/dev/null 2>&1 || true
}
answers() { K --request-timeout=5s get nodes; }
if cluster_exists; then
  start_cluster
  # Running, but not reachable from the Mac: the connection between Mac and VM is broken. A restart of the VM repairs it.
  end=$((SECONDS + 90)); until answers >/dev/null 2>&1 || [ $SECONDS -ge $end ]; do sleep 3; done
  if ! answers >/dev/null 2>&1; then
    echo "Kubernetes does not answer: restarting the VM once"
    colima stop --profile "$PROFILE" >/dev/null 2>&1 || true; start_vm; start_cluster
  fi
else
  bash5=/opt/homebrew/bin/bash; [ -x $bash5 ] || bash5="$(command -v bash)"
  "$bash5" -c '[ "${BASH_VERSINFO[0]}" -ge 4 ]' || die "the Agent Manager installer needs a newer bash: brew install bash"
  [ "$CLUSTER" = amp-local ] || die "the installer only knows the cluster name amp-local; set K3D_CLUSTER=amp-local in .env"
  echo "Installing, about 20 minutes, online. Log: infra/.install.log"
  curl -fsSL "$INSTALLER" -o infra/.k3d-install.sh
  ( "$bash5" infra/.k3d-install.sh || { cd "$(eval echo "$(envval CL_AGENT_MANAGER_HOME)")/deployments/quick-start" && K3D_FIX_DNS=0 "$bash5" ./install.sh; } ) > infra/.install.log 2>&1 || { tail -30 infra/.install.log; die "the installation of Agent Manager failed"; }
  ok "installed"
fi
wait_for "Kubernetes answers" 300 answers
# In-cluster *.localhost names go to host.k3d.internal. k3s drops that name when it restarts, both in CoreDNS and on the node.
host_ip="$(docker network inspect "$CTX" -f '{{range .IPAM.Config}}{{.Gateway}}{{end}}')"
hosts="$(K -n kube-system get configmap coredns -o jsonpath='{.data.NodeHosts}')"
if ! grep -qE "^$host_ip[[:space:]]+host\.k3d\.internal$" <<<"$hosts"; then
  K -n kube-system patch configmap coredns --type merge -p "$(H="$hosts" I="$host_ip" python3 -c 'import os,json
lines=[l for l in os.environ["H"].splitlines() if l.strip() and l.split()[1:] != ["host.k3d.internal"]]
print(json.dumps({"data":{"NodeHosts":"\n".join(lines+[os.environ["I"]+" host.k3d.internal"])+"\n"}}))')" >/dev/null; ok "CoreDNS knows host.k3d.internal"
fi
docker exec "$SRV" grep -q 'host\.k3d\.internal' /etc/hosts || docker exec "$SRV" sh -c "echo '$host_ip host.k3d.internal' >> /etc/hosts"
api_up() { [ "$(curl -s -o /dev/null -m 5 -w '%{http_code}' http://api.amp.localhost:8080/)" != 000 ] && K -n amp-thunder get configmap amp-thunder-bootstrap && K -n "$AMP_NS" rollout status deploy/amp-api --timeout=5s; }
wait_for "Agent Manager API" 600 api_up
# Nordvik does not use Prometheus, and its operator can crash without harm to anything else.
pods_up() { local l; l="$(K get pods -A --no-headers)" || return 1; [ -z "$(awk '$2 !~ /^prometheus-/ && $1 ~ /^('"$AMP_NS"'|amp-thunder|openbao|openchoreo-|default-default|external-secrets)/ && $4!="Running" && $4!="Completed" && $4!="Unknown"' <<<"$l")" ]; }
wait_for "Agent Manager pods" 450 pods_up || echo "  some pods are still starting; going on"
