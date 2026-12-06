# Harlan Road

A first-person psychological horror game for one sitting (about half an hour).

Late October, Calder County, West Virginia. The Harlans' farm is four hundred metres up a
gravel lane from the county road. Eli, nineteen, is home from his first semester to help
bring the corn in. Years later he tells what happened that night, once.

Something has been roosting in the barn. It comes to electric light, and to noise.

- Grounded found-footage look: a lived-in farmhouse, practical lamps, a camcorder picture.
- Fear from sound, darkness and waiting. No combat that works, no gore, two jump scares.
- Three endings, decided by what you did: whether you found your father's keys, kept the
  house dark, kept quiet, and stayed with your family on the road.

Built with **Godot 4.7** (GDScript, Forward+). The world is built in code; there is no
editor-authored level to open, and everything can be checked from a terminal.

## Running it

1. Install [Godot 4.7.2 stable](https://godotengine.org/download) (the standard build, not
   .NET). A GPU with Vulkan support is needed (Forward+ renderer).
2. From this folder:
   ```bash
   godot --path . --import     # first time only: imports textures, audio, models
   godot --path .              # play
   ```
   Or open `project.godot` in the editor and press F5.

Headphones are recommended. The game autosaves at every story beat; **Continue** on the
title screen resumes from the last one.

## Controls

| | Keyboard / mouse | Gamepad |
|---|---|---|
| Move / look | W A S D / mouse | left stick / right stick |
| Sprint (stamina) | Shift | click left stick |
| Crouch | Ctrl | B |
| Interact | E | A |
| Flashlight | F | Y |
| Radio on / off | R | X |
| Phone (messages, current objective) | Tab | Back |
| Wristwatch | T (hold) | D-pad up |
| Hold breath (while hidden) | Space | LB |
| Shotgun out / away, fire | 1, left mouse | D-pad right, RT |
| Pause, settings | Esc | Start |

Every key can be rebound in **Settings**, which also has: graphics quality, fullscreen,
V-Sync, VHS effect on/off and intensity, brightness, field of view, mouse sensitivity,
invert Y, four volume sliders, subtitles and subtitle size, **reduce flashing** and
**reduce screen shake**.

## How the night works (no spoilers)

- There is no health bar and no HUD. Your phone holds the current objective; your radio
  hisses when it is close; your flashlight falters when it is very close.
- It is drawn to electric light and to noise. Darkness is safer, and you cannot see in it.
- It never appears from nowhere: you will hear it, or see its eyes, before it can reach
  you, and there is always time to get out of sight. Hide, keep still, hold your breath.
- If it takes you, the screen cuts to black and the night resumes from the last beat.

## Exporting builds

`export_presets.cfg` has three presets: **Linux**, **Windows Desktop** and **macOS**.

1. Install the export templates for the same Godot version (editor: *Editor → Manage
   Export Templates → Download and Install*; or unpack the official
   `Godot_v4.7.2-stable_export_templates.tpz` into
   `~/.local/share/godot/export_templates/4.7.2.stable/` on Linux,
   `%APPDATA%\Godot\export_templates\4.7.2.stable\` on Windows,
   `~/Library/Application Support/Godot/export_templates/4.7.2.stable/` on macOS).
2. Export from the editor (*Project → Export…*) or from a terminal:
   ```bash
   tools/export.sh             # all three, into build/export/
   tools/export.sh linux       # or: windows | macos
   ```
   which is the same as
   ```bash
   godot --headless --path . --export-release "Linux" build/export/linux/HarlanRoad.x86_64
   godot --headless --path . --export-release "Windows Desktop" build/export/windows/HarlanRoad.exe
   godot --headless --path . --export-release "macOS" build/export/macos/HarlanRoad.zip
   ```
3. Ship the executable together with the `.pck` next to it (Linux, Windows) or the `.zip`
   containing `Harlan Road.app` (macOS).

Notes:
- The exported game leaves out `tools/`, `docs/` and the generator scripts.
- Windows: the executable keeps Godot's icon and version info unless you install
  [rcedit](https://github.com/electron/rcedit), point the editor at it and turn on
  *Modify Resources* in the preset. The build is not code-signed.
- macOS: the app is a universal binary with an ad-hoc signature. On another Mac it will be
  quarantined until it is opened with right-click → Open, or signed and notarised with
  your own Apple Developer ID (set in the preset's *Codesign* and *Notarization* fields).

## Checking it without playing it

Everything below runs from a terminal; on a machine without a display it uses Xvfb and a
software Vulkan driver (slow, but the real renderer).

```bash
tools/smoke.sh              # load every scene; fails on any error or warning
tools/autoplay.sh all       # play the whole night to each of the three endings, then load
                            # every checkpoint cold and test failure/reload
tools/autoplay.sh ai        # the creature keeps its promises (118 checks); also: systems, house, farm
tools/screenshots.sh house  # fixed camera positions into build/screenshots/ (sets in tools/shots.gd)
tools/perf.sh               # per-frame render workload vs budgets + CPU frame times over a playthrough
```

Debug helpers (debug builds only): `F3` shows the AI state, noise and the tracked choices;
`godot --path . -- --beat=a3_dark` starts at any story beat (ids in `docs/design.md`);
`-- --moth=siege` or `-- --moth=ambient` lets the creature loose without the story.

## Where things are

```
scenes/            thin scene files; the world is assembled by scripts
scripts/autoload/  settings, game state + save, noise, sound, narration, power, HUD
scripts/player/    first-person controller, flashlight, hiding
scripts/interact/  doors, drawers, switches, pickups, hiding places
scripts/world/     house, barn, farm, terrain and prop builders
scripts/ai/        the Mothman, the tension director, its waypoint graph, the family
scripts/story/     the night: 21 beats, checkpoints, endings
shaders/           VHS post-process, sky, water, eyeshine, TV static
assets/            CC0 textures, models and recordings; generated textures and audio
narration/         lines.json (every word in the game), script.md, audio/<LINE_ID>.wav
tools/             tests, screenshot and profiling harnesses, asset generators
docs/              design.md, progress.md, placeholders.md
```

## Finishing it

The game is complete and playable start to finish, with stand-ins where a production
would have bespoke assets. `docs/placeholders.md` lists every one and how to swap it
without touching game code. The big ones:

- **Voices.** Narration and dialogue are subtitles over silent placeholder files. Record
  each line in `narration/script.md` to `narration/audio/<LINE_ID>.wav` and the game plays
  it and times the subtitle to it.
- **People.** The family are stylised CC0 characters, kept in low light.
- **Sound.** Most effects are synthesised; 38 CC0 recordings override them and have not
  been auditioned by ear.

## Content

Horror; sustained threat; a family, including a child, in danger. No gore, nothing
graphic; all harm is implied and none of it is shown. Two sudden loud scares. Flashing
and screen shake can be reduced in Settings.

## Credits and licences

All third-party assets are CC0 and listed with their sources in `CREDITS.md`. Everything
else — code, the story and its text, generated textures and audio — was made for this
project. The Mothman is West Virginia folklore; the county, the road, the family and the
events are invented.
