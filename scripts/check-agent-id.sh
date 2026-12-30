#!/usr/bin/env bash
# Proves that one agent ID runs all the way: ThunderID token -> exchanged token -> API gateway -> audit log -> Agent Manager.
#   scripts/check-agent-id.sh [agent-booking-assistant|agent-quote-upsell|agent-damage-triage|agent-logistics-planner]     none = all four
cd "$(dirname "$0")/.." && exec python3 tools/check_agent_id.py "$@"
