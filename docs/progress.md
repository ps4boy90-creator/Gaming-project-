# Progress log

## M0 — project setup (done)
- Godot 4.7.2 stable installed; Forward+ verified rendering headless (Xvfb + Mesa llvmpipe Vulkan).
- Project skeleton, folder structure, `CLAUDE.md`, `docs/design.md`.
- Autoloads: `Settings` (config, input map, remapping backend), `Game` (state, flags, inventory, save, tool-mode dispatch).
- `tools/smoke.sh` loads every scene under the real renderer and fails on any error/warning line. `tools/import.sh` imports assets.
- Verified: smoke test passes (and fails when an error is injected).

## M1 — core systems in a gray-box room (done)
- `Player`: walk/sprint (stamina)/crouch, head bob, breathing sway, interaction ray with contextual prompts, flashlight (battery, beam cookie, flicker hook), radio static hook, shotgun, hiding with peek + hold-breath, gamepad + keyboard/mouse.
- Interactables: `Door`, `Drawer`, `Pickup`, `LightSwitch`, `HideSpot`, `PhysProp`, generic `Interactable`.
- Systems: `NoiseSys` (every action reports a noise radius), `Power` + `ElectricLight` (registry of lit sources, breaker/grid, flicker), `Sfx` (manifest-driven audio, occlusion, reverb zones), `Narration` (line DB + subtitles), `Hud` (VHS pass, prompts, subtitles, fades, cards, phone, watch, pause, settings).
- Settings menu: quality, fullscreen, v-sync, VHS toggle + intensity, brightness, FOV, sensitivity, invert Y, volumes, subtitles + size, reduce flashing, reduce shake, key remapping.
- `Build`/`Kit` world-building helpers (shared unit box + world-triplanar materials, walls with openings, stairs with collision ramps, windows).
- Tools: `tools/screenshots.sh`, `tools/autoplay.sh systems` (29 automated checks: movement speed, stamina, stairs, door, switch, breaker, pickup, drawer, hiding, breath noise, prop noise, gunshot tracking).
- Verified: smoke PASS, systems autoplay 29/29, screenshots reviewed (fixed: flashlight beam was a hard-edged disc → projector cookie; settings menu anchoring; audio playbacks leaking at exit → clean quit path).
- Note: the noise autoload is named `NoiseSys` because `Noise` is a built-in Godot class.
