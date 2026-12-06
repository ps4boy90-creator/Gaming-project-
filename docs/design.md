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

**Act 1 — Ordinary Evening (~6 min)**
| Beat | What happens | Teaches |
|---|---|---|
| `a1_dinner` | Title card. Kitchen table, dinner talk. Ruth hands out chores. | look |
| `a1_chickens` | Take the feed scoop from the porch bin, feed the hens. They are restless. | move, interact |
| `a1_wash` | Bring in four items from the clothesline. Duke stares at the tree line. A red glint at the corn's edge. | pickups |
| `a1_barn_light` | Barn yard-light is out: flip the switch inside the barn. Cattle uneasy. Walt dismisses the glint. Lights flicker. | switches, sprint |
| `a1_june` | Back inside. June says there was a man at her window. Go up, look out: something tall by the well — then nothing. Walt: "It's a crane. Or an owl." | stairs, doors |

**Act 2 — First Contact (~8 min)**
| Beat | What happens |
|---|---|
| `a2_power` | Power cuts. Landline is dead (try it). Cell flickers 0–1 bar; a text half-sends. Walt takes a lantern to check the cattle. Twenty minutes pass. |
| `a2_flashlight` | Ruth: take the flashlight from the kitchen drawer, go find your father. |
| `a2_to_barn` | Walk to the barn in the dark. Silhouette crosses the moon. |
| `a2_barn` | Barn: stall gates open, cattle gone. Walt's lantern on its side, his handheld radio (required), his key ring (optional, in the far stall). In the hayloft: a roost facing June's window — claw gouges, shed down, small things taken from the farm arranged in a row. **Jump scare 1:** the shape in the rafters unfolds. Hide behind the bales while it prowls; hold your breath. It leaves through the loft door. |
| `a2_return` | Get back to the house. Ruth lets Eli in. Ruth and June barricade in the parents' bedroom. |

**Act 3 — Siege (~10 min)**
| Beat | What happens |
|---|---|
| `a3_surge` | The power comes back by itself — every light and the TV blaze on. Wing thuds on the roof; a wingspan shadow crosses the living-room window. Ruth through the door: "It's the lights. Eli, it wants the lights." |
| `a3_breaker` | Get to the cellar and throw the main breaker. Optional: Walt's shotgun over the mantel (loud, useless — false comfort). **Jump scare 2:** as Eli comes up from the cellar it hits the kitchen window. Then glass upstairs: it is inside. |
| `a3_dark` | Cross the dark house to the bedroom using the radio's static as a proximity warning. Hiding spots: under-stair closet, under beds, wardrobe. |
| `a3_walt` | Walt on the radio: alive, leg hurt, in the machine shed, truck won't turn over. Plan: out through the cellar bulkhead, meet at the shed, walk to the county road. |
| `a3_exit` | Lead Ruth and June down and out through the bulkhead while it is in the attic. |

**Act 4 — The Road (~6 min)**
| Beat | What happens |
|---|---|
| `a4_shed` | Machine shed. Walt. The pickup is dead (try it). |
| `a4_drive` | 400 m of gravel through fog. Eyeshine pacing the family in the field. When static spikes: light off, stop, wait. Running ahead leaves the family behind. |
| `a4_gate` | The stock gate at the county road is chained. With Walt's keys: it opens. Without: over the top — Walt can't climb. |
| `a4_reveal` | From the road, looking back in first gray light: it stands on the last power pole up the lane, wings open against the gray — the only clear look, a few seconds, ~120 m away — then it is gone. |
| `ending` | Ending narration + card. |

### Endings
Tracked flags (all visible in the debug overlay, `F3`):
- `has_walt_keys` — picked up Walt's key ring in the barn.
- `fired_shotgun` — fired at any point (also counts as loud).
- `loud_events` — count of loud noises (≥ 14 m radius) during Acts 3–4.
- `lights_score` — the breaker was thrown within 150 s of the surge **and** no house light
  or flashlight drew a Hunt afterwards.
- `abandoned_family` — in Act 4, more than 35 m from the family for 25 s cumulative, or
  reaching the gate alone.

| Ending | Rule | Who lives | Narrator |
|---|---|---|---|
| **Worst** — *Eli alone* | `abandoned_family`, or (`fired_shotgun` and not `lights_score`) | Eli | flat, clipped, unforgiving of himself |
| **Best** — *dawn* | `has_walt_keys` and `lights_score` and not `fired_shotgun` and `loud_events` ≤ 3 and not `abandoned_family` | all four + Duke | steady, almost warm |
| **Partial** — *two of us* | everything else | Eli and June | grieving, careful |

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
- Performance target 60 fps on a mid-range GPU: ≤ 4 shadowed lights in view, MultiMesh
  for corn/trees/grass, visibility ranges on clutter, 75 % render scale by default.

## 7. Verification
- `tools/smoke.sh` — loads every scene under the real renderer (Xvfb + llvmpipe) and
  fails on any error or warning line.
- `tools/screenshots.sh` — fixed camera positions; images reviewed after every milestone
  for readability, lighting and scale.
- `tools/autoplay.sh` — scripted critical path: teleports between objectives, fires
  interactions, proves every act completes and each ending is reachable.
- `tools/perf.sh` — draw calls / primitives / frame time at fixed positions.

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
| Date | Saturday, October 26. Dinner 7:40 pm; dawn 7:18 am (the night is compressed by narration). |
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
| Stock gate | Chained. Walt's keys unlock it; without them the story offers "climb over" (slower, noisy). |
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
