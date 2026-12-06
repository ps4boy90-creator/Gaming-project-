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

## M3 — exterior: terrain, barn, fields, sky, moon, fog (done)
- `scripts/world/terrain.gd` + `shaders/terrain.gdshader`: rolling ground as pure functions (height, surface blend, footstep surface), levelled pads under every building, gravel drive, dirt tracks, ploughed field rows, pond bowl and creek bed. The placeholder slab is gone.
- `scripts/world/barn.gd`: red barn you can walk through — three stalls with gates, aisle, workbench, hay bales, stairs to a railed loft, hay door, the roost corner (evidence of something living up there), 5 lights with switches, 2 hide spots, its own reverb zone.
- `scripts/world/farm.gd`: silo, chicken coop and run, machine shed with pickup and tractor, old well, clothesline with the wash on it, paddock, pond with jetty, creek, 390 m fenced lane with power poles, chained stock gate, county road, mailbox and road sign, perimeter fences, map borders.
- Vegetation: standing corn, stubble, grass, reeds and ~900 trees as wind-swayed card MultiMeshes with distance culling.
- `shaders/sky.gdshader` (stars, drifting cloud, a moon that follows the light, a dawn blend), `shaders/water.gdshader`, volumetric fog with low mist banks over the fields.
- CC0 models (family, dog, cow, chicken, pickup, tractor) and 38 CC0 recordings added and credited; `Sfx` picks recordings over procedural sounds by id.
- New test: `tools/autoplay.sh farm` — 130 checks: every named point is standable; house → barn → loft → paddock, shed, well, corn, pond and the whole lane are walked by a steering bot; gates and doors; hide spots; switches; surfaces; nine border probes; story hooks present and dormant.
- Verified: smoke PASS, systems 29/29, house 90/90, farm 130/130, 39 exterior screenshots reviewed in three passes.
- Fixed from review: fog was a bright cyan wall against a black sky → one fog/horizon colour, thinner volumetrics; corn field vanished in its own mist → mist thinned; barn interior was black with a glossy loft floor → lighter low-specular wood, stronger bulbs with bounce fills; grass tufts brighter than the ground → tints matched; toy-bright vehicles → darkened; corn cards cartoonish → redrawn with narrow blades; night away from the moon unreadable → moonlight and ambient raised, flashlight reach extended.
- Fixed from tests: disabled story interactables still blocked the interact ray (the chained gate could not be unlocked through the dormant "climb over" box) → disabled interactables now have no collision; you could walk off the jetty into deep water → jetty shortened, wading lip added.

## M4 — Mothman AI, tension director, hiding, full audio (done)
- `scripts/ai/waypoints.gd`: hand-authored walk graph (102 nodes: every room, stair, doorway, the ring round the house, barn, loft, shed, yard, lane) with door ids on edges, plus perches (silo, both barn ridges, rafters, house ridge, porch roof, well, corn edge, tree lines, every power pole, the two story windows).
- `scripts/ai/mothman_body.gd` + `shaders/eyeshine.gdshader`: the creature, built in code — hunched, faceless, near-black, folding wings, red eyeshine that reads at 100 m.
- `scripts/ai/mothman.gd`: ABSENT / LURK / INVESTIGATE / HUNT / RETREAT / SCRIPTED. Senses are limited to noise that reaches it, lit lamps and line of sight. Walks the graph, opens doors, forces locked ones, is stopped by barred ones, flies between perches, listens at hiding places, checks a hiding place it has reason to suspect. Story API: `place`, `scripted_walk`, `scripted_fly`, `lurk`, `investigate`, `hunt`, `retreat`, `vanish`.
- `scripts/ai/director.gd`: AMBIENT and SIEGE pacing with heat, guaranteed quiet gaps, `hold()` for set pieces, the default failure flow (cut to black, back to a safe point).
- `scripts/world/ambience.gd`: the farm's sound bed and its reactions — insects stop, cattle and hens panic, the TV snows up, lamps stutter. Occlusion and per-room reverb were already in `Sfx`.
- Player: the flashlight all but dies next to it; stamina now recovers while hiding; the body is inside the hiding place while hidden (it used to stay at the exit point).
- New test: `tools/autoplay.sh ai` — 118 checks: graph reachable, nodes on floors, no edge through a wall; lurk appears, flees, leaves when stared at; wing beats ≥ 4 s before landing; noise and light attract; doors opened, locked doors forced, barred doors hold; screech and ≥ 6 s before a catch; sprinting away works; a quiet hidden player is passed even when it listens at the door; breathing, being seen going in, or hiding out of breath does not work; corn hides a crouched player; the shotgun only calls it; quiet gaps ≥ 45 s; `hold()`; decoy light; failure flow.
- `tools/screenshots.sh moth`: 17 creature shots (daylight model check, ridge, silo, well, corn glint, rafters, hall, window, pole at dawn). Sandbox: `-- --moth=siege` or `--moth=ambient` lets it loose without the story.
- Verified: smoke PASS, systems 29/29, house 90/90, farm 130/130, ai 118/118, creature screenshots reviewed in three passes.
- Fixed from review: no eyes visible at the corn (it stood 3 m inside the rows) → perch moved to the first row; the eye glow leaked through walls → shadowed; fully lit by the flashlight at close range → beam dims near it.
- Fixed from tests: three graph edges cut through a wall, the hen run and a brick pier → rerouted; the hunt lead was 5.8 s → corrected for catch distance; a hidden player's body was left outside the hiding place; breath could never be recovered while hidden; a sound started during shutdown leaked → one-shots are refused while closing.
