class_name Kit
extends RefCounted
## Modular building kit. Every place in the game is assembled from these
## pieces, so a wall in Old Ford and a wall in Clerkenwell are the same wall.
## All pieces are primitives with generated textures; swap the texture by
## dropping a PNG of the same name into res://assets/textures/.

const TEXELS_PER_METRE := 32.0


## A textured box with a collider. The workhorse of every kit.
static func box(size: Vector3, tex: String, at := Vector3.ZERO, solid := true, surface := "", tint := Color.WHITE, density := 1.0) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Assets.mat(tex, TEXELS_PER_METRE / Assets.TEX * density, tint)
	if not solid:
		mi.position = at
		return mi
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	body.collision_mask = 0
	body.position = at
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	if surface != "":
		body.set_meta("surface", surface)
	return body


## A flat piece of ground. `surface` names the footstep sound.
static func ground(size: Vector2, tex: String, surface: String, at := Vector3.ZERO, density := 1.0) -> Node3D:
	return box(Vector3(size.x, 0.4, size.y), tex, at + Vector3(0, -0.2, 0), true, surface, Color.WHITE, density)


## A thin decal-like slab laid on the ground: a gravel strip, a flowerbed, a rug.
static func patch(size: Vector2, tex: String, at: Vector3, surface := "", tint := Color.WHITE) -> Node3D:
	var n := box(Vector3(size.x, 0.04, size.y), tex, at + Vector3(0, 0.0, 0), surface != "", surface, tint)
	return n


