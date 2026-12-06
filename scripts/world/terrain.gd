class_name Terrain
extends RefCounted
## Height field, ground-type weights, mesh and collision for the farm.
##
## Everything is a pure function of (x, z) so builders, AI and tests can ask for the
## ground height anywhere without touching the scene. The house stands on a flat pad at
## y = 0 and its cellar / bulkhead cut-outs (House.TERRAIN_HOLES) are left open.

const CELL := 2.0
## Meshed blocks on the CELL grid: [x0, x1, z0, z1]. Farm, then the driveway corridor.
const BLOCKS := [[-124.0, 124.0, -124.0, 100.0], [-70.0, 84.0, 100.0, 452.0]]
## Flat area around the house that is meshed by hand around the cellar holes.
const PATCH := [-14.0, 14.0, -12.0, 12.0]
const CHUNK := 48.0

const DRIVE_Z0 := 12.0
const ROAD_Z := 414.0
const ROAD_HALF := 3.3
const POND := Vector2(52.0, 22.0)
const POND_R := 10.0
const CORN := [-70.0, 20.0, -75.0, -42.0]     # x0, x1, z0, z1 (whole field)
const CORN_STANDING_X1 := -24.0               # west of this the corn still stands
const CREEK_BED := -0.55

## Flat building pads: [cx, cz, half_x, half_z, feather]. Height is sampled at the centre
## (the house pad is fixed at 0).
const PAD_DEFS := {
	"house": [0.0, 0.5, 15.0, 13.5, 12.0],
	"barn": [34.0, -32.0, 9.0, 12.5, 9.0],
	"silo": [45.0, -44.0, 4.0, 4.0, 6.0],
	"coop": [22.0, -8.0, 5.0, 4.5, 6.0],
	"shed": [-30.0, 6.0, 9.0, 8.0, 7.0],
	"well": [-16.0, -14.0, 1.8, 1.8, 4.0],
	"pond": [52.0, 22.0, 9.0, 9.0, 9.0],
	"road": [0.0, 414.0, 400.0, 5.0, 7.0],
}

## Worn tracks: [points, half-width, kind]. kind 1 = gravel, 2 = dirt.
const TRACKS := [
	[[Vector2(1.0, 8.0), Vector2(1.6, 10.0), Vector2(4.0, 13.0)], 1.0, 1],
	[[Vector2(4.0, 15.0), Vector2(-8.0, 13.0), Vector2(-21.0, 7.0)], 1.7, 1],
	[[Vector2(5.0, 9.0), Vector2(10.0, 3.0), Vector2(15.0, -11.0), Vector2(27.0, -19.5), Vector2(34.0, -22.0)], 1.0, 2],
	[[Vector2(4.8, -7.4), Vector2(9.0, -9.0), Vector2(15.0, -11.0)], 0.6, 2],
	[[Vector2(11.5, 0.5), Vector2(18.0, -3.0), Vector2(24.5, -4.4)], 0.55, 2],
	[[Vector2(-2.0, -7.0), Vector2(-15.0, -13.0)], 0.45, 2],
	[[Vector2(10.0, 3.0), Vector2(13.0, 2.6)], 0.9, 2],
]

static var _pads: Dictionary = {}


static func drive_x(z: float) -> float:
	return 4.0 + 5.0 * sin(maxf(z - DRIVE_Z0, 0.0) * 0.011)


static func creek_x(z: float) -> float:
	return 66.0 + 3.0 * sin(z * 0.045)


static func _raw(x: float, z: float) -> float:
	var h := 0.8 * sin(x * 0.021 + 1.3) * cos(z * 0.017 - 0.4)
	h += 0.45 * sin(x * 0.047 + z * 0.031 + 0.7)
	h += 0.12 * sin(x * 0.13 - z * 0.11 + 2.0)
	h -= 1.11
	# the ground climbs under the tree lines (west, north) and on the far creek bank
	h += 0.08 * maxf(-78.0 - x, 0.0) + 0.07 * maxf(-80.0 - z, 0.0)
	h += minf(0.14 * maxf(x - creek_x(z) - 7.0, 0.0), 5.0)
	return h


