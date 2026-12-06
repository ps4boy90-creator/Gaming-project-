#!/usr/bin/env bash
# Performance profile. Usage: tools/perf.sh [render|cpu|all]
#   render  per-frame GPU workload at fixed camera positions, checked against budgets
#           (draw calls, primitives, shadow-casting lamps); needs the real renderer
#   cpu     a whole best-ending playthrough without a renderer: script + physics time per
#           frame, world build time, hitches
source "$(dirname "$0")/common.sh"
WHAT="${1:-all}"
FAIL=0
if [ "$WHAT" = "render" ] || [ "$WHAT" = "all" ]; then
  LOG="$ROOT/build/logs/perf_render.log"
  # a small window keeps software-rendered frames short (see tools/perf_runner.gd for why
  # that matters); the counts themselves do not depend on resolution
  run_godot "$LOG" --resolution "${PERF_RES:-320x180}" -- --perf
  CODE=$?
  grep -E "^\[perf\]" "$LOG"
  P="$(problems "$LOG")"
  if [ -n "$P" ]; then echo "---- problems ----"; echo "$P" | head -40; fi
  if [ $CODE -ne 0 ] || [ -n "$P" ] || ! grep -q "PERF_OK" "$LOG"; then
    echo "PERF render: FAIL (exit $CODE) — see $LOG"; FAIL=1
  else
    echo "PERF render: PASS"
  fi
fi
if [ "$WHAT" = "cpu" ] || [ "$WHAT" = "all" ]; then
  LOG="$ROOT/build/logs/perf_cpu.log"
  HEADLESS=1 run_godot "$LOG" --fixed-fps 60 -- --autoplay=best --frametimes
  CODE=$?
  grep -E "^\[frames\]" "$LOG"
  P="$(problems "$LOG")"
  if [ -n "$P" ]; then echo "---- problems ----"; echo "$P" | head -40; fi
  if [ $CODE -ne 0 ] || [ -n "$P" ] || ! grep -q "FRAMES_OK" "$LOG"; then
    echo "PERF cpu: FAIL (exit $CODE) — see $LOG"; FAIL=1
  else
    echo "PERF cpu: PASS"
  fi
fi
exit $FAIL
