# Harlan Road — design document

Working title: **Harlan Road**. Single-sitting first-person psychological horror,
25–35 minutes. Godot 4.7 (stable), GDScript, Forward+.

## 1. Pillars
1. **Dread over shock.** Silence, routine, and small wrong details. Two hard jump scares
   in the whole game, both earned by long build-ups.
2. **An omen, not a monster.** The Mothman watches. It is drawn to electric light and to
   noise. It is never fully lit, never fully seen until one brief, distant final reveal.
3. **A true account.** Everything is mundane, lived-in, real-world scale. The survivor
   narrates years later; the narrator's tone depends on who made it out.
4. **It never cheats.** The creature only knows what the noise and light systems tell it
   plus line of sight. Every approach is telegraphed. The player always gets a window.

## 2. Style
Grounded found-footage realism through a camcorder/VHS lens. The owner's reference for
overall feel is the Fears to Fathom series; this project takes only the broad genre
conventions (VHS post-process, mundane settings, diegetic UI). All assets, names, UI,
layouts and story beats are original.

**Visual**
- Eye height 1.6 m, subtle head bob and breathing sway, no HUD clutter.
- CC0 photographic PBR textures (ambientCG / Poly Haven), believable clutter, wear.
- VHS stack (toggle + intensity slider): 75 % render scale upscaled, edge chromatic
  aberration, faint interlacing, tape noise + tracking glitches that spike with tension,
  bloom (Environment glow), grain, vignette, desaturation, crushed blacks.
- Warm tungsten interiors (≈2700 K) against cold blue-green night exteriors.
- Practical light only: porch light, kitchen lamp, TV glow, flashlight, moonlight.
  Volumetric fog over the fields. Flicker is storytelling.
- Brightness/gamma slider; a low ambient floor keeps silhouettes readable.

**Mothman presentation ladder** (each rung is used before the next):
red eyeshine at the corn edge → silhouette across the moon → shape in the barn rafters →
wingspan shadow crossing a window → sounds inside the house → final distant reveal.
Folklore design: tall hunched humanoid, gray-brown, folded wings (~3 m / 10 ft span),
large dull-red glowing eyes, no clear face.

**Audio**
- Ambient bed: crickets, wind, distant dog, house creaks, fridge hum, restless livestock.
- Mothman: heavy wing thuds, distorted low screech, radio/TV static swelling with
  proximity, livestock panic.
- 3D audio with raycast occlusion (volume + low-pass) and per-room reverb (Area3D reverb
  buses). Footsteps per surface. Breathing changes when sprinting, hiding, holding breath.
- Retrospective narration as subtitles + one silent placeholder audio file per line ID
  (`narration/audio/<ID>.wav`) ready to be replaced by recordings.

**UI** — diegetic and minimal: phone (texts, signal, clock), handheld radio, flashlight,
wristwatch. No health bar. Subtitles on by default. Small contextual prompts.

## 3. Story

Late October, present day. Calder County, West Virginia (fictional). Weak cell signal.

| Character | | |
|---|---|---|
| **Eli** Harlan | 19 | Player. Home from his first semester to help with harvest. Narrator, years later. |
| **Walt** Harlan | 48 | Father. Stubborn, practical, dismissive of anything he can't fix. |
| **Ruth** Harlan | 45 | Mother. Notices everything, says half of it. |
| **June** Harlan | 9 | Sister. Draws. Has been seeing "the tall man" for days. |
| **Duke** | | Farm dog. Knows before anyone. |

### Beat sheet (beat IDs are checkpoint IDs)
Every beat is a checkpoint and can be loaded cold (`--beat=<id>`); the world state for
each one is data in `Story.STATE`.