static func _box_dist(x: float, z: float, cx: float, cz: float, hx: float, hz: float) -> float:
	var dx := maxf(absf(x - cx) - hx, 0.0)
	var dz := maxf(absf(z - cz) - hz, 0.0)
	return sqrt(dx * dx + dz * dz)


static func _ensure_pads() -> void:
	if not _pads.is_empty():
		return
	for id in PAD_DEFS.keys():
		var d: Array = PAD_DEFS[id]
		var hh := 0.0
		if id == "road":
			hh = _raw(drive_x(ROAD_Z), ROAD_Z)
		elif id != "house":
			hh = _raw(float(d[0]), float(d[1]))
		_pads[id] = [float(d[0]), float(d[1]), float(d[2]), float(d[3]), float(d[4]), hh]


static func pad_height(id: String) -> float:
	_ensure_pads()
	return float(_pads[id][5])


static func pond_water_y() -> float:
	return pad_height("pond") - 0.5


static func creek_water_y() -> float:
	return CREEK_BED - 0.6


static func _padded(x: float, z: float) -> float:
	_ensure_pads()
	var h := _raw(x, z)
	for id in _pads.keys():
		var p: Array = _pads[id]
		var d := _box_dist(x, z, p[0], p[1], p[2], p[3])
		if d < float(p[4]):
			h = lerpf(float(p[5]), h, smoothstep(0.0, float(p[4]), d))
	return h


## Ground height at (x, z).
static func height(x: float, z: float) -> float:
	var h := _padded(x, z)
	# the driveway has no cross-slope
	if z > DRIVE_Z0 - 6.0 and z < ROAD_Z + 2.0:
		var dxr := drive_x(z)
		var d := absf(x - dxr)
		if d < 7.0:
			var w := (1.0 - smoothstep(2.4, 7.0, d)) * smoothstep(DRIVE_Z0 - 6.0, DRIVE_Z0 + 4.0, z)
			h = lerpf(h, _padded(dxr, z), w)
	# pond bowl
	var dp := Vector2(x, z).distance_to(POND)
	if dp < POND_R:
		h -= 1.7 * (1.0 - smoothstep(2.5, POND_R, dp))
	# creek: level banks, then the channel
	var dc := absf(x - creek_x(z))
	if dc < 11.0:
		h = lerpf(CREEK_BED, h, smoothstep(3.5, 11.0, dc))
		h -= 1.3 * (1.0 - smoothstep(0.8, 3.4, dc))
	return h


static func at(x: float, z: float) -> Vector3:
	return Vector3(x, height(x, z), z)


static func normal(x: float, z: float) -> Vector3:
	var e := 0.5
	return Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Ground-type weights: r = worn yard, g = gravel, b = bare dirt / mud, a = field soil.
