#!/usr/bin/env bash
# Everything of the Nordvik demo that runs in Kubernetes (namespaces rental-*). Safe to repeat; touches no other namespace.
#   infra/k8s/deploy.sh [all|identity|data|seed|reseed|gateway|apis|core|portal|status]      several names run one after another
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT"; source infra/lib.sh
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
export AGENT_URL; AGENT_URL="$([ "$(envval AGENT_HOSTING)" = external ] && echo 'http://{agent}.rental-agents.svc.cluster.local:8000' || echo 'http://gateway-default.openchoreo-data-plane.svc.cluster.local:19080')"

secret() { local ns="$1" n="$2"; shift 2; K -n "$ns" create secret generic "$n" "$@" --dry-run=client -o yaml | K apply -f - >/dev/null; }
config() { local ns="$1" n="$2"; shift 2; K -n "$ns" create configmap "$n" "$@" --dry-run=client -o yaml | K apply -f - >/dev/null; }
sum() { shasum | cut -c1-16; }
base() {
  local ns; for ns in $SPACES; do K get ns "$ns" >/dev/null 2>&1 || K create ns "$ns" >/dev/null; K label ns "$ns" app.kubernetes.io/part-of=nordvik-rental --overwrite >/dev/null; done
  secret rental-data rental-secrets --from-literal=postgres="$(envval POSTGRES_PASSWORD)"
  secret rental-core rental-secrets --from-literal=postgres="$(envval POSTGRES_PASSWORD)" --from-literal=agentShared="$(envval AGENT_SHARED_KEY)" --from-literal=agentKeys="$(cat .state/agent-keys.json 2>/dev/null || echo '{}')"
}
# Builds in the VM, and imports into k3d only when the image changed. Prints the image id.
image() { # image <name> <context>
  local id
  build() { docker build -q --label nordvik.demo=1 -t "nordvik/$1:dev" "$2" >"$TMP/$1.log" 2>&1; }
  build "$@" || { sleep 5; build "$@"; } || { echo "✗ image nordvik/$1:dev was not built:" >&2; tail -40 "$TMP/$1.log" >&2; return 1; }     # twice: a download can fail
  id="$(docker image inspect -f '{{.Id}}' "nordvik/$1:dev")"
  # Streams the image straight into the node: `k3d image import` uses one helper container, and two imports at once break each other.
  in_node() { docker exec "$CTX-server-0" ctr -n k8s.io images ls "name==docker.io/nordvik/$1:dev" 2>/dev/null | awk 'NR==2{print $3}'; }
  [ "$id" = "$(in_node "$1")" ] || { docker save "nordvik/$1:dev" | docker exec -i "$CTX-server-0" ctr -n k8s.io images import - >"$TMP/$1.import" 2>&1 && [ "$id" = "$(in_node "$1")" ]; } || { echo "✗ import of nordvik/$1:dev failed: $(tail -2 "$TMP/$1.import")" >&2; return 1; }
  docker image prune -f --filter label=nordvik.demo=1 --filter until=1h >/dev/null 2>&1 || true      # this demo's own superseded images, nobody else's
  echo "$id"
}
# Marks a deployment with a fingerprint, so its pods restart only when the image or its configuration changed.
roll() { # roll <namespace> <deployment> <fingerprint>
  K -n "$1" patch deploy "$2" -p "{\"spec\":{\"template\":{\"metadata\":{\"annotations\":{\"nordvik/fingerprint\":\"$(printf '%s' "$3" | sum)\"}}}}}" >/dev/null
  K -n "$1" rollout status "deploy/$2" --timeout=120s >/dev/null || { K -n "$1" logs "deploy/$2" --tail 8 | cut -c1-400; return 1; }
}
identity() {
  secret rental-identity thunderid-admin --from-literal=password="$(envval THUNDERID_ADMIN_PASSWORD)"
  python3 -I infra/thunderid/resources.py "$ENV_FILE" > "$TMP/50-nordvik.yaml"
  # The bootstrap runs on install only. When it changed, ThunderID is reinstalled: it holds nothing but what this file describes.
  local new have; new="$(sum < "$TMP/50-nordvik.yaml")"; have="$(K -n rental-identity get cm thunderid-nordvik-bootstrap -o jsonpath='{.metadata.annotations.nordvik/sum}' 2>/dev/null || true)"
  if [ "$new" != "$have" ] && K -n rental-identity get pvc thunderid-database-pvc >/dev/null 2>&1; then
    note "identity configuration changed: reinstalling Nordvik's ThunderID"
    helm --kube-context "$CTX" -n rental-identity uninstall thunderid --ignore-not-found --wait >/dev/null
    K -n rental-identity delete job thunderid-setup --ignore-not-found >/dev/null      # after an interrupted start it still holds the volumes
    K -n rental-identity delete pvc thunderid-certs-pvc thunderid-database-pvc thunderid-secrets-pvc --ignore-not-found --timeout=90s >/dev/null
  fi
  config rental-identity thunderid-nordvik-bootstrap --from-file=50-nordvik.yaml="$TMP/50-nordvik.yaml"
  helm --kube-context "$CTX" upgrade --install thunderid oci://ghcr.io/thunder-id/helm-charts/thunderid --version 1.1.2 -n rental-identity -f infra/thunderid/values.yaml --wait --timeout 6m >"$TMP/helm.log" 2>&1 || { tail -5 "$TMP/helm.log"; return 1; }
  K -n rental-identity annotate cm thunderid-nordvik-bootstrap "nordvik/sum=$new" --overwrite >/dev/null
  K apply -f infra/k8s/identity-route.yaml >/dev/null
  wait_for "ThunderID 1.1.2: 8 people, 4 agents (http://id.nordvik.localhost:8080)" 120 http_ok http://id.nordvik.localhost:8080/.well-known/openid-configuration
}
data() {
  K apply -f infra/k8s/data.yaml >/dev/null
  K -n rental-data rollout status deploy/postgres --timeout=240s >/dev/null; K -n rental-support rollout status deploy/mailpit --timeout=240s >/dev/null; ok "Postgres 16 and Mailpit (http://mail.nordvik.localhost:8080)"
}
psql_() { K -n rental-data exec -i deploy/postgres -- psql -U rental -d rental -v ON_ERROR_STOP=1 -qtA "$@"; }
job_over() { local s; s="$(K -n rental-data get job seed -o jsonpath='{.status.succeeded}{.status.conditions[?(@.type=="Failed")].status}')"; [[ "$s" == *1* || "$s" == *True* ]]; }
seed() { # when empty, or when the data is from an earlier day: its dates count from the seed day. --force always
  local day; day="$(psql_ -c "select value from rental.meta where key='seeded_on'" 2>/dev/null || true)"
  if [ "${1:-}" != --force ] && [ -n "$day" ]; then
    [ "$day" = "$(TZ=Europe/Stockholm date +%F)" ] && ok "example data is from today" || note "example data is from $day; its dates count from then. Fresh data: ./up.sh --reseed"
    return
  fi
  image seed services/postgres >/dev/null
  K -n rental-data delete job seed --ignore-not-found >/dev/null; render infra/k8s/seed-job.yaml | K apply -f - >/dev/null
  wait_for "" 120 job_over >/dev/null && [ "$(K -n rental-data get job seed -o jsonpath='{.status.succeeded}')" = 1 ] || { K -n rental-data logs job/seed --tail 20; return 1; }
  ok "example data: $(K -n rental-data logs job/seed | awk '/^(machine_unit|booking|customer_company|invoice) /{printf "%s %s  ", $2, $1}')"
}
gateway() {
  secret rental-gateway gateway-secrets --from-literal=admin="$(envval GATEWAY_ADMIN_PASSWORD)"
  # Own certificate and storage key, made once and kept in the cluster
  K -n rental-gateway get secret gateway-aes >/dev/null 2>&1 || { openssl rand 32 > "$TMP/aes"; K -n rental-gateway create secret generic gateway-aes --from-file=default-aesgcm256-v1.bin="$TMP/aes" >/dev/null; }
  K -n rental-gateway get secret gateway-tls >/dev/null 2>&1 || { openssl req -x509 -newkey rsa:2048 -nodes -days 825 -subj /CN=api.nordvik.localhost -keyout "$TMP/k" -out "$TMP/c" 2>/dev/null; K -n rental-gateway create secret tls gateway-tls --cert="$TMP/c" --key="$TMP/k" >/dev/null; }
  config rental-gateway gateway-config --from-file=config.toml=infra/gateway/config.toml
  render infra/k8s/gateway.yaml > "$TMP/gateway.yaml"; K apply -f "$TMP/gateway.yaml" >/dev/null
  local f; f="$(cat infra/gateway/config.toml "$TMP/gateway.yaml")$(envval GATEWAY_ADMIN_PASSWORD)"; roll rental-gateway gateway-controller "$f"; roll rental-gateway gateway-runtime "$f"
  apis
}
apis() { # through a short port-forward to the gateway's management API
  local port=19191 pf auth api name path code; auth="admin:$(envval GATEWAY_ADMIN_PASSWORD)"
  K -n rental-gateway port-forward svc/gateway-controller $port:9090 >/dev/null 2>&1 & pf=$!
  local url="http://127.0.0.1:$port/api/management/v1"
  for _ in $(seq 1 40); do curl -sf -m 3 -o /dev/null -K <(printf 'user = "%s"\n' "$auth") "$url/rest-apis" && break; sleep 0.5; done
  for api in "rest-api rest-apis rental-api" "mcp mcp-proxies rental-mcp"; do
    read -r name path api <<<"$api"; render "infra/gateway/$name.yaml" > "$TMP/$name.yaml"
    code="$(curl -s -m 20 -o "$TMP/out" -w '%{http_code}' -K <(printf 'user = "%s"\n' "$auth") -X PUT "$url/$path/$api" -H 'Content-Type: application/yaml' --data-binary @"$TMP/$name.yaml")"
    [ "$code" = 404 ] && code="$(curl -s -m 20 -o "$TMP/out" -w '%{http_code}' -K <(printf 'user = "%s"\n' "$auth") -X POST "$url/$path" -H 'Content-Type: application/yaml' --data-binary @"$TMP/$name.yaml")"
    [[ "$code" == 2* ]] || { kill $pf; echo "✗ gateway refused $name ($code): $(head -c 600 "$TMP/out")"; return 1; }
  done
  kill $pf 2>/dev/null || true; wait $pf 2>/dev/null || true; ok "API gateway: rental API and MCP proxy"
}
core() {
  local id; id="$(image rental-core services/rental-core | tail -1)"; [ -n "$id" ] || return 1
  render infra/k8s/rental-core.yaml > "$TMP/core.yaml"; K apply -f "$TMP/core.yaml" >/dev/null
  roll rental-core rental-core "$id$AGENT_URL$(envval AGENT_SHARED_KEY)$(envval POSTGRES_PASSWORD)$(cat .state/agent-keys.json 2>/dev/null || true)"; ok "rental-core: REST and MCP"
}
portal() { local id; id="$(image portal web/portal | tail -1)"; [ -n "$id" ] || return 1; K apply -f infra/k8s/portal.yaml >/dev/null; roll rental-portal portal "$id"; ok "portal http://portal.nordvik.localhost:8080"; }
build_core() { image rental-core services/rental-core >/dev/null; }
data_seed() { data; seed; }
# Runs functions side by side; fails if one of them fails.
together() { local f i=0 pids=() rc=0; for f in "$@"; do ( $f ) & pids+=($!); done; for f in "$@"; do wait "${pids[$i]}" || { echo "✗ step '$f' failed" >&2; rc=1; }; i=$((i + 1)); done; return $rc; }

base
[ $# -gt 0 ] || set -- all
for t in "$@"; do case "$t" in
  all) together identity data_seed gateway build_core; together core portal ;;
  reseed) seed --force ;;
  identity|data|seed|gateway|apis|core|portal|data_seed) $t ;;
  backend) together data_seed gateway build_core; core ;;
  status) for ns in $SPACES; do K -n "$ns" get pods --no-headers | sed "s/^/$ns  /"; done ;;
  *) sed -n 2,4p "$0"; exit 2 ;;
esac; done
