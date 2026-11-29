"""Build the SIG M7 and AK-12 models with their cartridges, export and render.

    python3 build.py                      # full build: .blend, .glb, final renders
    python3 build.py --res 960 --samples 24 --shots lineup   # quick look test

Requires `pip install bpy pillow`. Cycles on CPU.
"""
import argparse
import os
import sys
from math import cos, radians, sin

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import ak12  # noqa: E402
import ammo  # noqa: E402
import gunkit as k  # noqa: E402
import m7  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("--res", type=int, default=1920)
ap.add_argument("--samples", type=int, default=96)
ap.add_argument("--shots", default="lineup,m7,ak12,rounds")
ap.add_argument("--no-export", action="store_true")
args = ap.parse_args()

ENLARGE = 3.0  # display scale of the "detail" cartridge beside each rifle

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def collection(name):
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    return c


# ------------------------------------------------------------------ materials
s = k.srgb
M = {
    "coyote_ano": k.material("coyote_anodized", s(112, 80, 46), 0.5, 0.44),
    "coyote_poly": k.material("coyote_polymer", s(128, 96, 60), 0.0, 0.6),
    "coyote_mag": k.material("coyote_magazine", s(132, 98, 58), 0.0, 0.52),
    "optic": k.material("optic_cerakote", s(146, 114, 74), 0.25, 0.55),
    "steel": k.material("black_steel", s(38, 38, 40), 0.85, 0.42),
    "bolt": k.material("bolt_steel", s(120, 120, 122), 1.0, 0.33),
    "suppressor": k.material("suppressor_cerakote", s(146, 108, 72), 0.3, 0.6),
    "rubber": k.material("rubber", s(20, 20, 20), 0.0, 0.85),
    "lens": k.material("lens", s(40, 90, 120), 1.0, 0.06, coat=1.0, coat_rough=0.02),
    "ak_steel": k.material("ak_black_steel", s(44, 44, 47), 0.8, 0.4),
    "ak_poly": k.material("ak_black_polymer", s(34, 34, 36), 0.0, 0.52),
    "ak_mag": k.material("ak_magazine", s(38, 38, 40), 0.0, 0.46),
    "brass": k.material("brass", s(203, 162, 88), 1.0, 0.27),
    "case_steel": k.material("case_head_stainless", s(196, 197, 200), 1.0, 0.3),
    "copper": k.material("copper_jacket", s(190, 118, 74), 1.0, 0.3),
    "tip_steel": k.material("penetrator_steel", s(70, 72, 76), 1.0, 0.35),
    "primer": k.material("primer_nickel", s(190, 186, 176), 1.0, 0.3),
    "lacquer": k.material("lacquered_steel", s(74, 84, 62), 0.6, 0.38, coat=0.6, coat_rough=0.2),
    "copper_wash": k.material("copper_washed_jacket", s(176, 104, 66), 1.0, 0.32),
    "primer_brass": k.material("primer_brass", s(196, 158, 92), 1.0, 0.3),
    "sealant": k.material("sealant_red", s(150, 22, 26), 0.0, 0.45),
}

# ------------------------------------------------------------------ models
c_m7, c_ak, c_ammo, c_disp = (collection(n) for n in ("SIG_M7", "AK_12", "Cartridges", "Display"))
r_m7 = m7.build(M, c_m7)
r_ak = ak12.build(M, c_ak)
k.begin("", None, c_ammo)
rd68 = ammo.round_68x51(M)
rd545 = ammo.round_545x39(M)


def tris(objs):
    dg = bpy.context.evaluated_depsgraph_get()
    n = 0
    for o in objs:
        if o.type == "MESH":
            me = o.evaluated_get(dg).to_mesh()
            me.calc_loop_triangles()
            n += len(me.loop_triangles)
            o.evaluated_get(dg).to_mesh_clear()
    return n


def extent(objs):
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in objs:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, w))
            hi = Vector(map(max, hi, w))
    return lo, hi


bpy.context.view_layer.update()
for name, objs in (("SIG M7", r_m7.children), ("AK-12", r_ak.children),
                   ("6.8x51mm", [rd68]), ("5.45x39mm", [rd545])):
    lo, hi = extent(objs)
    d = (hi - lo) * 1000
    print(f"[model] {name:10s} parts={len(objs):3d} tris={tris(objs):7d} "
          f"L={d.x:6.1f} W={d.y:5.1f} H={d.z:6.1f} mm")

