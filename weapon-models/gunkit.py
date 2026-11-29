"""Small hard-surface modelling kit for Blender (bpy as a module).

All geometry is authored in millimetres and scaled to metres when the mesh is
finished. Axes: +X = muzzle, +Z = up, +Y = shooter's left.
"""
import math
from math import radians, sin, cos, tan

import bmesh
import bpy
from mathutils import Matrix, Vector

MM = 0.001


class _State:
    col = None
    parent = None
    prefix = ""


S = _State()


def begin(prefix, parent, col):
    S.prefix, S.parent, S.col = prefix, parent, col


def empty(name, col):
    ob = bpy.data.objects.new(name, None)
    ob.empty_display_size = 0.05
    col.objects.link(ob)
    return ob


# ---------------------------------------------------------------- materials
def srgb(r, g, b):
    def c(v):
        v /= 255.0
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4

    return (c(r), c(g), c(b), 1.0)


def material(name, rgba, metallic=0.0, rough=0.5, coat=0.0, coat_rough=0.15):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = rgba
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Coat Roughness"].default_value = coat_rough
    m.diffuse_color = rgba
    m.metallic = metallic
    m.roughness = rough
    return m


# ---------------------------------------------------------------- 2D helpers
def fillet(pts, r_default=0.0, n=5):
    """Round polygon corners. Each point is (a, b) or (a, b, radius)."""
    out = []
    N = len(pts)
    for i in range(N):
        p = pts[i]
        r = p[2] if len(p) > 2 else r_default
        P = Vector(p[:2])
        if r <= 0:
            out.append((P.x, P.y))
            continue
        u = Vector(pts[i - 1][:2]) - P
        v = Vector(pts[(i + 1) % N][:2]) - P
        lu, lv = u.length, v.length
        u /= lu
        v /= lv
        ang = u.angle(v)
        d = min(r / tan(ang / 2), 0.45 * lu, 0.45 * lv)
        t1, t2 = P + u * d, P + v * d
        for k in range(n + 1):
            t = k / n
            q = (1 - t) ** 2 * t1 + 2 * t * (1 - t) * P + t * t * t2
            out.append((q.x, q.y))
    return out


def stadium(cx, cz, length, width, n=8, rot=0.0):
    """Slot outline (rounded ends). Long axis along the first coordinate,
    optionally turned `rot` degrees in its own plane."""
    r = width / 2
    h = length / 2 - r
    pts = []
    for k in range(n + 1):
        a = -math.pi / 2 + math.pi * k / n
        pts.append((h + r * cos(a), r * sin(a)))
    for k in range(n + 1):
        a = math.pi / 2 + math.pi * k / n
        pts.append((-h + r * cos(a), r * sin(a)))
    c, sn = cos(radians(rot)), sin(radians(rot))
    return [(cx + x * c - z * sn, cz + x * sn + z * c) for x, z in pts]


def rot2(pts, origin, deg):
    """Rotate 2D points about origin (counter-clockwise, degrees)."""
    c, sn = cos(radians(deg)), sin(radians(deg))
    ox, oz = origin
    return [(ox + (x - ox) * c - (z - oz) * sn, oz + (x - ox) * sn + (z - oz) * c) for x, z in pts]


def strip(pts, t):
    """Thicken an open polyline into a closed polygon (offset to its left)."""
    P = [Vector(p) for p in pts]
    off = []
    for i, p in enumerate(P):
        ns = []
        if i > 0:
            d = (p - P[i - 1]).normalized()
            ns.append(Vector((-d.y, d.x)))
        if i < len(P) - 1:
            d = (P[i + 1] - p).normalized()
            ns.append(Vector((-d.y, d.x)))
        nrm = sum(ns, Vector((0, 0))).normalized()
        k = t / max(0.3, nrm.dot(ns[0]))
        off.append(p + nrm * k)
    return [(p.x, p.y) for p in P] + [(p.x, p.y) for p in reversed(off)]


def arc_poly(c, r_in, r_out, a0, a1, n=24):
    """Annular sector about c; angle 0 points to -X, increasing angles swing down."""
    def pt(r, a):
        a = radians(a)
        return (c[0] - r * cos(a), c[1] - r * sin(a))

    outer = [pt(r_out, a0 + (a1 - a0) * k / n) for k in range(n + 1)]
    inner = [pt(r_in, a1 + (a0 - a1) * k / n) for k in range(n + 1)]
    return outer + inner


# ---------------------------------------------------------------- mesh core
def _mods(ob, bevel, segs, angle):
    me = ob.data
    for p in me.polygons:
        p.use_smooth = True
    if bevel:
        m = ob.modifiers.new("Bevel", "BEVEL")
        m.width = bevel * MM
        m.segments = segs
        m.limit_method = "ANGLE"
        m.angle_limit = radians(angle)
        m.use_clamp_overlap = False
    else:
        me.set_sharp_from_angle(angle=radians(angle))
    wn = ob.modifiers.new("WeightedNormal", "WEIGHTED_NORMAL")
    wn.keep_sharp = True
    wn.weight = 80


