#!/usr/bin/env bash
# Recorded walkthrough of the Nordvik demo, about 12 minutes. One command:
#   demorun/run.sh
# Options (environment): DEMO_SPEED=1.25 (higher is slower) · DEMO_START_HOLD=15 still seconds on the title card · DEMO_HOLD=5 still seconds at the end ·
#   DEMO_WIDTH=1920 (window width) · DEMO_RESET=0 (keep the data) · DEMO_PARTS=5,8 (only these parts) · DEMO_HEADLESS=1 and DEMO_SHOTS=<folder> (rehearsal)
set -euo pipefail
cd "$(dirname "$0")"; ROOT="$(cd .. && pwd)"; source "$ROOT/infra/lib.sh"
[ -d node_modules/playwright-core ] || npm install --silent --no-audit --no-fund --fetch-timeout=20000
if ! python3 "$ROOT/tools/ready.py"; then echo "… starting and repairing the demo (some minutes)"; "$ROOT/up.sh"; fi
[ "${DEMO_RESET:-1}" = 0 ] || "$ROOT/infra/k8s/deploy.sh" reseed      # every recording starts from fresh example data
[ "${DEMO_HEADLESS:-0}" = 1 ] || { echo "▶ Chrome opens and signs in to Agent Manager first. Start your screen recording when the title card appears (it stands still for ${DEMO_START_HOLD:-15} s)."; echo "  Keep the window in front and do not click in it. Ctrl+C stops the demo."; }
exec caffeinate -dis node demo.mjs