# ------------------------------------------------------------------ export (true scale, at origin)
if not args.no_export:
    os.makedirs(os.path.join(HERE, "export"), exist_ok=True)

    def export(objs, fname):
        for o in bpy.data.objects:
            o.select_set(False)
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "export", fname),
                                  use_selection=True, export_apply=True)

    export([r_m7, *r_m7.children], "sig_m7.glb")
    export([r_ak, *r_ak.children], "ak12.glb")
    export([rd68], "round_6.8x51mm.glb")
    export([rd545], "round_5.45x39mm.glb")

# ------------------------------------------------------------------ display board
# Rifles hang in the XZ plane in front of a wall; camera looks along +Y.
r_m7.location = (0, 0, 0.20)
r_ak.location = (0, 0, -0.12)
UP = (0, radians(-90), 0)  # bullet tip up


def place(ob, x, z, scale=1.0):
    ob.location = (x, 0, z)
    ob.rotation_euler = UP
    ob.scale = (scale,) * 3


def clone(ob, name):
    c = bpy.data.objects.new(name, ob.data)
    c_disp.objects.link(c)
    for m in ob.modifiers:
        n = c.modifiers.new(m.name, m.type)
        if m.type == "WEIGHTED_NORMAL":
            n.keep_sharp, n.weight = m.keep_sharp, m.weight
    return c


place(rd68, 0.330, 0.20 - 0.150)             # true scale, under the handguard
place(rd545, 0.330, -0.12 - 0.190)
big68 = clone(rd68, "display_6.8x51mm_x3")
big545 = clone(rd545, "display_5.45x39mm_x3")
place(big68, 0.790, 0.20 - 0.150, ENLARGE)
place(big545, 0.790, -0.12 - 0.190, ENLARGE)

k.begin("display_", None, c_disp)
wall_mat = k.material("wall", s(34, 40, 50), 0.0, 0.75)
wall = k.box("wall", -4000, 4000, 90, 100, -3000, 3000, wall_mat, bevel=0)

# macro set for the cartridge close-up, well away from the board
MAC = Vector((0.0, -6.0, 0.0))
slab_mat = k.material("slab", s(30, 33, 38), 0.0, 0.28)
slab = k.box("slab", -600, 600, -6000 - 500, -6000 + 700, -20, 0, slab_mat, bevel=0)
back = k.box("macro_back", -3000, 3000, -6000 + 700, -6000 + 710, -20, 2000, wall_mat, bevel=0)
mac68 = clone(rd68, "display_macro_6.8x51mm")
mac545 = clone(rd545, "display_macro_5.45x39mm")
for ob, x in ((mac68, -0.016), (mac545, 0.016)):
    ob.location = MAC + Vector((x, 0, 0))
    ob.rotation_euler = UP
lay68 = clone(rd68, "display_macro_6.8x51mm_lying")
lay545 = clone(rd545, "display_macro_5.45x39mm_lying")
lay68.location = MAC + Vector((-0.110, 0.040, 0.006005))
lay68.rotation_euler = (0, 0, radians(28))
lay545.location = MAC + Vector((0.098, 0.050, 0.005))
lay545.rotation_euler = (0, 0, radians(162))


# ------------------------------------------------------------------ lights
def look(ob, target):
    ob.rotation_euler = (Vector(target) - ob.location).to_track_quat("-Z", "Y").to_euler()


def area(name, loc, target, size, power, color=(1, 1, 1)):
    d = bpy.data.lights.new(name, "AREA")
    d.shape = "RECTANGLE"
    d.size, d.size_y = size
    d.energy = power
    d.color = color
    ob = bpy.data.objects.new(name, d)
    c_disp.objects.link(ob)
    ob.location = loc
    look(ob, target)
    return ob


