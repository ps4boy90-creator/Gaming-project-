class_name Props
extends RefCounted
## Furniture and clutter built from primitives. Every function creates its own Kit at
## `pos` (floor centre of the piece) rotated by `yaw` degrees; the front faces local +Z.
## Real-world dimensions throughout.

const GEN := "res://assets/textures/gen/"
const CLUTTER := 16.0


static func _wood() -> Material:
	return Build.mat("wood", Color(0.9, 0.85, 0.8), 0.9)


static func _dark() -> Material:
	return Build.mat("wood_dark", Color(0.8, 0.75, 0.7), 0.9)


static func _white() -> Material:
	return Build.flat(Color(0.8, 0.79, 0.73), 0.32)


static func _steel() -> Material:
	return Build.mat("metal", Color(0.75, 0.75, 0.75), 1.0)


static func table(parent: Node, pos: Vector3, yaw := 0.0, size := Vector3(1.6, 0.76, 0.95)) -> Kit:
	var k := Kit.new(parent, "Table", pos, yaw)
	var w := _wood()
	k.box(Vector3(0, size.y - 0.02, 0), Vector3(size.x, 0.04, size.z), w)
	k.box(Vector3(0, size.y - 0.09, 0), Vector3(size.x - 0.12, 0.09, size.z - 0.12), w, false)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			k.box(Vector3(sx * (size.x * 0.5 - 0.08), (size.y - 0.04) * 0.5, sz * (size.z * 0.5 - 0.08)),
				Vector3(0.07, size.y - 0.04, 0.07), w, false)
	return k


static func chair(parent: Node, pos: Vector3, yaw := 0.0) -> Kit:
	var k := Kit.new(parent, "Chair", pos, yaw)
	var w := _wood()
	k.box(Vector3(0, 0.45, 0), Vector3(0.44, 0.04, 0.44), w, false)
	k.solid(Vector3(0, 0.23, 0), Vector3(0.44, 0.46, 0.44))
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * 0.19, 0.22, 0.19), Vector3(0.04, 0.44, 0.04), w, false)
		k.box(Vector3(sx * 0.19, 0.48, -0.2), Vector3(0.04, 0.96, 0.04), w, false)
	k.box(Vector3(0, 0.84, -0.2), Vector3(0.36, 0.16, 0.025), w, false)
	k.box(Vector3(0, 0.62, -0.2), Vector3(0.36, 0.05, 0.025), w, false)
	return k


## Base cabinet run, `length` metres along local X, back against -Z.
static func counter(parent: Node, pos: Vector3, yaw: float, length: float, sink_at := INF) -> Kit:
	var k := Kit.new(parent, "Counter", pos, yaw)
	var body_m := Build.mat("wood", Color(0.78, 0.8, 0.72), 0.9)
	var top := Build.flat(Color(0.52, 0.5, 0.44), 0.45)
	k.box(Vector3(0, 0.43, 0), Vector3(length, 0.86, 0.58), body_m)
	k.box(Vector3(0, 0.88, 0.01), Vector3(length + 0.02, 0.04, 0.63), top, false)
	k.box(Vector3(0, 0.05, 0.27), Vector3(length, 0.1, 0.02), Build.flat(Color(0.05, 0.05, 0.05)), false)
	# door seams
	var n := int(length / 0.5)
	for i in range(1, n):
		k.box(Vector3(-length * 0.5 + i * (length / n), 0.4, 0.292), Vector3(0.008, 0.62, 0.004), Build.flat(Color(0.1, 0.09, 0.07)), false)
	if sink_at != INF:
		k.box(Vector3(sink_at, 0.895, 0.02), Vector3(0.62, 0.012, 0.42), _steel(), false)
		k.box(Vector3(sink_at, 0.885, 0.02), Vector3(0.52, 0.02, 0.34), Build.flat(Color(0.12, 0.12, 0.13), 0.3, 0.6), false)
		k.cyl(Vector3(sink_at, 1.02, -0.2), 0.012, 0.24, _steel())
		k.cyl(Vector3(sink_at, 1.13, -0.12), 0.012, 0.18, _steel(), false, Vector3(90, 0, 0))
	return k


static func wall_cabinet(parent: Node, pos: Vector3, yaw: float, length: float) -> Kit:
	var k := Kit.new(parent, "WallCabinet", pos, yaw)
	var m := Build.mat("wood", Color(0.78, 0.8, 0.72), 0.9)
	k.box(Vector3(0, 0.35, 0), Vector3(length, 0.7, 0.33), m)
	var n := int(length / 0.45)
	for i in range(1, n):
		k.box(Vector3(-length * 0.5 + i * (length / n), 0.35, 0.167), Vector3(0.008, 0.66, 0.004), Build.flat(Color(0.1, 0.09, 0.07)), false)
	return k


static func fridge(parent: Node, pos: Vector3, yaw := 0.0) -> Kit:
	var k := Kit.new(parent, "Fridge", pos, yaw)
	var w := _white()
	k.box(Vector3(0, 0.86, 0), Vector3(0.76, 1.72, 0.7), w)
	k.box(Vector3(0, 1.26, 0.352), Vector3(0.74, 0.01, 0.006), Build.flat(Color(0.2, 0.2, 0.2)), false)
	k.box(Vector3(-0.3, 1.5, 0.37), Vector3(0.03, 0.3, 0.04), _steel(), false)
	k.box(Vector3(-0.3, 0.95, 0.37), Vector3(0.03, 0.5, 0.04), _steel(), false)
	# magnets and notes: the lived-in layer
	k.clutter_range = CLUTTER
	k.quad(Vector3(0.12, 1.0, 0.354), Vector2(0.16, 0.16), Build.image_mat(GEN + "note_2.jpg"), Vector3(0, 0, 3))
	k.quad(Vector3(-0.08, 0.7, 0.354), Vector2(0.3, 0.23), Build.image_mat(GEN + "drawing_barn.jpg"), Vector3(0, 0, -4))
	k.quad(Vector3(0.14, 1.52, 0.354), Vector2(0.13, 0.13), Build.image_mat(GEN + "note_3.jpg"), Vector3(0, 0, -2))
	return k


