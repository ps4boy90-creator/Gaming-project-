# Weapon models — SIG M7 and AK-12, with their cartridges

Procedural hard-surface models built in Blender (Python, `bpy`), each with its
service cartridge modelled to drawing dimensions.

| Asset | File | Size (L × W × H) | Triangles |
|---|---|---|---|
| SIG M7 (MCX-SPEAR, 13 in barrel, SLX suppressor, XM157-style optic) | `export/sig_m7.glb` | 920 × 77 × 291 mm | ~54k |
| AK-12 (6P70, 2018 pattern, 30-round magazine) | `export/ak12.glb` | 943 × 72 × 280 mm | ~48k |
| 6.8×51mm (.277 SIG Fury) hybrid-case round | `export/round_6.8x51mm.glb` | 71.8 × ⌀12.0 mm | ~5k |
| 5.45×39mm 7N6-style round | `export/round_5.45x39mm.glb` | 57.0 × ⌀10.0 mm | ~5k |

- `weapons.blend` — the full scene: source models, profile board, studio set,
  cartridge macro set, lights and cameras.
- `renders/`
  - `sig_m7.png`, `ak12.png` — studio shots, cartridges at true scale
  - `sig_m7_detail.png`, `ak12_detail.png` — receiver close-ups
  - `lineup.png` — orthographic profile board (large cartridge shown ×3)
  - `cartridges.png` — both rounds at true relative scale

![SIG M7](renders/sig_m7.png)
![AK-12](renders/ak12.png)

## What is modelled

**SIG M7** — chamfered upper with rail ledge, ejection-port boss and closed
door, brass deflector, side and rear charging handles, lower with the curved
rear parting line, flared magwell, fenced magazine release, ambidextrous
selector, QD sockets, stippled grip with front-strap grooves, 20-round
magazine with witness holes and slanted floorplate, skeletonised M-LOK
handguard (five rows of cuts), gas block and piston visible through the
slots, knurled suppressor collar, folding/collapsing stock with release lever,
sling slot and ribbed butt pad, folded back-up sights, XM157-style optic with
cantilever mount.

**AK-12** — stamped receiver with trunnion plates, rivets and magazine dimple,
railed top cover with the bolt carrier and charging handle in the port, ramped
rear aperture sight, selector with thumb paddle and АВ/ОД markings, vented
upper and grooved lower handguards with top, bottom and side rails, fluted gas
tube, gas block with hooded front sight, bayonet and rod lugs, quick-detach
muzzle brake with crown, waffle-pattern magazine with round-count windows,
grooved grip, telescoping side-folding stock with position rail and ribbed
butt pad.

## Conventions

- Real-world scale, metres. In Blender: **+X = muzzle, +Z = up, +Y = shooter's
  left**; origin on the bore axis at the rear face of the receiver. glTF files
  are exported Y-up as usual. The rounds lie along +X with the case head at the
  origin.
- Each rifle is a root empty with named parts (`M7_magazine`, `M7_trigger`,
  `AK12_bolt_carrier`, `AK12_selector`, `M7_optic_*`, …) so magazines, stocks,
  charging handles, the suppressor and the optic can be animated, swapped or
  hidden.
- **Materials.** The glTF exports carry plain PBR values (base colour /
  metallic / roughness, no textures). The renders and `weapons.blend` use
  procedural Cycles finishes from `shading.py`: mottled anodising, edge wear
  down to bare metal, crevice grime, moulded-polymer grain and grip stippling,
  lengthwise marks on the cartridge cases. Those are not baked, so they do not
  travel with the `.glb` files.
- In `weapons.blend` the source collections (`SIG_M7`, `AK_12`, `Cartridges`)
  sit at the origin and are excluded from the view layer; everything on show
  in `Display` is a collection instance or linked copy of them.

## Accuracy

Overall lengths, barrel lengths, cartridge dimensions and the Picatinny rail
profile are to published figures. Rifle proportions and details were measured
off reference photographs (US Army M7 photo; Kalashnikov Concern AK-12 photo),
right side only — left-side details are simplified. Manufacturer logos,
most markings and everything inside the receivers are not modelled. These are
visual assets, not engineering drawings.

## Rebuilding

```bash
pip install bpy pillow
python3 build.py                                   # exports, weapons.blend, final renders
python3 build.py --res 960 --samples 24 --shots lineup --no-export   # quick look test
python3 build.py --shots zoom_m7_rear,zoom_ak_front --flat --no-export  # close inspection views
```

| File | Contents |
|---|---|
| `gunkit.py` | modelling helpers: profile extrusions, lathe, Picatinny rail, slot cutters, booleans, lettering |
| `m7.py`, `ak12.py` | the two rifles, dimensions in millimetres |
| `ammo.py` | the two cartridges |
| `shading.py` | procedural render finishes |
| `build.py` | materials, sets, export, cameras, lights, renders and labels |

Rendering is Cycles on CPU; the six final 1920×1080 stills take roughly half
an hour in total on 4 cores.