BC = Vector((0.28, 0.0, 0.0))  # board centre
board_lights = [
    area("key", BC + Vector((-0.9, -1.7, 1.3)), BC, (1.4, 1.0), 95, (1.0, 0.96, 0.9)),
    area("fill", BC + Vector((1.5, -1.9, -0.5)), BC, (1.6, 1.6), 24, (0.85, 0.92, 1.0)),
    area("top_strip", BC + Vector((0.0, -0.45, 0.95)), BC + Vector((0, 0, 0.1)), (1.8, 0.2), 60),
    area("low_strip", BC + Vector((0.0, -0.6, -0.9)), BC + Vector((0, 0, -0.1)), (1.8, 0.25), 14,
         (0.8, 0.9, 1.0)),
]
macro_lights = [
    area("m_key", MAC + Vector((-0.35, -0.35, 0.45)), MAC + Vector((0, 0, 0.03)), (0.5, 0.4), 22,
         (1.0, 0.96, 0.9)),
    area("m_fill", MAC + Vector((0.5, -0.5, 0.2)), MAC + Vector((0, 0, 0.03)), (0.6, 0.6), 8,
         (0.85, 0.92, 1.0)),
    area("m_rim", MAC + Vector((0.15, 0.45, 0.3)), MAC + Vector((0, 0, 0.03)), (0.5, 0.2), 14),
]

world = bpy.data.worlds.new("world")
world.use_nodes = True
bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs["Color"].default_value = (0.05, 0.06, 0.075, 1)
bg.inputs["Strength"].default_value = 1.0
scene.world = world

# ------------------------------------------------------------------ cameras
def camera(name, ortho=False, lens=70):
    d = bpy.data.cameras.new(name)
    d.lens = lens
    d.clip_start, d.clip_end = 0.01, 50
    if ortho:
        d.type = "ORTHO"
    ob = bpy.data.objects.new(name, d)
    c_disp.objects.link(ob)
    return ob


def corners(objs):
    pts = []
    for o in objs:
        for c in o.bound_box:
            pts.append(o.matrix_world @ Vector(c))
    return pts


def fit(cam, objs, direction, margin=1.12, target=None):
    """Aim along -direction and back off until every bbox corner is in frame."""
    bpy.context.view_layer.update()
    pts = corners(objs)
    centre = target or sum(pts, Vector()) / len(pts)
    cam.location = centre + Vector(direction).normalized() * 3
    look(cam, centre)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    flat = [c for p in pts for c in p]
    loc, scale = cam.camera_fit_coords(dg, flat)
    cam.location = loc
    if cam.data.type == "ORTHO":
        cam.data.ortho_scale = scale * margin
    else:
        back = (Vector(loc) - centre)
        cam.location = centre + back * margin + (Vector(loc) - centre - back)
    bpy.context.view_layer.update()


def meshes(*roots):
    out = []
    for r in roots:
        out += [r] if r.type == "MESH" else [c for c in r.children if c.type == "MESH"]
    return out


scene.render.resolution_x = args.res
scene.render.resolution_y = int(args.res * 9 / 16)

cam_line = camera("cam_lineup", ortho=True)
fit(cam_line, meshes(r_m7, r_ak, big68, big545), (0, -1, 0), margin=1.16)
cam_m7 = camera("cam_m7", lens=75)
fit(cam_m7, meshes(r_m7, big68), (sin(radians(30)) * cos(radians(9)), -cos(radians(30)) * cos(radians(9)),
                                  sin(radians(9))), margin=1.10)
cam_ak = camera("cam_ak12", lens=75)
fit(cam_ak, meshes(r_ak, big545), (sin(radians(30)) * cos(radians(9)), -cos(radians(30)) * cos(radians(9)),
                                   sin(radians(9))), margin=1.10)
cam_mac = camera("cam_rounds", lens=90)
cam_mac.location = MAC + Vector((0.08, -0.52, 0.10))
look(cam_mac, MAC + Vector((-0.012, 0, 0.043)))
cam_mac.data.dof.use_dof = True
cam_mac.data.dof.focus_distance = (cam_mac.location - MAC).length
cam_mac.data.dof.aperture_fstop = 11

# ------------------------------------------------------------------ render setup
scene.render.engine = "CYCLES"
cy = scene.cycles
cy.device = "CPU"
cy.samples = args.samples
cy.use_adaptive_sampling = True
cy.adaptive_threshold = 0.02
cy.use_denoising = True
cy.denoiser = "OPENIMAGEDENOISE"
cy.max_bounces = 6
cy.caustics_reflective = cy.caustics_refractive = False
cy.sample_clamp_indirect = 8
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.view_settings.exposure = -0.35
scene.render.image_settings.file_format = "PNG"

m7_set = meshes(r_m7) + [rd68, big68]
ak_set = meshes(r_ak) + [rd545, big545]
macro_set = [mac68, mac545, lay68, lay545, slab, back]
SHOTS = {
    "lineup": (cam_line, m7_set + ak_set + [wall], board_lights),
    "m7": (cam_m7, meshes(r_m7) + [big68, wall], board_lights),
    "ak12": (cam_ak, meshes(r_ak) + [big545, wall], board_lights),
    "rounds": (cam_mac, macro_set, macro_lights),
}
OUT = os.path.join(HERE, "renders")
os.makedirs(OUT, exist_ok=True)