static func stove(parent: Node, pos: Vector3, yaw := 0.0) -> Kit:
	var k := Kit.new(parent, "Stove", pos, yaw)
	var w := _white()
	k.box(Vector3(0, 0.45, 0), Vector3(0.76, 0.9, 0.64), w)
	k.box(Vector3(0, 1.0, -0.29), Vector3(0.76, 0.2, 0.06), w, false)
	k.box(Vector3(0, 0.42, 0.322), Vector3(0.6, 0.42, 0.006), Build.flat(Color(0.05, 0.05, 0.06), 0.2), false)
	k.box(Vector3(0, 0.72, 0.34), Vector3(0.56, 0.025, 0.03), _steel(), false)
	for bx in [-0.19, 0.19]:
		for bz in [-0.14, 0.14]:
			k.cyl(Vector3(bx, 0.905, bz), 0.09, 0.012, Build.flat(Color(0.04, 0.04, 0.04), 0.6), false, Vector3.ZERO, 14)
	k.clutter_range = CLUTTER
	k.cyl(Vector3(-0.19, 0.98, 0.14), 0.11, 0.13, _steel(), false, Vector3.ZERO, 14)      # pot
	k.box(Vector3(-0.38, 0.99, 0.14), Vector3(0.14, 0.02, 0.025), Build.flat(Color(0.05, 0.05, 0.05)), false)
	return k


static func couch(parent: Node, pos: Vector3, yaw := 0.0, length := 2.0) -> Kit:
	var k := Kit.new(parent, "Couch", pos, yaw)
	var f := Build.mat("fabric", Color(0.55, 0.5, 0.42), 2.0)
	var f2 := Build.mat("fabric", Color(0.62, 0.56, 0.47), 2.0)
	k.box(Vector3(0, 0.2, 0), Vector3(length, 0.4, 0.9), f)
	k.box(Vector3(0, 0.62, -0.36), Vector3(length, 0.52, 0.2), f)
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * (length * 0.5 - 0.1), 0.42, 0.02), Vector3(0.2, 0.3, 0.86), f)
	var n := 3
	for i in n:
		var cx := -length * 0.5 + 0.2 + (length - 0.4) / n * (i + 0.5)
		k.box(Vector3(cx, 0.45, 0.07), Vector3((length - 0.4) / n - 0.02, 0.12, 0.66), f2, false)
		k.box(Vector3(cx, 0.68, -0.22), Vector3((length - 0.4) / n - 0.04, 0.36, 0.12), f2, false, Vector3(-10, 0, 0))
	# a thrown blanket
	k.box(Vector3(length * 0.3, 0.53, 0.1), Vector3(0.5, 0.04, 0.7), Build.image_mat(GEN + "quilt.jpg"), false, Vector3(0, 12, 0))
	return k


static func armchair(parent: Node, pos: Vector3, yaw := 0.0) -> Kit:
	var k := Kit.new(parent, "Armchair", pos, yaw)
	var f := Build.mat("leather", Color(0.55, 0.45, 0.4), 1.5)
	k.box(Vector3(0, 0.21, 0), Vector3(0.9, 0.42, 0.86), f)
	k.box(Vector3(0, 0.68, -0.33), Vector3(0.9, 0.6, 0.2), f)
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * 0.37, 0.46, 0.02), Vector3(0.17, 0.26, 0.82), f)
	k.box(Vector3(0, 0.46, 0.06), Vector3(0.54, 0.1, 0.62), f, false)
	return k


## CRT television on a stand. Returns {"kit", "screen": MeshInstance3D, "light": ElectricLight}.
static func tv(parent: Node, pos: Vector3, yaw := 0.0) -> Dictionary:
	var k := Kit.new(parent, "TV", pos, yaw)
	k.box(Vector3(0, 0.25, 0), Vector3(1.1, 0.5, 0.46), _dark())
	var plastic := Build.flat(Color(0.05, 0.05, 0.055), 0.5)
	k.box(Vector3(0, 0.79, -0.02), Vector3(0.74, 0.58, 0.5), plastic)
	k.box(Vector3(0.3, 0.57, 0.235), Vector3(0.1, 0.05, 0.01), Build.flat(Color(0.12, 0.12, 0.12)), false)
	var screen := MeshInstance3D.new()
	screen.mesh = Build.quad_mesh(Vector2(0.6, 0.45))
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/tv_static.gdshader")
	screen.material_override = sm
	screen.position = Vector3(0, 0.82, 0.235)
	k.root.add_child(screen)
	var l := ElectricLight.make(k.root, Vector3(0, 0.85, 0.7), Build.TV_BLUE, 0.9, 5.5, "tv", "house", true)
	l.attract = 1.2
	# rabbit ears
	k.cyl(Vector3(-0.1, 1.28, -0.1), 0.004, 0.5, _steel(), false, Vector3(0, 0, 22))
	k.cyl(Vector3(0.1, 1.28, -0.1), 0.004, 0.5, _steel(), false, Vector3(0, 0, -22))
	return {"kit": k, "screen": screen, "light": l}


