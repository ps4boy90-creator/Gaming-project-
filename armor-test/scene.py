"""M7 vs Level III plate: build the range scene and render the shots."""
import argparse
import os
import sys
from math import radians

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "weapon-models"))

import ammo  # noqa: E402
import figures  # noqa: E402
import gunkit as k  # noqa: E402
import m7  # noqa: E402
import shading  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("--res", type=int, default=1920)
ap.add_argument("--samples", type=int, default=64)
ap.add_argument("--shots", default="wide,shooter,shooter_flash,flight,impact,result")
ap.add_argument("--frames", default="", help="impact frame range a:b (default all)")
ap.add_argument("--flat", action="store_true")
args = ap.parse_args()

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def collection(name):
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    return c


s = k.srgb
M = {
    "coyote_ano": k.material("coyote_anodized", s(108, 80, 50), 0.55, 0.42),
    "coyote_poly": k.material("coyote_polymer", s(140, 108, 72), 0.0, 0.58),
    "coyote_grip": k.material("coyote_grip_texture", s(128, 94, 56), 0.0, 0.7),
    "coyote_mag": k.material("coyote_magazine", s(146, 110, 66), 0.0, 0.5),
    "optic": k.material("optic_anodized", s(138, 122, 96), 0.45, 0.48),
    "optic_cap": k.material("optic_tan", s(176, 142, 84), 0.1, 0.5),
    "steel": k.material("black_steel", s(40, 40, 42), 0.85, 0.42),
    "black_ano": k.material("black_hardware", s(30, 30, 32), 0.7, 0.45),
    "suppressor": k.material("suppressor_cerakote", s(150, 106, 66), 0.2, 0.62),
    "rubber": k.material("rubber", s(22, 22, 22), 0.0, 0.82),
    "lens": k.material("lens", s(40, 90, 120), 1.0, 0.06, coat=1.0, coat_rough=0.02),
    "brass": k.material("brass", s(203, 162, 88), 1.0, 0.27),
    "case_steel": k.material("case_head_stainless", s(196, 197, 200), 1.0, 0.3),
    "copper": k.material("copper_jacket", s(190, 118, 74), 1.0, 0.3),
    "primer": k.material("primer_nickel", s(190, 186, 176), 1.0, 0.3),
    "lead": k.material("lead_core", s(92, 92, 98), 1.0, 0.45),
    "smear": k.material("lead_smear", s(120, 120, 126), 0.5, 0.5),
    "plate_steel": k.material("armor_steel", s(150, 152, 156), 1.0, 0.32),
    "plate": k.material("armor_plate", s(34, 36, 38), 0.0, 0.55),
    "fabric": k.material("carrier_fabric", s(50, 48, 38), 0.0, 0.9),
    "stencil": k.material("stencil_paint", s(205, 205, 198), 0.0, 0.7),
}

FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
M["font"] = bpy.data.fonts.load(FONT) if os.path.exists(FONT) else None

# ------------------------------------------------------------------ cast
BORE = 1360.0            # bore axis and plate-centre height, mm
RANGE = 15000.0          # NIJ rifle test distance, mm
c_m7, c_cast, c_set = (collection(n) for n in ("SIG_M7", "Cast", "Set"))
r_m7 = m7.build(M, c_m7)
r_m7.location = (0, 0, BORE * k.MM)
k.begin("", None, c_cast)
rd68 = ammo.round_68x51(M)
rd68.hide_render = True
bullet = ammo.bullet_68(M)
ghost_a = figures.ghost_material("ghost_shooter", (0.5, 0.78, 1.0))
ghost_b = figures.ghost_material("ghost_target", (0.78, 0.86, 1.0))
shooter = figures.figure("ghost_shooter", figures.shooter_joints(BORE), ghost_a, c_cast, yaw=50, head_yaw=8,
                         feet=((1, 0.12), (0.72, -0.7)))
target = figures.figure("ghost_target", figures.target_joints(RANGE + 130, BORE), ghost_b, c_cast, yaw=0)
plate, carrier = figures.armor(RANGE, BORE, M, c_cast)
if not args.flat:
    shading.metal(M["coyote_ano"], (0.55, 0.47, 0.36, 1), wear=0.6, mottle=0.2, grime=0.55)
    for key in ("black_ano", "steel"):
        shading.metal(M[key], (0.33, 0.32, 0.31, 1), wear=0.45, mottle=0.1, grime=0.3)
    shading.metal(M["suppressor"], (0.3, 0.24, 0.18, 1), wear=0.35, mottle=0.22, grain=0.5, wear_rough=0.5)
    shading.metal(M["optic"], (0.55, 0.47, 0.36, 1), wear=0.5, mottle=0.1, grain=0.35, wear_rough=0.4)
    for key in ("coyote_poly", "coyote_mag"):
        shading.polymer(M[key])
    shading.polymer(M["coyote_grip"], stipple=0.9, polish=0.3)
    shading.polymer(M["rubber"], grain=0.8, grain_scale=1500.0, polish=0.15)
    shading.polymer(M["fabric"], grain=1.0, grain_scale=900.0, polish=0.1)
    shading.polymer(M["plate"], grain=0.6, grain_scale=1200.0, polish=0.4)
    shading.drawn(M["copper"], tarnish=0.15, tarnish_col=(0.12, 0.05, 0.03, 1))
    shading.metal(M["plate_steel"], (0.6, 0.6, 0.62, 1), wear=0.2, mottle=0.06, grime=0.2, scratch=0.14)