def px(cam, world_pt):
    v = world_to_camera_view(scene, cam, Vector(world_pt))
    return v.x * scene.render.resolution_x, (1 - v.y) * scene.render.resolution_y


def label(path, items):
    """items: (x, y, text, size_px, weight, anchor, rgba)"""
    from PIL import Image, ImageDraw, ImageFont
    im = Image.open(path).convert("RGBA")
    ov = Image.new("RGBA", im.size, (0, 0, 0, 0))
    dr = ImageDraw.Draw(ov)
    f = {"b": "/usr/share/fonts/opentype/inter/Inter-Bold.otf",
         "m": "/usr/share/fonts/opentype/inter/Inter-Medium.otf"}
    for x, y, text, size, weight, anchor, col in items:
        try:
            font = ImageFont.truetype(f[weight], int(size))
        except OSError:
            font = ImageFont.load_default(int(size))
        dr.text((x, y), text, font=font, fill=col, anchor=anchor)
    Image.alpha_composite(im, ov).convert("RGB").save(path)


W = args.res
u = W / 1920.0
INK, DIM, ACC = (236, 238, 242, 255), (170, 178, 190, 255), (229, 178, 60, 255)

for shot in args.shots.split(","):
    cam, visible, lights = SHOTS[shot]
    vis = set(visible) | set(lights)
    for o in bpy.data.objects:
        o.hide_render = o.type in ("MESH", "LIGHT") and o not in vis
    scene.camera = cam
    path = os.path.join(OUT, {"lineup": "lineup.png", "m7": "sig_m7.png", "ak12": "ak12.png",
                              "rounds": "cartridges.png"}[shot])
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    items = []
    if shot == "lineup":
        for root_z, title, sub, cal, big, small, small_x in (
                (0.20, "SIG M7", "MCX-SPEAR  ·  13 in barrel  ·  916 mm",
                 "6.8×51mm", big68, rd68, 0.330),
                (-0.12, "AK-12", "6P70  ·  415 mm barrel  ·  940 mm",
                 "5.45×39mm", big545, rd545, 0.330)):
            x, y = px(cam, (-0.245, 0, root_z + (0.115 if title == "SIG M7" else 0.125)))
            items.append((x, y, title, 44 * u, "b", "ls", INK))
            items.append((x, y + 30 * u, sub, 17 * u, "m", "ls", DIM))
            x, y = px(cam, (0.83, 0, big.location.z + 0.06))
            items.append((x, y, cal, 30 * u, "b", "ls", ACC))
            items.append((x, y + 26 * u, f"shown ×{ENLARGE:g}", 16 * u, "m", "ls", DIM))
            x, y = px(cam, (small_x + 0.016, 0, small.location.z + 0.012))
            items.append((x, y, "1:1", 16 * u, "m", "ls", DIM))
    elif shot in ("m7", "ak12"):
        t, c = (("SIG M7", "6.8×51mm") if shot == "m7" else ("AK-12", "5.45×39mm"))
        H = scene.render.resolution_y
        items.append((60 * u, H - 78 * u, t, 52 * u, "b", "ls", INK))
        items.append((60 * u, H - 44 * u, f"{c}  ·  cartridge shown ×{ENLARGE:g}", 20 * u, "m", "ls", ACC))
    elif shot == "rounds":
        for ob, t, c in ((mac68, "6.8×51mm", "SIG M7  ·  71.8 mm"), (mac545, "5.45×39mm", "AK-12  ·  57.0 mm")):
            ln = 0.0718 if ob is mac68 else 0.057
            x, y = px(cam, ob.location + Vector((0, 0, ln + 0.008)))
            items.append((x, y - 24 * u, t, 28 * u, "b", "ms", INK))
            items.append((x, y, c, 16 * u, "m", "ms", DIM))
    label(path, items)
    print("[render]", path)

# ------------------------------------------------------------------ save scene
for o in bpy.data.objects:
    o.hide_render = False
for o in macro_set + macro_lights:
    o.hide_render = True
scene.camera = cam_line
if not args.no_export:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "weapons.blend"), compress=True)
    print("[saved] weapons.blend")
