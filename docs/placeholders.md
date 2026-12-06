# Placeholders and things to replace

Everything in this file is unfinished, stand-in, or meant to be swapped. Each entry says
what it is, where it lives, and how to replace it without touching game code.

| What | Where | Status | How to replace |
|---|---|---|---|
| Animal voices (cow, dog, chicken, owl) and the dog growl / chicken panic loops | `assets/audio/` | Synthesised; overridden by recordings in `assets/audio_ext/` where one exists | Drop a recording named `<sound id>.ogg` into `assets/audio_ext/` (ids are in `assets/audio/manifest.json`); `Sfx` prefers that folder. |
| Shotgun blast, glass break, truck starter, furniture drag | `assets/audio/` | Synthesised, stylised | Same as above. |
| Breathing loops | `assets/audio/breath_*` | Filtered noise | Same as above. |
| Furniture and fixtures | `scripts/world/props.gd` | Built from boxes and cylinders; reads fine under VHS + low light, simple up close (toilet, armchair, TV) | Each prop is one function; swap its body for a `.glb` instance and keep the collision box. |
| Family bodies (`man.glb`, `woman.glb`, `girl.glb`) | `assets/models/` | CC0 stylised low-poly characters; proportions are toy-like, the girl most of all, and nobody looks 48, 45 or 9. Used in low light only. No lip movement, no hands on props | Replace the `.glb` (same clip names: Idle, Walk, Run, Crouch) or change the path in `FamilyMember.BODIES`. |
| Family poses | `FamilyMember.POSES`, `BENDS` | "sit" and "floor" are an idle frame with the hips, knees and elbows bent in code; "crouch" is one held frame of the pack's Crouch clip. Stiff, and nobody eats | Add real clips to the model and point `POSES` at them; delete the matching `BENDS` entry. |
| Family movement | `scripts/ai/family_member.gd` | They walk the waypoint graph in straight segments with no collision: the player can walk through them, and they can clip a door leaf that is still swinging. They pop to their marks between some Act 1 beats | Give them a `CharacterBody3D` and avoidance if it shows; marks are in `Story.STATE`. |
| All voices | `narration/audio/<LINE_ID>.wav` | 99 silent placeholder files (under half a second each), one per spoken line. The narrator, the family and the radio announcer are subtitles only, timed from the length of the text | Record each line to the file of the same name: anything longer than half a second is played and the subtitle stays up for its length. `python3 tools/gen_narration.py --check` verifies every line has a file and no file is orphaned. |
| Radio weather item | `R_A1_NEWS` | A subtitle and a squelch; no programme audio | Same as any other line. |
| Dog, cows, chickens | `assets/models/` | CC0 low-poly; the dog only has Idle and Walk | Same as above (`Animal`). |
| Pickup and tractor | `assets/models/pickup.glb`, `tractor.glb` | CC0 toy-proportioned vehicles, darkened and stretched in code | Replace the `.glb`; scale and placement are in `Farm._shed()`. |
| Trees, tree line | `assets/textures/gen/tree_*.png`, `treeline.png` | Generated silhouettes on crossed cards; fine at night, flat in daylight or under the flashlight at close range | Replace the PNGs (same alpha layout) or swap `Farm._trees()` for meshes. |
| Corn, stubble, grass, reeds | `assets/textures/gen/` | Generated card textures | Replace the PNGs. |
| Recorded sounds (38 files) | `assets/audio_ext/` | CC0 freesound recordings picked by description and duration; **nobody has listened to them** (no audio device in the build environment). Levels and loop points are unchecked | Audition each; delete any that do not fit and the procedural version takes over automatically. |
| Crickets bed | `amb_crickets_loop` vs `amb_crickets_field_loop` | Two candidates; which one is the outdoor bed is decided by ear | Pick in `assets/audio_ext/manifest.json`. |
| The Mothman's body | `scripts/ai/mothman_body.gd` | Built from spheres, cylinders and flat wing fans. Works as a silhouette in the dark, which is the only way it is ever shown; in daylight the open wings are plainly triangles and there is no skinning (the legs swing, the head turns, the wings fold and flap) | Any node with `set_open()`, `set_shine()`, `set_gait()`, `look_toward()`, `eye_position()` and a `flap` property can replace it: change `MothmanBody.new()` in `Mothman._ready()`. |
| Mothman sounds (wing thuds, screeches, chitter, presence, claws on wood, roof thump) | `assets/audio/` | Synthesised | Recordings of the same id in `assets/audio_ext/`. |
| Television sound | `amb_tv_static_loop` | Static only: there is no programme audio, the set just hisses | Add a second loop for programme audio in `Ambience` if wanted. |
| Chase through fences | `Mothman._hunt_tick()` | Outdoors it runs straight at a seen player and will pass through a fence or a tree card | Add outdoor obstacles to the low-ray test in `_clear_run()` if it ever shows. |
| Blackout candle | `scripts/world/candle.gd` | A jar, a wax cylinder and an unshaded flame quad with a flickering light | Swap the meshes in `Candle.make()`. |
| Wash on the line | `Farm` clothesline pickups | Flat rectangles of cloth | Replace with cloth meshes; the pickups are plain `Pickup` nodes. |
| Dinner | `House` kitchen table | Plates and cups are cylinders and boxes; the chair at the table (`dinner_seat`) has an unused interact hook, the game seats Eli itself | Dress the table in `House._kitchen()`. |
| The reveal | `Story._b_a4_reveal()` | The creature stands on the last power pole against the dawn sky for about four seconds; the wings are the flat fans described above. It is far enough away to carry it | Better body, same staging. |
| Ending | `Story._b_ending()` | Narration over black and one text card per ending; no credits roll yet (M6) | — |