# ------------------------------------------------------------------ range
k.begin("set_", None, c_set)
floor_mat = k.material("range_floor", s(34, 35, 38), 0.0, 0.55)
wall_mat = k.material("range_wall", s(26, 28, 32), 0.0, 0.85)
line_mat = k.material("lane_line", s(200, 160, 40), 0.0, 0.6)
k.box("floor", -6000, 26000, -5000, 5000, -40, 0, floor_mat, bevel=0)
k.box("back_wall", 21000, 21100, -5000, 5000, 0, 4500, wall_mat, bevel=0)
for y in (-1100, 1100):
    k.box(f"lane_line_{y > 0:d}", -3000, 21000, y - 30, y + 30, 0, 1.5, line_mat, bevel=0)
k.box("firing_line", -60, 0, -1100, 1100, 0, 1.5, line_mat, bevel=0)
if not args.flat:
    shading.concrete(floor_mat)


def look(ob, target_pt):
    ob.rotation_euler = (Vector(target_pt) - ob.location).to_track_quat("-Z", "Y").to_euler()


def area(name, loc, target_pt, size, power, color=(1, 1, 1)):
    d = bpy.data.lights.new(name, "AREA")
    d.shape = "RECTANGLE"
    d.size, d.size_y = size
    d.energy = power
    d.color = color
    ob = bpy.data.objects.new(name, d)
    c_set.objects.link(ob)
    ob.location = loc
    look(ob, target_pt)
    return ob


WARM, COOL = (1.0, 0.94, 0.86), (0.8, 0.89, 1.0)
for i, x in enumerate((0.3, 5.0, 10.0, 15.0)):                       # overhead lane lights
    area(f"lane_light_{i}", (x, 0, 3.4), (x, 0, 0), (1.6, 0.5), 260 if i in (0, 3) else 90, WARM if i == 0 else COOL)
area("shooter_rim", (-1.6, -1.6, 2.2), (0.1, 0, 1.3), (1.2, 0.4), 220, COOL)
area("target_key", (13.2, -1.5, 2.3), (15.05, 0, 1.3), (1.0, 0.8), 170, WARM)
world = bpy.data.worlds.new("world")
world.use_nodes = True
next(n for n in world.node_tree.nodes if n.type == "BACKGROUND").inputs["Color"].default_value = (0.012, 0.014, 0.018, 1)
scene.world = world


def camera(name, loc, aim, lens=50, fstop=None, focus=None):
    d = bpy.data.cameras.new(name)
    d.lens = lens
    d.clip_start, d.clip_end = 0.02, 80
    ob = bpy.data.objects.new(name, d)
    c_set.objects.link(ob)
    ob.location = loc
    look(ob, aim)
    if fstop:
        d.dof.use_dof = True
        d.dof.aperture_fstop = fstop
        d.dof.focus_distance = (Vector(loc) - Vector(focus or aim)).length
    return ob


B = BORE * k.MM
R = RANGE * k.MM

