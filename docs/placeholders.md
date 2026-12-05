# Placeholders and things to replace

Everything in this file is unfinished, stand-in, or meant to be swapped. Each entry says
what it is, where it lives, and how to replace it without touching game code.

| What | Where | Status | How to replace |
|---|---|---|---|
| Animal voices (cow, dog, chicken, owl) and the dog growl / chicken panic loops | `assets/audio/` | Synthesised; likely to sound artificial | Drop a recording named `<sound id>.ogg` into `assets/audio_ext/` (ids are in `assets/audio/manifest.json`); `Sfx` prefers that folder. |
| Shotgun blast, glass break, truck starter, furniture drag | `assets/audio/` | Synthesised, stylised | Same as above. |
| Breathing loops | `assets/audio/breath_*` | Filtered noise | Same as above. |
| Furniture and fixtures | `scripts/world/props.gd` | Built from boxes and cylinders; reads fine under VHS + low light, simple up close (toilet, armchair, TV) | Each prop is one function; swap its body for a `.glb` instance and keep the collision box. |
| Ground around the house | `scripts/world/world.gd` `_ground()` | Flat slab (until M3 terrain) | Replaced by the terrain in M3. |
| Sky | `scripts/world/world.gd` | Flat colour (until M3 sky shader) | Replaced in M3. |

