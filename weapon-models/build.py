"""Build the SIG M7 and AK-12 models with their cartridges, export and render.

    python3 build.py                      # full build: .blend, .glb, final renders
    python3 build.py --res 960 --samples 24 --shots lineup --no-export   # quick look test

Requires `pip install bpy pillow`. Cycles on CPU.
"""
import argparse
import os
import sys
from math import atan2, cos, radians, sin

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import ak12  # noqa: E402
import ammo  # noqa: E402
import gunkit as k  # noqa: E402
import m7  # noqa: E402
import shading  # noqa: E402

ALL_SHOTS = "lineup,m7,ak12,m7_detail,ak12_detail,rounds"
ap = argparse.ArgumentParser()
ap.add_argument("--res", type=int, default=1920)
ap.add_argument("--samples", type=int, default=160)
ap.add_argument("--shots", default=ALL_SHOTS)
ap.add_argument("--no-export", action="store_true")
ap.add_argument("--flat", action="store_true", help="skip the procedural finishes (fast preview)")
args = ap.parse_args()

ENLARGE = 3.0  # display scale of the "detail" cartridge beside each rifle on the lineup board

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def collection(name):
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    return c


# ------------------------------------------------------------------ materials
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
    "bolt": k.material("bolt_steel", s(96, 96, 98), 1.0, 0.36),
    "suppressor": k.material("suppressor_cerakote", s(150, 106, 66), 0.2, 0.62),
    "rubber": k.material("rubber", s(22, 22, 22), 0.0, 0.82),
    "lens": k.material("lens", s(40, 90, 120), 1.0, 0.06, coat=1.0, coat_rough=0.02),
    "ak_steel": k.material("ak_black_steel", s(28, 28, 30), 0.75, 0.4),
    "ak_tube": k.material("ak_stock_tube", s(26, 26, 28), 0.9, 0.22),
    "ak_poly": k.material("ak_black_polymer", s(21, 21, 22), 0.0, 0.42),
    "ak_mag": k.material("ak_magazine", s(23, 22, 21), 0.0, 0.4),
    "mag_window": k.material("mag_window", s(34, 30, 26), 0.0, 0.08, coat=1.0),
    "paint": k.material("marking_paint", s(190, 190, 186), 0.0, 0.6),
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
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
M["font"] = bpy.data.fonts.load(FONT) if os.path.exists(FONT) else None

# ------------------------------------------------------------------ models (true scale, at the origin)
c_m7, c_ak, c_ammo, c_disp = (collection(n) for n in ("SIG_M7", "AK_12", "Cartridges", "Display"))
r_m7 = m7.build(M, c_m7)
r_ak = ak12.build(M, c_ak)
k.begin("", None, c_ammo)
rd68 = ammo.round_68x51(M)
rd545 = ammo.round_545x39(M)
bpy.context.view_layer.update()


def meshes(root):
    return [root] if root.type == "MESH" else [c for c in root.children if c.type == "MESH"]


def tris(objs):
    dg = bpy.context.evaluated_depsgraph_get()
    n = 0
    for o in objs:
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        n += len(me.loop_triangles)
        ev.to_mesh_clear()
    return n


def local_corners(objs):
    return [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]


SIZE = {}
for name, objs in (("SIG M7", meshes(r_m7)), ("AK-12", meshes(r_ak)), ("6.8x51mm", [rd68]), ("5.45x39mm", [rd545])):
    pts = local_corners(objs)
    d = [(max(p[i] for p in pts) - min(p[i] for p in pts)) * 1000 for i in range(3)]
    SIZE[name] = d
    print(f"[model] {name:10s} parts={len(objs):3d} tris={tris(objs):7d} "
          f"L={d[0]:6.1f} W={d[1]:5.1f} H={d[2]:6.1f} mm")

# ------------------------------------------------------------------ export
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

if not args.flat:
    shading.apply(M)

# The source collections stay at the origin and out of the render; everything
# on show is a collection instance or a linked copy placed in "Display".
for c in (c_m7, c_ak, c_ammo):
    bpy.context.view_layer.layer_collection.children[c.name].exclude = True