static func bookshelf(parent: Node, pos: Vector3, yaw := 0.0, width := 0.9, height := 1.9) -> Kit:
	var k := Kit.new(parent, "Bookshelf", pos, yaw)
	var w := _dark()
	k.box(Vector3(0, height * 0.5, -0.14), Vector3(width, height, 0.02), w, false)
	k.solid(Vector3(0, height * 0.5, 0), Vector3(width, height, 0.3))
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * (width * 0.5 - 0.012), height * 0.5, 0), Vector3(0.024, height, 0.3), w, false)
	var rows := int(height / 0.38)
	var books := Build.image_mat(GEN + "books.jpg")
	for i in rows + 1:
		var y := 0.04 + i * ((height - 0.06) / rows)
		k.box(Vector3(0, y, 0), Vector3(width - 0.04, 0.022, 0.29), w, false)
		if i < rows:
			k.box(Vector3(randf_range(-0.05, 0.05), y + 0.14, 0.0), Vector3(width - 0.14, 0.24, 0.2), books, false)
	return k


## Bed with its head against -Z. Returns {"kit", "hide": HideSpot or null}.
static func bed(parent: Node, pos: Vector3, yaw := 0.0, width := 1.5, length := 2.0, hide_id := "") -> Dictionary:
	var k := Kit.new(parent, "Bed", pos, yaw)
	var w := _dark()
	# raised frame so there is real space underneath
	k.box(Vector3(0, 0.46, 0), Vector3(width, 0.08, length), w, false)
	k.solid(Vector3(0, 0.6, 0), Vector3(width, 0.36, length))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			k.box(Vector3(sx * (width * 0.5 - 0.04), 0.21, sz * (length * 0.5 - 0.04)), Vector3(0.07, 0.42, 0.07), w)
	k.box(Vector3(0, 0.75, -length * 0.5 + 0.02), Vector3(width, 0.9, 0.05), w, false)
	k.box(Vector3(0, 0.5, length * 0.5 - 0.02), Vector3(width, 0.36, 0.04), w, false)
	k.box(Vector3(0, 0.6, 0), Vector3(width - 0.06, 0.2, length - 0.08), Build.flat(Color(0.8, 0.78, 0.72), 0.9), false)
	k.box(Vector3(0, 0.71, 0.15), Vector3(width + 0.04, 0.035, length - 0.5), Build.image_mat(GEN + "quilt.jpg"), false)
	var pc := 2 if width > 1.2 else 1
	for i in pc:
		var px := (float(i) - (pc - 1) * 0.5) * 0.68
		k.box(Vector3(px, 0.76, -length * 0.5 + 0.3), Vector3(0.6, 0.11, 0.38), Build.flat(Color(0.86, 0.85, 0.8), 0.9), false, Vector3(6, 0, 0))
	var hide: HideSpot = null
	if hide_id != "":
		# crawl in from the +X side
		hide = HideSpot.make(k.root, Vector3(width * 0.5 - 0.1, 0, 0.1), 0.0, Vector3(0.5, 0.5, length * 0.8), hide_id, "Hide under bed")
		hide.cam_local = Vector3(-width * 0.5 + 0.2, 0.2, 0.0)
		hide.cam_yaw_deg = 90.0
		hide.yaw_range_deg = 55.0
		hide.pitch_range_deg = 12.0
		hide.peek_dist = 0.3
		hide.exit_local = Vector3(0.75, 0.0, 0.0)
	return {"kit": k, "hide": hide}


static func dresser(parent: Node, pos: Vector3, yaw := 0.0, width := 1.1) -> Kit:
	var k := Kit.new(parent, "Dresser", pos, yaw)
	var w := _wood()
	k.box(Vector3(0, 0.43, 0), Vector3(width, 0.86, 0.5), w)
	for i in 3:
		k.box(Vector3(0, 0.16 + i * 0.27, 0.252), Vector3(width - 0.08, 0.23, 0.012), _dark(), false)
		for sx in [-0.25, 0.25]:
			k.box(Vector3(sx * width, 0.16 + i * 0.27, 0.262), Vector3(0.08, 0.016, 0.016), Build.flat(Color(0.5, 0.44, 0.3), 0.4, 0.7), false)
	return k


