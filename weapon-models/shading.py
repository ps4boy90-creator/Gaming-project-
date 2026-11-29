"""Procedural render finishes (Cycles): mottled anodising, edge wear, crevice
grime, moulded-polymer grain, drawn-brass scratches.

Applied after the glTF export, so the exported assets keep plain PBR values.
Texture space is each object's own coordinates (metres).
"""
import bpy


def _mul(c, f):
    return (c[0] * f, c[1] * f, c[2] * f, 1.0)


class G:
    """Minimal node-graph helper around one material."""

    def __init__(self, mat):
        self.t = mat.node_tree
        self.N, self.L = self.t.nodes, self.t.links
        self.bsdf = next(n for n in self.N if n.type == "BSDF_PRINCIPLED")
        self.co = self.N.new("ShaderNodeTexCoord").outputs["Object"]
        self.base = tuple(self.bsdf.inputs["Base Color"].default_value)
        self.rough = self.bsdf.inputs["Roughness"].default_value
        self.metal = self.bsdf.inputs["Metallic"].default_value

    def _in(self, sock, v):
        if isinstance(v, bpy.types.NodeSocket):
            self.L.new(v, sock)
        else:
            sock.default_value = v

    def math(self, op, a, b=0.0, clamp=False):
        n = self.N.new("ShaderNodeMath")
        n.operation, n.use_clamp = op, clamp
        self._in(n.inputs[0], a)
        self._in(n.inputs[1], b)
        return n.outputs[0]

    def ramp(self, x, lo, hi, a=0.0, b=1.0):
        n = self.N.new("ShaderNodeMapRange")
        n.clamp = True
        self._in(n.inputs[0], x)
        for i, v in zip((1, 2, 3, 4), (lo, hi, a, b)):
            n.inputs[i].default_value = v
        return n.outputs[0]

    def lerp(self, t, a, b):
        n = self.N.new("ShaderNodeMix")
        n.data_type = "FLOAT"
        self._in(n.inputs[0], t)
        self._in(n.inputs[2], a)
        self._in(n.inputs[3], b)
        return n.outputs[0]

    def mixc(self, t, a, b):
        n = self.N.new("ShaderNodeMix")
        n.data_type = "RGBA"
        self._in(n.inputs[0], t)
        self._in(n.inputs[6], a)
        self._in(n.inputs[7], b)
        return n.outputs[2]

    def noise(self, scale, detail=4.0, rough=0.55, distortion=0.0, stretch=None):
        n = self.N.new("ShaderNodeTexNoise")
        vec = self.co
        if stretch:
            m = self.N.new("ShaderNodeMapping")
            m.inputs["Scale"].default_value = stretch
            self.L.new(self.co, m.inputs["Vector"])
            vec = m.outputs["Vector"]
        self.L.new(vec, n.inputs["Vector"])
        n.inputs["Scale"].default_value = scale
        n.inputs["Detail"].default_value = detail
        n.inputs["Roughness"].default_value = rough
        n.inputs["Distortion"].default_value = distortion
        return n.outputs[0]

    def voronoi(self, scale):
        n = self.N.new("ShaderNodeTexVoronoi")
        self.L.new(self.co, n.inputs["Vector"])
        n.inputs["Scale"].default_value = scale
        return n.outputs["Distance"]

    def edge(self, radius):
        """~0 on flats, rising towards 1 on convex and concave edges."""
        b = self.N.new("ShaderNodeBevel")
        b.samples = 4
        b.inputs["Radius"].default_value = radius
        g = self.N.new("ShaderNodeNewGeometry")
        d = self.N.new("ShaderNodeVectorMath")
        d.operation = "DOT_PRODUCT"
        self.L.new(b.outputs["Normal"], d.inputs[0])
        self.L.new(g.outputs["Normal"], d.inputs[1])
        return self.math("SUBTRACT", 1.0, d.outputs["Value"], clamp=True)

    def cavity(self, distance):
        n = self.N.new("ShaderNodeAmbientOcclusion")
        n.samples = 4
        n.inputs["Distance"].default_value = distance
        return self.ramp(n.outputs["AO"], 0.45, 0.92, 1.0, 0.0)

    def bump(self, height, strength, distance):
        n = self.N.new("ShaderNodeBump")
        n.inputs["Strength"].default_value = strength
        n.inputs["Distance"].default_value = distance
        self._in(n.inputs["Height"], height)
        self.L.new(n.outputs["Normal"], self.bsdf.inputs["Normal"])

    def out(self, color=None, rough=None, metal=None):
        for name, v in (("Base Color", color), ("Roughness", rough), ("Metallic", metal)):
            if v is not None:
                self._in(self.bsdf.inputs[name], v)