PTS = {"m7": local_corners(meshes(r_m7)), "ak": local_corners(meshes(r_ak))}
VERTS = {key: [v.co.copy() for o in meshes(r) for v in o.data.vertices]
         for key, r in (("m7", r_m7), ("ak", r_ak))}


def instance(name, col):
    ob = bpy.data.objects.new(name, None)
    ob.instance_type = "COLLECTION"
    ob.instance_collection = col
    ob.empty_display_size = 0.05
    c_disp.objects.link(ob)
    return ob


def clone(ob, name, loc, rot=(0, 0, 0), scale=1.0):
    c = bpy.data.objects.new(name, ob.data)
    c_disp.objects.link(c)
    for m in ob.modifiers:
        n = c.modifiers.new(m.name, m.type)
        if m.type == "WEIGHTED_NORMAL":
            n.keep_sharp, n.weight = m.keep_sharp, m.weight
    c.location, c.rotation_euler, c.scale = loc, rot, (scale,) * 3
    return c


UP = (0, radians(-90), 0)  # bullet tip up
LEN = {rd68: 0.07176, rd545: 0.057}
RIM = {rd68: 0.006005, rd545: 0.005}
k.begin("display_", None, c_disp)

# ------------------------------------------------------------------ set 1: profile board
BOARD = {"m7": 0.20, "ak": -0.13}
b_m7 = instance("board_SIG_M7", c_m7)
b_ak = instance("board_AK_12", c_ak)
b_m7.location = (0, 0, BOARD["m7"])
b_ak.location = (0, 0, BOARD["ak"])
b68 = clone(rd68, "board_6.8x51mm", (0.330, 0, BOARD["m7"] - 0.150), UP)
b545 = clone(rd545, "board_5.45x39mm", (0.330, 0, BOARD["ak"] - 0.185), UP)
big68 = clone(rd68, "board_6.8x51mm_x3", (0.800, 0, BOARD["m7"] - 0.150), UP, ENLARGE)
big545 = clone(rd545, "board_5.45x39mm_x3", (0.800, 0, BOARD["ak"] - 0.185), UP, ENLARGE)
wall_mat = k.material("wall", s(52, 56, 62), 0.0, 0.8)
wall = k.box("wall", -4000, 4000, 62, 72, -3000, 3000, wall_mat, bevel=0)
board_set = [b_m7, b_ak, b68, b545, big68, big545, wall]

# ------------------------------------------------------------------ set 2: studio floor
ST0 = Vector((0.0, -8.0, 0.0))
floor_mat = k.material("studio_floor", s(30, 30, 32), 0.0, 0.58)
back_mat = k.material("studio_backdrop", s(30, 32, 36), 0.0, 0.9)
floor = k.box("floor", -5000, 5000, -8000 - 5000, -8000 + 5000, -30, 0, floor_mat, bevel=0)
backdrop = k.box("backdrop", -8000, 8000, -8000 + 3200, -8000 + 3210, -30, 5000, back_mat, bevel=0)


def rest_pose(verts, x_support):
    """Tilt about Y and lift so the rifle sits on its two lowest points either
    side of x_support (lower convex hull of the side profile)."""
    pts = sorted({(round(v.x, 5), round(v.z, 5)) for v in verts})
    hull = []
    for p in pts:
        while len(hull) >= 2:
            (x1, z1), (x2, z2) = hull[-2], hull[-1]
            if (x2 - x1) * (p[1] - z1) - (z2 - z1) * (p[0] - x1) <= 0:
                hull.pop()
            else:
                break
        hull.append(p)
    for p, q in zip(hull, hull[1:]):
        if p[0] <= x_support <= q[0]:
            a = atan2(q[1] - p[1], q[0] - p[0])
            lift = -(-p[0] * sin(a) + p[1] * cos(a))
            return a, lift
    raise ValueError("no support edge")


s_m7 = instance("studio_SIG_M7", c_m7)
s_ak = instance("studio_AK_12", c_ak)
for inst, key, xs in ((s_m7, "m7", 0.120), (s_ak, "ak", 0.150)):
    a, lift = rest_pose(VERTS[key], xs)
    inst.rotation_euler = (0, a, 0)
    inst.location = ST0 + Vector((0, 0, lift))
    print(f"[pose] {key}: pitch {a * 57.2958:+.1f} deg, bore height {lift * 1000:.0f} mm")