## What is left (1 - sum) is pasture grass.
static func weights(x: float, z: float) -> Color:
	var p := Vector2(x, z)
	var yard := 1.0 - smoothstep(4.0, 11.0, _box_dist(x, z, 0.0, 0.5, 8.0, 7.0))
	var gravel := 0.0
	var dirt := 0.0
	if z > DRIVE_Z0 and z < ROAD_Z:
		gravel = 1.0 - smoothstep(1.5, 2.4, absf(x - drive_x(z)))
	for t in TRACKS:
		var pts: Array = t[0]
		var hw := float(t[1])
		var best := 1e9
		for i in pts.size() - 1:
			best = minf(best, _seg_dist(p, pts[i], pts[i + 1]))
		var w := 1.0 - smoothstep(hw * 0.6, hw * 1.5, best)
		if int(t[2]) == 1:
			gravel = maxf(gravel, w)
		else:
			dirt = maxf(dirt, w * 0.9)
	# trodden ground round the outbuildings
	dirt = maxf(dirt, 1.0 - smoothstep(1.0, 5.0, _box_dist(x, z, 34.0, -32.0, 6.5, 9.5)))
	dirt = maxf(dirt, 1.0 - smoothstep(0.0, 1.5, _box_dist(x, z, 23.5, -8.0, 4.5, 3.0)))
	dirt = maxf(dirt, 1.0 - smoothstep(0.0, 3.0, _box_dist(x, z, 45.0, -44.0, 3.0, 3.0)))
	dirt = maxf(dirt, (1.0 - smoothstep(1.2, 3.2, p.distance_to(Vector2(-16.0, -14.0)))) * 0.8)
	gravel = maxf(gravel, 1.0 - smoothstep(0.0, 4.0, _box_dist(x, z, -27.0, 6.0, 7.0, 7.0)))
	# paddock behind the barn
	dirt = maxf(dirt, (1.0 - smoothstep(0.0, 2.0, _box_dist(x, z, 33.75, -48.65, 7.75, 7.35))) * 0.75)
	# mud at the water
	var dp := p.distance_to(POND)
	dirt = maxf(dirt, 1.0 - smoothstep(POND_R - 2.5, POND_R + 1.5, dp))
	dirt = maxf(dirt, 1.0 - smoothstep(2.5, 5.0, absf(x - creek_x(z))))
	var soil := 1.0 - smoothstep(0.0, 1.6, _box_dist(x, z, (CORN[0] + CORN[1]) * 0.5, (CORN[2] + CORN[3]) * 0.5,
		(CORN[1] - CORN[0]) * 0.5, (CORN[3] - CORN[2]) * 0.5))
	gravel = clampf(gravel, 0.0, 1.0)
	dirt = clampf(dirt, 0.0, 1.0) * (1.0 - gravel)
	soil *= (1.0 - gravel) * (1.0 - dirt)
	yard *= (1.0 - gravel) * (1.0 - dirt) * (1.0 - soil)
	return Color(yard, gravel, dirt, soil)


## Footstep surface name at a world position.
static func surface_at(x: float, z: float) -> String:
	if absf(z - ROAD_Z) < ROAD_HALF:
		return "concrete"
	var w := weights(x, z)
	if w.g > 0.45:
		return "gravel"
	if w.b + w.a > 0.5:
		return "dirt"
	return "grass"


static func in_corn(x: float, z: float) -> bool:
	return x > CORN[0] and x < CORN_STANDING_X1 and z > CORN[2] and z < CORN[3]


# ----------------------------------------------------------------------------- mesh

static func _in_patch(x: float, z: float) -> bool:
	return x > PATCH[0] and x < PATCH[1] and z > PATCH[2] and z < PATCH[3]


static func _in_hole(x: float, z: float) -> bool:
	for r: Rect2 in House.TERRAIN_HOLES:
		if x > r.position.x and x < r.end.x and z > r.position.y and z < r.end.y:
			return true
	return false


## Split values for the hand-meshed patch: grid lines plus the hole edges.
static func _cuts(lo: float, hi: float, extra: Array) -> Array:
	var c: Array = []
	var v := lo
	while v < hi - 0.001:
		c.append(v)
		v += CELL
	c.append(hi)
	for e in extra:
		if float(e) > lo and float(e) < hi:
			c.append(float(e))
	c.sort()
	var out: Array = []
	for f in c:
		if out.is_empty() or absf(float(f) - float(out[-1])) > 0.001:
			out.append(float(f))
	return out


## Build the ground under `parent`. Returns {"root", "body", "material"}.
## The ground is a pure function of (x, z), so it is generated once per run: a checkpoint
## reload rebuilds the scene but reuses these.
static var _chunks: Dictionary = {}     # chunk key -> ArrayMesh
static var _shape: ConcavePolygonShape3D


