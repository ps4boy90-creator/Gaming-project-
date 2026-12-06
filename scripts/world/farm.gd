class_name Farm
extends RefCounted
## Everything outside the farmhouse: barn, silo, coop, machine shed, well, clothesline,
## fences, the lane to the county road, vegetation, water and the invisible bounds.
## Positions are world-space; heights come from Terrain.

const BARN := Vector2(34.0, -32.0)
const SILO := Vector2(45.0, -44.0)
const COOP := Vector2(22.0, -8.0)
const SHED := Vector2(-30.0, 6.0)
const WELL := Vector2(-16.0, -14.0)
const LINE := Vector2(14.0, 2.5)
const POND_LIP_R := 6.2
const GATE_Z := 402.0
const SILO_H := 15.0

const BOUND_N := -79.0
const BOUND_W := -74.0
const BOUND_S := 72.0
const LANE_W := -13.0
const LANE_E := 21.0

const MODELS := "res://assets/models/"


static func g(x: float, z: float, y_off := 0.0) -> Vector3:
	return Vector3(x, Terrain.height(x, z) + y_off, z)


static func build(parent: Node3D) -> Dictionary:
	var root := Node3D.new()
	root.name = "Farm"
	parent.add_child(root)
	var R := {
		"root": root, "lights": {}, "doors": {}, "hides": {}, "use": {}, "pickups": {},
		"switches": {}, "points": {}, "veg": {}, "models": {},
	}
	var barn_o := Vector3(BARN.x, Terrain.pad_height("barn"), BARN.y)
	R["barn"] = Barn.build(root, barn_o, R)
	R["barn_origin"] = barn_o
	for id in Barn.POINTS.keys():
		R["points"][id] = barn_o + (Barn.POINTS[id] as Vector3)
	_silo(root, R)
	_coop(root, R)
	_shed(root, R)
	_well(root, R)
	_clothesline(root, R)
	_paddock(root, R)
	_lane(root, R)
	_fences(root, R)
	_bounds(root)
	_water(root, R)
	_vegetation(root, R)
	_points(R)
	return R


static func _points(R: Dictionary) -> void:
	var P: Dictionary = R["points"]
	P["yard"] = g(10.0, 5.0)
	P["clothesline"] = g(LINE.x + 0.7, LINE.y + 1.3)
	P["duke_watch"] = g(8.0, -9.5)
	P["corn_edge"] = g(-22.5, -44.0)
	P["glint"] = g(-27.0, -45.5, 2.0)
	P["corn_deep"] = g(-48.0, -58.0)
	P["well"] = g(WELL.x + 1.6, WELL.y + 1.2)
	P["well_figure"] = g(WELL.x - 1.5, WELL.y - 1.0)
	P["silo_base"] = g(SILO.x - 4.4, SILO.y + 1.0)
	P["silo_top"] = Vector3(SILO.x, Terrain.pad_height("silo") + SILO_H + 1.3, SILO.y)
	P["pond_shore"] = g(41.5, 22.0)
	P["pasture"] = g(-45.0, 40.0)
	P["drive_start"] = g(4.0, 14.0)
	for z in [60.0, 120.0, 180.0, 240.0, 300.0, 360.0]:
		P["drive_%d" % int(z)] = g(Terrain.drive_x(z), z)
	var gx := Terrain.drive_x(GATE_Z)
	P["gate_in"] = g(gx, GATE_Z - 2.2)
	P["gate_out"] = g(gx, GATE_Z + 2.4)
	P["road"] = g(Terrain.drive_x(Terrain.ROAD_Z), Terrain.ROAD_Z, 0.1)
	P["road_east"] = g(30.0, Terrain.ROAD_Z, 0.1)


# ----------------------------------------------------------------------------- helpers

