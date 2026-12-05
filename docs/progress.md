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

## M2 — farmhouse interior, lit, with the VHS pass (done)
- `scripts/world/house.gd`: the whole farmhouse in code — stone cellar, ground floor (kitchen, hall, living room, mudroom), upper floor (parents' room, bathroom, kids' room, box room), attic, gable roof, chimney, front porch, back stoop and the cellar bulkhead with steps up to the yard. 18 windows, 12 doors, three staircases, real-world dimensions.
- `scripts/world/props.gd`: furniture and clutter library (table, chairs, counters, fridge, stove, couch, CRT TV with static shader, beds you can hide under, wardrobe, tub, shelves of jars, workbench, breaker panel, wall phone, radio, coats, boots, place settings, drawings, mail, photos, rugs, curtains, toys).
- Lighting: 15 switchable practical lights (ceiling fixtures, lamps, TV glow, porch light, cellar and attic bulbs, nightlight), all registered with `Power`; room lights are shadowed and have wall switches. Warm tungsten inside against cold moonlight outside.
- 10 hide spots (under-stair closet, three beds, wardrobe, bathtub, behind the couch, behind the furnace, behind boxes in the box room and attic).
- Story hooks already placed: dinner seat, landline, kitchen radio, flashlight in the junk drawer, batteries, shotgun over the mantel, breaker panel, barricade dresser, feed bin, bulkhead door (barred).
- Textures: 28 CC0 PBR sets from ambientCG (`tools/fetch_textures.py`, logged in `CREDITS.md`) + original generated images (`tools/gen_textures.py`). Audio: 124 procedural sounds (`tools/gen_audio.py`).
- `scenes/world.tscn` + `scripts/world/world.gd` (environment, moon, placeholder ground, TV wiring, debug setups).
- New test: `tools/autoplay.sh house` — 90 checks: every named point is standable, all three staircases and the bulkhead steps can be walked, every door opens and closes, every hide spot lets you in and puts you back on clear floor, switch / drawer / flashlight / grid / breaker behave.
- Verified: smoke PASS, systems 29/29, house 90/90, 28 screenshots reviewed.
- Fixed from review: ceilings were near-black and speckled (light too close to the ceiling, heavy normal map) → fixture lowered, flat ceiling paint, soft bounce lights; kitchen floor checks were 60 cm → 28 cm; appliances looked rusty → enamel; attic stairs had no headroom and no room to step on → moved and the opening lengthened; an inward-swinging front door pushed the player into the corner behind it → doors now swing away from the user; hide-spot exits inside a closet door's swing → moved; bulkhead steps started at the door → landing added; blackout was unreadable → moonlight and ambient raised.
