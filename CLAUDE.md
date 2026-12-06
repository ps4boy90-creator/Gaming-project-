# Harlan Road — project memory

First-person psychological horror, single sitting (25–35 min). A family on an isolated
West Virginia farm is hunted over one October night by the Mothman, treated as a folklore
omen rather than a generic monster. Framed as a true account narrated years later by the
survivor (Eli). Fear comes from atmosphere, sound and dread. Full plan: `docs/design.md`.

## Non-negotiables
- **Engine:** Godot 4.7.x stable, GDScript, 3D, Forward+. Never switch engines silently.
- **No editor GUI needed:** text `.tscn` scenes are thin wrappers; worlds are built in code.
- **Everything verifiable headless:** smoke test, screenshot review, autoplay harness (below).
- **Assets:** procedural or CC0 only. Every external asset is logged in `CREDITS.md`.
  Anything placeholder/unfinished is logged in `docs/placeholders.md`.
- **Content rules:** max two hard jump scares in the whole game (barn rafters, kitchen
  window). No gore, nothing graphic, harm is implied only, nothing is ever shown happening
  to a child. No real people, brands, or real place names below state level (the county,
  road and stations are fictional).
- **Originality:** the style is grounded found-footage/VHS realism. The owner's reference
  for general feel is the Fears to Fathom series, but nothing from it (assets, names,
  logos, UI art, layouts, story beats) may be copied. Everything here is original.
- **The Mothman never cheats:** every threat is telegraphed (audio, radio static, red
  glints) and the player always gets a fair window to hide. It is never fully lit or
  fully seen until the final reveal, which is brief and far away.
- **Readable darkness:** dark but never unplayable; brightness slider exists.
- Don't ask the owner questions a sensible default can answer; record the default in
  `docs/design.md` ("Decisions and defaults").

## Workflow
- Work in milestones M0–M6 (see `docs/design.md`). Each ends with: playable build,
  passing smoke test, screenshot review, a commit, and an entry in `docs/progress.md`.
- Develop on the branch this session was given; commit at the end of every milestone.
- Do not put model identifiers in commits, code comments or docs.

## Commands
```bash
tools/import.sh            # import assets (needed after adding/changing assets)
tools/smoke.sh             # load every scene, fail on any error/warning
tools/screenshots.sh [set] # capture fixed camera positions into build/screenshots/
                           # (sets: tools/shots.gd; story_<scene> sets load one checkpoint each)
tools/autoplay.sh [mode]   # systems | house | farm | ai | best | partial | worst | beats | all
tools/perf.sh [render|cpu] # render workload at 15 fixed views vs budgets; CPU frame times over a
                           # whole playthrough (render runs at 320x180 on purpose: see design.md §7)
tools/export.sh [target]   # linux | windows | macos | all, into build/export/ (needs export templates)
python3 tools/gen_audio.py     # regenerate procedural audio
python3 tools/gen_textures.py  # regenerate procedural textures (drawings, calendar, corn…)
python3 tools/gen_narration.py # regenerate narration/script.md + silent placeholder audio
```
Headless rendering here = Xvfb + Mesa llvmpipe Vulkan (slow, but real Forward+). Autoplay
runs without a renderer and is fast (a whole night in under a minute); run the suites one
or two at a time, not all in parallel. `godot --path . -- --beat=<id>` starts at a beat.

## Layout
```
project.godot
export_presets.cfg Linux, Windows Desktop, macOS (JSON is included by filter: the game reads it raw)
scenes/            thin .tscn wrappers (main, title, world, test_room)
scripts/autoload/  Settings, Game, NoiseSys, Sfx, Narration, Power, Hud
scripts/player/    controller, flashlight, inventory, hiding
scripts/interact/  Interactable base + door, drawer, switch, pickup, hide spot, props
scripts/world/     Build helpers, terrain, house/farm/barn builders, props
scripts/ai/        Mothman, tension director, waypoint graph, family + animals
scripts/story/     Story beats, checkpoints, endings
scripts/ui/        HUD, phone, watch, menus, title
shaders/           vhs post-process, sky, water, eyeshine, tv static
assets/            textures (CC0 PBR + generated), audio (procedural), audio_ext (CC0
                   recordings that override procedural ids), models (CC0 .glb)
narration/         lines.json (source of truth), script.md, audio/<LINE_ID>.wav
tools/             smoke test, screenshots, autoplay, perf, export, generators
docs/              design.md, progress.md, placeholders.md
```

## Conventions
- World units are metres. +X east, +Z south, house front door faces south (+Z).
- Player eye height 1.6 m. Real-world scale everywhere (doors 0.9 × 2.03 m, counters 0.9 m).
- Static geometry: one shared unit `BoxMesh` scaled per instance + world-triplanar
  materials (auto-instanced, no UV work). See `scripts/world/build.gd`.
- Asset access goes through interfaces so placeholders can be swapped without code edits:
  `Sfx` (sound id → file via `assets/audio/manifest.json`), `Build.mat()` (texture set
  name → folder), `FamilyMember` (NPC body), `Narration` (line id → text + audio file).
- Electric lights register with `Power`; noise goes through `NoiseSys.emit()`. The Mothman
  reads only those two systems plus line of sight — no hidden knowledge of the player.
- The Mothman moves along the named graph in `scripts/ai/waypoints.gd`. New rooms, doors or
  furniture that block a path need the graph updated; `tools/autoplay.sh ai` checks every
  edge against the world. Sandbox: `godot --path . -- --moth=siege` (or `ambient`).
- Story state is data: each beat has a world-state stamp (`Story.STATE`) so any checkpoint
  can be loaded cold (used by checkpoints and by the autoplay harness). A beat is a
  coroutine `_b_<id>(cold)`; inside the story every wait goes through Story's own helpers
  (`wait`, `until`, `say`, `hold_for`, all driven by its `tick` signal), never a scene-tree
  timer, so a checkpoint reload cannot leave a coroutine running.
- The ending rule is the pure function `Story.decide_ending(flags)`. Change it and the
  table in `tools/autoplay_story.gd` and the one in `docs/design.md` change with it.
- A checkpoint reload frees and rebuilds the world scene, so: never connect a lambda to an
  autoload's signal from a scene node (connect a method); nodes that set surface override
  materials on imported models clear them in `_exit_tree` (`Build.drop_overrides`).
- Text lives in `narration/lines.json` only. After editing it run
  `python3 tools/gen_narration.py` (rewrites `narration/script.md`, adds placeholders).
- Smoke test must stay at zero errors and zero warnings.