**Act 1 — Ordinary Evening (~6 min)**
| Beat | What happens | Teaches |
|---|---|---|
| `a1_dinner` | Two title cards. Eli is seated at the kitchen table; narration over dinner talk, the radio murmurs a weather item, Ruth hands out chores, a text arrives. | look, subtitles |
| `a1_chickens` | Take the feed scoop from the porch bin, feed the hens. They are restless. Walt walks out to the barn ahead of you. | move, interact, sprint |
| `a1_wash` | Bring in the wash (four pieces) from the clothesline. Duke whines at the tree line. A red glint at the corn's edge, gone when you walk toward it. | pickups |
| `a1_barn_light` | The barn yard-light is out: flip the switch inside the barn. Cattle uneasy. Walt dismisses the glint. The lights flicker. | switches, phone |
| `a1_june` | Back inside. June: "There was a man at my window." Go up and look out of her window: something tall by the well, then nothing. Walt: a crane, or an owl. | stairs, doors, crouch |

**Act 2 — First Contact (~8 min)**
| Beat | What happens |
|---|---|
| `a2_power` | The power cuts. The landline is dead (try it). A text fails to send. Walt takes the lantern to check the cattle. Card: TWENTY MINUTES LATER. |
| `a2_flashlight` | A candle on the kitchen table. Ruth: the flashlight is in the junk drawer; go find your father. |
| `a2_to_barn` | Walk to the barn in the dark. A silhouette crosses the moon. |
| `a2_barn` | Stall gates open, cattle gone. Walt's lantern on its side, his handheld radio (required), his key ring (optional, far stall). |
| `a2_loft` | The hayloft: a roost — claw gouges, shed down, small things taken from the farm laid in a row. The shape folded in the rafters has been there the whole time, eyes shut. **Jump scare 1:** it opens them and unfolds. Get down behind the bales and hold your breath while it prowls the loft; it leaves by the hay door. |
| `a2_return` | Back to the house. Ruth lets Eli in and bolts the door; lock the back door; Ruth and June barricade themselves in the parents' bedroom. |

**Act 3 — Siege (~10 min)**
| Beat | What happens |
|---|---|
| `a3_surge` | The power comes back by itself: every light and the TV blaze on. Wing thuds on the roof; a wingspan shadow crosses the living-room window. Ruth through the door: "It's the lights." |
| `a3_breaker` | Get to the cellar and throw the main breaker. Optional: Walt's shotgun over the mantel (loud, useless, false comfort). **Jump scare 2:** coming back up through the kitchen, it is at the window. Then glass upstairs: it is inside. |
| `a3_dark` | Cross the dark house to the bedroom with the radio's static as the only warning. Hiding places: under-stair closet, beds, wardrobe. Knock twice. |
| `a3_walt` | Walt on the radio: alive, leg hurt, in the machine shed, truck won't turn over. Sit out the night behind the barricade. Card: 5:52 AM. |
| `a3_exit` | It is walking the attic. Lead Ruth and June down and out through the cellar bulkhead before it comes down (about 85 s). |

**Act 4 — The Road (~6 min)**
| Beat | What happens |
|---|---|
| `a4_shed` | It comes out onto the roof ridge and watches them cross the yard. Walt on the shed floor with Duke. The pickup is dead (trying it is optional, and loud). Help him up. |
| `a4_drive` | 400 m of gravel through fog at Walt's limp. Twice, eyeshine paces the family out in the field and drifts in: light off, stand still, it goes on by. After a careless night it does not go on by (see Endings). Running ahead leaves the family behind. |
| `a4_gate` | The stock gate at the county road is chained. With Walt's keys it opens. Without: over the top — Walt can't climb, Ruth won't leave him, June goes with Eli. |
| `a4_reveal` | From the road, looking back in the first gray light: it stands on the last power pole up the lane, wings open against the sky — the only clear look, eight seconds, ~120 m away, the camera leaning in on it — then it is gone. |
| `ending` | Ending narration over black, then a closing card. |

### Endings
Tracked in `Game.flags` (all visible in the debug overlay, `F3`); the rule itself is
`Story.decide_ending()`, a pure function that the test harness checks as a table.
- `has_walt_keys` — picked up Walt's key ring in the barn.
- `fired_shotgun` — fired at any point.
- `loud_events` — bursts of loud noise in Acts 3–4: anything heard 9 m away or more
  (sprinting, slammed doors, the truck, the gun), counted at most once every 6 s. The
  breaker's own clunk does not count.
