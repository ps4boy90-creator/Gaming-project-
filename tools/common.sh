#!/usr/bin/env bash
# Shared helpers for the tool scripts. Source this file.
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"
mkdir -p "$ROOT/build/logs" "$ROOT/build/screenshots"
[ -f "$ROOT/build/.gdignore" ] || : > "$ROOT/build/.gdignore"

# Lines that are environment noise, not project problems.
# (The Jolt job-pool line is an engine-internal transient seen only when this machine is
# CPU-starved; the engine waits and carries on.)
NOISE_FILTER='ALSA lib|audio_driver_alsa|All audio drivers failed|audio_server.cpp|XDG_RUNTIME_DIR|libdecor|dbus|Jolt Physics job system exceeded|^$'

# run_godot <logfile> [godot args...]  — real renderer under Xvfb when possible.
run_godot() {
  local log="$1"; shift
  if [ "${HEADLESS:-0}" = "1" ] || ! command -v xvfb-run >/dev/null 2>&1; then
    "$GODOT" --path "$ROOT" --headless --audio-driver Dummy "$@" >"$log" 2>&1
  else
    xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --path "$ROOT" --audio-driver Dummy \
      --rendering-driver vulkan "$@" >"$log" 2>&1
  fi
}

# problems <logfile> — print error/warning lines (after the noise filter).
problems() {
  grep -nE "ERROR|WARNING|SCRIPT ERROR|Parse Error|Shader compilation|Failed|Invalid call|null instance" "$1" \
    | grep -vE "$NOISE_FILTER" || true
}