## Wardrobe you can hide in. Returns {"kit", "hide", "door"}.
static func wardrobe(parent: Node, pos: Vector3, yaw: float, hide_id: String) -> Dictionary:
	var k := Kit.new(parent, "Wardrobe", pos, yaw)
	var w := _dark()
	var wd := 1.1
	var h := 2.0
	var d := 0.62
	k.box(Vector3(0, h * 0.5, -d * 0.5 + 0.015), Vector3(wd, h, 0.03), w)
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * (wd * 0.5 - 0.015), h * 0.5, 0), Vector3(0.03, h, d), w)
	k.box(Vector3(0, h - 0.015, 0), Vector3(wd, 0.03, d), w)
	k.box(Vector3(0, 0.03, 0), Vector3(wd, 0.06, d), w)
	k.box(Vector3(0.28, h * 0.5, d * 0.5 - 0.015), Vector3(0.54, h, 0.03), w)           # fixed right panel
	k.cyl(Vector3(0, 1.75, 0), 0.012, wd - 0.08, _steel(), false, Vector3(0, 0, 90))
	for i in 4:                                                                         # hanging clothes
		k.box(Vector3(-0.42 + i * 0.1 + (0.4 if i > 1 else 0.0), 1.28, 0.02), Vector3(0.05, 0.9, 0.42),
			Build.mat("fabric", [Color(0.25, 0.28, 0.35), Color(0.4, 0.2, 0.18), Color(0.3, 0.32, 0.26), Color(0.5, 0.48, 0.42)][i], 2.0), false)
	var door_m := Build.mat("wood_dark", Color(0.8, 0.75, 0.7), 0.9, false)
	var door := Door.make(k.root, Vector3(-wd * 0.5 + 0.02, 0.06, d * 0.5), 0.54, h - 0.1, 0.0, door_m, hide_id + "_door", 0.03)
	door.fixed_swing = -1
	door.label = "wardrobe"
	door.sfx_open = "drawer_open"
	door.sfx_close = "drawer_close"
	var hide := HideSpot.make(k.root, Vector3(-0.27, 0.06, 0.0), 0.0, Vector3(0.5, 1.8, 0.5), hide_id, "Hide in wardrobe")
	hide.cam_local = Vector3(0.0, 1.38, -0.05)
	hide.cam_yaw_deg = 0.0
	hide.yaw_range_deg = 35.0
	hide.peek_dist = 0.12
	hide.exit_local = Vector3(0.3, 0.0, 1.15)
	hide.door = door
	return {"kit": k, "hide": hide, "door": door}


static func nightstand(parent: Node, pos: Vector3, yaw := 0.0) -> Kit:
	var k := Kit.new(parent, "Nightstand", pos, yaw)
	k.box(Vector3(0, 0.28, 0), Vector3(0.46, 0.56, 0.4), _wood())
	return k


## Lamp with a shade. Returns the ElectricLight (positioned at the bulb).
static func lamp(parent: Node, pos: Vector3, floor_lamp: bool, id: String, energy := 1.6, range_m := 6.0,
		shadows := true) -> ElectricLight:
	var k := Kit.new(parent, "Lamp_" + id, pos, 0.0)
	var h := 1.5 if floor_lamp else 0.36
	var brass := Build.flat(Color(0.35, 0.28, 0.16), 0.45, 0.7)
	k.cyl(Vector3(0, 0.012, 0), 0.13 if floor_lamp else 0.08, 0.024, brass)
	k.cyl(Vector3(0, h * 0.5, 0), 0.014, h, brass)
	var shade := MeshInstance3D.new()
	shade.mesh = Build.cyl_mesh(0.2 if floor_lamp else 0.14, 0.24 if floor_lamp else 0.17, 14, 0.13 if floor_lamp else 0.09)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.82, 0.74, 0.58)
	sm.roughness = 0.9
	sm.emission_enabled = true
	sm.emission = Color(1.0, 0.72, 0.42)
	sm.emission_energy_multiplier = 1.4
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	shade.material_override = sm
	shade.position = Vector3(0, h + 0.06, 0)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	k.root.add_child(shade)
	var l := ElectricLight.make(k.root, Vector3(0, h + 0.05, 0), Build.TUNGSTEN, energy, range_m, id, "house", shadows)
	l.bulb = shade
	l.bulb_energy = 1.4
	l._refresh(1.0)
	return l


## Bare ceiling fixture. `drop` hangs the bulb on a cord.
static func ceiling_light(parent: Node3D, pos: Vector3, id: String, energy := 1.8, range_m := 7.0, shadows := true,
		color := Build.TUNGSTEN, drop := 0.0, grp := "house") -> ElectricLight:
	var holder := Node3D.new()
	holder.name = "Ceiling_" + id
	holder.position = pos
	parent.add_child(holder)
	if drop > 0.0:
		var cord := MeshInstance3D.new()
		cord.mesh = Build.cyl_mesh(0.004, drop, 6)
		cord.material_override = Build.flat(Color(0.05, 0.05, 0.05))
		cord.position = Vector3(0, -drop * 0.5, 0)
		holder.add_child(cord)
	else:
		var base := MeshInstance3D.new()
		base.mesh = Build.cyl_mesh(0.11, 0.03, 14)
		base.material_override = Build.flat(Color(0.7, 0.68, 0.6))
		base.position = Vector3(0, -0.015, 0)
		holder.add_child(base)
	var l := ElectricLight.make(holder, Vector3(0, -drop - (0.09 if drop > 0.0 else 0.2), 0), color, energy, range_m, id, grp, shadows)
	l.add_bulb(0.05 if drop > 0.0 else 0.1, Vector3(0, 0.0 if drop > 0.0 else 0.1, 0), color)
	return l


static func toilet(parent: Node, pos: Vector3, yaw := 0.0) -> Kit:
	var k := Kit.new(parent, "Toilet", pos, yaw)
	var c := Build.flat(Color(0.86, 0.86, 0.82), 0.25)
	k.box(Vector3(0, 0.2, 0.08), Vector3(0.36, 0.4, 0.5), c)
	k.box(Vector3(0, 0.42, 0.08), Vector3(0.4, 0.04, 0.52), c, false)
	k.box(Vector3(0, 0.62, -0.24), Vector3(0.44, 0.4, 0.18), c)
	return k