def metal(mat, wear_col, wear=0.6, mottle=0.14, grime=0.5, grime_col=(0.03, 0.025, 0.02, 1),
          grain=0.25, edge_r=0.0011, wear_rough=0.3, scratch=0.10):
    """Coated metal: anodising / phosphate / paint over aluminium or steel."""
    g = G(mat)
    big = g.noise(9, 5, 0.6, 1.5)
    mid = g.noise(70, 4, 0.6)
    fine = g.noise(1100, 3, 0.5)
    scr = g.noise(140, 3, 0.6, stretch=(1, 45, 45))
    col = g.mixc(g.ramp(big, 0.32, 0.72), _mul(g.base, 1 - mottle), _mul(g.base, 1 + mottle))
    em = g.ramp(g.edge(edge_r), 0.03, 0.30)
    brk = g.ramp(g.noise(240, 5, 0.65), 0.44, 0.68)
    chips = g.ramp(g.noise(650, 2, 0.5), 0.71, 0.77)
    w = g.math("ADD", g.math("MULTIPLY", g.math("MULTIPLY", em, brk), wear),
               g.math("MULTIPLY", chips, 0.22 * wear), clamp=True)
    col = g.mixc(w, col, wear_col)
    cav = g.math("MULTIPLY", g.math("MULTIPLY", g.cavity(0.004), g.ramp(mid, 0.25, 0.7, 0.45, 1.0)), grime)
    col = g.mixc(cav, col, grime_col)
    r = g.math("ADD", g.math("ADD", g.rough, g.ramp(mid, 0.2, 0.8, -0.09, 0.09)),
               g.ramp(scr, 0.3, 0.7, -scratch, scratch))
    r = g.lerp(w, r, wear_rough)
    r = g.math("ADD", r, g.math("MULTIPLY", cav, 0.25), clamp=True)
    m = g.lerp(w, g.metal, 1.0)
    m = g.math("MULTIPLY", m, g.math("SUBTRACT", 1.0, g.math("MULTIPLY", cav, 0.7)))
    g.out(col, r, m)
    g.bump(g.math("ADD", fine, g.math("MULTIPLY", scr, 0.6)), grain, 0.00004)


def polymer(mat, grain=0.5, grain_scale=2600.0, polish=0.6, grime=0.45,
            grime_col=(0.05, 0.043, 0.036, 1), stipple=0.0):
    """Moulded glass-filled polymer: fine grain, polished edges, dusty recesses."""
    g = G(mat)
    big = g.noise(11, 4, 0.6, 1.0)
    mid = g.noise(80, 4, 0.6)
    fine = g.noise(grain_scale, 2, 0.5)
    col = g.mixc(g.ramp(big, 0.3, 0.7), _mul(g.base, 0.9), _mul(g.base, 1.08))
    em = g.math("MULTIPLY", g.ramp(g.edge(0.002), 0.02, 0.25), g.ramp(g.noise(200, 4, 0.6), 0.3, 0.7))
    em = g.math("MULTIPLY", em, polish)
    col = g.mixc(em, col, _mul(g.base, 1.5))
    cav = g.math("MULTIPLY", g.math("MULTIPLY", g.cavity(0.005), g.ramp(mid, 0.25, 0.7, 0.4, 1.0)), grime)
    col = g.mixc(cav, col, grime_col)
    r = g.math("ADD", g.rough, g.ramp(big, 0.25, 0.75, -0.07, 0.07))
    r = g.math("SUBTRACT", r, g.math("MULTIPLY", em, 0.22))
    r = g.math("ADD", r, g.math("MULTIPLY", cav, 0.2), clamp=True)
    g.out(col, r)
    if stipple:
        h = g.math("SUBTRACT", 1.0, g.ramp(g.voronoi(1500.0), 0.0, 0.55))
        g.bump(g.math("ADD", h, g.math("MULTIPLY", fine, 0.3)), stipple, 0.00025)
    else:
        g.bump(fine, grain, 0.00005)


