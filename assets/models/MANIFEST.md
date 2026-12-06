# assets/models — external CC0 models

All files here are **CC0 1.0 (public-domain dedication)**. Every source page was fetched on
2026-12-05 and showed `License(s): CC0` (OpenGameArt licence field, linking to
`creativecommons.org/publicdomain/zero/1.0/`). Credit is not required; it is listed anyway.

All eight files import cleanly in Godot 4.7.2 (`godot --headless --import`, then loaded as
`PackedScene`, instantiated, bounds measured with CPU skinning). No import warnings or errors.

## Conventions (the same for every file)

| Thing | Value |
|---|---|
| Units | metres, already at real-world size — **use scale 1.0** |
| Origin | on the ground (`y = 0` is the sole of the feet / bottom of the tyres), centred on X and Z |
| Up / forward | +Y up, **model faces +Z** (glTF "front"). Godot's `look_at()` points −Z at the target, so call `look_at(target, Vector3.UP, true)` (`use_model_front = true`) or rotate the instance 180° about Y |
| Node tree | `<file name>` (Node3D, scene root added by Godot) → `Model` (Node3D, identity) → rig/meshes; `AnimationPlayer` is a child of the scene root |
| Animation loop flags | **none are set** (glTF has no loop flag). Set them once after instancing, e.g. `ap.get_animation("Walk").loop_mode = Animation.LOOP_LINEAR` |
| Materials | plain StandardMaterial3D after import, roughness 0.85–0.9, metallic 0, no normal maps |

Minimal use:

```gdscript
var man := preload("res://assets/models/man.glb").instantiate()
add_child(man)
var ap: AnimationPlayer = man.get_node("AnimationPlayer")
for n in ["Idle", "Walk", "Run"]:
    ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
ap.play("Idle")
```

## Files

Sizes are the axis-aligned bounds in metres as imported by Godot (X × Y × Z = width × height × length),
measured in the rest pose. For the three people the rest pose is a T-pose, so X is the arm span;
the standing (Idle) footprint is given separately.

### man.glb — 453 KB, 1 772 tris, 45 bones
- **Source page:** https://opengameart.org/content/animated-characters-protagonists
- **Pack:** Animated Characters Protagonists 1.2 — **Author:** Kenney (www.kenney.nl), uploaded by the `Kenney` account
- **Licence evidence:** page field "License(s): CC0"; `License.txt` in the zip: "License: (Creative Commons Zero, CC0) http://creativecommons.org/publicdomain/zero/1.0/ — You can use this content for personal, educational, and commercial purposes."
- **Download:** https://opengameart.org/sites/default/files/kenney_animated-characters-protanogists-1.2.zip
- **Original format:** GLB (`Models/GLB format/character-large.glb`) + separate per-animation GLBs + PNG skin (`Skins/adventurer.png`, 1024²)
- **Size:** 1.792 × 1.800 × 0.329 (T-pose). Idle pose ≈ 0.63 wide × 1.71 tall × 0.51 deep
- **Looks like:** bearded man, green work shirt, tan trousers, boots
- **Animations:** `Idle` 1.07 s, `Walk` 1.07 s, `Run` 0.67 s, `Crouch` 0.42 s (ends crouched), `Jump` 0.50 s, `Death` 0.73 s (ends lying on back), `Attack` 1.00 s, `Punch` 0.80 s, `Kick` 0.80 s, `Shoot` 1.07 s

### woman.glb — 418 KB, 1 772 tris, 45 bones
- Same page / pack / author / licence / download as `man.glb`
- **Original:** `character-feminine.glb` + `Skins/skater-feminine.png`
- **Size:** 1.618 × 1.680 × 0.295 (T-pose). Idle ≈ 0.58 × 1.60 × 0.48
- **Looks like:** black hair with a teal streak, black top with a teal heart, red sleeves, black trousers, red trainers
- **Animations:** same ten names and lengths as `man.glb`