- `breaker_secs` — seconds from "throw the breaker" to the house going dark.
- `light_hunts` — hunts that started on a house light or the flashlight after that.
- `abandoned_family` — on the lane, more than 35 m from Walt for 25 s in total, or
  reaching the gate that far ahead.
- *lights were kept off* = `breaker_secs` ≤ 150 and `light_hunts` ≤ 1.

| Ending | Rule | Who is at the road | Narrator |
|---|---|---|---|
| **Worst** — *Eli alone* | `abandoned_family`, or (`fired_shotgun` and lights not kept off) | Eli | flat, clipped, unforgiving of himself |
| **Best** — *dawn* | `has_walt_keys` and lights kept off and not `fired_shotgun` and `loud_events` ≤ 6 | all four and Duke | steady, almost warm |
| **Partial** — *two of us* | everything else | Eli and June | grieving, careful |

How the partial ending comes about depends on what went wrong, so the last line of the
narration changes with it:
- no keys, otherwise careful: the family reaches the gate together; Walt cannot climb it,
  Ruth stays with him, June goes over with Eli (`stayed_at_gate`).
- a careless night (too loud, lights left on, or the gun): the thing does not pass by on
  the lane. At the second pass Walt and Ruth send the children on and turn back to draw
  it off (`lane_lost`). With the gun fired and the lights left on this is the worst
  ending instead: June does not reach the road either, and that is only ever told.

Nothing is shown. Loss is conveyed by who is standing at the road and by narration.

## 4. Map

150 × 150 m playable farm plus a 400 m driveway corridor. +X east, +Z south.
House front door faces south. Borders: tree lines (N, W), creek (E), fences, fog.

| Place | Centre (x, z) | Notes |
|---|---|---|
| Farmhouse | (0, 0) | 12 × 9 m, cellar + 2 floors + attic, south porch |
| Yard + clothesline | (13, 2) | east of the house |
| Chicken coop | (22, -8) | fenced run |
| Old well | (-16, -14) | between house and corn; visible from June's window |
| Red barn | (34, -32) | 12 × 18 m, hayloft, stalls, tool bench |
| Silo | (45, -44) | 5 m dia., 15 m tall, north-east of the barn |
| Paddock | (34, -49) | board fence behind the barn's open north door; gap on the west side |
| Machine shed | (-30, 6) | open front (east), pickup + tractor |
| Cornfield | x −70…20, z −75…−42 | east half harvested to stubble |
| Pond | (52, 22) | |
| Creek | x ≈ 66 | runs N–S, east border |
| Driveway | from (4, 12) south to z = 402 | gravel lane between wire fences, ~390 m; power poles down its west side; chained stock gate, then mailbox at the county road |
| County road | z = 414 | runs E–W |

Farmhouse plan (floor-to-floor 3.0 m; built by `scripts/world/house.gd`, which also
holds the named standing points, room boxes and the terrain cut-outs):
- **Cellar:** one windowless room; furnace (hide behind it), jar shelves, workbench,
  breaker panel (east wall, SE corner), bulkhead door (east wall) with open stone steps
  up to the yard. Stairs up along the north wall to the mudroom.
- **Ground:** living room (W front: fireplace, shotgun over the mantel, TV), kitchen/dining
  (E back: back door N, sink window N, the east window is the jump-scare window), entry
  hall (E front) with an enclosed staircase and the under-stair closet, mudroom/pantry
  (W back: cellar door). The rooms form a loop: living - hall - kitchen - mudroom - living.
