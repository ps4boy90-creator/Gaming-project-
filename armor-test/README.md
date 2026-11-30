# M7 vs Level III armour — 20-second ballistics clip

A translucent "ghost" shooter fires the SIG M7 down a 15 m lane at a second
ghost figure wearing a Level III plate carrier. The clip follows the 6.8×51mm
full-metal-jacket bullet in slow motion into a cut-away of the plate.

- **Output:** `m7_vs_level3.mp4` — 1920×1080, 24 fps, about 20 s, H.264 + AAC
- **Shots:** lane establishing shot → shooter fires → bullet in flight →
  cut-away impact (78 rendered frames) → result on the plate with the verdict

## The verdict, and where it comes from

**Shown in the clip: the plate stops the bullet.** This is an estimate from
comparable published tests, not a measured result — nobody has published a
test of a lead-core 6.8×51 FMJ against a Level III plate.

| Fact | Source |
|---|---|
| Level III is certified against one threat: 7.62×51 M80, 9.6 g at 847 m/s | NIJ Standard 0101.06 |
| SIG 135 gr Elite Ball FMJ (lead core, brass case): 2,750 ft/s from 16 in; about 2,600 ft/s (≈790 m/s) from a 13 in barrel | SIG Sauer load data; one independent chronograph video |
| That is about 2,750 J, roughly 20% less than M80 at its test velocity (3,440 J) | computed |
| A certified Level III steel plate stopped faster soft-core 6.8 bullets (113 gr copper at 3,220 ft/s) | Buffman R.A.N.G.E. test, 16 in barrel, 45 ft |
| The Army's steel-penetrator XM1186 round at about 3,120 ft/s went through the same plate | same test |

Caveats that the clip states or implies:

- The 13 in velocity for the FMJ load rests on a single chronograph source.
- None of the US Army's 6.8 rounds is a lead-core FMJ; the FMJ is SIG's
  commercial ball load. The Army general-purpose round behaves very
  differently, which is why the closing card mentions it.
- The plate shown is steel. A polyethylene Level III plate is also expected to
  stop this bullet, with lower confidence — there is no 6.8 test on
  polyethylene at all.
- The impact is an illustration of how a lead-core bullet breaks up on hard
  steel. It is hand-animated, not a physics simulation.

## Rebuilding

```bash
pip install bpy pillow numpy          # plus ffmpeg on the PATH
python3 scene.py --shots wide,shooter,shooter_flash,flight,result --samples 72
python3 scene.py --shots impact --samples 40          # 78 frames, the slow part
python3 edit.py                                        # -> m7_vs_level3.mp4
python3 edit.py --proof 40,118,170,240,420             # layout check stills
```

| File | Contents |
|---|---|
| `figures.py` | ghost figures built from joint positions, ghost material, plate carrier |
| `scene.py` | range, cast, props, cameras, lights and the per-shot renders |
| `edit.py` | camera moves, titles, synthesised sound and the encode |

The rifle, cartridge and finishes come from `../weapon-models`. Rendered
frames go to `frames/` (not committed). Sound is synthesised in `edit.py`;
there is no narration or music.
