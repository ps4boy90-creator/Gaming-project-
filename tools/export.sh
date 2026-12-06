#!/usr/bin/env bash
# Export release builds into build/export/. Usage: tools/export.sh [linux|windows|macos|all]
# Needs the export templates for this Godot version (see README).
source "$(dirname "$0")/common.sh"
WHAT="${1:-all}"
FAIL=0
one() {  # one <preset name> <output path>
  local preset="$1" out="$ROOT/$2" log="$ROOT/build/logs/export_$(basename "$(dirname "$2")").log"
  mkdir -p "$(dirname "$out")"
  rm -f "$out"
  "$GODOT" --headless --path "$ROOT" --export-release "$preset" "$out" >"$log" 2>&1
  local code=$?
  # "Failed" also matches harmless rcedit/notarisation notes; an export is good when the
  # file exists and the engine reported no error.
  local p; p="$(grep -nE "ERROR|SCRIPT ERROR|Parse Error|export_project.*failed" "$log" | grep -vE "$NOISE_FILTER" || true)"
  if [ $code -ne 0 ] || [ ! -s "$out" ] || [ -n "$p" ]; then
    echo "EXPORT $preset: FAIL (exit $code) — see $log"; [ -n "$p" ] && echo "$p" | head -20; FAIL=1
  else
    echo "EXPORT $preset: ok  $(du -sh "$(dirname "$out")" | cut -f1)  $2"
  fi
}
case "$WHAT" in
  linux)   one "Linux" build/export/linux/HarlanRoad.x86_64 ;;
  windows) one "Windows Desktop" build/export/windows/HarlanRoad.exe ;;
  macos)   one "macOS" build/export/macos/HarlanRoad.zip ;;
  all)     one "Linux" build/export/linux/HarlanRoad.x86_64
           one "Windows Desktop" build/export/windows/HarlanRoad.exe
           one "macOS" build/export/macos/HarlanRoad.zip ;;
  *) echo "usage: tools/export.sh [linux|windows|macos|all]"; exit 2 ;;
esac
exit $FAIL