def scatter(src, tag, spots):
    out = []
    for i, (x, y, yaw) in enumerate(spots):
        if yaw is None:
            out.append(clone(src, f"studio_{tag}_{i}", ST0 + Vector((x, y, 0)), UP))
        else:
            out.append(clone(src, f"studio_{tag}_{i}", ST0 + Vector((x, y, RIM[src])), (0, 0, radians(yaw))))
    return out


SPOTS = [(0.300, -0.105, None), (0.330, -0.128, None), (0.268, -0.140, None),
         (0.392, -0.100, 205), (0.205, -0.175, 20)]
st68 = scatter(rd68, "6.8x51mm", SPOTS)
st545 = scatter(rd545, "5.45x39mm", SPOTS)

# ------------------------------------------------------------------ set 3: cartridge macro
MAC = Vector((0.0, -16.0, 0.0))
slab_mat = k.material("slab", s(40, 42, 46), 0.0, 0.3)
slab = k.box("slab", -600, 600, -16000 - 500, -16000 + 700, -20, 0, slab_mat, bevel=0)
back = k.box("macro_back", -3000, 3000, -16000 + 700, -16000 + 710, -20, 2000, back_mat, bevel=0)
mac68 = clone(rd68, "macro_6.8x51mm", MAC + Vector((-0.016, 0, 0)), UP)
mac545 = clone(rd545, "macro_5.45x39mm", MAC + Vector((0.016, 0, 0)), UP)
lay68 = clone(rd68, "macro_6.8x51mm_lying", MAC + Vector((-0.110, 0.040, RIM[rd68])), (0, 0, radians(28)))
lay545 = clone(rd545, "macro_5.45x39mm_lying", MAC + Vector((0.098, 0.050, RIM[rd545])), (0, 0, radians(162)))
macro_set = [mac68, mac545, lay68, lay545, slab, back]
if not args.flat:
    shading.concrete(floor_mat)
    shading.concrete(slab_mat)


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


WARM, COOL = (1.0, 0.95, 0.88), (0.82, 0.9, 1.0)
BC = Vector((0.28, 0.0, 0.03))
board_lights = [
    area("b_key", BC + Vector((-0.9, -1.7, 1.3)), BC, (1.4, 1.0), 120, WARM),
    area("b_fill", BC + Vector((1.5, -1.9, -0.5)), BC, (1.6, 1.6), 30, COOL),
    area("b_top", BC + Vector((0.0, -0.5, 1.0)), BC + Vector((0, 0, 0.1)), (1.8, 0.2), 70),
    area("b_low", BC + Vector((0.0, -0.7, -0.95)), BC + Vector((0, 0, -0.1)), (1.8, 0.25), 18, COOL),
]
SC = ST0 + Vector((0.24, 0, 0.16))
studio_lights = [
    area("s_key", SC + Vector((-0.55, -1.25, 1.25)), SC, (1.0, 0.7), 150, WARM),
    area("s_rim", SC + Vector((0.5, 1.1, 0.85)), SC + Vector((0, 0, 0.05)), (1.7, 0.22), 85, COOL),
    area("s_top", SC + Vector((0.1, 0.05, 1.3)), SC, (1.6, 0.5), 40),
    area("s_fill", SC + Vector((1.5, -1.3, 0.25)), SC, (1.2, 1.2), 14, COOL),
    area("s_back", ST0 + Vector((0.2, 2.2, 0.6)), ST0 + Vector((0.2, 3.2, 0.9)), (3.0, 1.2), 55, COOL),
]
macro_lights = [
    area("m_key", MAC + Vector((-0.35, -0.35, 0.45)), MAC + Vector((0, 0, 0.03)), (0.5, 0.4), 22, WARM),
    area("m_fill", MAC + Vector((0.5, -0.5, 0.2)), MAC + Vector((0, 0, 0.03)), (0.6, 0.6), 8, COOL),
    area("m_rim", MAC + Vector((0.15, 0.45, 0.3)), MAC + Vector((0, 0, 0.03)), (0.5, 0.2), 14),
]

world = bpy.data.worlds.new("world")
world.use_nodes = True
bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs["Color"].default_value = (0.03, 0.033, 0.04, 1)
bg.inputs["Strength"].default_value = 1.0
scene.world = world


