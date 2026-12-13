# Spring Heeled Jack

A first-person investigation horror set in London, late February to mid-March 1838.
Low-poly, low-res, fog, no HUD. Built in Godot 4 with GDScript.

The design is in `docs/Spring Heeled Jack Claude Code Prompt.md` (build instructions
first, then the story bible). The story bible is the single source of truth.

## Run it

1. Install [Godot 4.5](https://godotengine.org/download) or newer (standard build, not .NET).
2. Open Godot, choose **Import**, and pick `project.godot` in this folder. Press **F5**.

Or from a terminal in this folder:

```
godot --path .
```

The project uses the Compatibility renderer, so it runs on old and integrated graphics.

## Controls

| Action | Keys | Gamepad |
| --- | --- | --- |
| Move | W A S D | Left stick |
| Look | Mouse | Right stick |
| Sprint | Shift | Click left stick |
| Crouch (toggle) | Ctrl or C | B |
| Lean | Q and E | Shoulder buttons |
| Interact, advance text | F or left click | A |
| Lantern: snuff or light | L or right click | Y |
| Hold breath | Space | X |
| Free the mouse | Esc | |

There is no HUD. Stamina is heard as breathing. Held breath closes the edges of
the picture in. The only words on screen are a label when Vale looks straight at
something he can use, and the text boxes of a conversation.

## Build status

The game is built in seven steps, in the order the build instructions give.

- [x] **1. Project skeleton, player controller, render pipeline, lantern and fog**
- [ ] 2. Night 1 (Bearbinder Lane) as a complete vertical slice
- [ ] 3. Interviews, witness board, Theories page, link board, scare director
- [ ] 4. Nights 2 and 3
- [ ] 5. Nights 4 and 5
- [ ] 6. Nights 6, 7 and 8, the flags, all three endings
- [ ] 7. Polish: audio mix, checkpoints, pause menu, settings, export build

Step 1 boots to the title card, then "NIGHT ONE: Bearbinder Lane", then the lane at
Old Ford: the garden wall and gate, Mrs. Dobbs's yard, the wall walk and the rain
barrel. Hobb stands at the gate and speaks his first lines. Clues, the notebook and
the rain-barrel scare arrive in step 2.

## How it is put together

```
project.godot
data/story.json         every line of text: cards, labels, talks, notebook lines
scenes/main.tscn        the one scene; everything else is built in code
shaders/
  retro_surface.gdshader  vertex wobble, nearest textures, banded light
  unlit.gdshader          flames, lit glass, silhouettes
  post.gdshader           dither, grain, tape wobble, vignette
scripts/
  main.gd               render pipeline, level loading, text
  game.gd               input map, flags (Truth, Mercy, cane, threads), save file
  story.gd              loads story.json
  assets.gd             named textures, sounds, fonts and materials
  player.gd             Vale: walk, sprint, crouch, lean, interact, hold breath
  lantern.gd            oil, shrinking light, snuff and strike, spirit blue
  kit.gd                modular building pieces
  figure.gd             low-poly people
  level.gd              base class for a place: fog, ambient light, spawn
  levels/old_ford.gd    Night 1
  ui/title_card.gd      white serif on black
  ui/text_box.gd        one line of dialogue at a time
  dev_harness.gd        scripted test runs and screenshots (development only)
```

**Render pipeline.** The world draws into a 480x270 SubViewport at a 70 degree field
of view. That image is stretched over the window with nearest-neighbour filtering and
one full-screen shader. Fog is the draw distance: the camera's far plane sits just
past the end of the fog.

**Text.** Nothing is voiced and no line of text lives in code. `data/story.json` holds
every card, label, talk and notebook line, each with a speaker, a night and a trigger.

**Flags.** `Game.flags` holds the cross-night threads. `Game.truth()`, `Game.mercy()`
and `Game.has_cane()` are the three that choose the ending and its details.

## Swapping assets

All art and sound is placeholder, generated in code. Nothing is downloaded. Every
asset is asked for by name, and a file with that name replaces the placeholder:

| Kind | Drop a file here | Example |
| --- | --- | --- |
| Texture | `assets/textures/<name>.png` | `brick_soot.png`, `mud.png`, `linen.png` |
| Sound | `assets/audio/<name>.ogg` or `.wav` | `wind.ogg`, `step_gravel_0.wav`, `match.wav` |
| Font | `assets/fonts/serif.ttf` | any serif face |

The names in use are the `match` cases in `scripts/assets.gd` (`_paint` for textures,
`_synth` for sounds). Character looks are rows in `CAST` in `scripts/figure.gd`.
Without `assets/fonts/serif.ttf` the game uses the system's serif font.

## Checking a build

Run headless and look for errors:

```
godot --headless --path . --quit-after 1500
```

Run a scripted plan and save screenshots (needs a display; `xvfb-run` works):

```
SHJ_SKIP_CARDS=1 SHJ_PLAN=/path/to/plan.json godot --path . --rendering-driver opengl3
```

A plan is a JSON file: `{"out": "/folder/for/shots", "steps": [...]}`. Steps are
handled in this order within one step: `wait`, `tp`, `yaw`, `pitch`, `press` (with
`time`), `hold`, `release`, `say`, `advance`, `set`, `print`, `shot`, `quit`.
