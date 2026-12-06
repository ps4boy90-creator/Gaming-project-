# Placeholders and things to replace

Everything in this file is unfinished, stand-in, or meant to be swapped. Each entry says
what it is, where it lives, and how to replace it without touching game code.

| What | Where | Status | How to replace |
|---|---|---|---|
| Animal voices (cow, dog, chicken, owl) and the dog growl / chicken panic loops | `assets/audio/` | Synthesised; overridden by recordings in `assets/audio_ext/` where one exists | Drop a recording named `<sound id>.ogg` into `assets/audio_ext/` (ids are in `assets/audio/manifest.json`); `Sfx` prefers that folder. |
| Shotgun blast, glass break, truck starter, furniture drag | `assets/audio/` | Synthesised, stylised | Same as above. |
| Breathing loops | `assets/audio/breath_*` | Filtered noise | Same as above. |
| Furniture and fixtures | `scripts/world/props.gd` | Built from boxes and cylinders; reads fine under VHS + low light, simple up close (toilet, armchair, TV) | Each prop is one function; swap its body for a `.glb` instance and keep the collision box. |
| Family bodies (`man.glb`, `woman.glb`, `girl.glb`) | `assets/models/` | CC0 stylised low-poly characters; proportions are toy-like, the girl most of all. Used in low light only | Replace the `.glb` (same animation names: Idle, Walk, Run, Crouch) or change the path in `FamilyMember`. |
| Dog, cows, chickens | `assets/models/` | CC0 low-poly; the dog only has Idle and Walk | Same as above (`Animal`). |
| Pickup and tractor | `assets/models/pickup.glb`, `tractor.glb` | CC0 toy-proportioned vehicles, darkened and stretched in code | Replace the `.glb`; scale and placement are in `Farm._shed()`. |
| Trees, tree line | `assets/textures/gen/tree_*.png`, `treeline.png` | Generated silhouettes on crossed cards; fine at night, flat in daylight or under the flashlight at close range | Replace the PNGs (same alpha layout) or swap `Farm._trees()` for meshes. |
| Corn, stubble, grass, reeds | `assets/textures/gen/` | Generated card textures | Replace the PNGs. |
| Recorded sounds (38 files) | `assets/audio_ext/` | CC0 freesound recordings picked by description and duration; **nobody has listened to them** (no audio device in the build environment). Levels and loop points are unchecked | Audition each; delete any that do not fit and the procedural version takes over automatically. |
| Crickets bed | `amb_crickets_loop` vs `amb_crickets_field_loop` | Two candidates; which one is the outdoor bed is decided by ear | Pick in `assets/audio_ext/manifest.json`. |
