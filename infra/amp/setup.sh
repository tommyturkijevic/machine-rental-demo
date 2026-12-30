#!/usr/bin/env bash
# Agent Manager configuration for the Nordvik demo; see setup.py for the parts.
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; source "$ROOT/infra/lib.sh"; export CTX ENV_FILE
exec python3 -I "$ROOT/infra/amp/setup.py" "$@"