static func build(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "Terrain"
	parent.add_child(root)
	var mat := _material()
	if _shape == null:
		_generate()
	for key: Vector2i in _chunks.keys():
		var mi := MeshInstance3D.new()
		mi.name = "Chunk_%d_%d" % [key.x, key.y]
		mi.mesh = _chunks[key]
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "Col"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface", "terrain")
	var cs := CollisionShape3D.new()
	cs.shape = _shape
	body.add_child(cs)
	root.add_child(body)
	return {"root": root, "body": body, "material": mat}


static func _generate() -> void:
	var tools: Dictionary = {}    # chunk key -> SurfaceTool
	var faces := PackedVector3Array()
	# every grid point is a corner of four cells: work it out once
	var memo: Dictionary = {}

	var add_quad := func(x0: float, x1: float, z0: float, z1: float) -> void:
		var key := Vector2i(floori((x0 + x1) * 0.5 / CHUNK), floori((z0 + z1) * 0.5 / CHUNK))
		var st: SurfaceTool = tools.get(key)
		if st == null:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[key] = st
		var c: Array = [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]
		var v: Array = []
		for q: Vector2 in c:
			var m: Variant = memo.get(q)
			if m == null:
				m = [Vector3(q.x, height(q.x, q.y), q.y), normal(q.x, q.y), weights(q.x, q.y)]
				memo[q] = m
			v.append(m)
		# clockwise seen from above = front face
		for i in [0, 1, 2, 0, 2, 3]:
			var p: Vector3 = v[i][0]
			st.set_normal(v[i][1])
			st.set_color(v[i][2])
			st.add_vertex(p)
			faces.append(p)

	for b in BLOCKS:
		var x := float(b[0])
		while x < float(b[1]) - 0.001:
			var z := float(b[2])
			while z < float(b[3]) - 0.001:
				if not _in_patch(x + CELL * 0.5, z + CELL * 0.5):
					add_quad.call(x, x + CELL, z, z + CELL)
				z += CELL
			x += CELL
	# the flat patch round the house, with the cellar and bulkhead left open
	var ex: Array = []
	var ez: Array = []
	for r: Rect2 in House.TERRAIN_HOLES:
		ex.append_array([r.position.x, r.end.x])
		ez.append_array([r.position.y, r.end.y])
	var xs := _cuts(PATCH[0], PATCH[1], ex)
	var zs := _cuts(PATCH[2], PATCH[3], ez)
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var mx := (float(xs[i]) + float(xs[i + 1])) * 0.5
			var mz := (float(zs[j]) + float(zs[j + 1])) * 0.5
			if not _in_hole(mx, mz):
				add_quad.call(float(xs[i]), float(xs[i + 1]), float(zs[j]), float(zs[j + 1]))

	for key in tools.keys():
		var st: SurfaceTool = tools[key]
		st.index()
		_chunks[key] = st.commit()
	_shape = ConcavePolygonShape3D.new()
	_shape.set_faces(faces)


static func _tex(set_name: String, file: String) -> Texture2D:
	var p := Build.TEX_DIR + set_name + "/" + file
	return load(p) if ResourceLoader.exists(p) else null


static func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/terrain.gdshader")
	var layers := {"grass": "grass", "yard": "yard", "gravel": "gravel", "dirt": "dirt"}
	for l in layers.keys():
		m.set_shader_parameter(l + "_c", _tex(layers[l], "color.jpg"))
		m.set_shader_parameter(l + "_n", _tex(layers[l], "normal.jpg"))
	var n := NoiseTexture2D.new()
	n.width = 256
	n.height = 256
	n.seamless = true
	var fn := FastNoiseLite.new()
	fn.seed = 7
	fn.frequency = 0.02
	fn.fractal_octaves = 4
	n.noise = fn
	m.set_shader_parameter("noise_tex", n)
	return m
