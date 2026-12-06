#!/usr/bin/env bash
# Scripted critical-path run. Usage: tools/autoplay.sh [systems|house|farm|ai|best|partial|worst|beats|all]
# best/partial/worst play the whole night to that ending; beats loads every checkpoint cold
# and checks the ending rule, failure/reload and the lane-loss variants; all = those four.
source "$(dirname "$0")/common.sh"
MODE="${1:-all}"
LOG="$ROOT/build/logs/autoplay_$MODE.log"
HEADLESS="${HEADLESS:-1}" run_godot "$LOG" --fixed-fps 60 -- "--autoplay=$MODE"
CODE=$?
grep -E "^\[autoplay\]" "$LOG" | grep -vE "  ok:" | tail -n 60
echo "passed checks: $(grep -c '  ok:' "$LOG")"
P="$(problems "$LOG")"
if [ -n "$P" ]; then echo "---- problems ----"; echo "$P" | head -40; fi
if [ $CODE -ne 0 ] || [ -n "$P" ] || ! grep -q "AUTOPLAY_OK" "$LOG"; then
  echo "AUTOPLAY: FAIL (exit $CODE) — see $LOG"; exit 1
fi
echo "AUTOPLAY: PASS ($MODE)"
