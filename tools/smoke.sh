#!/usr/bin/env bash
# Smoke test: load every scene; fail on any error or warning.
source "$(dirname "$0")/common.sh"
LOG="$ROOT/build/logs/smoke.log"
run_godot "$LOG" --resolution 640x360 -- --smoke
CODE=$?
P="$(problems "$LOG")"
grep -E "^\[smoke\]" "$LOG" | tail -n 40
if [ -n "$P" ]; then echo "---- problems ----"; echo "$P"; fi
if [ $CODE -ne 0 ] || [ -n "$P" ] || ! grep -q "SMOKE_OK" "$LOG"; then
  echo "SMOKE: FAIL (exit $CODE) — see $LOG"; exit 1
fi
echo "SMOKE: PASS"
