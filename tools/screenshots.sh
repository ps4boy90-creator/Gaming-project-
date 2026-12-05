#!/usr/bin/env bash
# Capture review screenshots. Usage: tools/screenshots.sh [set|all] [shot-name]
source "$(dirname "$0")/common.sh"
SET="${1:-all}"
ONLY="${2:-}"
LOG="$ROOT/build/logs/shots.log"
RES="${SHOT_RES:-960x540}"
EXTRA=()
[ -n "$ONLY" ] && EXTRA+=("--only=$ONLY")
run_godot "$LOG" --resolution "$RES" -- "--shots=$SET" "${EXTRA[@]}"
grep -E "^\[shots\]" "$LOG"
P="$(problems "$LOG")"
if [ -n "$P" ]; then echo "---- problems ----"; echo "$P"; exit 1; fi