## Clawfoot-style tub with a shower curtain to hide behind. Returns {"kit", "hide"}.
static func bathtub(parent: Node, pos: Vector3, yaw: float, hide_id: String) -> Dictionary:
	var k := Kit.new(parent, "Bathtub", pos, yaw)
	var c := Build.flat(Color(0.84, 0.84, 0.8), 0.25)
	var L := 1.6
	var W := 0.75
	k.box(Vector3(0, 0.12, 0), Vector3(L, 0.08, W), c)
	for sz in [-1.0, 1.0]:
		k.box(Vector3(0, 0.36, sz * (W * 0.5 - 0.03)), Vector3(L, 0.44, 0.06), c)
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * (L * 0.5 - 0.03), 0.36, 0), Vector3(0.06, 0.44, W), c)
	k.cyl(Vector3(-L * 0.5 + 0.1, 0.75, 0), 0.015, 0.3, _steel())
	# curtain rail + curtain along the +Z side
	k.cyl(Vector3(0, 1.95, W * 0.5 + 0.02), 0.01, L + 0.1, _steel(), false, Vector3(0, 0, 90))
	var cur := Build.image_mat(GEN + "curtain.jpg")
	k.box(Vector3(0.15, 1.18, W * 0.5 + 0.02), Vector3(L - 0.3, 1.5, 0.02), cur, false)
	var hide := HideSpot.make(k.root, Vector3(0.1, 0.1, 0.25), 0.0, Vector3(1.2, 0.9, 0.4), hide_id, "Hide in the tub")
	hide.cam_local = Vector3(-0.1, 0.62, -0.25)
	hide.cam_yaw_deg = 0.0
	hide.yaw_range_deg = 60.0
	hide.peek_dist = 0.5
	hide.exit_local = Vector3(0.0, 0.0, 0.75)
	return {"kit": k, "hide": hide}


static func vanity(parent: Node, pos: Vector3, yaw := 0.0) -> Kit:
	var k := Kit.new(parent, "Vanity", pos, yaw)
	k.box(Vector3(0, 0.4, 0), Vector3(0.8, 0.8, 0.5), _wood())
	k.box(Vector3(0, 0.82, 0), Vector3(0.84, 0.04, 0.54), Build.flat(Color(0.85, 0.85, 0.82), 0.3), false)
	k.box(Vector3(0, 0.83, 0.02), Vector3(0.44, 0.03, 0.32), Build.flat(Color(0.7, 0.7, 0.68), 0.2), false)
	k.cyl(Vector3(0, 0.92, -0.18), 0.012, 0.16, _steel())
	# mirror (dull, old silvering)
	k.box(Vector3(0, 1.5, -0.24), Vector3(0.6, 0.75, 0.02), Build.flat(Color(0.32, 0.36, 0.36), 0.12, 0.9), false)
	k.box(Vector3(0, 1.5, -0.25), Vector3(0.66, 0.81, 0.02), _dark(), false)
	return k


static func washer(parent: Node, pos: Vector3, yaw := 0.0) -> Kit:
	var k := Kit.new(parent, "Washer", pos, yaw)
	k.box(Vector3(0, 0.45, 0), Vector3(0.68, 0.9, 0.64), _white())
	k.box(Vector3(0, 0.98, -0.27), Vector3(0.68, 0.16, 0.08), _white(), false)
	k.cyl(Vector3(0, 0.5, 0.325), 0.2, 0.01, Build.flat(Color(0.1, 0.1, 0.12), 0.2), false, Vector3(90, 0, 0), 16)
	return k


## Open shelving with jars / boxes. kind: "jars", "pantry", "boxes".
static func shelves(parent: Node, pos: Vector3, yaw: float, width := 1.4, height := 1.8, kind := "jars") -> Kit:
	var k := Kit.new(parent, "Shelves", pos, yaw)
	var w := Build.mat("planks", Color(0.8, 0.75, 0.7), 1.0)
	k.solid(Vector3(0, height * 0.5, 0), Vector3(width, height, 0.36))
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * (width * 0.5 - 0.02), height * 0.5, 0), Vector3(0.04, height, 0.36), w, false)
	var rows := 4
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(pos)
	for i in rows:
		var y := 0.12 + i * ((height - 0.2) / (rows - 1))
		k.box(Vector3(0, y, 0), Vector3(width, 0.03, 0.36), w, false)
		if i == rows - 1 and kind != "boxes":
			continue
		var x := -width * 0.5 + 0.12
		k.clutter_range = CLUTTER
		while x < width * 0.5 - 0.12:
			match kind:
				"jars":
					var r := rng.randf_range(0.04, 0.055)
					var jh := rng.randf_range(0.12, 0.19)
					var col: Color = [Color(0.5, 0.2, 0.1), Color(0.6, 0.5, 0.2), Color(0.3, 0.35, 0.15), Color(0.5, 0.12, 0.12), Color(0.6, 0.55, 0.45)][rng.randi() % 5]
					k.cyl(Vector3(x, y + 0.015 + jh * 0.5, rng.randf_range(-0.08, 0.08)), r, jh, Build.flat(col, 0.15), false, Vector3.ZERO, 10)
					k.cyl(Vector3(x, y + 0.02 + jh, 0), r * 0.9, 0.012, Build.flat(Color(0.6, 0.55, 0.35), 0.4, 0.7), false, Vector3.ZERO, 10)
					x += r * 2.0 + rng.randf_range(0.02, 0.09)
				"pantry":
					var bw := rng.randf_range(0.07, 0.16)
					var bh := rng.randf_range(0.14, 0.26)
					var c2: Color = [Color(0.6, 0.2, 0.15), Color(0.2, 0.3, 0.5), Color(0.7, 0.6, 0.3), Color(0.8, 0.8, 0.75), Color(0.25, 0.4, 0.25)][rng.randi() % 5]
					k.box(Vector3(x + bw * 0.5, y + 0.015 + bh * 0.5, rng.randf_range(-0.06, 0.06)), Vector3(bw, bh, 0.12), Build.flat(c2, 0.7), false)
					x += bw + rng.randf_range(0.01, 0.08)
				_:
					var cw := rng.randf_range(0.28, 0.42)
					var chh := rng.randf_range(0.2, 0.3)
					k.box(Vector3(x + cw * 0.5, y + 0.015 + chh * 0.5, 0), Vector3(cw, chh, 0.3), Build.flat(Color(0.5, 0.4, 0.28), 0.9), false)
					x += cw + rng.randf_range(0.03, 0.1)
		k.clutter_range = 0.0
	return k


