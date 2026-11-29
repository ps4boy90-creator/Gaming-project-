# Weapon models — SIG M7 and AK-12, with their cartridges

Procedural hard-surface models built in Blender (Python, `bpy`), each with its
service cartridge modelled to drawing dimensions.

| Asset | File | Size (L × W × H) | Triangles |
|---|---|---|---|
| SIG M7 (MCX-SPEAR, 13 in barrel, SLX suppressor, XM157-style optic) | `export/sig_m7.glb` | 916 × 78 × 293 mm | ~33k |
| AK-12 (6P70, 2018 pattern, 30-round magazine) | `export/ak12.glb` | 941 × 69 × 281 mm | ~24k |
| 6.8×51mm (.277 SIG Fury) hybrid-case round | `export/round_6.8x51mm.glb` | 71.8 × ⌀12.0 mm | ~5k |
| 5.45×39mm 7N6-style round | `export/round_5.45x39mm.glb` | 57.0 × ⌀10.0 mm | ~5k |

- `weapons.blend` — the full scene: both rifles, the true-scale rounds beside
  them, the ×3 display rounds, lights and cameras.
- `renders/` — `lineup.png` (orthographic profile board), `sig_m7.png`,
  `ak12.png`, `cartridges.png` (both rounds at true relative scale).

![Lineup](renders/lineup.png)

## Conventions

- Real-world scale, metres. In Blender: **+X = muzzle, +Z = up, +Y = shooter's
  left**; origin on the bore axis at the rear face of the receiver. glTF files
  are exported Y-up as usual. The rounds lie along +X with the case head at the
  origin.
- Each rifle is a root empty with named parts (`M7_magazine`, `M7_trigger`,
  `AK12_bolt_carrier`, `AK12_selector`, `M7_optic_*`, …) so magazines, stocks,
  charging handles, the suppressor and the optic can be animated, swapped or
  hidden. Materials are plain PBR values (base colour / metallic / roughness),
  no textures.
- In the renders the large cartridge beside each rifle is shown at ×3 so it
  reads; the small one under the handguard is 1:1.

## Accuracy

Overall lengths, barrel lengths, cartridge dimensions and the Picatinny rail
profile are to published figures. Rifle proportions were taken from reference
photographs (US Army M7 photo; Kalashnikov Concern AK-12 photo). Small parts —
controls, optic internals, markings — are simplified, and nothing inside the
receivers is modelled. These are visual assets, not engineering drawings.

## Rebuilding

```bash
pip install bpy pillow
python3 build.py                                   # exports, weapons.blend, final renders
python3 build.py --res 960 --samples 24 --shots lineup --no-export   # quick look test
```

| File | Contents |
|---|---|
| `gunkit.py` | modelling helpers: profile extrusions, lathe, Picatinny rail, slot cutters, booleans |
| `m7.py`, `ak12.py` | the two rifles, dimensions in millimetres |
| `ammo.py` | the two cartridges |
| `build.py` | materials, scene, export, cameras, lights, renders and labels |

Rendering is Cycles on CPU (the four final 1920×1080 stills take a few minutes
in total on 4 cores).