## An invisible wall. The fog is the real edge of the map; this stops the feet.
static func blocker(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	body.collision_mask = 0
	body.position = at
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	return body


## A low-poly cylinder with no collider: posts, barrels, chimney pots.
static func cylinder(radius_top: float, radius_bottom: float, height: float, tex: String, at := Vector3.ZERO, sides := 8, tint := Color.WHITE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius_top
	cm.bottom_radius = radius_bottom
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = Assets.mat(tex, 2.0, tint, false, true)
	mi.position = at
	return mi


## A brick garden wall with a coping. The Old Ford wall is seven feet: 2.13 m.
static func wall(length: float, height := 2.13, tex := "brick_soot", thickness := 0.34) -> Node3D:
	var n := Node3D.new()
	n.add_child(box(Vector3(length, height, thickness), tex, Vector3(0, height * 0.5, 0)))
	n.add_child(box(Vector3(length, 0.09, thickness + 0.10), "slate", Vector3(0, height + 0.045, 0), false))
	return n


## A plain house front. `storeys` are 2.9 m each. Windows are unlit quads; a
## lit window glows ochre and throws a small warm light.
static func facade(width: float, storeys: int, tex := "brick_soot", lit_windows: Array = [], lean := 0.0, door := true) -> Node3D:
	var n := Node3D.new()
	var h := storeys * 2.9
	var wall_body := box(Vector3(width, h, 0.5), tex, Vector3(0, h * 0.5, 0))
	n.add_child(wall_body)
	# The roof: a dark slab that leans over the street.
	n.add_child(box(Vector3(width + 0.3, 0.25, 1.4), "slate", Vector3(0, h + 0.12, -0.35), false))
	var cols := maxi(int(width / 2.4), 1)
	var index := 0
	for s in storeys:
		for c in cols:
			var x := (c + 0.5) * width / cols - width * 0.5
			var y := s * 2.9 + 1.65
			if s == 0 and door and c == cols / 2:
				n.add_child(_door_quad(Vector3(x, 1.02, 0.26)))
				continue
			n.add_child(window(Vector3(x, y, 0.26), index in lit_windows))
			index += 1
	n.rotation.x = lean
	return n


static func window(at: Vector3, lit := false, size := Vector2(0.95, 1.35)) -> Node3D:
	var n := Node3D.new()
	n.position = at
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	if lit:
		var m := Assets.unlit("window_lit", Color.WHITE, 1.15)
		mi.material_override = m
		var l := OmniLight3D.new()
		l.light_color = Assets.LAMP
		l.light_energy = 0.7
		l.omni_range = 4.5
		l.omni_attenuation = 1.4
		l.position = Vector3(0, 0, 0.6)
		n.add_child(l)
	else:
		mi.material_override = Assets.mat("window_dark", 1.0, Color.WHITE, false)
	n.add_child(mi)
	# Sill.
	n.add_child(box(Vector3(size.x + 0.16, 0.07, 0.12), "plaster_soot", Vector3(0, -size.y * 0.5 - 0.03, 0.03), false))
	return n


static func _door_quad(at: Vector3) -> Node3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.95, 2.04)
	mi.mesh = q
	mi.material_override = Assets.mat("door", 1.0, Color.WHITE, false)
	mi.position = at
	return mi


## A street lamp on a post. Old Ford has one oil lamp at a corner; main
## streets have gas. Returns the node with a "light" meta so a level can make
## it gutter or lean.
static func street_lamp(gas := true, height := 3.1) -> Node3D:
	var n := Node3D.new()
	n.add_child(cylinder(0.05, 0.075, height, "iron", Vector3(0, height * 0.5, 0), 6))
	n.add_child(cylinder(0.10, 0.12, 0.3, "iron", Vector3(0, 0.15, 0), 6))
	var head := Node3D.new()
	head.position = Vector3(0, height + 0.2, 0)
	n.add_child(head)
	head.add_child(box(Vector3(0.30, 0.04, 0.30), "iron", Vector3(0, -0.2, 0), false))
	head.add_child(box(Vector3(0.36, 0.05, 0.36), "iron", Vector3(0, 0.2, 0), false))
	head.add_child(box(Vector3(0.12, 0.10, 0.12), "iron", Vector3(0, 0.27, 0), false))
	var glass := MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(0.26, 0.36, 0.26)
	glass.mesh = gb
	var gm := Assets.unlit("white", Assets.LAMP, 1.5 if gas else 1.15)
	gm.set_shader_parameter("flicker", 0.25 if gas else 0.5)
	glass.material_override = gm
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(glass)
	var l := OmniLight3D.new()
	l.light_color = Assets.LAMP
	l.light_energy = 3.2 if gas else 2.0
	l.omni_range = 9.0 if gas else 6.5
	l.omni_attenuation = 1.3
	l.shadow_enabled = true
	l.shadow_bias = 0.08
	l.position = Vector3(0, -0.05, 0)
	head.add_child(l)
	var flick := LampFlicker.new()
	flick.light = l
	flick.amount = 0.06 if gas else 0.16
	head.add_child(flick)
	n.set_meta("light", l)
	n.set_meta("head", head)
	# The post is thin, but a man still walks into it.
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.1
	shape.height = height
	cs.shape = shape
	cs.position.y = height * 0.5
	body.add_child(cs)
	n.add_child(body)
	return n


## Iron area railings.
static func railings(length: float, height := 1.1) -> Node3D:
	var n := Node3D.new()
	n.add_child(box(Vector3(length, 0.04, 0.04), "iron", Vector3(0, height - 0.08, 0), false))
	n.add_child(box(Vector3(length, 0.04, 0.04), "iron", Vector3(0, 0.15, 0), false))
	var count := int(length / 0.16)
	for i in count + 1:
		var x := -length * 0.5 + i * length / maxf(count, 1)
		n.add_child(box(Vector3(0.025, height, 0.025), "iron", Vector3(x, height * 0.5, 0), false))
	n.add_child(blocker(Vector3(length, height, 0.1), Vector3(0, height * 0.5, 0)))
	return n


## A timber fence or paling.
static func fence(length: float, height := 1.3) -> Node3D:
	var n := Node3D.new()
	n.add_child(box(Vector3(length, height, 0.06), "wood_dark", Vector3(0, height * 0.5, 0)))
	for i in int(length / 1.8) + 1:
		var x := -length * 0.5 + i * 1.8
		n.add_child(box(Vector3(0.1, height + 0.12, 0.1), "wood_dark", Vector3(minf(x, length * 0.5), (height + 0.12) * 0.5, 0.05), false))
	return n


## A hedge: a dark green block with no hard edge in the fog.
static func hedge(length: float, height := 1.9, depth := 0.9) -> Node3D:
	return box(Vector3(length, height, depth), "hedge", Vector3(0, height * 0.5, 0))


## A water butt or rain barrel.
static func barrel(height := 1.15, radius := 0.42) -> Node3D:
	var n := Node3D.new()
	n.add_child(cylinder(radius * 0.92, radius * 0.92, height, "wood", Vector3(0, height * 0.5, 0), 10))
	for y in [0.18, height * 0.5, height - 0.18]:
		n.add_child(cylinder(radius * 0.95, radius * 0.95, 0.05, "iron", Vector3(0, y, 0), 10))
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	cs.shape = shape
	cs.position.y = height * 0.5
	body.add_child(cs)
	n.add_child(body)
	return n


## A washing line with wet sheets: simple cloth planes hung between two posts.
static func washing_line(length: float, sheets := 3, height := 1.9) -> Node3D:
	var n := Node3D.new()
	for x in [-length * 0.5, length * 0.5]:
		n.add_child(box(Vector3(0.08, height + 0.1, 0.08), "wood_dark", Vector3(x, (height + 0.1) * 0.5, 0), false))
	n.add_child(box(Vector3(length, 0.015, 0.015), "cloth_cream", Vector3(0, height, 0), false))
	for i in sheets:
		var w := length / sheets * 0.8
		var x := -length * 0.5 + (i + 0.5) * length / sheets
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		var drop := 1.25 + 0.15 * sin(i * 2.1)
		q.size = Vector2(w, drop)
		mi.mesh = q
		var m := ShaderMaterial.new()
		m.shader = Assets.SURFACE_SHADER
		m.set_shader_parameter("albedo_tex", Assets.texture("linen"))
		m.set_shader_parameter("triplanar", false)
		m.set_shader_parameter("uv_scale", 1.0)
		mi.material_override = m
		mi.position = Vector3(x, height - drop * 0.5, 0)
		mi.set_meta("sheet", true)
		n.add_child(mi)
		var back := mi.duplicate()
		back.rotation.y = PI
		n.add_child(back)
	return n


## An iron garden gate in two leaves, hung in a gap in a wall.
static func iron_gate(width := 1.3, height := 1.9) -> Node3D:
	var n := Node3D.new()
	for side in [-1.0, 1.0]:
		n.add_child(box(Vector3(0.42, height + 0.45, 0.42), "brick_soot", Vector3(side * (width * 0.5 + 0.21), (height + 0.45) * 0.5, 0)))
		n.add_child(box(Vector3(0.5, 0.1, 0.5), "slate", Vector3(side * (width * 0.5 + 0.21), height + 0.5, 0), false))
	var leaf := Node3D.new()
	leaf.name = "Leaf"
	leaf.position = Vector3(-width * 0.5, 0, 0)
	n.add_child(leaf)
	leaf.add_child(box(Vector3(width, 0.05, 0.04), "iron", Vector3(width * 0.5, height - 0.05, 0), false))
	leaf.add_child(box(Vector3(width, 0.05, 0.04), "iron", Vector3(width * 0.5, 0.25, 0), false))
	leaf.add_child(box(Vector3(width, 0.05, 0.04), "iron", Vector3(width * 0.5, height * 0.55, 0), false))
	var bars := int(width / 0.13)
	for i in bars + 1:
		var x := i * width / bars
		leaf.add_child(box(Vector3(0.025, height, 0.025), "iron", Vector3(x, height * 0.5, 0), false))
	return n


## A cottage: one storey, a pitched roof and a chimney.
static func cottage(width: float, depth: float, tex := "plaster_soot", lit := false) -> Node3D:
	var n := Node3D.new()
	var h := 2.6
	n.add_child(box(Vector3(width, h, depth), tex, Vector3(0, h * 0.5, 0)))
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(width + 0.5, 1.6, depth + 0.5)
	roof.mesh = pm
	roof.material_override = Assets.mat("slate", TEXELS_PER_METRE / Assets.TEX)
	roof.position = Vector3(0, h + 0.8, 0)
	n.add_child(roof)
	n.add_child(box(Vector3(0.6, 1.5, 0.6), "brick_soot", Vector3(width * 0.3, h + 1.5, 0), false))
	n.add_child(cylinder(0.13, 0.16, 0.4, "brick", Vector3(width * 0.3, h + 2.4, 0), 6))
	n.add_child(window(Vector3(-width * 0.22, 1.5, depth * 0.5 + 0.01), lit, Vector2(0.8, 0.9)))
	n.add_child(_door_quad(Vector3(width * 0.2, 1.02, depth * 0.5 + 0.01)))
	return n


## A flat quad carrying a cut-out mark: a print, a gouge, a scorch. Faces +Z
## standing, or up when `flat` is true.
static func decal(tex: String, size: Vector2, at: Vector3, flat := false, tint := Color.WHITE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = Assets.decal(tex, tint)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	if flat:
		mi.rotation.x = -PI * 0.5
	return mi


## A sheet of paper: pinned to a board, lying on a desk. Faces +Z, or up.
static func paper(size: Vector2, at: Vector3, flat := false, tint := Color.WHITE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = Assets.SURFACE_SHADER
	m.set_shader_parameter("albedo_tex", Assets.texture("paper"))
	m.set_shader_parameter("triplanar", false)
	m.set_shader_parameter("uv_scale", 1.0)
	m.set_shader_parameter("tint", tint)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	if flat:
		mi.rotation.x = -PI * 0.5
	return mi


## Interior shell: floor, ceiling and four walls with a dark wainscot. The
## room is centred on its origin, floor at y = 0. One flickering light per
## room is the level's business, not the kit's.
static func room(size: Vector3, wall_tex := "plaster_soot", floor_tex := "boards") -> Node3D:
	var n := Node3D.new()
	var t := 0.24
	n.add_child(ground(Vector2(size.x, size.z), floor_tex, "wood"))
	n.add_child(box(Vector3(size.x, 0.2, size.z), "plaster_soot", Vector3(0, size.y + 0.1, 0)))
	for side in [-1.0, 1.0]:
		n.add_child(box(Vector3(size.x + t * 2.0, size.y, t), wall_tex, Vector3(0, size.y * 0.5, side * (size.z + t) * 0.5)))
		n.add_child(box(Vector3(t, size.y, size.z), wall_tex, Vector3(side * (size.x + t) * 0.5, size.y * 0.5, 0)))
		n.add_child(box(Vector3(size.x, 1.0, 0.04), "wainscot", Vector3(0, 0.5, side * (size.z * 0.5 - 0.02)), false))
		n.add_child(box(Vector3(0.04, 1.0, size.z), "wainscot", Vector3(side * (size.x * 0.5 - 0.02), 0.5, 0), false))
	return n


## A plain desk or counter: a top on two pedestals.
static func desk(width := 1.8, depth := 0.8, height := 0.95) -> Node3D:
	var n := Node3D.new()
	n.add_child(box(Vector3(width, 0.06, depth), "wood", Vector3(0, height - 0.03, 0)))
	n.add_child(box(Vector3(width - 0.1, height - 0.06, depth - 0.1), "wood_dark", Vector3(0, (height - 0.06) * 0.5, 0)))
	return n


## An oil lamp for a desk or a doorstep. Returns the node with a "light" meta.
static func oil_lamp(energy := 1.6, reach := 6.0) -> Node3D:
	var n := Node3D.new()
	n.add_child(cylinder(0.05, 0.07, 0.10, "brass", Vector3(0, 0.05, 0), 6))
	var glass := MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(0.07, 0.16, 0.07)
	glass.mesh = gb
	var gm := Assets.unlit("white", Assets.LAMP, 1.2)
	gm.set_shader_parameter("flicker", 0.4)
	glass.material_override = gm
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = Vector3(0, 0.18, 0)
	n.add_child(glass)
	var l := OmniLight3D.new()
	l.light_color = Assets.LAMP
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.2
	l.shadow_enabled = true
	l.shadow_bias = 0.08
	l.position = Vector3(0, 0.32, 0)
	n.add_child(l)
	var flick := LampFlicker.new()
	flick.light = l
	flick.amount = 0.12
	n.add_child(flick)
	n.set_meta("light", l)
	return n


## A cart or coach wheel on its edge, axle along X.
static func wheel(radius: float) -> Node3D:
	var n := Node3D.new()
	# A thin dark disc stands in for the gaps; rim, spokes and hub sit proud of it.
	var back := cylinder(radius * 0.93, radius * 0.93, 0.02, "cloth_black", Vector3.ZERO, 12)
	back.rotation.z = PI * 0.5
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(back)
	var spokes := 8
	for i in spokes:
		var a := float(i) / spokes * TAU
		var spoke := box(Vector3(0.05, radius * 0.92, 0.045), "wood_dark", Vector3(0, sin(a), cos(a)) * radius * 0.5, false)
		spoke.rotation.x = PI * 0.5 - a
		n.add_child(spoke)
		# The rim, one short felloe between each pair of spokes.
		var mid := a + PI / spokes
		var chord := 2.0 * radius * sin(PI / spokes) + 0.02
		var rim := box(Vector3(0.075, 0.07, chord), "wood_dark", Vector3(0, sin(mid), cos(mid)) * radius * 0.955, false)
		rim.rotation.x = PI * 0.5 - mid
		n.add_child(rim)
	var hub := cylinder(radius * 0.17, radius * 0.17, 0.16, "iron", Vector3.ZERO, 6)
	hub.rotation.z = PI * 0.5
	n.add_child(hub)
	return n


## A cab horse: boxes. It only has to stand in a lane and be a horse-shaped dark.
static func horse() -> Node3D:
	var n := Node3D.new()
	n.add_child(box(Vector3(0.50, 0.62, 1.55), "horse", Vector3(0, 1.22, 0), false))
	var neck := box(Vector3(0.30, 0.75, 0.36), "horse", Vector3(0, 1.72, -0.86), false)
	neck.rotation.x = -0.55
	n.add_child(neck)
	var head := box(Vector3(0.24, 0.30, 0.62), "horse", Vector3(0, 1.98, -1.30), false)
	head.rotation.x = 0.5
	n.add_child(head)
	for x in [-0.17, 0.17]:
		for z in [-0.62, 0.62]:
			n.add_child(box(Vector3(0.13, 0.95, 0.13), "horse", Vector3(x, 0.475, z), false))
	n.add_child(box(Vector3(0.08, 0.55, 0.08), "horse", Vector3(0, 1.05, 0.84), false))
	n.add_child(blocker(Vector3(0.7, 2.0, 2.4), Vector3(0, 1.0, -0.3)))
	return n


## A hackney coach with its horse and the driver's box. Faces -Z. Returns the
## node with a "driver_seat" meta: where a seated Figure goes.
static func cab() -> Node3D:
	var n := Node3D.new()
	var black := Color(0.42, 0.42, 0.46)
	# The body, hung high over the wheels: a narrow tub below, the wider box above.
	n.add_child(box(Vector3(1.20, 0.55, 1.55), "coat_dark", Vector3(0, 1.02, 0.3), false, "", black))
	n.add_child(box(Vector3(1.45, 1.05, 1.95), "coat_dark", Vector3(0, 1.80, 0.3), false, "", black))
	n.add_child(box(Vector3(1.57, 0.07, 2.10), "cloth_black", Vector3(0, 2.36, 0.3), false))
	# A luggage rail on the roof.
	for z in [-0.6, 1.2]:
		n.add_child(box(Vector3(1.40, 0.09, 0.04), "iron", Vector3(0, 2.44, z), false))
	for side in [-1.0, 1.0]:
		var pane := quad("window_dark", Vector2(0.46, 0.44), Vector3(side * 0.728, 1.98, 0.3))
		pane.rotation.y = side * PI * 0.5
		n.add_child(pane)
		# The door: a paler frame round the glass and down to the step.
		n.add_child(box(Vector3(0.02, 1.02, 0.04), "wood_dark", Vector3(side * 0.73, 1.80, -0.02), false))
		n.add_child(box(Vector3(0.02, 1.02, 0.04), "wood_dark", Vector3(side * 0.73, 1.80, 0.62), false))
		n.add_child(box(Vector3(0.02, 0.04, 0.68), "wood_dark", Vector3(side * 0.73, 1.70, 0.3), false))
		n.add_child(box(Vector3(0.03, 0.03, 0.12), "brass", Vector3(side * 0.745, 1.62, 0.52), false))
		n.add_child(box(Vector3(0.22, 0.03, 0.34), "iron", Vector3(side * 0.74, 0.62, 0.3), false))
		var rear := wheel(0.66)
		rear.position = Vector3(side * 0.82, 0.66, 0.98)
		n.add_child(rear)
		var front := wheel(0.46)
		front.position = Vector3(side * 0.78, 0.46, -0.92)
		n.add_child(front)
		# Shafts to the horse.
		n.add_child(box(Vector3(0.06, 0.06, 2.5), "wood_dark", Vector3(side * 0.36, 1.08, -2.35), false))
		# A carriage lamp each side of the box.
		n.add_child(box(Vector3(0.10, 0.20, 0.10), "iron", Vector3(side * 0.70, 1.78, -0.78), false))
		var glow := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(0.065, 0.11, 0.105)
		glow.mesh = gm
		glow.material_override = Assets.unlit("window_lit", Color.WHITE, 1.1)
		glow.position = Vector3(side * 0.722, 1.77, -0.78)
		n.add_child(glow)
	var lamp := OmniLight3D.new()
	lamp.light_color = Assets.LAMP
	lamp.light_energy = 0.45
	lamp.omni_range = 3.2
	lamp.omni_attenuation = 1.5
	lamp.position = Vector3(0, 1.9, -1.25)
	n.add_child(lamp)
	# Axles and the perch under the body.
	n.add_child(box(Vector3(1.60, 0.07, 0.07), "iron", Vector3(0, 0.66, 0.98), false))
	n.add_child(box(Vector3(1.52, 0.07, 0.07), "iron", Vector3(0, 0.46, -0.92), false))
	n.add_child(box(Vector3(0.10, 0.10, 2.0), "wood_dark", Vector3(0, 0.70, 0.03), false))
	# The driver's box and footboard.
	n.add_child(box(Vector3(1.15, 0.45, 0.50), "wood_dark", Vector3(0, 1.42, -0.98), false))
	n.add_child(box(Vector3(1.15, 0.60, 0.06), "wood_dark", Vector3(0, 1.00, -1.22), false))
	var foot := box(Vector3(1.15, 0.05, 0.42), "wood_dark", Vector3(0, 0.98, -1.42), false)
	foot.rotation.x = 0.35
	n.add_child(foot)
	n.set_meta("driver_seat", Vector3(0, 1.24, -1.0))
	var h := horse()
	h.position = Vector3(0, 0, -2.9)
	n.add_child(h)
	n.add_child(blocker(Vector3(1.7, 2.4, 2.9), Vector3(0, 1.2, 0.0)))
	return n


## A snapped steel spring: a short helix of small bars.
static func coil(radius := 0.022, length := 0.085, turns := 3.0) -> Node3D:
	var n := Node3D.new()
	var steps := int(turns * 8.0)
	for i in steps:
		var a := float(i) / 8.0 * TAU
		var seg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(radius * 0.86, 0.007, 0.007)
		seg.mesh = bm
		seg.material_override = Assets.mat("steel", 1.0, Color.WHITE, false, true)
		seg.position = Vector3(cos(a) * radius, float(i) / steps * length - length * 0.5, sin(a) * radius)
		seg.rotation.y = -a + PI * 0.5
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(seg)
	# The seat plate at one end, where the maker's stamp goes.
	var plate := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(radius * 2.4, 0.006, radius * 2.4)
	plate.mesh = pm
	plate.material_override = Assets.mat("steel", 1.0, Color(0.8, 0.8, 0.85), false, true)
	plate.position = Vector3(0, -length * 0.5 - 0.004, 0)
	n.add_child(plate)
	var stamp := decal("decal_stamp", Vector2(radius * 2.0, radius * 1.0), Vector3(0, -length * 0.5 - 0.0075, 0))
	stamp.rotation.x = PI * 0.5
	n.add_child(stamp)
	return n


## A flat textured rectangle: a door in a wall, a clock face. Faces +Z.
static func quad(tex: String, size: Vector2, at: Vector3, tint := Color.WHITE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = Assets.SURFACE_SHADER
	m.set_shader_parameter("albedo_tex", Assets.texture(tex))
	m.set_shader_parameter("triplanar", false)
	m.set_shader_parameter("uv_scale", 1.0)
	m.set_shader_parameter("tint", tint)
	mi.material_override = m
	mi.position = at
	return mi