### girl.glb — 431 KB, 1 604 tris, 45 bones
- Same page / pack / author / licence / download as `man.glb`
- **Original:** `character-medium.glb` (the pack's shorter, larger-headed body type) + `Skins/skater-feminine.png`, **recoloured by us**
- **Size:** 1.278 × 1.330 × 0.370 (T-pose). Idle ≈ 0.50 × 1.29 × 0.40
- **Looks like:** dark hair with the same teal streak, mustard-yellow tee with the teal heart, off-white long sleeves, blue jeans, red trainers
- **Animations:** same ten names and lengths as `man.glb`
- **Caveat:** this is not a purpose-made child model — no rigged CC0 child could be obtained. It is the pack's stylised short body scaled to 1.33 m, so the head is large for the body (cartoon proportions) next to the two adults

### dog.glb — 132 KB, 602 tris, 34 bones
- **Source page:** https://opengameart.org/content/animated-animales-low-poly
- **Pack:** "Animated Animales Low Poly" (= Quaternius *Animal Pack Vol.2*) — **Author:** Quaternius (`quaternius` account)
- **Licence evidence:** page field "License(s): CC0"
- **Download:** https://opengameart.org/sites/default/files/Animal%20Pack%20Vol.2%20by%20%40Quaternius.zip
- **Original format:** FBX (`FBX/Dog.fbx`)
- **Size:** 0.330 × 0.680 × 1.072 (Labrador-sized; 0.68 m is the top of the head)
- **Animations:** `Idle` 1.67 s, `Walk` 1.67 s (source name `Walking`). **No run, bark, sit or death clip**
- **Notes:** flat-shaded, single material. Source colour was near-white; recoloured tan (sRGB 0.62, 0.45, 0.28) — override the material albedo to change it. Bones have generic names (`Bone.003` is the head). A `dog_pivot` node carries the −90° yaw that turns the source's +X facing to +Z

### cow.glb — 371 KB, 796 tris, 39 bones
- **Source page:** https://opengameart.org/content/lowpoly-animated-farm-animal-pack
- **Pack:** LowPoly Animated Farm Animal Pack — **Author:** Quaternius
- **Licence evidence:** page field "License(s): CC0"; `License.txt` in the zip: "License: CC0 1.0 Universal (CC0 1.0) Public Domain Dedication https://creativecommons.org/publicdomain/zero/1.0/"
- **Download:** https://opengameart.org/sites/default/files/Farm%20Animals%20by%20%40Quaternius.zip
- **Original format:** FBX (`FBX/Cow.fbx`)
- **Size:** 0.634 × 1.450 × 2.584 (Holstein, black and white, flat-shaded, 3 materials)
- **Animations:** `Idle` 6.25 s, `Walk` 3.33 s, `WalkSlow` 2.08 s, `Run` 1.42 s, `Jump` 1.71 s, `Death` 1.25 s (ends lying on its side)

### chicken.glb — 392 KB, 2 724 tris, 40 bones
- **Source page:** https://opengameart.org/content/chicken-animated
- **Title:** Chicken (animated) — **Author:** CDmir (Čestmír Dammer), made for the Kelgar project
- **Licence evidence:** page field "License(s): CC0"; `license.txt` in the zip: "License: CC0 / Author: Čestmír Dammer / Note: Model was created for Kelgar project (http://www.kelgar.org/). UV-Texture was derived from photos by Rick Hoppmann."
- **Download:** https://opengameart.org/sites/default/files/chicken_0.zip
- **Original format:** Blender 2.7x `.blend` (`chickenV2.blend`) + 1024² PNG texture
- **Size:** 0.218 × 0.420 × 0.303 (brown hen, photo-textured)
- **Animations:** `Idle` 3.08 s (source `Idle1`), `Idle2` 1.50 s, `Walk` 2.21 s, `Eat` 2.21 s (source `Eating`), `Peck` 0.42 s (source `Pecking1`), `Die` 1.00 s (source `Dying`). **No run/flap/panic clip**
- **Notes:** texture downscaled to 512² JPEG; the normal map and a stray untextured sculpt object (`Cylinder`) were dropped; a 49 s `Idle` take and the peck start/stop transition clips were left out to save space. This is the one photo-textured model — it is more realistic than the flat-shaded dog and cow

### pickup.glb — 188 KB, 2 082 tris, static
- **Source page:** https://opengameart.org/content/car-kit
- **Pack:** Car Kit 3.1 — **Author:** Kenney (www.kenney.nl)
- **Licence evidence:** page field "License(s): CC0"; `License.txt` in the zip: "License: (Creative Commons Zero, CC0) http://creativecommons.org/publicdomain/zero/1.0/"
- **Download:** https://opengameart.org/sites/default/files/kenney_car-kit_3.1.zip
- **Original format:** GLB (`Models/GLB format/truck.glb`) + external `Textures/colormap.png` (now embedded)
- **Size:** 1.950 × 1.690 × 3.835 — green single-cab pickup with an open bed
- **Notes:** stubbier than a real pickup (about 5.3 m); it was scaled so the width is right. Scale Z up if you want it longer. The four wheels are separate nodes (`wheel-front-left`, `wheel-front-right`, `wheel-back-left`, `wheel-back-right`) with origins at the hub, so they can be spun or steered; `body` is the rest. No animations, no interior, doors do not open

### tractor.glb — 187 KB, 2 044 tris, static
- Same page / pack / author / licence / download as `pickup.glb`
- **Original:** `Models/GLB format/tractor.glb`
- **Size:** 2.094 × 2.500 × 3.436 — grey cab tractor with an orange bonnet
- **Notes:** same node layout as the pickup (`body` + four wheel nodes)

## What we changed (allowed under CC0)

- Rescaled every model to real-world metres with the scale baked into vertices, bone rest positions,
  inverse bind matrices and translation tracks (no scaled nodes, except the dog's armature which
  keeps the source's own 1.215 factor).
- Moved origins to ground level and centre; turned the dog to face +Z.
- People: merged Kenney's ten separate animation files into each character file and embedded the
  skin texture. The animations are authored for the *medium* body, so for the *large* and
  *feminine* bodies each bone's rotation is re-applied relative to that body's own rest pose and
  the hip height is scaled by leg length (×1.10). Checked by rendering Idle/Walk/Run/Crouch/Death.
- Girl skin: black tee → mustard yellow, red sleeves → off-white, black trousers → denim blue.
- Dog: material recoloured tan. Animals from FBX: materials set opaque (the FBX carried alpha 0).
- Animation names had their `Armature|` prefixes removed.

## Not obtained

- **A purpose-made child model, a German-shepherd-type dog, more realistic adults, a farmer outfit.**
  The Quaternius packs that have them (Ultimate Modular Men — includes a "Farmer" —, Ultimate
  Modular Women, Zombie Apocalypse Kit with two dogs, Ultimate Animated Animals with glTF files)
  are distributed only through Google Drive folders, and every file there — even the 1 KB
  `License.txt` — returned Google's "Quota exceeded … too many users have viewed or downloaded
  this file recently" page from this environment. Those packs are CC0 on quaternius.com and can be
  dropped in later if someone downloads them by hand.
- **Run / bark / panic animations** for the dog and chicken do not exist in the source packs.
