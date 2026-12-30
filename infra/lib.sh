# Shared settings and helpers. Sourced by up.sh, down.sh and the scripts in infra/.
ENV_FILE="$ROOT/.env"
envval() { grep -E "^$1=" "$ENV_FILE" 2>/dev/null | head -1 | cut -d= -f2- || true; }
setenv() { python3 -I - "$ENV_FILE" "$1" "$2" <<'PY'
import os, sys
p, k, v = sys.argv[1:]
lines = open(p).read().splitlines()
if any(l.startswith(k + "=") for l in lines): lines = [f"{k}={v}" if l.startswith(k + "=") else l for l in lines]
else: lines.append(f"{k}={v}")
open(p, "w").write("\n".join(lines) + "\n"); os.chmod(p, 0o600)
PY
}
PROFILE="$(envval COLIMA_PROFILE)"; PROFILE="${PROFILE:-agent-manager}"
CLUSTER="$(envval K3D_CLUSTER)"; CLUSTER="${CLUSTER:-amp-local}"
CTX="k3d-$CLUSTER"
SPACES="rental-identity rental-data rental-core rental-gateway rental-portal rental-support"
[ "$PROFILE" = default ] && DOCKER_CONTEXT=colima || DOCKER_CONTEXT="colima-$PROFILE"; export DOCKER_CONTEXT CTX
K() { kubectl --context "$CTX" "$@"; }
# Fills {{NAME}} from .env (and from the environment for the rest). Stops when a name has no value.
render() { python3 -I - "$1" "$ENV_FILE" <<'PY'
import os, re, sys
env = {**os.environ, **dict(l.strip().split("=", 1) for l in open(sys.argv[2]) if "=" in l and not l.startswith("#"))}
t = open(sys.argv[1]).read(); missing = sorted({k for k in re.findall(r"\{\{([A-Z_]+)\}\}", t) if not env.get(k)})
if missing: sys.exit(f"{sys.argv[1]}: no value in .env for {', '.join(missing)}")
sys.stdout.write(re.sub(r"\{\{([A-Z_]+)\}\}", lambda m: env[m.group(1)], t))
PY
}
# Lists are read to the end before they are searched: "list | grep -q" fails now and then under pipefail.
vm_exists() { local l; l="$(colima list 2>/dev/null || true)"; grep -q "^$PROFILE " <<<"$l"; }
vm_running() { local l; l="$(colima list 2>/dev/null || true)"; grep -q "^$PROFILE .*Running" <<<"$l"; }
cluster_exists() { local l; l="$(k3d cluster list 2>/dev/null || true)"; grep -q "^$CLUSTER " <<<"$l"; }
cluster_answers() { vm_running && K --request-timeout=8s get ns >/dev/null 2>&1; }
ok() { printf '\033[32m✓\033[0m %s\n' "$*"; }
note() { printf '\033[33m!\033[0m %s\n' "$*"; }
step() { printf '\n\033[1m▶ %s\033[0m\n' "$*"; }
die() { printf '\033[31m✗ %s\033[0m\n' "$*" >&2; exit 1; }
wait_for() { local what="$1" secs="$2" end; shift 2; end=$((SECONDS + secs)); while [ $SECONDS -lt $end ]; do "$@" >/dev/null 2>&1 && { ok "$what"; return 0; }; sleep 2; done; echo "✗ $what: not ready after ${secs}s"; return 1; }
http_ok() { curl -sf -o /dev/null -m 5 "$1"; }