- **Upper:** parents' bedroom (W front, the barricade room), bathroom (W back), kids' room
  (E back, June's window faces north), box room (E front), hall with the steep attic stairs.
- **Attic:** one room under the gable; the gable window is boarded from inside.

## 5. Systems

**Player** — CharacterBody3D. Walk 3.0 m/s, sprint 5.6 m/s (stamina 6 s, regen 2.5 s
delay), crouch 1.5 m/s (eye 0.95 m). Head bob + breathing sway (scaled by accessibility).
Interaction ray 2.2 m. Keyboard/mouse and gamepad.

**Flashlight** — spot light, battery 300 s per charge, spare batteries as pickups, flickers
when the Mothman is within 25 m. Counts as an electric light for the AI.

**Interaction** — `Interactable` base class. Doors, drawers, and switches are
`AnimatableBody3D`s driven by damped motion (push away from the player, can be blocked) —
a deliberate choice over rigid-body hinges, which are unreliable against a character
controller. Loose props are real `RigidBody3D`s and make noise when they fall.

**Inventory** — keys, batteries, fuses (the breaker panel's main is stiff: no fuse puzzle,
fuse is an optional spare for the barn light in Act 1), shotgun + shells, radio, flashlight.

**Phone** — raise with Tab. Clock, signal bars (0–1), message thread with Ruth/Walt/June,
current reminder (the objective, written as Eli's own note).
**Watch** — hold T: wrist glance with the time. **Radio** — R toggles; static = proximity;
scripted story broadcasts play through it.

**Noise** — `NoiseSys.emit(pos, radius, kind)`. Reference radii: crouch step 1.5 m, walk 4 m,
sprint 9 m, door 6 m, drawer 4 m, dropped prop 8 m, glass 18 m, shotgun 80 m.
Holding breath (Space) while hidden removes breathing noise for up to 10 s. Calm
breathing carries 1.6 m; out of breath (after sprinting) it carries 3.5 m until the
stamina comes back, which it does while hiding.

**Power** — registry of every electric light with switch state; main breaker and grid
state. `Power.lit_sources()` is what the creature can see.

**Hiding** — closets, under beds, behind bales. Enter with interact; camera constrained;
peek with A/D; Space holds breath. The Mothman passes a hidden, quiet player; it takes
someone from a hiding place only if it saw them go in or heard noise from it. While it
searches a room it sometimes walks up to a hiding place there and stands listening for
two seconds: that is the moment to hold your breath.

**Mothman AI** (`scripts/ai/mothman.gd`) — states `ABSENT`, `LURK` (stands at a perch
and watches: eyeshine or a silhouette; never attacks from it, leaves when approached,
stared at, or when its time is up), `INVESTIGATE` (goes to a noise or a light, looks the
place over, leaves), `HUNT` (searches the rooms round the last place it had reason to
think you were), `RETREAT`, plus `SCRIPTED` for set pieces. It moves kinematically along
a hand-authored graph of 102 named nodes (`scripts/ai/waypoints.gd`): it walks indoors
and across short outdoor stretches, flies anything longer and to and from its perches.
What it knows: noises that reach it (`NoiseSys`, radius-limited), lit electric lights
(`Power`), and what it can see (a ray from its eyes; 14 m in the dark, 34 m if you carry a
light or stand in one, 4 m if you crouch in standing corn; window glass blocks it).
Telegraph contract, all of it checked by `tools/autoplay.sh ai`:
- radio static rises from 40 m, the insects stop from 55 m, the TV goes to snow, lamps
  near it stutter, the flashlight dims to a fifth right beside it, livestock panic;
- wing beats for ≥ 4 s before it lands anywhere near you;
- a screech when a hunt starts, and never less than 6 s between that screech and the
  earliest moment it could reach you; if it finds you later in the same hunt it shrieks
  and holds for a second before it comes;
- closed doors cost it a second and are heard opening; locked doors are rattled for
  2.6 s and then forced; a barred door (the barricade) holds, and it gives up;
- catch = within 1.6 m with line of sight to an unhidden player, or a check of a hiding
  place it saw you enter or heard you in. The shotgun can hit it; it only tells it where
  you are.

**Tension director** (`scripts/ai/director.gd`) — modes `OFF`, `AMBIENT` (Acts 1–2 and
4: it only ever lurks) and `SIEGE` (Act 3). "Heat" rises with lit lights and loud noise
and shortens the quiet between visits from 80 s toward the 45 s minimum; it never goes
below that. In a dark, quiet siege it walks past outside twice, then comes in; a lit
lamp brings it to that lamp (so a light left on in the barn is a decoy); a gunshot ends
the quiet at once. `hold(true)` hands the creature to a set piece; `hold(false)` takes it
away again and starts a full quiet gap. It also drives the tension value the VHS pass,
breathing and the dread drone read.

**Ambience** (`scripts/world/ambience.gd`) — crickets, wind and room-tone beds that
cross-fade indoors/outdoors, fixed sources (fridge, creek, corn, cattle, hens, cellar
drip, the TV), sparse one-shots (far dog, owl, house creaks), and the reactions listed
above. Silence is the alarm.

**Failure** — cut to black, a one-line narrator fragment, reload the last checkpoint.
Autosave at every beat.

**Family NPCs** — `FamilyMember` interface (`set_pose`, `go_to`, `follow`, `say`). Bodies
are swappable; shipped bodies are dim-lit low-detail stand-ins (see placeholders).

**Settings** — graphics quality, VHS on/off + intensity, brightness, FOV, mouse
sensitivity, invert Y, key remapping, master/voice/ambience volume, subtitles + size,
reduce flashing, reduce screen shake.

## 6. Technical plan
- Worlds are generated by builder scripts from data (`scripts/world/`); `.tscn` files are
  thin. One shared unit box mesh + world-triplanar materials keeps draw calls batched.
- One world scene holds the whole farm (no loading screens).
- Interior navigation for the Mothman and family uses a hand-authored waypoint graph
  (`AStar3D`), which is deterministic and testable headless. No navmesh baking.
- Story = ordered beats with data stamps for world state; coroutine per beat.
- Performance target 60 fps on a mid-range GPU: MultiMesh for corn/trees/grass,
  visibility ranges on clutter, 75 % render scale by default, shadows only on lamps that
  need them (7 near the camera on an ordinary evening; 14 for the minute of the surge,
  when every lamp in the house is on). Budgets and measurements: section 7.
- The terrain never changes, so its meshes and collision shape are generated once per run
  and reused by every checkpoint reload.
- Exports: three presets in `export_presets.cfg`; everything under `res://` is packed
  except tools, docs and generators, and `*.json` is included explicitly because the game
  reads its text and sound manifests as plain files.

## 7. Verification
- `tools/smoke.sh` — loads every scene under the real renderer (Xvfb + llvmpipe) and
  fails on any error or warning line.
- `tools/screenshots.sh` — fixed camera positions; images reviewed after every milestone
  for readability, lighting and scale.
- `tools/autoplay.sh` — `systems`, `house`, `farm`, `ai`: unit-style checks of each layer.
  `best`, `partial`, `worst`: a bot plays the whole night to each ending using only the
  player's own controls. `beats`: every checkpoint loads cold, the ending rule as a table,
  failure and reload.
- `tools/perf.sh` — two halves. `render`: 15 fixed views (the heaviest moments) measured
  for draw calls, shadow draw calls, primitives and shadowed lamps near the camera,
  against budgets of 3000 / 4500 / 2.5 M / 16. Run at 320×180: counts do not depend on
  resolution, and under a software renderer slow frames make the engine redraw every
  shadow every frame, which inflates them. `cpu`: a whole best-ending playthrough,
  headless, timing every frame; fails on any frame over 50 ms outside a load or a p99
  over 8 ms.
- `tools/export.sh` — exports the three builds; the Linux one is booted afterwards.

## 8. Milestones
M0 setup · M1 player + interaction + flashlight + noise + settings (gray-box) ·
M2 farmhouse + VHS shader · M3 exterior · M4 Mothman, director, hiding, audio ·
M5 four acts scripted · M6 endings, polish, performance, export presets, README.

## 9. Decisions and defaults (things the brief left open)
| Topic | Decision |
|---|---|
| Godot version | 4.7.2 stable (latest stable at project start). |
| Repo layout | Godot project at repo root. The unrelated existing `us-military-brief/` folder is left untouched apart from an empty `.gdignore` so Godot skips it. |
| County / place names | Fictional: Calder County, Harlan Road, County Road 9. No real towns or stations. |
| Date | A Thursday in late October, no year. Dinner 7:40 pm; the power fails 8:11; the long wait behind the barricade is a card ("5:52 AM"); first gray light on the lane about 6:45. |
| Why the breaker matters if the power is out | The grid drops in Act 2 and comes back by itself in Act 3 with every light on. Killing the main breaker is the fix. |
| Walt's fate | Alive but hurt; hides in the machine shed. His keys open the chained stock gate at the road — that is what "saving Walt's keys" buys. |
| Barricade room | Parents' bedroom, upstairs. |
| Shotgun | Over the living-room mantel; 2 shells in the mantel box. Fires, kicks, deafens, does nothing. |
| Jump scares | Exactly two: barn rafters (Act 2), kitchen window (Act 3). |
| Doors | Damped animatable bodies rather than rigid-body hinges (reliability). |
| Peek | Only from hiding spots (A/D). No general lean. |
| Objectives | Shown as Eli's phone reminder + a brief fade-in line; no persistent HUD. |
| Wristwatch | Hold T. Time advances with story beats, not real time. |
| Controls | WASD, Shift sprint, Ctrl/C crouch, E interact, F flashlight, R radio, Tab phone, T watch, Space hold breath, LMB fire (shotgun out), 1 shotgun, Esc pause. Gamepad: sticks, A interact, B crouch, L3 sprint, Y flashlight, X radio, LB breath, RT fire, Back phone, Start pause. |
| Render scale | 75 % (bilinear) by default; quality presets change shadows/fog/scale. |
| Voice | Narrator + dialogue ship as subtitles with silent placeholder files per line. |
| NPC bodies | Dim-lit stand-ins behind `FamilyMember`; swap list in `docs/placeholders.md`. |
| Save | One slot, `user://save.json`, autosave per beat. Settings in `user://settings.cfg`. |
| Failure fragments | Short narrator lines implying memory gaps ("I don't remember the next part.") then checkpoint. |
| Debug | F3 overlay (AI state, noise, flags), `--beat=<id>` to start at a beat, `--autoplay=<ending>`. Debug keys only in debug builds. |
| Language | English only. |
| Doors | Every door swings away from whoever opens it (closets and the wardrobe always open outward). An inward-swinging front door could shove the player into the corner behind it, so nothing swings toward the user except closet doors. |
| Main staircase | Enclosed between two walls (old farmhouse style) rather than open with a balustrade: no light leaks between floors, one clear choke point, and a closet underneath. |
| Cellar | No windows: with the breaker off it is the darkest place in the house. The bulkhead is barred from inside until the family uses it in Act 3. |
| Interior lighting | Shadow-casting practical lights only, each with a faint unshadowed "bounce" light so rooms are not single hard pools. No baked GI (the world is built in code). |
| Terrain | Height, surface blend and footstep surface are pure functions of (x, z) in `scripts/world/terrain.gd`; every building sits on a levelled pad, the house pad is fixed at y = 0. One mesh in 48 m chunks, one collision shape. No heightmap image to edit: change the functions. |
| Moon | Low in the north-east so it hangs over the barn as seen from the yard and back-lights anything on the barn roof or the silo. It is the only light outdoors once the power is out. |
| Night readability | Moonlight 0.36 + a faint blue ambient (0.13): outlines and paths always read, detail needs the flashlight. Tuned from screenshots; the brightness slider scales the final image on top. |
| Fog | Depth fog and volumetric fog share one dark blue-green colour, which is also the sky's horizon colour, so distance fades into the sky instead of into a bright wall. Low mist banks (fog volumes) sit over the corn, the stubble, the pond, the south-west pasture and the lane; a negative volume keeps the house interior clear. Lowest quality preset drops the volumetric part. |
| Borders | Tree lines north and west, the creek east (you can wade in, not across), a fence south; the lane is fenced both sides to the county road, which is boxed 40 m either way by fog and an unseen wall. All borders are plain collision behind something visible. |
| Pond | Wadeable shallows only; an unseen lip stops you about 4 m from the bank. The jetty stops short of it. |
| Barn layout | Main doors (south) stand a body-width ajar and do not move; man door on the west side; the north aisle door stands open onto the paddock (the Mothman's way in and out, and the player's second exit). Loft by an east-side stair. The hay door over the main doors cannot be reached: the loft is cut away behind it. The roost is the loft's south-west corner. |
| Stock gate | Chained. Walt's keys unlock it; without them Eli and June climb over (a short fade) and Walt and Ruth stay. |
| Vegetation | Crossed alpha-tested cards in chunked MultiMeshes with wind sway (corn, stubble, grass tufts, reeds, trees), distance-culled. Trees are silhouettes first: they are only ever seen at night. |
| Final reveal distance | The silo is ~450 m from the county road, too far (and too fogged) to read. The reveal is staged from the road looking back up the lane at the last power pole (~120 m), against the first gray light; the silo keeps its role for mid-game sightings from the yard. Set in M5. |
| Mothman movement | Kinematic along a hand-authored waypoint graph, not physics or a navmesh: deterministic, cheap, testable, and it can never get stuck on furniture. It chases in a straight line only while the floor between is clear (a low ray), otherwise along the graph. Outdoors it may pass through a fence or a hedge card; it is flying or half-flying there. |
| Mothman body | Built in code (`scripts/ai/mothman_body.gd`): near-black matte figure 2.3 m tall with bird legs, a shoulder hump, no neck and no face, folding wing fans (3.3 m open) and two eyeshine quads that never shrink below a few pixels, so the eyes read as glints at 100 m. A faint shadowed red glow lights surfaces within 2 m of its face. Swappable behind four methods. |
| Never fully lit | The flashlight loses 80 % of its output within ~3 m of it; its skin reflects almost nothing; scripted sightings are always backlit or behind glass. |
| What it cannot do | See through window glass, hear a held breath, open a barred door, come from the south (the lane is the way out). It does not know where the player is unless one of its three senses told it. |
| Hearing while away | When it is not on the farm only a noise of 60 m radius or more reaches it — in practice the shotgun. Everything else is the director's business. |
| Listening at hiding places | 65 % of the time, after looking a room over, it walks to the nearest hiding place in that room and listens for 2 s. It has no idea whether anyone is in it. |
| Lights as bait | The director sends it to the strongest lit lamp wherever that is; the TV counts slightly more than a bulb. Leaving the barn light on draws it there. |
| June's "man at the window" | A perch in the back yard under her (first-floor) window; the kitchen jump scare uses a perch outside the kitchen's east window. |
| Recorded sounds | CC0 recordings in `assets/audio_ext/` override procedural sounds of the same id. They were chosen by description and length, not by ear (no audio device here): listed in `docs/placeholders.md` as "audition before release". |
| Act 1 is safe | The director is off until the barn. Everything seen in Act 1 (glint at the corn, figure by the well) is a scripted stand that vanishes when the player comes within 9–24 m of it, so the evening can be played at any pace and nothing can go wrong in it. |
| Walt in Act 1 | He walks out to the barn while Eli does the hens and the wash, so he is found there, not teleported. Ruth and June are placed on their marks when Eli comes back in. |
| Time skips | Two cards do the work of the hours the game does not play: "TWENTY MINUTES LATER" (Walt has not come back) and "5:52 AM" (the night behind the barricade). |
| Blackout candle | Ruth lights a candle on the kitchen table when the power fails, so the first minute without a flashlight is readable. It is a flame, not an electric light: it is not registered with `Power` and the Mothman ignores it. It is gone by morning. |
| Loft hiding place | One, behind the bale wall on the loft floor, 3 m from where the thing stops to look the loft over. It always listens there once; ten seconds of held breath is enough with a second or two to spare. |
| The rafters | The folded shape is in the rafters from the moment the player enters the barn, eyes shut and unlit. Jump scare 1 is the eyes opening, not something arriving. |
| Jump scare 2 | Fires once, when the player comes up from the cellar into the kitchen after throwing the breaker. A player who leaves by the bulkhead instead never sees it; the glass upstairs still breaks. |
| Leaving the house | While it walks the attic (85 s) the stairs, the hall and the cellar are safe at walking pace. After that the director takes the house back and the same route has to be done the hard way. |
| The truck | Trying the pickup is optional. It is the loudest thing on the farm after the gun and counts as a loud event. |
| Walt's pace | 2.2 m/s at best, × 0.62 with the limp (about 1.4 m/s): the lane takes four to five minutes if the family is kept together. The player walks at 3.0, so staying together is a choice the whole way. |
| Lane passes | Two, at 118 m and 236 m. Each: eyes 34 m out in the field, Walt says to stop, 4.5 s to get the light off and stand still while it drifts in to 17 m, then it listens for 7 s. More than 1.5 s of light or movement in that time and it hunts; otherwise it falls back into the fog. |
| Loud | Noise that carries 9 m or more, once per 6 s. Best ending tolerates 6 such bursts across Acts 3–4: a few sprints, not a habit. |
| Lights kept off | The breaker thrown within 150 s of being told, and at most one hunt drawn by a lamp or the flashlight afterwards. |
| Leaving them behind | 35 m from Walt for 25 s in total on the lane. A narration line marks it after 8 s, while there is still time to turn round. |
| Family bodies | No collision, no noise, no line of sight for the Mothman: it hunts the player. They follow along the same waypoint graph it uses and open doors as they come to them. |
| Sitting | The character pack has no seated animation; `FamilyMember` bends the hips, knees and elbows of a held idle frame instead (`BENDS`), so "sit" and "floor" work on any body with the same bone names. |
| Checkpoints | Loading one reloads the whole world scene and applies that beat's state stamp; flags and inventory are snapshotted at each save and restored on failure (the count of failures is kept). |
| Failure | Cut to black, a short narrator fragment ("I don't remember the next part."), reload of the current beat. The fragment is different if Eli was caught with the flashlight on or inside a hiding place, which is the only hint the game gives. |
| Objective hints | The first time an objective needs a control it has not asked for before, the key is shown under it ("[F] flashlight"). Nothing else is ever prompted. |
| The reveal, how long | Eight seconds on the pole: six with its wings out, two folded, then it flies while the narrator is still speaking. Brief enough to stay the only clear look; long enough to find it. |
| The reveal, how close | It stays 120 m away. Instead of bringing it nearer, the camera zooms in 3× over three seconds, as someone holding a camcorder would, and eases back as it leaves. Field of view from Settings is the base; the zoom is not a setting. |
| Reveal line | "It was looking at us" becomes "…at me" when Eli reaches the road alone. |
| Credits | Three short cards after the title at the end (sources of the public-domain assets, the engine, a line saying what is folklore and what is invented). No scroll, no names. |
| Endings seen | Recorded in `user://accounts.json`, separate from the save, never cleared by a new game. Its only use is one line on the title card: "Accounts on file: n of 3." No hints about how to reach the others. |
| Performance budgets | 3000 draw calls, 4500 shadow draw calls, 2.5 M primitives, 16 shadowed lamps within 25 m. Chosen as what a mid-range GPU from the last several years draws at 60 fps with room to spare; the game peaks at 420 / 1101 / 0.22 M / 14. |
| What "60 fps" rests on | Measured: workload per frame and CPU time per frame (under 1 ms of game code on average). Not measured: frames per second on a GPU, which the build environment does not have. Stated as such in the README. |
| Export contents | Tools, docs, generators and build output are excluded from exported games; JSON is included explicitly. macOS is a universal build, which needs ETC2/ASTC texture import switched on project-wide. |
| Signing and icons | Left to whoever ships it: unsigned Windows build, ad-hoc signed macOS build, default icon. Listed in `docs/placeholders.md`. |