static func _mm(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, xf: Array,
		custom: Array = [], vis_end := 0.0, shadows := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = not custom.is_empty()
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, custom[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
		mi.visibility_range_end_margin = 4.0
	mi.extra_cull_margin = 1.5
	parent.add_child(mi)
	return mi


## Upright card (or two crossed cards) with its base at the origin.
static func _card(w: float, h: float, crossed := true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var angles: Array = [0.0, PI * 0.5] if crossed else [0.0]
	for a: float in angles:
		var dx := Vector3(cos(a), 0, sin(a)) * w * 0.5
		var n := Vector3(-sin(a), 0, cos(a))
		var up := Vector3(0, h, 0)
		var v: Array = [[-dx, Vector2(0, 1)], [dx, Vector2(1, 1)], [dx + up, Vector2(1, 0)], [-dx + up, Vector2(0, 0)]]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_uv(v[i][1])
			st.add_vertex(v[i][0])
	return st.commit()


static func _foliage(tex: String, tint: Color, sway: float, height: float, backlight := 0.25,
		cutoff := 0.42) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foliage.gdshader")
	m.set_shader_parameter("albedo_tex", load(Props.GEN + tex))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("height", height)
	m.set_shader_parameter("backlight", backlight)
	m.set_shader_parameter("cutoff", cutoff)
	return m


## Transform for a unit box stretched from p to q with the given cross-section.
static func _beam_xf(p: Vector3, q: Vector3, thick_y: float, thick_z: float) -> Transform3D:
	var d := q - p
	var x := d.normalized()
	var side := x.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3(0, 0, 1)
	side = side.normalized()
	var up := side.cross(x).normalized()
	return Transform3D(Basis(d, up * thick_y, side * thick_z), (p + q) * 0.5)


static func _model(parent: Node3D, file: String, pos: Vector3, yaw_deg: float, scale := Vector3.ONE) -> Node3D:
	var path := MODELS + file
	if not ResourceLoader.exists(path):
		return null
	var n: Node3D = (load(path) as PackedScene).instantiate()
	n.position = pos
	n.rotation.y = deg_to_rad(yaw_deg)
	n.scale = scale
	parent.add_child(n)
	return n


## Knock a bright toy-coloured model back to something a night scene can carry.
static func _weather(n: Node, mul: Color, rough := 0.75) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src is BaseMaterial3D:
				var m := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
				m.albedo_color = m.albedo_color * mul
				m.roughness = rough
				m.metallic = 0.0
				mi.set_surface_override_material(i, m)
	for c in n.get_children():
		_weather(c, mul, rough)


# ----------------------------------------------------------------------------- silo

static func _silo(root: Node3D, R: Dictionary) -> void:
	var o := Vector3(SILO.x, Terrain.pad_height("silo"), SILO.y)
	var k := Kit.new(root, "Silo", o, 0.0, "concrete")
	var conc := Build.mat("concrete", Color(0.62, 0.62, 0.6), 0.35)
	var steel := Build.mat("metal", Color(0.5, 0.52, 0.55), 0.5)
	var rust := Build.mat("rust", Color(0.45, 0.42, 0.42), 0.6)
	k.cyl(Vector3(0, SILO_H * 0.5, 0), 2.5, SILO_H, conc, true, Vector3.ZERO, 24)
	var y := 1.2
	while y < SILO_H:
		k.cyl(Vector3(0, y, 0), 2.53, 0.05, rust, false, Vector3.ZERO, 24)
		y += 1.15
	k.sphere(Vector3(0, SILO_H, 0), 2.56, steel, Vector3(1.0, 0.52, 1.0))
	k.cyl(Vector3(0, SILO_H + 1.36, 0), 0.25, 0.3, steel, false)
	# ladder and unloading chute on the barn side
	for sx in [-0.22, 0.22]:
		k.box(Vector3(sx, SILO_H * 0.5 + 0.4, 2.62), Vector3(0.04, SILO_H - 0.8, 0.04), rust, false)
	var ry := 0.9
	while ry < SILO_H:
		k.box(Vector3(0, ry, 2.62), Vector3(0.44, 0.03, 0.03), rust, false)
		ry += 0.38
	k.box(Vector3(-2.9, SILO_H * 0.5, 0), Vector3(0.7, SILO_H, 0.8), steel, true)
	R["silo"] = k


# ----------------------------------------------------------------------------- coop

static func _wire_mat() -> StandardMaterial3D:
	var key := "chicken_wire"
	if Build._mats.has(key):
		return Build._mats[key]
	var m := StandardMaterial3D.new()
	var p := Props.GEN + "chicken_wire.png"
	if ResourceLoader.exists(p):
		m.albedo_texture = load(p)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 2.2
	m.roughness = 0.5
	m.metallic = 0.6
	Build._mats[key] = m
	return m


static func _coop(root: Node3D, R: Dictionary) -> void:
	var o := Vector3(COOP.x, Terrain.pad_height("coop"), COOP.y)
	var k := Kit.new(root, "Coop", o, 0.0, "wood")
	var red := Build.mat("barn_wood", Color(0.8, 0.72, 0.7), 0.55)
	var planks := Build.mat("planks", Color(0.7, 0.66, 0.6), 0.8)
	var white := Build.flat(Color(0.7, 0.69, 0.64), 0.8)
	var metal := Build.mat("metal_roof", Color(0.55, 0.56, 0.56), 0.5)
	var wire := _wire_mat()
	# hen house on legs
	for lx in [-2.5, -0.3]:
		for lz in [-0.9, 0.9]:
			k.box(Vector3(lx, 0.2, lz), Vector3(0.1, 0.4, 0.1), planks, false)
	k.box(Vector3(-1.4, 1.1, 0), Vector3(2.4, 1.4, 2.0), red)
	k.solid(Vector3(-1.4, 0.2, 0), Vector3(2.4, 0.4, 2.0))
	k.box(Vector3(-1.4, 1.92, 0), Vector3(2.9, 0.06, 2.5), metal, true, Vector3(0, 0, 7.0))
	k.box(Vector3(-1.4, 1.0, -1.25), Vector3(1.6, 0.5, 0.5), red)          # nest boxes
	k.box(Vector3(-1.4, 1.28, -1.3), Vector3(1.7, 0.04, 0.62), metal, false, Vector3(-12, 0, 0))
	k.box(Vector3(-0.19, 0.62, 0.45), Vector3(0.02, 0.4, 0.34), Build.flat(Color(0.02, 0.02, 0.02)), false)   # pop door
	k.box(Vector3(0.22, 0.3, 0.45), Vector3(0.95, 0.03, 0.3), planks, false, Vector3(0, 0, -24))
	k.box(Vector3(-1.4, 1.05, 1.01), Vector3(0.7, 1.2, 0.02), white, false)                                    # keeper's door
	k.box(Vector3(-1.4, 1.05, 1.02), Vector3(0.6, 1.1, 0.02), red, false)
	# run
	var h := 1.6
	var x0 := -0.2
	var x1 := 5.0
	var z0 := -2.5
	var z1 := 2.5
	for px in [x0, 2.4, x1]:
		for pz in [z0, z1]:
			k.box(Vector3(px, h * 0.5, pz), Vector3(0.09, h, 0.09), planks, false)
	k.box(Vector3(x1, h * 0.5, 0.0), Vector3(0.09, h, 0.09), planks, false)
	for gp in [2.0, 3.0]:
		k.box(Vector3(gp, h * 0.5, z1), Vector3(0.09, h, 0.09), planks, false)
	var panels := [
		[Vector3((x0 + x1) * 0.5, h * 0.5, z0), Vector3(x1 - x0, h, 0.01)],
		[Vector3(x1, h * 0.5, 0), Vector3(0.01, h, z1 - z0)],
		[Vector3((x0 + 2.0) * 0.5, h * 0.5, z1), Vector3(2.0 - x0, h, 0.01)],
		[Vector3((3.0 + x1) * 0.5, h * 0.5, z1), Vector3(x1 - 3.0, h, 0.01)],
		[Vector3(x0, h * 0.5, -1.75), Vector3(0.01, h, 1.5)],
		[Vector3(x0, h * 0.5, 1.75), Vector3(0.01, h, 1.5)],
	]
	for p in panels:
		var c: Vector3 = p[0]
		var sz: Vector3 = p[1]
		var pane := k.box(c, sz, wire, false)
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		k.solid(c + Vector3(0, 0.3, 0), Vector3(maxf(sz.x, 0.08), h + 0.6, maxf(sz.z, 0.08)))
		k.box(c + Vector3(0, h * 0.5, 0), Vector3(maxf(sz.x, 0.05), 0.07, maxf(sz.z, 0.05)), planks, false)
	var gate := Door.make_bare(k.root, Vector3(2.0, 0.04, z1), 1.0, h - 0.1, 0.0, "coop_gate", 0.06)
	for gy in [0.04, h - 0.14]:
		Build.loose_box(gate, Vector3(0.5, gy, 0), Vector3(1.0, 0.07, 0.04), planks)
	for gxx in [0.035, 0.965]:
		Build.loose_box(gate, Vector3(gxx, (h - 0.1) * 0.5, 0), Vector3(0.07, h - 0.1, 0.04), planks)
	var gw := Build.loose_box(gate, Vector3(0.5, (h - 0.1) * 0.5, 0), Vector3(0.9, h - 0.2, 0.008), wire)
	gw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gate.label = "gate"
	gate.sfx_open = "gate_creak"
	gate.sfx_close = "gate_creak"
	R["doors"]["coop_gate"] = gate
	# feeder, waterer, straw
	var galv := Build.flat(Color(0.42, 0.44, 0.46), 0.4, 0.7)
	k.cyl(Vector3(2.7, 0.2, 0.2), 0.2, 0.4, galv, true, Vector3.ZERO, 12, 0.12)
	k.cyl(Vector3(2.7, 0.03, 0.2), 0.3, 0.06, galv, false, Vector3.ZERO, 12)
	k.cyl(Vector3(4.2, 0.16, -1.6), 0.16, 0.32, Build.flat(Color(0.6, 0.15, 0.12), 0.5), true)
	var hay := Build.mat("hay", Color(1.2, 1.05, 0.7), 0.9)
	for sp in [[1.2, -1.2, 0.8], [3.8, 1.2, 0.6], [0.8, 1.4, 0.5]]:
		k.sphere(Vector3(float(sp[0]), 0.0, float(sp[1])), float(sp[2]), hay, Vector3(1.2, 0.08, 1.0))
	var feed := Interactable.make(k.root, Vector3(2.7, 0.35, 0.2), Vector3(0.8, 0.7, 0.8), "Scatter feed", "Use_feed_hens")
	feed.enabled = false
	R["use"]["feed_hens"] = feed
	R["coop"] = k
	R["points"]["coop_gate"] = o + Vector3(2.5, 0, 3.6)
	R["points"]["coop_in"] = o + Vector3(2.5, 0, 1.4)
	var hens: Array = []
	for hp in [[1.0, -1.4], [3.6, 0.9], [4.2, -0.6], [1.6, 1.3], [3.2, -1.7]]:
		hens.append(o + Vector3(float(hp[0]), 0.0, float(hp[1])))
	R["points"]["hens"] = hens


# ----------------------------------------------------------------------------- shed

static func _shed(root: Node3D, R: Dictionary) -> void:
	var o := Vector3(SHED.x, Terrain.pad_height("shed"), SHED.y)
	var k := Kit.new(root, "Shed", o, 0.0, "concrete")
	var tin := Build.mat("metal_roof", Color(0.5, 0.5, 0.47), 0.5)
	var beam := Build.mat("wood_dark", Color(0.8, 0.76, 0.7), 0.7)
	var rust := Build.mat("rust", Color(0.5, 0.48, 0.48), 0.7)
	var hb := 3.5
	var hf := 3.95
	k.wall(Vector2(-4.5, -7.0), Vector2(-4.5, 7.0), 0.0, hb, 0.1, tin)
	k.wall(Vector2(-4.5, -7.0), Vector2(4.5, -7.0), 0.0, hb, 0.1, tin)
	k.wall(Vector2(-4.5, 7.0), Vector2(4.5, 7.0), 0.0, hb, 0.1, tin)
	var ang := rad_to_deg(atan((hf - hb) / 9.0))
	k.box(Vector3(0, (hb + hf) * 0.5 + 0.1, 0), Vector3(9.9, 0.07, 14.9), tin, true, Vector3(0, 0, ang))
	for sz in [-7.0, 7.0]:
		k.box(Vector3(0, (hb + hf) * 0.5 - 0.18, sz), Vector3(9.2, 0.5, 0.09), tin, false, Vector3(0, 0, ang))
	for pz in [-6.9, -2.3, 2.3, 6.9]:
		k.box(Vector3(4.4, hf * 0.5, pz), Vector3(0.2, hf, 0.2), beam)
		k.box(Vector3(0, hb + 0.12 + 0.22, pz), Vector3(9.0, 0.2, 0.12), beam, false, Vector3(0, 0, ang))
	k.box(Vector3(4.4, hf - 0.12, 0), Vector3(0.18, 0.24, 14.0), beam, false)
	for px in [-3.0, 0.0, 3.0]:
		k.box(Vector3(px, hb + 0.2 + (px + 4.5) * (hf - hb) / 9.0, 0), Vector3(0.08, 0.12, 14.0), beam, false)
	# what little sky comes in through the open east side (the roof shades the moon, and
	# flat ambient alone leaves the bays unreadable)
	for sz in [-3.6, 3.6]:
		var spill := Build.omni(k.root, Vector3(1.2, 2.5, sz), Color(0.5, 0.62, 0.74), 0.5, 8.0)
		spill.light_specular = 0.0
	# vehicles: pickup in the south bay, tractor in the middle one, both nose-out (east)
	var truck := _model(k.root, "pickup.glb", Vector3(0.2, 0.0, 4.6), 90.0, Vector3(1.0, 1.0, 1.28))
	if truck != null:
		_weather(truck, Color(0.5, 0.42, 0.4))
		R["models"]["pickup"] = truck
	k.solid(Vector3(0.2, 0.85, 4.6), Vector3(4.9, 1.7, 1.95))
	var tractor := _model(k.root, "tractor.glb", Vector3(-0.4, 0.0, 0.0), 90.0)
	if tractor != null:
		_weather(tractor, Color(0.5, 0.46, 0.42))
		R["models"]["tractor"] = tractor
	k.solid(Vector3(-0.4, 1.25, 0.0), Vector3(3.5, 2.5, 2.1))
	var start := Interactable.make(k.root, Vector3(0.6, 1.1, 3.55), Vector3(1.2, 1.0, 0.4), "Try the truck", "Use_pickup")
	start.enabled = false
	R["use"]["pickup"] = start
	# north bay: bench, drums, tyres, shelves, a tarped harrow
	Props.workbench(k.root, Vector3(-1.2, 0.0, -6.55), 0.0, 2.6)
	Props.shelves(k.root, Vector3(-4.2, 0.0, -4.4), 90.0, 1.8, 1.9, "boxes")
	for d in [[-3.9, -6.4, 0.0], [-3.2, -6.45, 0.0], [-3.75, -5.75, 1.0]]:
		k.cyl(Vector3(float(d[0]), 0.45, float(d[1])), 0.29, 0.9, rust if float(d[2]) > 0.5 else Build.flat(Color(0.1, 0.2, 0.34), 0.55, 0.3), true)
	var tyre := Build.flat(Color(0.03, 0.03, 0.03), 0.92)
	for t in 3:
		k.cyl(Vector3(2.9, 0.12 + t * 0.24, -6.2), 0.4, 0.23, tyre, false, Vector3(0, t * 20.0, 0), 14)
	k.solid(Vector3(2.9, 0.36, -6.2), Vector3(0.8, 0.72, 0.8))
	var tarp := Build.mat("fabric", Color(0.3, 0.42, 0.46), 0.8)
	k.box(Vector3(0.6, 0.45, -4.3), Vector3(2.6, 0.9, 1.5), tarp)
	k.box(Vector3(0.6, 0.93, -4.3), Vector3(2.2, 0.08, 1.1), tarp, false, Vector3(3, 6, 2))
	for jc in [[2.2, -3.0], [2.55, -3.1]]:
		k.box(Vector3(float(jc[0]), 0.23, float(jc[1])), Vector3(0.17, 0.46, 0.34), Build.flat(Color(0.5, 0.1, 0.08), 0.5), false)
	# south bay clutter: log pile along the wall
	for li in 9:
		k.cyl(Vector3(-3.6 + (li % 5) * 0.3 + (0.15 if li >= 5 else 0.0), 0.14 + (0.26 if li >= 5 else 0.0), 6.4), 0.14, 1.1,
			Build.mat("bark", Color(0.8, 0.8, 0.8), 1.5), false, Vector3(90, 0, 0), 8)
	k.solid(Vector3(-3.0, 0.3, 6.4), Vector3(1.7, 0.6, 1.1))
	# light + switch on the bay post
	var l := Props.ceiling_light(k.root, Vector3(0.5, hb + 0.2, -2.3), "shed", 1.6, 10.0, true, Build.TUNGSTEN_DIM, 0.5, "shed")
	l.switched_on = false
	l._refresh(1.0)
	R["lights"]["shed"] = l
	R["switches"]["shed"] = LightSwitch.make(k.root, Vector3(4.295, 1.3, -2.3), -90.0, [l])
	Sfx.reverb_area(k.root, Vector3(0, 2.0, 0), Vector3(9, 4, 14), "ReverbRoom", 0.25)
	R["shed"] = k
	var P: Dictionary = R["points"]
	P["shed_front"] = o + Vector3(8.0, 0, 0.5)
	P["shed_in"] = o + Vector3(2.6, 0, -2.4)
	P["shed_walt"] = o + Vector3(-2.6, 0, -4.9)
	P["pickup_door"] = o + Vector3(0.6, 0, 3.1)


# ----------------------------------------------------------------------------- well, clothesline

static func _well(root: Node3D, R: Dictionary) -> void:
	var o := Vector3(WELL.x, Terrain.pad_height("well"), WELL.y)
	var k := Kit.new(root, "Well", o, 0.0, "concrete")
	var stone := Build.mat("stone", Color(0.6, 0.62, 0.58), 0.7)
	var wood := Build.mat("planks", Color(0.55, 0.52, 0.48), 0.9)
	k.cyl(Vector3(0, 0.4, 0), 0.9, 0.8, stone, true, Vector3.ZERO, 14)
	k.cyl(Vector3(0, 0.805, 0), 0.62, 0.01, Build.flat(Color(0.0, 0.0, 0.0), 1.0), false, Vector3.ZERO, 14)
	# boards nailed over most of the mouth
	for b in [[-0.38, 4.0], [-0.1, -3.0], [0.2, 6.0]]:
		k.box(Vector3(float(b[0]), 0.83, 0.0), Vector3(0.24, 0.035, 1.75), wood, false, Vector3(0, float(b[1]), 0))
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * 0.82, 1.25, 0), Vector3(0.11, 1.9, 0.11), wood, false)
		k.box(Vector3(sx * 0.42, 2.38, 0), Vector3(1.1, 0.04, 1.3), wood, false, Vector3(0, 0, -sx * 28.0))
	k.cyl(Vector3(0, 1.75, 0), 0.07, 1.6, wood, false, Vector3(0, 0, 90), 8)
	k.cyl(Vector3(0.95, 1.75, 0.18), 0.012, 0.36, Build.flat(Color(0.12, 0.12, 0.12), 0.6, 0.6), false, Vector3(90, 0, 0), 6)
	k.cyl(Vector3(0.62, 0.99, 0.55), 0.14, 0.26, Build.flat(Color(0.3, 0.31, 0.33), 0.5, 0.7), false, Vector3(0, 0, 8), 10, 0.17)
	R["well"] = k


static func _clothesline(root: Node3D, R: Dictionary) -> void:
	var o := g(LINE.x, LINE.y)
	var k := Kit.new(root, "Clothesline", o, 0.0, "wood")
	var wood := Build.mat("planks", Color(0.6, 0.57, 0.52), 0.9)
	var cord := Build.flat(Color(0.75, 0.74, 0.7), 0.8)
	for sx in [-3.0, 3.0]:
		k.box(Vector3(sx, 1.0, 0), Vector3(0.1, 2.0, 0.1), wood)
		k.box(Vector3(sx, 1.95, 0), Vector3(0.08, 0.08, 1.3), wood, false)
		k.box(Vector3(sx * 0.93, 1.5, 0), Vector3(0.06, 1.0, 0.06), wood, false, Vector3(0, 0, sx * 8.0))
	for lz in [-0.55, 0.0, 0.55]:
		k.box(Vector3(0, 1.93, lz), Vector3(6.0, 0.012, 0.012), cord, false)
	# the wash: four things left out. Pickups, switched on by the chores beat.
	var cloths := [
		["wash_1", Vector3(-1.9, 1.38, 0.0), Vector3(1.5, 1.1, 0.012), Color(0.78, 0.77, 0.72)],   # sheet
		["wash_2", Vector3(0.1, 1.55, 0.55), Vector3(0.7, 0.75, 0.012), Color(0.38, 0.44, 0.56)],   # work shirt
		["wash_3", Vector3(1.5, 1.6, 0.0), Vector3(0.5, 0.62, 0.012), Color(0.8, 0.62, 0.66)],      # June's dress
		["wash_4", Vector3(1.9, 1.5, -0.55), Vector3(0.9, 0.85, 0.012), Color(0.6, 0.58, 0.44)],    # towel
	]
	for c in cloths:
		var sz: Vector3 = c[2]
		var pk := Pickup.make(k.root, c[1], "wash", "Take down the wash", sz + Vector3(0.1, 0.1, 0.3))
		pk.name = "Pickup_" + String(c[0])
		pk.sfx = "cloth_rustle"
		pk.enabled = false
		var m := StandardMaterial3D.new()
		m.albedo_color = c[3]
		m.roughness = 1.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		Build.loose_box(pk, Vector3.ZERO, sz, m)
		for px in [-sz.x * 0.4, sz.x * 0.4]:
			Build.loose_box(pk, Vector3(px, sz.y * 0.5 + 0.02, 0), Vector3(0.015, 0.07, 0.03), Build.flat(Color(0.7, 0.6, 0.4)))
		R["pickups"][c[0]] = pk
	Props.laundry_basket(k.root, Vector3(-0.6, 0.0, 1.1))
	R["clothesline"] = k


# ----------------------------------------------------------------------------- fences

class FenceSet:
	var posts: Array = []
	var wires: Array = []
	var boards: Array = []
	var body: StaticBody3D
	var rng := RandomNumberGenerator.new()

	## kind: "wire" or "board". `collide` adds a thin wall along the run.
	func run(a: Vector2, b: Vector2, kind := "wire", collide := false) -> void:
		var length := a.distance_to(b)
		var n := maxi(int(ceil(length / 3.0)), 1)
		var prev := Vector3.ZERO
		var ph := 1.35 if kind == "wire" else 1.5
		for i in n + 1:
			var p2 := a.lerp(b, float(i) / float(n))
			var base := Farm.g(p2.x, p2.y)
			var lean := Basis(Vector3(1, 0, 0), rng.randf_range(-0.05, 0.05)) * Basis(Vector3(0, 0, 1), rng.randf_range(-0.05, 0.05))
			var pw := 0.1 if kind == "wire" else 0.13
			posts.append(Transform3D(lean * Basis.from_scale(Vector3(pw, ph + 0.2, pw)), base + Vector3(0, ph * 0.5 - 0.1, 0)))
			if i > 0:
				if kind == "wire":
					for h in [0.4, 0.78, 1.16]:
						wires.append(Farm._beam_xf(prev + Vector3(0, h, 0), base + Vector3(0, h, 0), 0.014, 0.014))
				else:
					for h in [0.45, 0.9, 1.35]:
						boards.append(Farm._beam_xf(prev + Vector3(0, h, 0), base + Vector3(0, h, 0), 0.14, 0.03))
				if collide:
					var mid := (prev + base) * 0.5
					var d := base - prev
					var cs := CollisionShape3D.new()
					var sh := BoxShape3D.new()
					sh.size = Vector3(d.length(), 3.0, 0.14)
					cs.shape = sh
					cs.position = mid + Vector3(0, 1.3, 0)
					cs.rotation.y = atan2(-d.z, d.x)
					body.add_child(cs)
			prev = base


static func _fence_set(root: Node3D, node_name: String) -> FenceSet:
	var f := FenceSet.new()
	f.rng.seed = hash(node_name)
	f.body = StaticBody3D.new()
	f.body.name = node_name + "_Col"
	f.body.collision_layer = 1
	f.body.collision_mask = 0
	f.body.set_meta("surface", "wood")
	root.add_child(f.body)
	return f


static func _commit_fences(root: Node3D, f: FenceSet, node_name: String) -> void:
	var post_m := Build.mat("planks", Color(0.5, 0.48, 0.45), 1.5, false)
	if not f.posts.is_empty():
		_mm(root, node_name + "_Posts", Build.unit_box(), post_m, f.posts)
	if not f.wires.is_empty():
		_mm(root, node_name + "_Wires", Build.unit_box(), Build.flat(Color(0.2, 0.2, 0.2), 0.5, 0.7), f.wires)
	if not f.boards.is_empty():
		_mm(root, node_name + "_Boards", Build.unit_box(), post_m, f.boards)


static func _paddock(root: Node3D, R: Dictionary) -> void:
	var f := _fence_set(root, "Paddock")
	var x0 := 26.0
	var x1 := 41.5
	var zs := BARN.y - 9.3
	var zn := -56.0
	f.run(Vector2(x0, zs), Vector2(BARN.x - 6.1, zs + 0.15), "board", true)
	f.run(Vector2(BARN.x + 6.1, zs + 0.15), Vector2(x1, zs), "board", true)
	f.run(Vector2(x0, zs), Vector2(x0, -44.0), "board", true)
	f.run(Vector2(x0, -47.0), Vector2(x0, zn), "board", true)
	f.run(Vector2(x0, zn), Vector2(x1, zn), "board", true)
	f.run(Vector2(x1, zn), Vector2(x1, zs), "board", true)
	_commit_fences(root, f, "Paddock")
	var k := Kit.new(root, "PaddockProps", Vector3.ZERO, 0.0, "wood")
	var planks := Build.mat("planks", Color(0.5, 0.48, 0.45), 1.0)
	# gate left standing open
	var gp := g(x0, -47.0)
	k.box(gp + Vector3(-1.35, 0.75, -0.4), Vector3(2.9, 0.1, 0.04), planks, true, Vector3(0, 16, 0))
	for gy in [0.35, 1.15]:
		k.box(gp + Vector3(-1.35, gy, -0.4), Vector3(2.9, 0.1, 0.04), planks, false, Vector3(0, 16, 0))
	k.box(gp + Vector3(-1.35, 0.75, -0.4), Vector3(3.1, 0.08, 0.035), planks, false, Vector3(0, 16, 16))
	# stock tank and hay ring
	var galv := Build.flat(Color(0.42, 0.44, 0.46), 0.4, 0.7)
	var tp := g(39.2, -44.5)
	k.cyl(tp + Vector3(0, 0.32, 0), 0.95, 0.64, galv, true, Vector3.ZERO, 16)
	k.cyl(tp + Vector3(0, 0.6, 0), 0.9, 0.02, Build.flat(Color(0.01, 0.02, 0.025), 0.05), false, Vector3.ZERO, 16)
	var hr := g(31.0, -51.0)
	k.cyl(hr + Vector3(0, 0.5, 0), 0.95, 1.0, Build.mat("hay", Color(1.2, 1.05, 0.7), 0.9), true, Vector3.ZERO, 14)
	R["points"]["paddock"] = g(33.0, -47.0)
	R["points"]["paddock_gate"] = g(24.5, -45.5)
	var cows: Array = []
	for cp in [[30.0, -45.0], [35.5, -50.0], [37.5, -46.0]]:
		cows.append(g(float(cp[0]), float(cp[1])))
	R["points"]["cows_paddock"] = cows


static func _fences(root: Node3D, _R: Dictionary) -> void:
	var f := _fence_set(root, "Fences")
	var ce := Terrain.creek_x(BOUND_N) - 5.0
	f.run(Vector2(BOUND_W, BOUND_N), Vector2(ce, BOUND_N))
	f.run(Vector2(BOUND_W, BOUND_N), Vector2(BOUND_W, BOUND_S))
	f.run(Vector2(BOUND_W, BOUND_S), Vector2(LANE_W, BOUND_S))
	f.run(Vector2(LANE_E, BOUND_S), Vector2(Terrain.creek_x(BOUND_S) - 5.0, BOUND_S))
	f.run(Vector2(LANE_W, BOUND_S), Vector2(LANE_W, GATE_Z))
	f.run(Vector2(LANE_E, BOUND_S), Vector2(LANE_E, GATE_Z))
	var gx := Terrain.drive_x(GATE_Z)
	f.run(Vector2(LANE_W, GATE_Z), Vector2(gx - 2.25, GATE_Z), "wire", true)
	f.run(Vector2(gx + 2.25, GATE_Z), Vector2(LANE_E, GATE_Z), "wire", true)
	# a stretch of old fence on the far bank of the creek
	var z := -70.0
	while z < 60.0:
		f.run(Vector2(Terrain.creek_x(z) + 7.0, z), Vector2(Terrain.creek_x(z + 13.0) + 7.0, z + 13.0))
		z += 13.0
	_commit_fences(root, f, "Fences")


# ----------------------------------------------------------------------------- lane, gate, road

static func _lane(root: Node3D, R: Dictionary) -> void:
	var k := Kit.new(root, "Lane", Vector3.ZERO, 0.0, "concrete")
	var gx := Terrain.drive_x(GATE_Z)
	var gy := Terrain.height(gx, GATE_Z)
	var wood := Build.mat("planks", Color(0.5, 0.48, 0.45), 1.0)
	var galv := Build.flat(Color(0.4, 0.42, 0.44), 0.45, 0.7)
	# stock gate: hinge on the west post, swings out towards the road
	for sx in [-1.0, 1.0]:
		k.box(Vector3(gx + sx * 2.2, gy + 0.85, GATE_Z), Vector3(0.18, 1.9, 0.18), wood)
	var gate := Door.make_bare(k.root, Vector3(gx - 2.08, gy + 0.18, GATE_Z), 4.16, 1.25, 0.0, "stock_gate", 0.08, "concrete")
	for i in 5:
		Build.loose_box(gate, Vector3(2.08, 0.03 + i * 0.3, 0), Vector3(4.16, 0.045, 0.045), galv)
	for x in [0.03, 2.08, 4.13]:
		Build.loose_box(gate, Vector3(x, 0.63, 0), Vector3(0.045, 1.25, 0.045), galv)
	Build.loose_box(gate, Vector3(1.05, 0.63, 0), Vector3(2.4, 0.04, 0.04), galv, Vector3(0, 0, 30.5))
	Build.loose_box(gate, Vector3(3.1, 0.63, 0), Vector3(2.4, 0.04, 0.04), galv, Vector3(0, 0, -30.5))
	var chain := Build.flat(Color(0.2, 0.2, 0.21), 0.5, 0.8)
	Build.loose_box(gate, Vector3(4.12, 0.78, 0), Vector3(0.2, 0.05, 0.12), chain)
	Build.loose_box(gate, Vector3(4.2, 0.66, 0.06), Vector3(0.06, 0.09, 0.03), Build.flat(Color(0.5, 0.42, 0.2), 0.4, 0.8))
	gate.label = "gate"
	gate.locked = true
	gate.locked_prompt = "Chained shut"
	gate.key_item = "walt_keys"
	gate.fixed_swing = -1
	gate.open_angle_deg = 100.0
	gate.sfx_open = "gate_creak"
	gate.sfx_close = "gate_creak"
	R["doors"]["stock_gate"] = gate
	var climb := Interactable.make(k.root, Vector3(gx, gy + 0.9, GATE_Z - 0.25), Vector3(3.6, 1.2, 0.3), "Climb over", "Use_climb_gate")
	climb.enabled = false
	R["use"]["climb_gate"] = climb

	# county road
	var ry := Terrain.pad_height("road")
	var road := k.sub_body("concrete")
	var asphalt := Build.mat("asphalt", Color(0.5, 0.5, 0.52), 0.35)
	k.box(Vector3(0, ry - 0.12, Terrain.ROAD_Z), Vector3(260.0, 0.4, Terrain.ROAD_HALF * 2.0), asphalt, true, Vector3.ZERO, road)
	var paint := Build.flat(Color(0.62, 0.52, 0.18), 0.8)
	for sz in [-0.09, 0.09]:
		k.box(Vector3(0, ry + 0.082, Terrain.ROAD_Z + sz), Vector3(260.0, 0.004, 0.1), paint, false)
	for sz in [-1.0, 1.0]:
		k.box(Vector3(0, ry + 0.082, Terrain.ROAD_Z + sz * (Terrain.ROAD_HALF - 0.25)), Vector3(260.0, 0.004, 0.1),
			Build.flat(Color(0.62, 0.62, 0.6), 0.8), false)
	# mailbox and the road-name sign at the mouth of the lane
	var rx := Terrain.drive_x(Terrain.ROAD_Z - 4.0)
	var mb := Vector3(rx + 3.3, ry, Terrain.ROAD_Z - 4.4)
	k.box(mb + Vector3(0, 0.55, 0), Vector3(0.1, 1.1, 0.1), wood)
	k.box(mb + Vector3(0, 1.2, 0), Vector3(0.2, 0.22, 0.5), Build.flat(Color(0.2, 0.21, 0.22), 0.5, 0.5), false)
	k.cyl(mb + Vector3(0, 1.31, 0), 0.1, 0.5, Build.flat(Color(0.2, 0.21, 0.22), 0.5, 0.5), false, Vector3(90, 0, 0), 10)
	k.quad(mb + Vector3(-0.102, 1.2, 0), Vector2(0.44, 0.16), Build.image_mat(Props.GEN + "mailbox.jpg"), Vector3(0, -90, 0))
	k.quad(mb + Vector3(0.102, 1.2, 0), Vector2(0.44, 0.16), Build.image_mat(Props.GEN + "mailbox.jpg"), Vector3(0, 90, 0))
	k.box(mb + Vector3(0.11, 1.38, 0.12), Vector3(0.01, 0.16, 0.04), Build.flat(Color(0.6, 0.1, 0.08), 0.6), false)
	var sp := Vector3(rx - 4.2, ry, Terrain.ROAD_Z - 4.6)
	k.cyl(sp + Vector3(0, 1.4, 0), 0.03, 2.8, galv, true, Vector3.ZERO, 8)
	var sign_m := Build.image_mat(Props.GEN + "road_sign.jpg", 0.05)
	k.quad(sp + Vector3(0, 2.62, 0.012), Vector2(0.9, 0.22), sign_m)
	k.quad(sp + Vector3(0, 2.62, -0.012), Vector2(0.9, 0.22), sign_m, Vector3(0, 180, 0))
	R["points"]["mailbox"] = mb + Vector3(-0.9, 0, 0)

	# power line: along the road, then up the lane to the house
	var pole_m := Build.mat("bark", Color(0.42, 0.4, 0.38), 2.0)
	var poles: Array = []
	for px in [-105.0, -60.0, -15.0, 30.0, 75.0, 120.0]:
		poles.append(g(px, Terrain.ROAD_Z + 5.4))
	var road_n := poles.size()
	var z := 380.0
	while z > 20.0:
		poles.append(g(Terrain.drive_x(z) - 7.0, z))
		z -= 44.5
	for pi in poles.size():
		var p: Vector3 = poles[pi]
		k.cyl(p + Vector3(0, 4.1, 0), 0.13, 8.4, pole_m, true, Vector3.ZERO, 8, 0.1)
		k.box(p + Vector3(0, 7.7, 0), Vector3(1.5, 0.1, 0.1), pole_m, false, Vector3(0, 90.0 if pi < road_n else 0.0, 0))
	# transformer on the pole nearest the house
	var last: Vector3 = poles[-1]
	k.cyl(last + Vector3(0.3, 6.6, 0), 0.24, 0.7, Build.flat(Color(0.3, 0.31, 0.32), 0.5, 0.5), false, Vector3.ZERO, 10)
	R["points"]["transformer"] = last + Vector3(0.3, 6.6, 0)
	R["points"]["poles"] = poles
	var wires: Array = []
	var links: Array = []
	for i in road_n - 1:
		links.append([poles[i], poles[i + 1], Vector3(0, 0, 0.65)])
	links.append([poles[2], poles[road_n], Vector3(0.6, 0, 0)])
	for i in range(road_n, poles.size() - 1):
		links.append([poles[i], poles[i + 1], Vector3(0.65, 0, 0)])
	links.append([last, Vector3(-5.9, 6.2, 4.4) - Vector3(0, 7.7, 0), Vector3(0.05, 0, 0)])
	for l in links:
		for s in [-1.0, 1.0]:
			var a: Vector3 = (l[0] as Vector3) + Vector3(0, 7.78, 0) + (l[2] as Vector3) * s
			var b: Vector3 = (l[1] as Vector3) + Vector3(0, 7.78, 0) + (l[2] as Vector3) * s
			var sag := minf(a.distance_to(b) * 0.022, 1.1)
			var prev := a
			for j in range(1, 7):
				var t := float(j) / 6.0
				var q := a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
				wires.append(_beam_xf(prev, q, 0.02, 0.02))
				prev = q
	_mm(root, "PowerLines", Build.unit_box(), Build.flat(Color(0.02, 0.02, 0.02), 0.6), wires)
	R["lane"] = k


# ----------------------------------------------------------------------------- bounds

static func _bounds(root: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Bounds"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	root.add_child(body)
	var segs: Array = [
		[Vector2(BOUND_W, BOUND_N), Vector2(76.0, BOUND_N)],
		[Vector2(BOUND_W, BOUND_N), Vector2(BOUND_W, BOUND_S)],
		[Vector2(BOUND_W, BOUND_S), Vector2(LANE_W, BOUND_S)],
		[Vector2(LANE_E, BOUND_S), Vector2(76.0, BOUND_S)],
		[Vector2(LANE_W, BOUND_S), Vector2(LANE_W, GATE_Z + 4.0)],
		[Vector2(LANE_E, BOUND_S), Vector2(LANE_E, GATE_Z + 4.0)],
		[Vector2(LANE_W, GATE_Z + 4.0), Vector2(-40.0, GATE_Z + 4.0)],
		[Vector2(LANE_E, GATE_Z + 4.0), Vector2(46.0, GATE_Z + 4.0)],
		[Vector2(-40.0, GATE_Z + 4.0), Vector2(-40.0, Terrain.ROAD_Z + 7.5)],
		[Vector2(46.0, GATE_Z + 4.0), Vector2(46.0, Terrain.ROAD_Z + 7.5)],
		[Vector2(-40.0, Terrain.ROAD_Z + 7.5), Vector2(46.0, Terrain.ROAD_Z + 7.5)],
	]
	var z := BOUND_N
	while z < BOUND_S:
		var zn := minf(z + 9.0, BOUND_S)
		segs.append([Vector2(Terrain.creek_x(z) + 4.4, z), Vector2(Terrain.creek_x(zn) + 4.4, zn)])
		z = zn
	# the pond: you can wade the shallows, a low unseen lip keeps you out of the deep middle
	for i in 16:
		var ang := TAU * float(i) / 16.0
		var lip := CollisionShape3D.new()
		var lsh := BoxShape3D.new()
		lsh.size = Vector3(2.0 * POND_LIP_R * tan(PI / 16.0) + 0.3, 3.0, 0.3)
		lip.shape = lsh
		lip.position = Vector3(Terrain.POND.x + cos(ang) * POND_LIP_R, Terrain.pond_water_y() + 0.4, Terrain.POND.y + sin(ang) * POND_LIP_R)
		lip.rotation.y = PI * 0.5 - ang
		body.add_child(lip)
	for s in segs:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var d := b - a
		var n := maxi(int(ceil(d.length() / 20.0)), 1)
		for i in n:
			var p := a.lerp(b, float(i) / float(n))
			var q := a.lerp(b, float(i + 1) / float(n))
			var mid := (p + q) * 0.5
			var cs := CollisionShape3D.new()
			var sh := BoxShape3D.new()
			sh.size = Vector3(p.distance_to(q) + 0.4, 12.0, 0.4)
			cs.shape = sh
			cs.position = Vector3(mid.x, Terrain.height(mid.x, mid.y) + 3.0, mid.y)
			cs.rotation.y = atan2(-(q.y - p.y), q.x - p.x)
			body.add_child(cs)


# ----------------------------------------------------------------------------- water

static func _water(root: Node3D, R: Dictionary) -> void:
	var n := NoiseTexture2D.new()
	n.width = 256
	n.height = 256
	n.seamless = true
	var fn := FastNoiseLite.new()
	fn.seed = 21
	fn.frequency = 0.03
	fn.fractal_octaves = 3
	n.noise = fn
	var pond_m := ShaderMaterial.new()
	pond_m.shader = load("res://shaders/water.gdshader")
	pond_m.set_shader_parameter("noise_tex", n)
	pond_m.set_shader_parameter("ripple", 0.22)
	var pond := MeshInstance3D.new()
	pond.name = "Pond"
	var pm := PlaneMesh.new()
	pm.size = Vector2(26, 26)
	pond.mesh = pm
	pond.material_override = pond_m
	pond.position = Vector3(Terrain.POND.x, Terrain.pond_water_y(), Terrain.POND.y)
	pond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pond)
	# creek: a strip that follows the channel
	var creek_m := pond_m.duplicate() as ShaderMaterial
	creek_m.set_shader_parameter("flow", Vector2(0.0, 0.035))
	creek_m.set_shader_parameter("ripple", 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := Terrain.creek_water_y()
	var z := -124.0
	while z < 200.0:
		var z2 := z + 4.0
		var a := Terrain.creek_x(z)
		var b := Terrain.creek_x(z2)
		var v: Array = [Vector3(a - 4.0, y, z), Vector3(a + 4.0, y, z), Vector3(b + 4.0, y, z2), Vector3(b - 4.0, y, z2)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v[i])
		z = z2
	var creek := MeshInstance3D.new()
	creek.name = "Creek"
	creek.mesh = st.commit()
	creek.material_override = creek_m
	creek.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(creek)
	# a short plank jetty on the west shore of the pond
	var k := Kit.new(root, "Jetty", Vector3.ZERO, 0.0, "wood")
	var wood := Build.mat("planks", Color(0.5, 0.48, 0.45), 1.0)
	var jy := Terrain.pond_water_y() + 0.38
	var jx0 := Terrain.POND.x - 10.2
	k.box(Vector3(jx0 + 1.65, jy - 0.04, Terrain.POND.y), Vector3(3.5, 0.07, 1.2), wood)
	for px in [0.6, 1.9, 3.2]:
		for pz in [-0.55, 0.55]:
			k.box(Vector3(jx0 + px, jy - 0.7, Terrain.POND.y + pz), Vector3(0.1, 1.5, 0.1), wood, false)
	R["points"]["jetty"] = Vector3(jx0 + 2.7, jy, Terrain.POND.y)
	R["water"] = {"pond": pond, "creek": creek}


# ----------------------------------------------------------------------------- vegetation

static func _blocked(x: float, z: float) -> bool:
	if absf(x) < 8.5 and z > -8.0 and z < 9.5:
		return true
	if absf(x - BARN.x) < 7.2 and absf(z - BARN.y) < 10.4:
		return true
	if absf(x - SHED.x) < 5.2 and absf(z - SHED.y) < 7.6:
		return true
	if absf(x - (COOP.x + 1.2)) < 4.6 and absf(z - COOP.y) < 3.2:
		return true
	if Vector2(x, z).distance_to(SILO) < 3.4 or Vector2(x, z).distance_to(WELL) < 1.3:
		return true
	if Vector2(x, z).distance_to(Terrain.POND) < 8.6:
		return true
	if absf(x - Terrain.creek_x(z)) < 2.8:
		return true
	return false


static func _vegetation(root: Node3D, R: Dictionary) -> void:
	var veg := Node3D.new()
	veg.name = "Vegetation"
	root.add_child(veg)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242

	# --- standing corn (west part of the field) ---
	var corn_m := _foliage("corn.png", Color(0.78, 0.74, 0.62), 0.09, 2.5, 0.35)
	var corn_mesh := _card(1.05, 2.5)
	var chunks: Dictionary = {}
	var x := float(Terrain.CORN[0]) + 0.4
	while x < Terrain.CORN_STANDING_X1:
		var z := float(Terrain.CORN[2]) + 0.3
		while z < float(Terrain.CORN[3]) - 0.2:
			var px := x + rng.randf_range(-0.08, 0.08)
			var pz := z + rng.randf_range(-0.1, 0.1)
			var s := rng.randf_range(0.82, 1.14)
			var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
			var key := Vector2i(floori(px / 24.0), floori(pz / 24.0))
			if not chunks.has(key):
				chunks[key] = [[], []]
			chunks[key][0].append(Transform3D(b, g(px, pz, -0.03)))
			chunks[key][1].append(Color(rng.randf(), rng.randf(), 0, 0))
			z += 0.44
		x += 0.8
	var corn_nodes: Array = []
	for key in chunks.keys():
		corn_nodes.append(_mm(veg, "Corn_%d_%d" % [key.x, key.y], corn_mesh, corn_m, chunks[key][0], chunks[key][1], 95.0))
	R["veg"]["corn_material"] = corn_m

	# --- stubble (harvested east part) ---
	var stub_m := _foliage("stubble.png", Color(0.8, 0.76, 0.64), 0.0, 0.3, 0.2)
	var stub_mesh := _card(1.0, 0.3, false)
	chunks = {}
	x = Terrain.CORN_STANDING_X1 + 0.6
	while x < float(Terrain.CORN[1]) - 0.3:
		var z2 := float(Terrain.CORN[2]) + 0.5
		while z2 < float(Terrain.CORN[3]) - 0.3:
			var px2 := x + rng.randf_range(-0.05, 0.05)
			var pz2 := z2 + rng.randf_range(-0.2, 0.2)
			var b2 := Basis(Vector3.UP, PI * 0.5 + rng.randf_range(-0.25, 0.25)).scaled(Vector3(1.0, rng.randf_range(0.7, 1.3), 1.0))
			var key2 := Vector2i(floori(px2 / 24.0), floori(pz2 / 24.0))
			if not chunks.has(key2):
				chunks[key2] = [[], []]
			chunks[key2][0].append(Transform3D(b2, g(px2, pz2, -0.02)))
			chunks[key2][1].append(Color(rng.randf(), rng.randf(), 0, 0))
			z2 += 0.95
		x += 0.8
	for key in chunks.keys():
		_mm(veg, "Stubble_%d_%d" % [key.x, key.y], stub_mesh, stub_m, chunks[key][0], chunks[key][1], 60.0)

	# --- grass tufts: pasture, verges, the lane ---
	var grass_m := _foliage("grass_tuft.png", Color(0.44, 0.45, 0.3), 0.05, 0.5, 0.3, 0.35)
	var grass_mesh := _card(1.0, 0.5)
	chunks = {}
	var tries := 0
	while tries < 26000:
		tries += 1
		var gxp := rng.randf_range(BOUND_W - 6.0, 74.0)
		var gzp := rng.randf_range(BOUND_N - 6.0, BOUND_S + 8.0)
		if _blocked(gxp, gzp):
			continue
		var w := Terrain.weights(gxp, gzp)
		var grassy := 1.0 - w.r - w.g - w.b - w.a
		if rng.randf() > grassy + w.r * 0.12:
			continue
		_tuft(chunks, rng, gxp, gzp)
	tries = 0
	while tries < 13000:
		tries += 1
		var lz := rng.randf_range(BOUND_S, Terrain.ROAD_Z - 4.0)
		var lx := rng.randf_range(LANE_W - 8.0, LANE_E + 8.0)
		var wl := Terrain.weights(lx, lz)
		if wl.g > 0.2:
			continue
		_tuft(chunks, rng, lx, lz)
	for key in chunks.keys():
		_mm(veg, "Grass_%d_%d" % [key.x, key.y], grass_mesh, grass_m, chunks[key][0], chunks[key][1], 58.0)
	# reeds round the pond
	var reed_xf: Array = []
	var reed_c: Array = []
	for i in 260:
		var a := rng.randf_range(0.0, TAU)
		var r := rng.randf_range(Terrain.POND_R - 2.6, Terrain.POND_R + 0.6)
		if absf(angle_difference(a, PI)) < 0.35:
			continue      # leave the jetty clear
		var rp := Terrain.POND + Vector2(cos(a), sin(a)) * r
		var s2 := rng.randf_range(1.6, 2.8)
		reed_xf.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(0.8, s2, 0.8)), g(rp.x, rp.y, -0.05)))
		reed_c.append(Color(rng.randf(), rng.randf(), 0, 0))
	_mm(veg, "Reeds", grass_mesh, grass_m, reed_xf, reed_c, 90.0)

	_trees(veg, root, R, rng)