# ------------------------------------------------------------------ cameras
def camera(name, ortho=False, lens=70, fstop=None):
    d = bpy.data.cameras.new(name)
    d.lens = lens
    d.clip_start, d.clip_end = 0.01, 60
    if ortho:
        d.type = "ORTHO"
    if fstop:
        d.dof.use_dof = True
        d.dof.aperture_fstop = fstop
    ob = bpy.data.objects.new(name, d)
    c_disp.objects.link(ob)
    return ob


def world_pts(inst, key):
    bpy.context.view_layer.update()
    return [inst.matrix_world @ p for p in PTS[key]]


def obj_pts(obs):
    bpy.context.view_layer.update()
    return [o.matrix_world @ Vector(c) for o in obs for c in o.bound_box]


def fit(cam, pts, direction, margin=1.1):
    """Aim along -direction and back off until every point is in frame."""
    centre = sum(pts, Vector()) / len(pts)
    cam.location = centre + Vector(direction).normalized() * 3
    look(cam, centre)
    bpy.context.view_layer.update()
    loc, scale = cam.camera_fit_coords(bpy.context.evaluated_depsgraph_get(), [c for p in pts for c in p])
    if cam.data.type == "ORTHO":
        cam.location = loc
        cam.data.ortho_scale = scale * margin
    else:
        view = (centre - Vector(loc)).normalized()
        cam.location = Vector(loc) - view * (centre - Vector(loc)).length * (margin - 1)
    bpy.context.view_layer.update()


def sph(yaw, pitch):
    y, p = radians(yaw), radians(pitch)
    return (sin(y) * cos(p), -cos(y) * cos(p), sin(p))


scene.render.resolution_x = args.res
scene.render.resolution_y = int(args.res * 9 / 16)

cam_line = camera("cam_lineup", ortho=True)
fit(cam_line, world_pts(b_m7, "m7") + world_pts(b_ak, "ak") + obj_pts([big68, big545]), (0, -1, 0), 1.16)

CAMS = {}
for key, inst, rounds, focus_x, det_at in (("m7", s_m7, st68, 0.15, (0.205, -0.05, 0.072, 0.90)),
                                           ("ak12", s_ak, st545, 0.13, (0.185, -0.05, 0.088, 1.06))):
    pkey = "m7" if key == "m7" else "ak"
    cam = camera(f"cam_{key}", lens=85, fstop=11)
    fit(cam, world_pts(inst, pkey) + obj_pts(rounds), sph(27, 9), 1.06)
    focus = ST0 + Vector((focus_x, -0.03, 0.17))
    cam.data.dof.focus_distance = (cam.location - focus).length
    CAMS[key] = cam
    det = camera(f"cam_{key}_detail", lens=70, fstop=16)
    target = ST0 + Vector(det_at[:3])
    det.location = target + Vector(sph(24, 11)) * det_at[3]
    look(det, target)
    det.data.dof.focus_distance = (det.location - (ST0 + Vector((0.18, -0.05, 0.10)))).length
    CAMS[key + "_detail"] = det

cam_mac = camera("cam_rounds", lens=90, fstop=11)
cam_mac.location = MAC + Vector((0.08, -0.52, 0.10))
look(cam_mac, MAC + Vector((-0.012, 0, 0.043)))
cam_mac.data.dof.focus_distance = (cam_mac.location - MAC).length

# ------------------------------------------------------------------ render setup
scene.render.engine = "CYCLES"
cy = scene.cycles
cy.device = "CPU"
cy.samples = args.samples
cy.use_adaptive_sampling = True
cy.adaptive_threshold = 0.015
cy.use_denoising = True
cy.denoiser = "OPENIMAGEDENOISE"
cy.max_bounces = 6
cy.caustics_reflective = cy.caustics_refractive = False
cy.sample_clamp_indirect = 8
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.view_settings.exposure = -0.2
scene.render.image_settings.file_format = "PNG"

