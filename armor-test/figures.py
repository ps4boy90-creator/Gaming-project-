"""Translucent "ghost" figures and a Level III plate carrier.

Figures are assembled from capsules and ellipsoids between joint positions
(millimetres, +Z up), fused into one skin with a voxel remesh. Each pose is
just a dictionary of joints.
"""
from math import cos, radians, sin

import bmesh
import bpy
from mathutils import Matrix, Vector

import gunkit as k


def _capsule(bm, p0, p1, r0, r1, segs=20):
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    L = d.length
    prof = [(-r0 * cos(radians(t)), r0 * sin(radians(t))) for t in range(0, 91, 15)]
    prof += [(L + r1 * sin(radians(t)), r1 * cos(radians(t))) for t in range(0, 91, 15)]
    sub = k.lathe_bm(bmesh.new(), prof, segs)
    q = Vector((1, 0, 0)).rotation_difference(d.normalized())
    sub.transform(Matrix.Translation(p0) @ q.to_matrix().to_4x4())
    _merge(bm, sub)


def _ellipsoid(bm, c, radii, yaw=0.0, pitch=0.0):
    sub = bmesh.new()
    bmesh.ops.create_uvsphere(sub, u_segments=24, v_segments=14, radius=1.0)
    sub.transform(Matrix.Translation(Vector(c)) @ Matrix.Rotation(radians(yaw), 4, "Z")
                  @ Matrix.Rotation(radians(pitch), 4, "Y") @ Matrix.Diagonal((*radii, 1.0)))
    _merge(bm, sub)


def _merge(bm, sub):
    me = bpy.data.meshes.new("tmp")
    sub.to_mesh(me)
    sub.free()
    bm.from_mesh(me)
    bpy.data.meshes.remove(me)