# ------------------------------------------------------------------ extra props
# muzzle flash (suppressed: a short jet), shown only on the firing frame
k.begin("fx_", None, c_cast)
flash_mat = bpy.data.materials.new("muzzle_flash")
flash_mat.use_nodes = True
fb = next(n for n in flash_mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
fb.inputs["Base Color"].default_value = (1, 0.55, 0.2, 1)
fb.inputs["Emission Color"].default_value = (1, 0.62, 0.25, 1)
fb.inputs["Emission Strength"].default_value = 22
flash = k.lathe("muzzle_flash", [(703, 3), (712, 11), (730, 15), (760, 11), (800, 4), (826, 0.5)], flash_mat,
                origin=(0, 0, BORE), bevel=0, segs=24)
flash_light = bpy.data.objects.new("muzzle_flash_light", bpy.data.lights.new("muzzle_flash_light", "POINT"))
flash_light.data.energy, flash_light.data.color = 90, (1, 0.6, 0.3)
flash_light.data.shadow_soft_size = 0.05
flash_light.location = (0.86, -0.05, B + 0.03)
c_cast.objects.link(flash_light)

# cut-away of the plate for the impact close-up: everything on the far side of the bore plane
SEC = {}
t0, t1, t2, t3 = RANGE - 13, RANGE - 10, RANGE - 3, RANGE          # coat | steel | coat
k.begin("section_", None, c_cast)
for name, x0, x1, mat in (("coat_front", t0, t1, M["plate"]), ("steel", t1, t2, M["plate_steel"]),
                          ("coat_back", t2, t3, M["plate"]), ("carrier", t3, t3 + 14, M["fabric"])):
    SEC[name] = k.box(name, x0, x1, 0, 125 if name != "carrier" else 146, BORE - 150, BORE + 150, mat, bevel=0.4)
SEC["coat_front_hit"] = k.box("coat_front_hit", t0, t1, 0, 125, BORE - 150, BORE + 150, M["plate"], bevel=0.4)
k.cut(SEC["coat_front_hit"], [k.lathe("c", [(t0 - 2, 13.5), (t1 + 0.1, 8.5)], raw=True, origin=(0, 0, BORE), segs=32)])
SEC["steel_hit"] = k.box("steel_hit", t1, t2, 0, 125, BORE - 150, BORE + 150, M["plate_steel"], bevel=0.4)
k.cut(SEC["steel_hit"], [k.lathe("c", [(t1 - 1, 7.5), (t1 + 0.6, 5.5), (t1 + 1.3, 0.3)], raw=True,
                                 origin=(0, 0, BORE), segs=32)])
SEC["splat"] = k.lathe("splat", [(t1 - 0.7, 8.4), (t1 + 0.1, 7.6), (t1 + 1.25, 0.3)], M["smear"],
                       origin=(0, 0, BORE), bevel=0, segs=32)

# fragments for the impact: (object, direction, speed mm/frame, hot?)
import random  # noqa: E402
random.seed(7)
FRAGS = []
frag_mats = []
for nm, col, em in (("frag_lead", (0.42, 0.42, 0.45, 1), (1, 0.75, 0.45, 1)), ("frag_copper", (0.6, 0.3, 0.16, 1), (1, 0.6, 0.3, 1)),
                    ("frag_coat", (0.02, 0.02, 0.02, 1), None)):
    fm = k.material(nm, col, 1.0 if em else 0.0, 0.4)
    if em:
        fbs = next(n for n in fm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        fbs.inputs["Emission Color"].default_value = em
    frag_mats.append(fm)
k.begin("frag_", None, c_cast)
for i in range(240):
    kind = random.choices((0, 1, 2), (5, 3, 3))[0]
    r = random.uniform(0.18, 0.75) * (1.5 if kind == 2 else 1.0)
    ob = k.lathe(f"{i}", [(-r, 0.0), (-r * 0.5, r * 0.8), (r * 0.6, r * 0.9), (r * 1.3, 0.0)], frag_mats[kind],
                 bevel=0, segs=12)
    ang = random.uniform(0, 6.283)
    back = random.uniform(0.04, 0.6)
    d = Vector((-back, cos_ := __import__("math").cos(ang), __import__("math").sin(ang))).normalized()
    FRAGS.append((ob, d, random.uniform(3.5, 13.0), kind))
    ob.rotation_euler = (random.uniform(0, 6), random.uniform(0, 6), random.uniform(0, 6))

# impact scar on the whole plate, for the result shot
k.begin("scar_", None, c_cast)
star = []
for i in range(44):
    a = i / 44 * 6.2832
    rr = random.uniform(13, 30) if i % 2 else random.uniform(8, 12)
    star.append((rr * __import__("math").cos(a), rr * __import__("math").sin(a)))
scar_splash = k._mk(k._prism_bm(star, t0 - 0.5, t0 + 0.2, "YZ"), "lead_splash", M["smear"], bevel=0,
                    xf=__import__("mathutils").Matrix.Translation((0, 0, BORE)))
scar_core = k.lathe("bare_steel", [(t0 - 0.9, 8.5), (t0 + 0.3, 8.5)], M["plate_steel"], origin=(0, 0, BORE),
                    bevel=0.3, segs=32)
SCAR = [scar_splash, scar_core]

CAMS = {
    "wide": camera("cam_wide", (-2.9, -2.2, 1.8), (5.0, 0.35, 1.15), lens=36),
    "shooter": camera("cam_shooter", (1.55, -1.55, 1.42), (0.12, 0.02, B - 0.03), lens=60, fstop=5.6),
    "flight": camera("cam_flight", (7.0, -0.2, B + 0.004), (7.0, 0, B), lens=100, fstop=8),
    "impact": camera("cam_impact", (R - 0.046, -0.42, B), (R - 0.046, 0, B), lens=105),
    "result": camera("cam_target", (13.6, -1.0, 1.42), (15.0, 0.0, 1.3), lens=70, fstop=5.6),
}
area("impact_fill", (R - 0.35, -0.7, B + 0.35), (R - 0.02, 0, B), (0.5, 0.4), 28, WARM)
FLIGHT_LIGHTS = [area("flight_key", (6.9, -0.45, B + 0.4), (7.0, 0, B), (0.5, 0.3), 26, WARM),
                 area("flight_rim", (7.15, 0.3, B + 0.25), (7.0, 0, B), (0.4, 0.1), 30, COOL),
                 area("flight_under", (7.0, -0.2, B - 0.3), (7.0, 0, B), (0.4, 0.2), 6, COOL)]
impact_flash = bpy.data.objects.new("impact_flash", bpy.data.lights.new("impact_flash", "POINT"))
impact_flash.data.color = (1, 0.72, 0.4)
impact_flash.data.shadow_soft_size = 0.01
impact_flash.location = (R - 0.02, -0.02, B)
c_cast.objects.link(impact_flash)

scene.render.engine = "CYCLES"
cy = scene.cycles
cy.device = "CPU"
cy.samples = args.samples
cy.use_adaptive_sampling = True
cy.adaptive_threshold = 0.02
cy.use_denoising = True
cy.denoiser = "OPENIMAGEDENOISE"
cy.max_bounces = 6
cy.transparent_max_bounces = 16
cy.caustics_reflective = cy.caustics_refractive = False
cy.sample_clamp_indirect = 8
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.render.resolution_x = args.res
scene.render.resolution_y = int(args.res * 9 / 16)
scene.render.image_settings.file_format = "PNG"
OUT = os.path.join(HERE, "frames")
os.makedirs(OUT, exist_ok=True)

FULL_ARMOR = [plate, *carrier]
SECTION = list(SEC.values())
FRAG_OBS = [f[0] for f in FRAGS]
FX = [flash, flash_light, impact_flash, bullet, *SCAR, *SECTION, *FRAG_OBS, *FLIGHT_LIGHTS]
N_IMPACT, T_HIT = 78, 24                     # impact shot length and contact frame


def show(*visible, armor=True):
    for o in FX:
        o.hide_render = o not in visible
    for o in FULL_ARMOR:
        o.hide_render = not armor


def render(name):
    scene.render.filepath = os.path.join(OUT, f"{name}.png")
    bpy.ops.render.render(write_still=True)
    print("[render]", scene.render.filepath, flush=True)


def place_bullet(tip_x, squash=0.0):
    bullet.location = (tip_x, 0, B)
    bullet.scale = (1 - 0.94 * squash, 1 + 1.7 * squash, 1 + 1.7 * squash)


from math import exp  # noqa: E402


def impact_frame(f):
    hit = f >= T_HIT + 2
    vis = [bullet, impact_flash, SEC["coat_back"], SEC["carrier"],
           SEC["coat_front_hit" if hit else "coat_front"], SEC["steel_hit" if hit else "steel"]]
    t = f - T_HIT
    if t < 0:
        place_bullet((t0 + t * 6.2) * k.MM)
        impact_flash.data.energy = 0
    else:
        u = min(1.0, t / 8.0)
        place_bullet((t0 + 2.6 * u) * k.MM, u)
        impact_flash.data.energy = 7 * exp(-t / 2.2)
        if t >= 8:
            vis.remove(bullet)
            vis.append(SEC["splat"])
        for ob, d, sp, kind in FRAGS:
            tt = max(0.0, t - 0.5)
            dist = sp * (1 - exp(-tt / 22.0)) * 22.0          # drag-limited travel, mm
            p = Vector((t0 - 1.0, 0, BORE)) + d * dist + Vector((0, 0, -0.012 * tt * tt))
            ob.location = p * k.MM
            ob.rotation_euler.x += 0.35
            vis.append(ob)
        for fm in frag_mats[:2]:
            next(n for n in fm.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[
                "Emission Strength"].default_value = 9 * exp(-t / 5.0)
    show(*vis, armor=False)


for shot in args.shots.split(","):
    if shot == "wide":
        scene.camera = CAMS["wide"]
        show()
        render("wide")
    elif shot in ("shooter", "shooter_flash"):
        scene.camera = CAMS["shooter"]
        show(*([flash, flash_light] if shot.endswith("flash") else []))
        render(shot)
    elif shot == "flight":
        scene.camera = CAMS["flight"]
        place_bullet(7.016)
        show(bullet, *FLIGHT_LIGHTS)
        render("flight")
    elif shot == "impact":
        scene.camera = CAMS["impact"]
        a, b = (int(v) for v in args.frames.split(":")) if args.frames else (0, N_IMPACT)
        for f in range(a, b):
            impact_frame(f)
            render(f"impact_{f:03d}")
    elif shot == "result":
        scene.camera = CAMS["result"]
        show(*SCAR)
        render("result")
