class_name Kit
extends RefCounted
## A build context: a root Node3D plus one StaticBody3D that collects collision shapes.
## All coordinates passed to a Kit are in the root's local space.

var root: Node3D
var body: StaticBody3D
## Small clutter gets a visibility range so distant rooms cost nothing.
var clutter_range := 0.0


func _init(parent: Node, node_name: String, pos := Vector3.ZERO, rot_y_deg := 0.0,
		surface := "wood") -> void:
	root = Node3D.new()
	root.name = node_name
	root.position = pos
	root.rotation.y = deg_to_rad(rot_y_deg)
	parent.add_child(root)
	body = StaticBody3D.new()
	body.name = "Col"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta("surface", surface)
	root.add_child(body)


## Extra static body with a different footstep surface (e.g. concrete slab inside a wood house).
func sub_body(surface: String) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = "Col_" + surface
	b.collision_layer = 1
	b.collision_mask = 0
	b.set_meta("surface", surface)
	root.add_child(b)
	return b


func box(center: Vector3, size: Vector3, material: Material, collide := true,
		rot_deg := Vector3.ZERO, into: StaticBody3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Build.unit_box()
	mi.material_override = material
	mi.position = center
	mi.rotation = Build.deg3(rot_deg)
	mi.scale = size
	if clutter_range > 0.0:
		mi.visibility_range_end = clutter_range
		mi.visibility_range_end_margin = 2.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	root.add_child(mi)
	if collide:
		Build.add_box_shape(into if into != null else body, center, size, rot_deg)
	return mi


## Invisible collision only.
func solid(center: Vector3, size: Vector3, rot_deg := Vector3.ZERO, into: StaticBody3D = null) -> void:
	Build.add_box_shape(into if into != null else body, center, size, rot_deg)


func cyl(center: Vector3, radius: float, height: float, material: Material, collide := false,
		rot_deg := Vector3.ZERO, sides := 12, top_radius := -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Build.cyl_mesh(radius, height, sides, top_radius)
	mi.material_override = material
	mi.position = center
	mi.rotation = Build.deg3(rot_deg)
	if clutter_range > 0.0:
		mi.visibility_range_end = clutter_range
	root.add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = radius
		sh.height = height
		cs.shape = sh
		cs.position = center
		cs.rotation = Build.deg3(rot_deg)
		body.add_child(cs)
	return mi


func sphere(center: Vector3, radius: float, material: Material, squash := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Build.sphere_mesh(radius)
	mi.material_override = material
	mi.position = center
	mi.scale = squash
	if clutter_range > 0.0:
		mi.visibility_range_end = clutter_range
	root.add_child(mi)
	return mi


func quad(center: Vector3, size: Vector2, material: Material, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Build.quad_mesh(size)
	mi.material_override = material
	mi.position = center
	mi.rotation = Build.deg3(rot_deg)
	if clutter_range > 0.0:
		mi.visibility_range_end = clutter_range
	root.add_child(mi)
	return mi


## A staircase: visible steps + one smooth collision ramp.
## `from` is the foot at the lower floor, `to` the top edge at the upper floor (to.y > from.y).
## The run must be axis-aligned. `open_under` leaves the space below free (thin treads).
func stairs(from: Vector3, to: Vector3, width: float, material: Material, steps := 14,
		open_under := false) -> void:
	var run := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var run_len := run.length()
	var rise := to.y - from.y
	var dir := run / run_len
	var step_run := run_len / float(steps)
	var step_rise := rise / float(steps)
	var along_x := absf(dir.x) > 0.5
	for i in steps:
		var top := step_rise * float(i + 1)
		var hh := 0.06 if open_under else top
		var c := from + dir * (step_run * (float(i) + 0.5)) + Vector3(0.0, top - hh * 0.5, 0.0)
		var sz := Vector3(step_run, hh, width) if along_x else Vector3(width, hh, step_run)
		box(c, sz, material, false)
		if open_under:
			var rc := from + dir * (step_run * float(i)) + Vector3(0.0, top - step_rise * 0.5, 0.0)
			var rz := Vector3(0.03, step_rise, width) if along_x else Vector3(width, step_rise, 0.03)
			box(rc, rz, material, false)
	# Collision: a slab whose top face runs through the middle of each tread.
	var shift := dir * (step_run * 0.5)
	var a := from - shift
	var b := to - shift
	var mid := (a + b) * 0.5
	var slope_len := sqrt(run_len * run_len + rise * rise)
	var ang := rad_to_deg(atan2(rise, run_len))
	var rot := Vector3(0.0, 0.0, ang * signf(dir.x)) if along_x else Vector3(-ang * signf(dir.z), 0.0, 0.0)
	var ramp_size := Vector3(slope_len, 0.2, width) if along_x else Vector3(width, 0.2, slope_len)
	var n := Vector3(-dir.x * rise, run_len, -dir.z * rise).normalized()
	solid(mid - n * 0.1, ramp_size, rot)
	# flat cap under the last half tread
	var cap_c := to - shift * 0.5 + Vector3(0.0, -0.1, 0.0)
	var cap_sz := Vector3(step_run * 0.5, 0.2, width) if along_x else Vector3(width, 0.2, step_run * 0.5)
	solid(cap_c, cap_sz)


## Wall segment between two XZ points (axis-aligned), from y0 to y1, with openings.
## openings: Array of {"at": centre distance along the wall from a, "w": width,
##                     "y0": sill height above y0, "y1": head height above y0}
## `mat_a` faces the left-hand side when walking a -> b, `mat_b` the right-hand side.
func wall(a: Vector2, b: Vector2, y0: float, y1: float, thickness: float,
		mat_a: Material, mat_b: Material = null, openings: Array = []) -> void:
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var along_x := absf(dir.x) > 0.5
	var h := y1 - y0
	var ops := openings.duplicate()
	ops.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return float(p["at"]) < float(q["at"]))
	var cursor := 0.0
	var pieces: Array = []   # [s0, s1, py0, py1]
	for o in ops:
		var s0 := float(o["at"]) - float(o["w"]) * 0.5
		var s1 := float(o["at"]) + float(o["w"]) * 0.5
		if s0 > cursor + 0.001:
			pieces.append([cursor, s0, 0.0, h])
		if float(o["y0"]) > 0.001:
			pieces.append([s0, s1, 0.0, float(o["y0"])])
		if float(o["y1"]) < h - 0.001:
			pieces.append([s0, s1, float(o["y1"]), h])
		cursor = s1
	if cursor < length - 0.001:
		pieces.append([cursor, length, 0.0, h])
	var two := mat_b != null and mat_b != mat_a
	# left-hand normal of a->b in XZ
	var nrm := Vector2(dir.y, -dir.x)
	for p in pieces:
		var s_mid := (float(p[0]) + float(p[1])) * 0.5
		var s_len := float(p[1]) - float(p[0])
		var c2 := a + dir * s_mid
		var cy := y0 + (float(p[2]) + float(p[3])) * 0.5
		var ph := float(p[3]) - float(p[2])
		if two:
			var ht := thickness * 0.5
			for side in [0, 1]:
				var off: Vector2 = nrm * (ht * 0.5) * (1.0 if side == 0 else -1.0)
				var sz := Vector3(s_len, ph, ht) if along_x else Vector3(ht, ph, s_len)
				box(Vector3(c2.x + off.x, cy, c2.y + off.y), sz, mat_a if side == 0 else mat_b, false)
			var szc := Vector3(s_len, ph, thickness) if along_x else Vector3(thickness, ph, s_len)
			solid(Vector3(c2.x, cy, c2.y), szc)
		else:
			var sz2 := Vector3(s_len, ph, thickness) if along_x else Vector3(thickness, ph, s_len)
			box(Vector3(c2.x, cy, c2.y), sz2, mat_a, true)


## Window: frame + mullions + glass pane set into an opening of a wall running a->b.
func window(center: Vector3, width: float, height: float, along_x: bool, frame_mat: Material,
		glass_mat: Material, depth := 0.22, glass_into: StaticBody3D = null) -> MeshInstance3D:
	var f := 0.05
	var sx := func(w: float, d: float) -> Vector3: return Vector3(w, 1.0, d) if along_x else Vector3(d, 1.0, w)
	var off := func(u: float) -> Vector3: return Vector3(u, 0, 0) if along_x else Vector3(0, 0, u)
	# frame
	var s: Vector3 = sx.call(width, depth)
	box(center + Vector3(0, height * 0.5 - f * 0.5, 0), Vector3(s.x, f, s.z), frame_mat, false)
	box(center - Vector3(0, height * 0.5 - f * 0.5, 0), Vector3(s.x, f * 1.6, s.z * 1.25), frame_mat, false)
	var sv: Vector3 = sx.call(f, depth)
	box(center + off.call(width * 0.5 - f * 0.5), Vector3(sv.x, height, sv.z), frame_mat, false)
	box(center - off.call(width * 0.5 - f * 0.5), Vector3(sv.x, height, sv.z), frame_mat, false)
	# sash bar (double-hung look) and centre mullion
	var sm: Vector3 = sx.call(width, 0.05)
	box(center, Vector3(sm.x, 0.04, sm.z), frame_mat, false)
	var sc: Vector3 = sx.call(0.03, 0.04)
	box(center, Vector3(sc.x, height, sc.z), frame_mat, false)
	# glass
	var g: Vector3 = sx.call(width - f * 2.0, 0.012)
	var pane := box(center, Vector3(g.x, height - f * 2.0, g.z), glass_mat, false)
	var gs: Vector3 = sx.call(width, 0.06)
	solid(center, Vector3(gs.x, height, gs.z), Vector3.ZERO, glass_into)
	return pane


## Horizontal slab between x0..x1 / z0..z1 with its top at y_top, optionally with one
## rectangular hole (Rect2 in x/z). Top layer and underside can use different materials.
func slab(x0: float, x1: float, z0: float, z1: float, y_top: float, thick: float,
		mat_top: Material, mat_bottom: Material = null, hole := Rect2(), into: StaticBody3D = null) -> void:
	var rects: Array = []
	if hole.size.x > 0.0 and hole.size.y > 0.0:
		var hx0 := hole.position.x
		var hx1 := hole.position.x + hole.size.x
		var hz0 := hole.position.y
		var hz1 := hole.position.y + hole.size.y
		if hx0 > x0: rects.append([x0, hx0, z0, z1])
		if hx1 < x1: rects.append([hx1, x1, z0, z1])
		if hz0 > z0: rects.append([maxf(hx0, x0), minf(hx1, x1), z0, hz0])
		if hz1 < z1: rects.append([maxf(hx0, x0), minf(hx1, x1), hz1, z1])
	else:
		rects.append([x0, x1, z0, z1])
	for r in rects:
		var cx := (float(r[0]) + float(r[1])) * 0.5
		var cz := (float(r[2]) + float(r[3])) * 0.5
		var sx := float(r[1]) - float(r[0])
		var sz := float(r[3]) - float(r[2])
		if sx <= 0.001 or sz <= 0.001:
			continue
		if mat_bottom != null and mat_bottom != mat_top:
			var tt := minf(0.08, thick * 0.5)
			box(Vector3(cx, y_top - tt * 0.5, cz), Vector3(sx, tt, sz), mat_top, false)
			box(Vector3(cx, y_top - tt - (thick - tt) * 0.5, cz), Vector3(sx, thick - tt, sz), mat_bottom, false)
			solid(Vector3(cx, y_top - thick * 0.5, cz), Vector3(sx, thick, sz), Vector3.ZERO, into)
		else:
			box(Vector3(cx, y_top - thick * 0.5, cz), Vector3(sx, thick, sz), mat_top, true, Vector3.ZERO, into)


## Triangular gable wall in the plane x = px (or z = pz when along_x is false):
## base from -half..+half at y0, apex at y1.
func gable(center: Vector3, half: float, height: float, thickness: float, material: Material,
		normal_along_x := true) -> MeshInstance3D:
	var t := thickness * 0.5
	var a: Vector3
	var b: Vector3
	var c := Vector3(0, height, 0)
	var n: Vector3
	if normal_along_x:
		a = Vector3(0, 0, -half)
		b = Vector3(0, 0, half)
		n = Vector3(t, 0, 0)
	else:
		a = Vector3(-half, 0, 0)
		b = Vector3(half, 0, 0)
		n = Vector3(0, 0, t)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var g := (a + b + c) / 3.0
	var tri := func(p: Vector3, q: Vector3, r: Vector3) -> void:
		# Godot front faces are clockwise: outward normal = -cross. Flip if it points inward.
		var out_n := -(q - p).cross(r - p).normalized()
		var verts: Array = [p, q, r]
		if out_n.dot((p + q + r) / 3.0 - g) < 0.0:
			verts = [p, r, q]
			out_n = -out_n
		for v: Vector3 in verts:
			st.set_normal(out_n)
			st.add_vertex(v)
	var quad_f := func(p: Vector3, q: Vector3, r: Vector3, s: Vector3) -> void:
		tri.call(p, q, r)
		tri.call(p, r, s)
	tri.call(a + n, b + n, c + n)
	tri.call(a - n, b - n, c - n)
	quad_f.call(a - n, c - n, c + n, a + n)
	quad_f.call(c - n, b - n, b + n, c + n)
	quad_f.call(b - n, a - n, a + n, b + n)
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = center
	root.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	sh.points = PackedVector3Array([a + n, b + n, c + n, a - n, b - n, c - n])
	cs.shape = sh
	cs.position = center
	body.add_child(cs)
	return mi