static func workbench(parent: Node, pos: Vector3, yaw := 0.0, length := 2.0) -> Kit:
	var k := Kit.new(parent, "Workbench", pos, yaw)
	var w := Build.mat("planks", Color(0.85, 0.8, 0.75), 1.0)
	k.box(Vector3(0, 0.88, 0), Vector3(length, 0.07, 0.65), w)
	k.solid(Vector3(0, 0.44, 0), Vector3(length, 0.86, 0.6))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			k.box(Vector3(sx * (length * 0.5 - 0.06), 0.43, sz * 0.26), Vector3(0.09, 0.86, 0.09), w, false)
	k.box(Vector3(0, 0.25, 0), Vector3(length - 0.1, 0.03, 0.55), w, false)
	# pegboard + tools
	k.box(Vector3(0, 1.5, -0.31), Vector3(length, 0.9, 0.02), Build.flat(Color(0.36, 0.3, 0.22), 0.9), false)
	var st := _steel()
	var rust := Build.mat("rust", Color(0.7, 0.7, 0.7), 2.0)
	k.clutter_range = CLUTTER
	k.box(Vector3(-length * 0.3, 1.55, -0.29), Vector3(0.04, 0.34, 0.02), Build.flat(Color(0.3, 0.18, 0.1)), false)     # hammer
	k.box(Vector3(-length * 0.3, 1.73, -0.29), Vector3(0.14, 0.05, 0.035), st, false)
	k.box(Vector3(-length * 0.1, 1.5, -0.29), Vector3(0.12, 0.5, 0.012), rust, false)                                     # saw
	k.box(Vector3(length * 0.1, 1.55, -0.29), Vector3(0.025, 0.3, 0.02), st, false)                                       # wrench
	k.box(Vector3(length * 0.2, 1.55, -0.29), Vector3(0.025, 0.24, 0.02), st, false)
	k.box(Vector3(length * 0.35, 0.98, -0.1), Vector3(0.16, 0.14, 0.2), rust, false)                                      # vise
	k.cyl(Vector3(0.1, 0.96, 0.1), 0.06, 0.1, Build.flat(Color(0.5, 0.1, 0.08), 0.5), false, Vector3.ZERO, 10)            # can
	k.box(Vector3(-0.4, 0.94, 0.05), Vector3(0.36, 0.04, 0.2), Build.flat(Color(0.55, 0.12, 0.1), 0.5), false)            # toolbox
	k.clutter_range = 0.0
	return k


static func crate_stack(parent: Node, pos: Vector3, yaw := 0.0, count := 3) -> Kit:
	var k := Kit.new(parent, "Boxes", pos, yaw)
	var card := Build.flat(Color(0.47, 0.38, 0.26), 0.95)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(pos)
	var y := 0.0
	for i in count:
		var s := Vector3(rng.randf_range(0.42, 0.6), rng.randf_range(0.3, 0.42), rng.randf_range(0.36, 0.5))
		k.box(Vector3(rng.randf_range(-0.05, 0.05), y + s.y * 0.5, rng.randf_range(-0.05, 0.05)), s, card, true, Vector3(0, rng.randf_range(-12, 12), 0))
		k.box(Vector3(0, y + s.y + 0.001, 0), Vector3(0.06, 0.002, s.z), Build.flat(Color(0.6, 0.52, 0.36), 0.6), false)
		y += s.y
	return k


## Framed picture or taped-up paper on a wall. Faces local +Z.
static func picture(parent: Node, pos: Vector3, yaw: float, image: String, size: Vector2, framed := true,
		tilt := 0.0) -> Kit:
	var k := Kit.new(parent, "Picture", pos, yaw)
	k.clutter_range = 22.0
	if framed:
		k.box(Vector3(0, 0, 0.012), Vector3(size.x + 0.07, size.y + 0.07, 0.024), _dark(), false, Vector3(0, 0, tilt))
		k.quad(Vector3(0, 0, 0.026), size, Build.image_mat(GEN + image), Vector3(0, 0, tilt))
	else:
		k.quad(Vector3(0, 0, 0.006), size, Build.image_mat(GEN + image), Vector3(0, 0, tilt))
	return k


## Flat paper lying on a surface (mail, newspaper). `pos` is the surface point.
static func paper(parent: Node, pos: Vector3, yaw: float, image: String, size: Vector2) -> Kit:
	var k := Kit.new(parent, "Paper", pos, yaw)
	k.clutter_range = CLUTTER
	k.quad(Vector3(0, 0.004, 0), size, Build.image_mat(GEN + image), Vector3(-90, 0, 0))
	return k


static func rug(parent: Node, pos: Vector3, yaw: float, size: Vector2) -> Kit:
	var k := Kit.new(parent, "Rug", pos, yaw)
	k.quad(Vector3(0, 0.012, 0), size, Build.image_mat(GEN + "rug.png", 0.0, true), Vector3(-90, 0, 0))
	return k