studio_base = [floor, backdrop]
SHOTS = {
    "lineup": (cam_line, board_set, board_lights, "lineup.png"),
    "m7": (CAMS["m7"], [s_m7, *st68, *studio_base], studio_lights, "sig_m7.png"),
    "ak12": (CAMS["ak12"], [s_ak, *st545, *studio_base], studio_lights, "ak12.png"),
    "m7_detail": (CAMS["m7_detail"], [s_m7, *st68, *studio_base], studio_lights, "sig_m7_detail.png"),
    "ak12_detail": (CAMS["ak12_detail"], [s_ak, *st545, *studio_base], studio_lights, "ak12_detail.png"),
    "rounds": (cam_mac, macro_set, macro_lights, "cartridges.png"),
}
# close orthographic inspection views of each half of each rifle (not part of the default set)
for key, zc in (("m7", BOARD["m7"]), ("ak", BOARD["ak"])):
    for half, (x0, x1) in (("rear", (-0.245, 0.285)), ("front", (0.225, 0.755))):
        c = camera(f"cam_zoom_{key}_{half}", ortho=True)
        c.location = ((x0 + x1) / 2, -3, zc - 0.03)
        c.rotation_euler = (radians(90), 0, 0)
        c.data.ortho_scale = x1 - x0
        SHOTS[f"zoom_{key}_{half}"] = (c, board_set, board_lights, f"zoom_{key}_{half}.png")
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


u = args.res / 1920.0
INK, DIM, ACC = (236, 238, 242, 255), (176, 182, 192, 255), (229, 178, 60, 255)
SHOWN = [o for o in bpy.data.objects if o.users_collection and o.users_collection[0] is c_disp]

for shot in args.shots.split(","):
    cam, visible, lights, fname = SHOTS[shot]
    vis = set(visible) | set(lights)
    for o in SHOWN:
        if o.type != "CAMERA":
            o.hide_render = o not in vis
    scene.camera = cam
    path = os.path.join(OUT, fname)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    items = []
    H = scene.render.resolution_y
    if shot == "lineup":
        for root_z, title, sub, cal, big, small in (
                (BOARD["m7"], "SIG M7", f"MCX-SPEAR  ·  13 in barrel  ·  {SIZE['SIG M7'][0]:.0f} mm",
                 "6.8×51mm", big68, b68),
                (BOARD["ak"], "AK-12", f"6P70  ·  415 mm barrel  ·  {SIZE['AK-12'][0]:.0f} mm",
                 "5.45×39mm", big545, b545)):
            x, y = px(cam, (-0.235, 0, root_z + (0.118 if title == "SIG M7" else 0.105)))
            items.append((x, y, title, 44 * u, "b", "ls", INK))
            items.append((x, y + 30 * u, sub, 17 * u, "m", "ls", DIM))
            x, y = px(cam, (0.84, 0, big.location.z + 0.06))
            items.append((x, y, cal, 30 * u, "b", "ls", ACC))
            items.append((x, y + 26 * u, f"shown ×{ENLARGE:g}", 16 * u, "m", "ls", DIM))
            x, y = px(cam, (small.location.x + 0.016, 0, small.location.z + 0.012))
            items.append((x, y, "1:1", 16 * u, "m", "ls", DIM))
    elif shot == "rounds":
        for ob, t, c in ((mac68, "6.8×51mm", "SIG M7  ·  71.8 mm"), (mac545, "5.45×39mm", "AK-12  ·  57.0 mm")):
            x, y = px(cam, ob.location + Vector((0, 0, LEN[rd68 if ob is mac68 else rd545] + 0.008)))
            items.append((x, y - 24 * u, t, 28 * u, "b", "ms", INK))
            items.append((x, y, c, 16 * u, "m", "ms", DIM))
    elif not shot.startswith("zoom"):
        t, c = (("SIG M7", "6.8×51mm") if shot.startswith("m7") else ("AK-12", "5.45×39mm"))
        items.append((56 * u, H - 70 * u, t, 44 * u, "b", "ls", INK))
        items.append((56 * u, H - 40 * u, f"{c}  ·  cartridges at true scale", 18 * u, "m", "ls", ACC))
    label(path, items)
    print("[render]", path)

# ------------------------------------------------------------------ save scene
for o in SHOWN:
    o.hide_render = False
scene.camera = cam_line
if not args.no_export:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "weapons.blend"), compress=True)
    print("[saved] weapons.blend")