def ghost_material(name, tint=(0.55, 0.8, 1.0), glow=1.7, core=0.02):
    """See-through body with a bright rim: transparent facing the camera,
    emissive at grazing angles."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    mix = nt.nodes.new("ShaderNodeMixShader")
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    em = nt.nodes.new("ShaderNodeEmission")
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    pw = nt.nodes.new("ShaderNodeMath")
    add = nt.nodes.new("ShaderNodeMath")
    lw.inputs["Blend"].default_value = 0.24
    pw.operation = "POWER"
    pw.inputs[1].default_value = 1.35
    add.operation = "ADD"
    add.use_clamp = True
    add.inputs[1].default_value = core
    em.inputs["Color"].default_value = (*tint, 1)
    em.inputs["Strength"].default_value = glow
    nt.links.new(lw.outputs["Facing"], pw.inputs[0])
    nt.links.new(pw.outputs[0], add.inputs[0])
    nt.links.new(add.outputs[0], mix.inputs[0])
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    m.diffuse_color = (*tint, 0.35)
    return m


def figure(name, J, mat, col, yaw=0.0, head_yaw=None, feet=((1, 0), (1, 0)), voxel=7.0):
    """Build a figure from joints J (mm). `yaw` turns the torso about Z;
    `feet` gives each foot's pointing direction (left, right)."""
    bm = bmesh.new()
    hy = yaw if head_yaw is None else head_yaw
    _ellipsoid(bm, J["head"], (96, 78, 114), hy)
    _ellipsoid(bm, Vector(J["head"]) + Vector((cos(radians(hy)) * 30, sin(radians(hy)) * 30, -62)),
               (62, 56, 62), hy)                                   # jaw
    _capsule(bm, J["neck"], J["head"], 54, 50)
    _ellipsoid(bm, J["chest"], (112, 172, 166), yaw)
    _ellipsoid(bm, J["waist"], (98, 142, 160), yaw)
    _ellipsoid(bm, J["pelvis"], (102, 140, 112), yaw)
    for s in "lr":
        _capsule(bm, J["neck"], J["shoulder_" + s], 52, 58)
        _capsule(bm, J["shoulder_" + s], J["elbow_" + s], 60, 46)
        _capsule(bm, J["elbow_" + s], J["wrist_" + s], 45, 33)
        _capsule(bm, J["wrist_" + s], J["hand_" + s], 34, 40)
        _capsule(bm, J["hip_" + s], J["knee_" + s], 74, 56)
        _capsule(bm, J["knee_" + s], J["ankle_" + s], 60, 42)
        fx, fy = feet[0 if s == "l" else 1]
        a = Vector(J["ankle_" + s])
        heel = Vector((a.x - fx * 55, a.y - fy * 55, 42))
        toe = Vector((a.x + fx * 185, a.y + fy * 185, 34))
        _capsule(bm, heel, toe, 44, 36)
    bm.transform(Matrix.Scale(k.MM, 4))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    me.materials.append(mat)
    rm = ob.modifiers.new("Remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = voxel * k.MM
    rm.use_smooth_shade = True
    sm = ob.modifiers.new("Smooth", "CORRECTIVE_SMOOTH")
    sm.iterations = 12
    sm.factor = 0.7
    sm.use_only_smooth = True
    return ob


def shooter_joints(b):
    """Standing rifle stance, bore axis along +X at height b (mm), rifle
    datum (rear face of the receiver) at x = 0, body bladed 40 degrees."""
    return {
        "head": (-62, 26, b + 58), "neck": (-128, 72, b - 22),
        "chest": (-150, 88, b - 190), "waist": (-182, 100, b - 380), "pelvis": (-205, 108, b - 520),
        "shoulder_r": (-252, -68, b - 62), "elbow_r": (-82, -186, b - 291),
        "wrist_r": (22, -22, b - 128), "hand_r": (62, -4, b - 96),
        "shoulder_l": (-8, 218, b - 62), "elbow_l": (174, 172, b - 259),
        "wrist_l": (300, 28, b - 62), "hand_l": (348, 6, b - 46),
        "hip_l": (-146, 176, b - 540), "knee_l": (-28, 208, 505), "ankle_l": (40, 236, 84),
        "hip_r": (-262, 40, b - 540), "knee_r": (-318, 6, 492), "ankle_r": (-430, -24, 84),
    }


def target_joints(x, h=1360.0):
    """Standing upright at x, facing -X, chest (plate centre) at height h."""
    s = h - 1360
    return {
        "head": (x - 8, 0, 1668 + s), "neck": (x, 0, 1520 + s),
        "chest": (x + 6, 0, 1360 + s), "waist": (x + 4, 0, 1170 + s), "pelvis": (x + 8, 0, 1010 + s),
        "shoulder_r": (x + 4, 212, 1480 + s), "elbow_r": (x + 22, 262, 1200 + s),
        "wrist_r": (x - 18, 286, 960 + s), "hand_r": (x - 30, 288, 880 + s),
        "shoulder_l": (x + 4, -212, 1480 + s), "elbow_l": (x + 22, -262, 1200 + s),
        "wrist_l": (x - 18, -286, 960 + s), "hand_l": (x - 30, -288, 880 + s),
        "hip_l": (x + 8, -98, 990 + s), "knee_l": (x - 2, -108, 530), "ankle_l": (x + 14, -116, 84),
        "hip_r": (x + 8, 98, 990 + s), "knee_r": (x - 2, 108, 530), "ankle_r": (x + 14, 116, 84),
    }


def plate_outline(w=250.0, h=300.0, cut=52.0, drop=70.0):
    """Shooter's-cut rifle plate outline, centred, (across, up)."""
    return k.fillet([(-w / 2, -h / 2, 22), (w / 2, -h / 2, 22), (w / 2, h / 2 - drop, 14),
                     (w / 2 - cut, h / 2, 14), (-w / 2 + cut, h / 2, 14), (-w / 2, h / 2 - drop, 14)], n=4)


def armor(x_front, h, M, col, thickness=13.0):
    """Plate carrier worn by a figure facing -X whose chest front is at
    x_front (mm). Returns (plate, [carrier parts])."""
    k.begin("armor_", None, col)
    parts = []
    t = thickness
    plate = k._mk(k._prism_bm(plate_outline(), x_front - t, x_front, "YZ"), "plate_level_III", M["plate"],
                  bevel=3, segs=3, xf=Matrix.Translation((0, 0, h)))
    front = k._mk(k._prism_bm(plate_outline(292, 342, 60, 78), x_front - 4, x_front + 14, "YZ"),
                  "carrier_front", M["fabric"], bevel=5, segs=3, xf=Matrix.Translation((0, 0, h - 6)))
    parts.append(front)
    # cummerbund: ring round the torso
    ring = k.fillet([(x_front + 2, -172), (x_front + 2, 172), (x_front + 252, 172), (x_front + 252, -172)], 95, n=8)
    inner = k.fillet([(x_front + 12, -160), (x_front + 12, 160), (x_front + 240, 160), (x_front + 240, -160)],
                     88, n=8)
    band = k.prism_z("carrier_cummerbund", ring, h - 150, h - 20, M["fabric"], bevel=3)
    k.cut(band, [k.prism_z("c", inner, h - 300, h + 100, raw=True)])
    parts.append(band)
    for sgn in (1, -1):
        parts.append(k.prism("carrier_strap_%d" % (sgn > 0), k.fillet(
            [(x_front, h + 120), (x_front + 30, h + 212, 30), (x_front + 150, h + 222, 40),
             (x_front + 240, h + 120), (x_front + 228, h + 114), (x_front + 146, h + 208, 36),
             (x_front + 36, h + 198, 26), (x_front + 12, h + 116)], n=4), 62, M["fabric"], y=sgn * 92, bevel=2))
    back = k._mk(k._prism_bm(plate_outline(292, 342, 60, 78), x_front + 236, x_front + 254, "YZ"),
                 "carrier_back", M["fabric"], bevel=5, segs=3, xf=Matrix.Translation((0, 0, h - 6)))
    parts.append(back)
    k.S.prefix = "armor_"
    label = k.text("plate_label", "LEVEL III", 0, 0, 0, 30, M["stencil"], font=M.get("font"))
    label.data.transform(Matrix.Rotation(radians(-90), 4, "Z"))       # lettering faces -X
    lo = [min(v.co[i] for v in label.data.vertices) for i in range(3)]
    hi = [max(v.co[i] for v in label.data.vertices) for i in range(3)]
    label.data.transform(Matrix.Translation(((x_front - t) * k.MM - hi[0] - 0.0002, -(lo[1] + hi[1]) / 2,
                                             (h + 40) * k.MM - (lo[2] + hi[2]) / 2)))
    parts.append(label)
    return plate, parts