## Curtains for a window of `width` x `height` whose centre is `pos`; hang on the local +Z side.
static func curtains(parent: Node, pos: Vector3, yaw: float, width: float, height: float, closed := 0.28) -> Kit:
	var k := Kit.new(parent, "Curtains", pos, yaw)
	var m := Build.image_mat(GEN + "curtain.jpg")
	k.cyl(Vector3(0, height * 0.5 + 0.1, 0.07), 0.012, width + 0.4, _dark(), false, Vector3(0, 0, 90))
	var cw := width * closed + 0.12
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * (width * 0.5 + 0.1 - cw * 0.5), -0.03, 0.07), Vector3(cw, height + 0.24, 0.03), m, false)
	return k


static func coat_hooks(parent: Node, pos: Vector3, yaw: float) -> Kit:
	var k := Kit.new(parent, "Coats", pos, yaw)
	k.box(Vector3(0, 0, 0.012), Vector3(1.0, 0.09, 0.024), _dark(), false)
	var cols := [Color(0.3, 0.26, 0.18), Color(0.16, 0.2, 0.28), Color(0.42, 0.14, 0.12)]
	for i in 3:
		k.box(Vector3(-0.33 + i * 0.33, -0.42, 0.07), Vector3(0.3, 0.84 - i * 0.14, 0.1), Build.mat("fabric", cols[i], 2.0), false)
	return k


static func boots(parent: Node, pos: Vector3, yaw: float, color := Color(0.1, 0.08, 0.06)) -> Kit:
	var k := Kit.new(parent, "Boots", pos, yaw)
	k.clutter_range = CLUTTER
	var m := Build.flat(color, 0.6)
	for sx in [-0.08, 0.09]:
		k.box(Vector3(sx, 0.05, 0.03), Vector3(0.1, 0.1, 0.28), m, false, Vector3(0, sx * 60.0, 0))
		k.box(Vector3(sx, 0.2, -0.05), Vector3(0.1, 0.3, 0.12), m, false, Vector3(0, sx * 60.0, 0))
	return k


## A place setting: plate, cutlery, glass. `pos` is on the table surface.
static func place_setting(parent: Node, pos: Vector3, yaw: float, eaten := true) -> Kit:
	var k := Kit.new(parent, "Setting", pos, yaw)
	k.clutter_range = CLUTTER
	var china := Build.flat(Color(0.86, 0.85, 0.8), 0.3)
	k.cyl(Vector3(0, 0.008, 0), 0.13, 0.016, china, false, Vector3.ZERO, 16)
	if eaten:
		k.box(Vector3(0.02, 0.022, 0.01), Vector3(0.1, 0.012, 0.07), Build.flat(Color(0.35, 0.22, 0.12), 0.8), false, Vector3(0, 30, 0))
		k.sphere(Vector3(-0.05, 0.03, -0.03), 0.03, Build.flat(Color(0.75, 0.7, 0.5), 0.8), Vector3(1, 0.5, 1))
	var steel := _steel()
	k.box(Vector3(0.17, 0.004, 0), Vector3(0.016, 0.004, 0.2), steel, false)
	k.box(Vector3(-0.17, 0.004, 0), Vector3(0.02, 0.004, 0.19), steel, false)
	k.cyl(Vector3(0.14, 0.06, -0.17), 0.035, 0.12, Build.flat(Color(0.7, 0.78, 0.8, 1.0), 0.05), false, Vector3.ZERO, 10)
	return k


static func mug(parent: Node, pos: Vector3, color := Color(0.6, 0.2, 0.15)) -> Kit:
	var k := Kit.new(parent, "Mug", pos, 0.0)
	k.clutter_range = CLUTTER
	k.cyl(Vector3(0, 0.045, 0), 0.04, 0.09, Build.flat(color, 0.4), false, Vector3.ZERO, 10)
	k.box(Vector3(0.05, 0.045, 0), Vector3(0.02, 0.05, 0.012), Build.flat(color, 0.4), false)
	return k


static func wall_clock(parent: Node, pos: Vector3, yaw: float) -> Kit:
	var k := Kit.new(parent, "Clock", pos, yaw)
	k.box(Vector3(0, 0, 0.02), Vector3(0.34, 0.34, 0.04), _dark(), false)
	k.quad(Vector3(0, 0, 0.042), Vector2(0.29, 0.29), Build.image_mat(GEN + "clock.jpg"))
	return k


## Wall-mounted landline. Returns the Interactable.
static func wall_phone(parent: Node3D, pos: Vector3, yaw: float) -> Interactable:
	var k := Kit.new(parent, "WallPhone", pos, yaw)
	var c := Build.flat(Color(0.68, 0.62, 0.48), 0.5)
	k.box(Vector3(0, 0, 0.03), Vector3(0.12, 0.24, 0.06), c, false)
	k.box(Vector3(0, 0.02, 0.075), Vector3(0.05, 0.22, 0.04), c, false)
	k.cyl(Vector3(0.02, -0.3, 0.05), 0.006, 0.4, Build.flat(Color(0.6, 0.55, 0.42)), false, Vector3(0, 0, 8))
	var it := Interactable.make(k.root, Vector3(0, 0, 0.06), Vector3(0.22, 0.34, 0.14), "Pick up the phone", "LandlineUse")
	return it


