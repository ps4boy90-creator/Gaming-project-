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
| Notebook: open or shut | Tab | Back |
| Notebook: turn the page | A and D | Left stick |
| Put away the rule or the thing in hand | Esc or C | Start or B |
| Free the mouse | Esc | |

There is no HUD. Stamina is heard as breathing. Held breath closes the edges of
the picture in. The only words on screen are a label when Vale looks straight at
something he can use, the text boxes of a conversation, and a small grey line for
what the town is saying. Each key is named once, in grey, the first time it is needed.

The notebook is read by the light there is. With the lantern out, in the dark, the
pages cannot be read.

## Build status

The game is built in seven steps, in the order the build instructions give.

- [x] **1. Project skeleton, player controller, render pipeline, lantern and fog**
- [x] **2. Night 1 (Bearbinder Lane) as a complete vertical slice**
- [ ] 3. Interviews, witness board, Theories page, link board, scare director
- [ ] 4. Nights 2 and 3
- [ ] 5. Nights 4 and 5
- [ ] 6. Nights 6, 7 and 8, the flags, all three endings
- [ ] 7. Polish: audio mix, checkpoints, pause menu, settings, export build

Night 1 plays from start to finish:

1. **Lambeth Street station.** Hobb's desk: the station sheet, the desk book, and
   the Peckham letter pinned behind the sheet. The street door leads to the cab.
2. **The cab ride** to Old Ford, with Hobb opposite.
3. **The gate at Old Ford.** Five finds within a metre of ground: the gouges
   (measured with the pocket rule), the oilcloth on the latch, the steel coil
   (turned over in the hand to find the stamp), the two sets of prints (crouch,
   with a light), and the scorch ring on the iron.
4. **The witnesses.** Hobb at the gate, Maud Pepper on the kitchen step, Mrs. Dobbs
   in her yard across the lane.
5. **The wall walk.** Hobb sends Vale round the outside of the wall. The rain
   barrel, and whatever lands behind the wall.
6. **The flowerbed**, Hobb again, and the cab home.

The game saves at the station, on arrival at Old Ford, after the barrel and at the
cab. With a save on disk the title offers **Continue** or **Begin again**. After the
cab the build stops on a card: the hub at the Gilded Lantern is step 3.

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
  main.gd               render pipeline, level loading, text, interviews, captions
  game.gd               input map, flags, finds, coat, notes, save file
  story.gd              loads story.json
  assets.gd             named textures, sounds, fonts and materials
  player.gd             Vale: walk, sprint, crouch, lean, interact, hold breath, sit
  lantern.gd            oil, shrinking light, snuff and strike, spirit blue
  kit.gd                modular building pieces
  figure.gd             low-poly people, standing or seated
  level.gd              base class for a place: fog, spawn, finds, touch and zones
  interactable.gd       a thing Vale can look at and use
  inspect.gd            hands-on looking: the pocket rule, turning a thing over
  levels/station.gd     Night 1: the station front room
  levels/cab_ride.gd    Night 1: the cab to Old Ford
  levels/old_ford.gd    Night 1: the lane, the gate, the yard, the wall walk
  ui/title_card.gd      white serif on black
  ui/text_box.gd        one line of dialogue at a time
  ui/topic_menu.gd      the list of things Vale can ask
  ui/reader.gd          a paper held up to read
  ui/notebook.gd        the notebook: case page, coat, notes, copies, what was said
  dev_harness.gd        scripted test runs and screenshots (development only)
```

**Render pipeline.** The world draws into a 480x270 SubViewport at a 70 degree field
of view. That image is stretched over the window with nearest-neighbour filtering and
one full-screen shader. Fog is the draw distance: the camera's far plane sits just
past the end of the fog.

**Text.** Nothing is voiced and no line of text lives in code. `data/story.json` holds
every card, label, talk, find, paper and notebook line, each with a speaker or source,
a night and a trigger. Anything said can be read again in the notebook.

**Finds.** A find is a row under `finds` in `story.json` (name, where, tier, sketch,
notebook lines, whether it goes in the coat). A level calls `find("id")` when Vale
has done the looking. The notebook's case page draws a sketch for each find and
leaves a dashed blank for each Key or Careful find still missing. Hidden finds get
no blank.

**The lantern and the oil.** The flask does not burn indoors or in the cab. If it
runs dry, striking gives a match's worth of weak light for a few seconds, so a find
is never out of reach.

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
`time`), `hold`, `release`, `say`, `advance`, `interact`, `find`, `flag`, `call`,
`choose`, `notebook`, `turn`, `close`, `read_on`, `set`, `print`, `shot`, `quit`.
Add `"early": true` beside `"out"` to start the steps before a level has loaded.

| Variable | What it does |
| --- | --- |
| `SHJ_PLAN=/path/plan.json` | run a plan |
| `SHJ_SKIP_CARDS=1` | skip the title cards and the Continue menu |
| `SHJ_LEVEL=old_ford` | start a new game in one place: `station`, `cab_ride`, `old_ford` |
| `SHJ_CONTINUE=1` | with `SHJ_SKIP_CARDS`, load the save file |
