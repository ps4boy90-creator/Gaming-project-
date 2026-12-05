#!/usr/bin/env bash
# Import all assets (creates .godot/). Run after adding or changing assets.
source "$(dirname "$0")/common.sh"
"$GODOT" --path "$ROOT" --headless --audio-driver Dummy --import >"$ROOT/build/logs/import.log" 2>&1
P="$(problems "$ROOT/build/logs/import.log")"
if [ -n "$P" ]; then echo "$P"; echo "IMPORT: problems found"; exit 1; fi
echo "IMPORT: ok"