## Tabletop radio (kitchen). Returns its Kit; the story plays broadcasts from its position.
static func radio(parent: Node, pos: Vector3, yaw: float) -> Kit:
	var k := Kit.new(parent, "Radio", pos, yaw)
	k.box(Vector3(0, 0.08, 0), Vector3(0.28, 0.16, 0.1), Build.flat(Color(0.25, 0.16, 0.1), 0.6), false)
	k.box(Vector3(-0.05, 0.08, 0.051), Vector3(0.13, 0.11, 0.004), Build.flat(Color(0.5, 0.45, 0.35), 0.8), false)
	k.cyl(Vector3(0.08, 0.1, 0.055), 0.022, 0.012, _steel(), false, Vector3(90, 0, 0))
	k.cyl(Vector3(0.1, 0.36, -0.03), 0.003, 0.42, _steel(), false, Vector3(0, 0, -14))
	return k


## Main breaker panel. Returns {"kit", "use": Interactable, "lever": MeshInstance3D}.
static func breaker_panel(parent: Node3D, pos: Vector3, yaw: float) -> Dictionary:
	var k := Kit.new(parent, "BreakerPanel", pos, yaw)
	var gray := Build.mat("painted_metal", Color(0.5, 0.52, 0.5), 1.0)
	k.box(Vector3(0, 0, 0.05), Vector3(0.42, 0.62, 0.1), gray, false)
	k.box(Vector3(-0.3, 0.02, 0.1), Vector3(0.4, 0.6, 0.012), gray, false, Vector3(0, -70, 0))   # door hanging open
	for i in 8:
		for sx in [-0.07, 0.07]:
			k.box(Vector3(sx, 0.2 - i * 0.045, 0.105), Vector3(0.09, 0.03, 0.02), Build.flat(Color(0.06, 0.06, 0.06), 0.5), false)
	var lever := k.box(Vector3(0, 0.27, 0.12), Vector3(0.1, 0.05, 0.05), Build.flat(Color(0.7, 0.1, 0.08), 0.5), false)
	k.cyl(Vector3(0, 0.75, 0.03), 0.02, 0.9, _steel())      # conduit
	var it := Interactable.make(k.root, Vector3(0, 0.05, 0.12), Vector3(0.5, 0.7, 0.2), "Throw the main breaker", "BreakerUse")
	return {"kit": k, "use": it, "lever": lever}


static func furnace(parent: Node, pos: Vector3, yaw := 0.0) -> Kit:
	var k := Kit.new(parent, "Furnace", pos, yaw)
	var rust := Build.mat("rust", Color(0.55, 0.55, 0.55), 1.2)
	k.box(Vector3(0, 0.8, 0), Vector3(1.0, 1.6, 1.0), rust)
	k.box(Vector3(0, 0.6, 0.505), Vector3(0.5, 0.4, 0.02), Build.flat(Color(0.06, 0.06, 0.06), 0.6), false)
	k.cyl(Vector3(0, 1.95, 0), 0.16, 0.7, _steel(), true)
	k.cyl(Vector3(0.6, 2.2, 0), 0.14, 1.4, _steel(), false, Vector3(0, 0, 90))
	k.cyl(Vector3(-0.3, 2.2, -0.9), 0.12, 1.8, _steel(), false, Vector3(90, 0, 0))
	return k


static func water_heater(parent: Node, pos: Vector3) -> Kit:
	var k := Kit.new(parent, "WaterHeater", pos, 0.0)
	k.cyl(Vector3(0, 0.75, 0), 0.26, 1.5, _white(), true, Vector3.ZERO, 16)
	k.cyl(Vector3(0.1, 1.9, 0), 0.02, 0.8, _steel())
	return k


static func laundry_basket(parent: Node, pos: Vector3) -> Kit:
	var k := Kit.new(parent, "Basket", pos, 0.0)
	var wicker := Build.flat(Color(0.56, 0.45, 0.28), 0.9)
	k.cyl(Vector3(0, 0.16, 0), 0.24, 0.32, wicker, true, Vector3.ZERO, 14, 0.29)
	return k


static func toys(parent: Node, pos: Vector3) -> Kit:
	var k := Kit.new(parent, "Toys", pos, 0.0)
	k.clutter_range = CLUTTER
	var cols := [Color(0.7, 0.15, 0.12), Color(0.15, 0.3, 0.6), Color(0.8, 0.65, 0.15), Color(0.2, 0.5, 0.25)]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(pos)
	for i in 7:
		k.box(Vector3(rng.randf_range(-0.4, 0.4), 0.035, rng.randf_range(-0.3, 0.3)), Vector3(0.07, 0.07, 0.07),
			Build.flat(cols[i % 4], 0.6), false, Vector3(0, rng.randf_range(0, 90), 0))
	# a worn stuffed rabbit
	var fur := Build.flat(Color(0.6, 0.55, 0.48), 0.95)
	k.sphere(Vector3(0.5, 0.1, 0.1), 0.1, fur, Vector3(1, 1.2, 0.9))
	k.sphere(Vector3(0.5, 0.26, 0.1), 0.07, fur)
	k.box(Vector3(0.47, 0.37, 0.1), Vector3(0.025, 0.14, 0.02), fur, false, Vector3(0, 0, 8))
	k.box(Vector3(0.53, 0.37, 0.1), Vector3(0.025, 0.14, 0.02), fur, false, Vector3(0, 0, -12))
	return k


static func desk(parent: Node, pos: Vector3, yaw := 0.0) -> Kit:
	var k := table(parent, pos, yaw, Vector3(1.1, 0.74, 0.55))
	return k