def drawn(mat, tarnish=0.25, tarnish_col=(0.18, 0.11, 0.04, 1), scratch=0.08):
    """Drawn / turned cartridge metal: lengthwise marks, light handling tarnish."""
    g = G(mat)
    big = g.noise(40, 4, 0.6, 1.0)
    scr = g.noise(900, 3, 0.6, stretch=(0.02, 1, 1))
    spots = g.ramp(g.noise(260, 3, 0.6), 0.55, 0.8)
    t = g.math("MULTIPLY", g.math("ADD", g.ramp(big, 0.35, 0.75), spots, clamp=True), tarnish)
    col = g.mixc(t, g.base, tarnish_col)
    r = g.math("ADD", g.math("ADD", g.rough, g.ramp(scr, 0.25, 0.75, -scratch, scratch)),
               g.math("MULTIPLY", t, 0.35), clamp=True)
    g.out(col, r)
    g.bump(scr, 0.12, 0.00002)


def concrete(mat):
    g = G(mat)
    big = g.noise(1.6, 6, 0.65, 0.8)
    mid = g.noise(14, 6, 0.7)
    fine = g.noise(420, 4, 0.6)
    col = g.mixc(g.ramp(big, 0.25, 0.75), _mul(g.base, 0.72), _mul(g.base, 1.25))
    col = g.mixc(g.ramp(mid, 0.55, 0.8), col, _mul(g.base, 0.55))
    r = g.math("ADD", g.rough, g.ramp(mid, 0.2, 0.8, -0.16, 0.12), clamp=True)
    g.out(col, r)
    g.bump(g.math("ADD", g.math("MULTIPLY", mid, 0.7), g.math("MULTIPLY", fine, 0.3)), 0.35, 0.0006)


def apply(M):
    """Upgrade the plain export materials to their render finishes."""
    alu = (0.55, 0.47, 0.36, 1)        # bare aluminium showing through coyote anodise
    steel = (0.33, 0.32, 0.31, 1)      # bare steel
    for key in ("coyote_ano",):
        metal(M[key], alu, wear=0.6, mottle=0.2, grime=0.55)
    metal(M["black_ano"], steel, wear=0.4, mottle=0.1, grime=0.3, grime_col=(0.07, 0.06, 0.05, 1))
    metal(M["steel"], steel, wear=0.55, mottle=0.1, grime=0.3, grime_col=(0.07, 0.06, 0.05, 1))
    metal(M["ak_steel"], steel, wear=0.7, mottle=0.12, grime=0.35, grime_col=(0.09, 0.08, 0.07, 1))
    metal(M["ak_tube"], steel, wear=0.3, mottle=0.05, grime=0.2, grain=0.05, scratch=0.05)
    metal(M["bolt"], (0.6, 0.6, 0.6, 1), wear=0.3, mottle=0.08, grime=0.5, scratch=0.14)
    metal(M["suppressor"], (0.3, 0.24, 0.18, 1), wear=0.35, mottle=0.22, grime=0.5, grain=0.5,
          wear_rough=0.5)
    metal(M["optic"], alu, wear=0.5, mottle=0.1, grime=0.5, grain=0.35, wear_rough=0.4)
    metal(M["optic_cap"], alu, wear=0.3, mottle=0.08, grime=0.4, grain=0.3, wear_rough=0.45)
    for key in ("coyote_poly", "coyote_mag", "ak_poly", "ak_mag"):
        polymer(M[key], grime_col=(0.05, 0.043, 0.036, 1) if key.startswith("coyote") else (0.1, 0.09, 0.08, 1))
    polymer(M["coyote_grip"], stipple=0.9, polish=0.3)
    polymer(M["rubber"], grain=0.8, grain_scale=1500.0, polish=0.15, grime_col=(0.1, 0.09, 0.08, 1))
    drawn(M["brass"])
    drawn(M["case_steel"], tarnish=0.1, tarnish_col=(0.3, 0.3, 0.3, 1))
    drawn(M["copper"], tarnish=0.3, tarnish_col=(0.12, 0.05, 0.03, 1))
    drawn(M["copper_wash"], tarnish=0.3, tarnish_col=(0.12, 0.05, 0.03, 1))
    drawn(M["lacquer"], tarnish=0.25, tarnish_col=(0.03, 0.035, 0.02, 1), scratch=0.05)
    drawn(M["tip_steel"], tarnish=0.1, tarnish_col=(0.05, 0.05, 0.05, 1))