def _mk(bm, name, mat=None, bevel=0.6, segs=2, angle=30, raw=False, xf=None):
    if xf is not None:
        bm.transform(xf)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.transform(Matrix.Scale(MM, 4))
    me = bpy.data.meshes.new(S.prefix + name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(S.prefix + name, me)
    S.col.objects.link(ob)
    if raw:
        return ob
    for m in mat if isinstance(mat, (list, tuple)) else [mat]:
        me.materials.append(m)
    ob.parent = S.parent
    ob["bevel"] = float(bevel or 0)
    ob["angle"] = float(angle)
    _mods(ob, bevel, segs, angle)
    return ob


def _prism_bm(pts, a, b, plane):
    bm = bmesh.new()
    if plane == "XZ":
        mk = lambda p, t: (p[0], t, p[1])
    elif plane == "YZ":
        mk = lambda p, t: (t, p[0], p[1])
    else:
        mk = lambda p, t: (p[0], p[1], t)
    v0 = [bm.verts.new(mk(p, a)) for p in pts]
    v1 = [bm.verts.new(mk(p, b)) for p in pts]
    n = len(pts)
    bm.faces.new(v0)
    bm.faces.new(v1[::-1])
    for i in range(n):
        bm.faces.new((v0[i], v0[(i + 1) % n], v1[(i + 1) % n], v1[i]))
    return bm


def prism(name, pts, width, mat=None, y=0.0, **kw):
    """Side profile (x, z) extruded across the gun's width."""
    return _mk(_prism_bm(pts, y - width / 2, y + width / 2, "XZ"), name, mat, **kw)


def prism_x(name, pts, x0, x1, mat=None, **kw):
    """Cross-section (y, z) extruded along the bore."""
    return _mk(_prism_bm(pts, x0, x1, "YZ"), name, mat, **kw)


def prism_z(name, pts, z0, z1, mat=None, **kw):
    """Plan outline (x, y) extruded vertically."""
    return _mk(_prism_bm(pts, z0, z1, "XY"), name, mat, **kw)


def box(name, x0, x1, y0, y1, z0, z1, mat=None, **kw):
    pts = [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
    return _mk(_prism_bm(pts, y0, y1, "XZ"), name, mat, **kw)


def lathe_bm(bm, profile, segs=48, closed=False):
    """Revolve (x, r[, material_index]) about the X axis."""
    rings = []
    for p in profile:
        x, r = p[0], p[1]
        if r <= 1e-9:
            rings.append([bm.verts.new((x, 0, 0))])
        else:
            rings.append([
                bm.verts.new((x, r * cos(2 * math.pi * j / segs), r * sin(2 * math.pi * j / segs)))
                for j in range(segs)
            ])
    pairs = list(range(len(rings) - 1))
    for i in pairs + ([len(rings) - 1] if closed else []):
        a, b = rings[i], rings[(i + 1) % len(rings)]
        mi = profile[i][2] if len(profile[i]) > 2 else 0
        if len(a) == 1 and len(b) == 1:
            continue
        for j in range(segs):
            j2 = (j + 1) % segs
            if len(a) == 1:
                f = bm.faces.new((a[0], b[j2], b[j]))
            elif len(b) == 1:
                f = bm.faces.new((a[j], a[j2], b[0]))
            else:
                f = bm.faces.new((a[j], a[j2], b[j2], b[j]))
            f.material_index = mi
    if not closed:
        if len(rings[0]) > 1:
            f = bm.faces.new(rings[0][::-1])
            f.material_index = profile[0][2] if len(profile[0]) > 2 else 0
        if len(rings[-1]) > 1:
            f = bm.faces.new(rings[-1])
            f.material_index = profile[-2][2] if len(profile[-2]) > 2 else 0
    return bm


def _axis_xf(origin, axis):
    t = Matrix.Translation(Vector(origin))
    if axis == "X":
        return t
    if axis == "Y":
        return t @ Matrix.Rotation(radians(90), 4, "Z")
    return t @ Matrix.Rotation(radians(-90), 4, "Y")


def lathe(name, profile, mat=None, origin=(0, 0, 0), axis="X", segs=64, closed=False, **kw):
    """Turned part. Profile x runs along `axis` starting from `origin` (mm)."""
    bm = lathe_bm(bmesh.new(), profile, segs, closed)
    kw.setdefault("bevel", 0.4)
    return _mk(bm, name, mat, xf=_axis_xf(origin, axis), **kw)


def cyl(name, p0, p1, r, mat=None, segs=32, **kw):
    d = Vector(p1) - Vector(p0)
    q = Vector((1, 0, 0)).rotation_difference(d.normalized())
    xf = Matrix.Translation(Vector(p0)) @ q.to_matrix().to_4x4()
    bm = lathe_bm(bmesh.new(), [(0, r), (d.length, r)], segs)
    kw.setdefault("bevel", 0.3)
    return _mk(bm, name, mat, xf=xf, **kw)


def rail(name, x0, x1, ztop, mat, h=9.5, y=0.0, flip=False, roll=0.0, bevel=0.12):
    """MIL-STD-1913 Picatinny rail, slots on the standard 10.0076 mm pitch."""
    low = [(-10.35, -3), (-7.9, -5.5), (-7.9, -h), (7.9, -h), (7.9, -5.5), (10.35, -3)]
    tooth = [(-10.35, -3), (-10.6, -2.74), (-7.86, 0), (7.86, 0), (10.6, -2.74), (10.35, -3)]
    pitch, land = 10.0076, 4.78
    bm = bmesh.new()

    def add(pts, a, b):
        sub = _prism_bm(pts, a, b, "YZ")
        me = bpy.data.meshes.new("tmp")
        sub.to_mesh(me)
        sub.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)

    add(low, x0, x1)
    n = int((x1 - x0 - land) // pitch) + 1
    start = x0 + ((x1 - x0) - ((n - 1) * pitch + land)) / 2
    for i in range(n):
        add(tooth, start + i * pitch, start + i * pitch + land)
    xf = Matrix.Translation((0, y, ztop))
    if flip:
        roll = 180.0
    if roll:
        xf = xf @ Matrix.Rotation(radians(roll), 4, "X")
    return _mk(bm, name, mat, bevel=bevel, segs=1, xf=xf)


def cut(ob, cutters):
    """Boolean-subtract raw cutter objects from ob (bevel + cut applied to the mesh)."""
    bm = bmesh.new()
    for c in cutters:
        bm.from_mesh(c.data)
    me = bpy.data.meshes.new("cutter")
    bm.to_mesh(me)
    bm.free()
    cob = bpy.data.objects.new("cutter", me)
    S.col.objects.link(cob)
    # Bevel first, then cut: bevelling a face that already has holes in it
    # produces self-overlapping n-gons. Cut edges are left crisp.
    for m in ob.modifiers:
        m.show_viewport = m.type == "BEVEL"
    b = ob.modifiers.new("bool", "BOOLEAN")
    b.object = cob
    b.operation = "DIFFERENCE"
    b.solver = "EXACT"
    b.use_self = True
    dg = bpy.context.evaluated_depsgraph_get()
    new = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    for m in list(ob.modifiers):
        if m.type in ("BOOLEAN", "BEVEL"):
            ob.modifiers.remove(m)
        else:
            m.show_viewport = True
    old = ob.data
    new.name = old.name
    ob.data = new
    bpy.data.meshes.remove(old)
    for p in new.polygons:
        p.use_smooth = True
    new.set_sharp_from_angle(angle=radians(50))
    ob["bevel"] = 0.0
    for c in list(cutters) + [cob]:
        d = c.data
        bpy.data.objects.remove(c)
        bpy.data.meshes.remove(d)
    return ob


# cutter shorthands (raw objects, no material / modifiers)
def cbox(x0, x1, y0, y1, z0, z1):
    return box("c", x0, x1, y0, y1, z0, z1, raw=True)


def cslot_y(cx, cz, length, width, y0=-60, y1=60, xf=None, rot=0.0):
    return _mk(_prism_bm(stadium(cx, cz, length, width, rot=rot), y0, y1, "XZ"), "c", raw=True, xf=xf)


def cprism(pts, y0=-60, y1=60):
    return _mk(_prism_bm(pts, y0, y1, "XZ"), "c", raw=True)


def both_sides(half, depth=8.0):
    """(y0, y1) pairs for shallow cuts into both flanks of a part `half` wide."""
    return ((half, half + depth), (-half - depth, -half))


def text(name, body, x, z, y, size, mat, font=None, right=True, depth=0.06):
    """Flat lettering on a flank of the gun (right side = -Y)."""
    cu = bpy.data.curves.new(S.prefix + name, "FONT")
    cu.body = body
    cu.size = size * MM
    cu.extrude = depth * MM
    if font:
        cu.font = font
    ob = bpy.data.objects.new(S.prefix + name, cu)
    S.col.objects.link(ob)
    ob.location = (x * MM, y * MM, z * MM)
    ob.rotation_euler = (radians(90), 0, 0) if right else (radians(90), 0, radians(180))
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    me.transform(ob.matrix_world)
    bpy.data.objects.remove(ob)
    bpy.data.curves.remove(cu)
    out = bpy.data.objects.new(S.prefix + name, me)
    S.col.objects.link(out)
    me.materials.append(mat)
    out.parent = S.parent
    out["bevel"] = 0.0
    return out


def cslot_z(cx, cy, length, width, z0, z1):
    return _mk(_prism_bm(stadium(cx, cy, length, width), z0, z1, "XY"), "c", raw=True)


def ccyl(p0, p1, r, segs=20):
    return cyl("c", p0, p1, r, raw=True, segs=segs)