static func _tuft(chunks: Dictionary, rng: RandomNumberGenerator, x: float, z: float) -> void:
	var s := rng.randf_range(0.7, 1.5)
	var key := Vector2i(floori(x / 30.0), floori(z / 30.0))
	if not chunks.has(key):
		chunks[key] = [[], []]
	chunks[key][0].append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * rng.randf_range(0.8, 1.4), s)), g(x, z, -0.03)))
	chunks[key][1].append(Color(rng.randf(), rng.randf(), 0, 0))


static func _trees(veg: Node3D, root: Node3D, _R: Dictionary, rng: RandomNumberGenerator) -> void:
	var kinds := ["tree_1.png", "tree_2.png", "tree_3.png", "tree_pine.png"]
	var xf: Array = [[], [], [], []]
	var cu: Array = [[], [], [], []]
	var add := func(x: float, z: float, hgt: float, kind: int) -> void:
		var wid := hgt * (0.5 if kind == 3 else 1.0)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(wid, hgt, wid))
		xf[kind].append(Transform3D(b, g(x, z, -0.15)))
		cu[kind].append(Color(rng.randf(), rng.randf(), 0, 0))
	var pick := func() -> int:
		var r := rng.randf()
		return 3 if r < 0.3 else (0 if r < 0.55 else (1 if r < 0.8 else 2))
	# tree lines outside the fences
	for i in 150:
		add.call(rng.randf_range(-122.0, BOUND_W - 3.0), rng.randf_range(-120.0, 98.0), rng.randf_range(10.0, 17.0), pick.call())
	for i in 150:
		add.call(rng.randf_range(-122.0, 110.0), rng.randf_range(-122.0, BOUND_N - 3.0), rng.randf_range(10.0, 17.0), pick.call())
	for i in 120:
		var tz := rng.randf_range(-120.0, 98.0)
		add.call(rng.randf_range(Terrain.creek_x(tz) + 9.0, 120.0), tz, rng.randf_range(10.0, 17.0), pick.call())
	for i in 60:
		var sx := rng.randf_range(-122.0, 120.0)
		if sx > LANE_W - 6.0 and sx < LANE_E + 6.0:
			continue
		add.call(sx, rng.randf_range(BOUND_S + 5.0, 98.0), rng.randf_range(9.0, 15.0), pick.call())
	# both sides of the lane, thinning into fields, and behind the county road
	for i in 330:
		var lz := rng.randf_range(BOUND_S + 4.0, 448.0)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var off := 5.0 + 55.0 * pow(rng.randf(), 1.7)
		var lx := (LANE_W - off) if side < 0.0 else (LANE_E + off)
		if lz > GATE_Z and lz < Terrain.ROAD_Z + 9.0 and lx > -44.0 and lx < 50.0:
			continue
		if lx < -68.0 or lx > 82.0:
			continue
		add.call(lx, lz, rng.randf_range(9.0, 16.0), pick.call())
	for i in 80:
		add.call(rng.randf_range(-68.0, 82.0), rng.randf_range(Terrain.ROAD_Z + 10.0, 450.0), rng.randf_range(10.0, 17.0), pick.call())
	# feature trees inside the farm, with real trunks
	var feature := [
		[-10.5, 15.5, 15.0, 0], [-19.5, -17.5, 11.0, 1], [59.0, 13.0, 13.0, 2], [46.5, 32.5, 12.0, 0],
		[21.0, -27.0, 13.0, 2], [-52.0, 30.0, 14.0, 1], [-40.0, -30.0, 12.0, 0], [30.0, 52.0, 14.0, 2],
		[-58.0, -36.0, 12.0, 3], [60.0, -60.0, 14.0, 3], [-66.0, 58.0, 13.0, 3],
	]
	var k := Kit.new(root, "TreeTrunks", Vector3.ZERO, 0.0, "wood")
	var bark := Build.mat("bark", Color(0.42, 0.4, 0.38), 1.5)
	for f in feature:
		var fx := float(f[0])
		var fz := float(f[1])
		var fh := float(f[2])
		add.call(fx, fz, fh, int(f[3]))
		var th := fh * 0.36
		k.cyl(g(fx, fz, th * 0.5 - 0.2), 0.02 * fh + 0.04, th, bark, true, Vector3.ZERO, 10, 0.016 * fh)
	var mesh := _card(1.0, 1.0)
	for i in 4:
		var m := _foliage(kinds[i], Color(0.5, 0.5, 0.5), 0.06, 1.0, 0.0, 0.3)
		_mm(veg, "Trees_%d" % i, mesh, m, xf[i], cu[i], 0.0, false)
	# solid wall of woods behind the first rows
	var back := Build.image_mat(Props.GEN + "treeline.png", 0.0, true)
	var bk := Kit.new(root, "TreelineBackdrop", Vector3.ZERO, 0.0, "wood")
	var strips := [
		[Vector2(-124, -118), Vector2(124, -118)], [Vector2(-118, 100), Vector2(-118, -124)],
		[Vector2(112, -124), Vector2(112, 100)], [Vector2(-66, 98), Vector2(-124, 98)], [Vector2(124, 98), Vector2(80, 98)],
		[Vector2(-66, 452), Vector2(-66, 98)], [Vector2(80, 98), Vector2(80, 452)], [Vector2(84, 448), Vector2(-70, 448)],
	]
	for s in strips:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var n := maxi(int(round(a.distance_to(b) / 62.0)), 1)
		for i in n:
			var p := a.lerp(b, float(i) / float(n))
			var q := a.lerp(b, float(i + 1) / float(n))
			var mid := (p + q) * 0.5
			var d := q - p
			var quad := bk.quad(Vector3(mid.x, Terrain.height(mid.x, mid.y) + 7.0, mid.y), Vector2(d.length() + 0.5, 17.0), back,
				Vector3(0, rad_to_deg(atan2(-d.y, d.x)), 0))
			quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
