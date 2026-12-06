class_name MothmanBody
extends Node3D
## The Mothman's body, built from code. Faces local -Z, feet at the origin, ~2.3 m to the
## top of the head and ~2.6 m to the folded wing peaks; 3.3 m across with the wings open.
## It is a silhouette first: near-black, matte, no face — two red eyes and nothing else.
## Swappable: anything with `set_open()`, `set_shine()`, `set_gait()` and `look_toward()`
## can stand in for this class.

const HEIGHT := 2.3
const EYE_Y := 1.98
const SPAN := 3.3

var open := 0.0            # 0 folded, 1 spread
var open_target := 0.0
var flap := 0.0            # flap amplitude 0..1 (flight)
var gait := 0.0            # 0 standing, 1 walking
var shine := 1.0
var _t := 0.0
var _wing_l: MeshInstance3D
var _wing_r: MeshInstance3D
var _wing_mesh_l := ImmediateMesh.new()
var _wing_mesh_r := ImmediateMesh.new()
var _torso: Node3D
var _head: Node3D
var _legs: Array = []
var _eyes: Array = []
var _eye_mat: ShaderMaterial
var _glow: OmniLight3D
var _skin: StandardMaterial3D
var _membrane: StandardMaterial3D
var _last_open := -1.0
var _head_yaw := 0.0
var _head_yaw_target := 0.0


func _ready() -> void:
	_skin = StandardMaterial3D.new()
	_skin.albedo_color = Color(0.052, 0.046, 0.04)
	_skin.roughness = 1.0
	_skin.metallic_specular = 0.05
	_membrane = StandardMaterial3D.new()
	_membrane.albedo_color = Color(0.04, 0.036, 0.032)
	_membrane.roughness = 1.0
	_membrane.metallic_specular = 0.03
	_membrane.cull_mode = BaseMaterial3D.CULL_DISABLED
	_build()


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, scl := Vector3.ONE, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _skin
	mi.position = pos
	mi.scale = scl
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _build() -> void:
	# legs: long, thin, bent backwards at the knee like a bird's
	for s in [-1.0, 1.0]:
		var hip := Node3D.new()
		hip.position = Vector3(s * 0.15, 1.08, 0.02)
		add_child(hip)
		_part(hip, Build.cyl_mesh(0.07, 0.56, 8, 0.1), Vector3(s * 0.02, -0.27, -0.07), Vector3.ONE, Vector3(-15, 0, 0))
		_part(hip, Build.cyl_mesh(0.035, 0.55, 8, 0.065), Vector3(s * 0.03, -0.78, -0.07), Vector3.ONE, Vector3(15, 0, 0))
		_part(hip, Build.cyl_mesh(0.02, 0.26, 6, 0.04), Vector3(s * 0.03, -1.05, -0.12), Vector3.ONE, Vector3(78, 0, 0))
		_legs.append(hip)
	# torso: narrow hips, a deep hunched chest carried forward
	_torso = Node3D.new()
	add_child(_torso)
	_part(_torso, Build.sphere_mesh(0.5, 14), Vector3(0, 1.12, 0.02), Vector3(0.42, 0.36, 0.36))
	_part(_torso, Build.cyl_mesh(0.17, 0.62, 12, 0.3), Vector3(0, 1.42, -0.04), Vector3(1.0, 1.0, 0.82), Vector3(-12, 0, 0))
	_part(_torso, Build.sphere_mesh(0.5, 14), Vector3(0, 1.8, -0.12), Vector3(0.84, 0.72, 0.66))
	# shoulder hump behind the head: this is what makes the outline "wrong"
	_part(_torso, Build.sphere_mesh(0.5, 14), Vector3(0, 2.02, 0.06), Vector3(0.74, 0.5, 0.52))
	# head: no neck, no face — a low dome sunk between the shoulders
	_head = Node3D.new()
	_head.position = Vector3(0, 1.98, -0.24)
	_torso.add_child(_head)
	_part(_head, Build.sphere_mesh(0.5, 14), Vector3(0, 0.04, 0.0), Vector3(0.44, 0.4, 0.42))
	# eyes
	_eye_mat = ShaderMaterial.new()
	_eye_mat.shader = load("res://shaders/eyeshine.gdshader")
	for s in [-1.0, 1.0]:
		var e := MeshInstance3D.new()
		e.mesh = Build.quad_mesh(Vector2(1, 1))
		e.material_override = _eye_mat
		e.position = Vector3(s * 0.095, 0.03, -0.2)
		e.extra_cull_margin = 4.0
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_head.add_child(e)
		_eyes.append(e)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.12, 0.05)
	_glow.light_energy = 0.09
	_glow.omni_range = 2.2
	_glow.position = Vector3(0, 0.0, -0.45)
	# shadowed, so the glow never leaks through a wall it is standing behind
	_glow.shadow_enabled = true
	_head.add_child(_glow)
	# wings
	_wing_l = MeshInstance3D.new()
	_wing_l.mesh = _wing_mesh_l
	_wing_l.material_override = _membrane
	add_child(_wing_l)
	_wing_r = MeshInstance3D.new()
	_wing_r.mesh = _wing_mesh_r
	_wing_r.material_override = _membrane
	add_child(_wing_r)
	_rebuild_wings(0.0, 0.0)


## One wing as a fan of membrane panels. `o` = how far open, `f` = flap angle (radians).
func _wing(im: ImmediateMesh, s: float, o: float, f: float) -> void:
	var sh := Vector3(s * 0.3, 1.98, 0.08)
	# folded: the wrist stands above the head and the wing hangs like a closed umbrella
	var wrist := Vector3(s * 0.46, 2.58, 0.22).lerp(Vector3(s * 1.2, 2.5, 0.06), o)
	var tip := Vector3(s * 0.4, 0.42, 0.3).lerp(Vector3(s * 1.65, 1.62, 0.16), o)
	var mid := Vector3(s * 0.52, 1.1, 0.36).lerp(Vector3(s * 1.08, 1.02, 0.22), o)
	var low := Vector3(s * 0.3, 0.62, 0.3).lerp(Vector3(s * 0.55, 0.86, 0.2), o)
	var hip := Vector3(s * 0.17, 1.12, 0.2)
	var pts: Array = [wrist, tip, mid, low, hip]
	if absf(f) > 0.001:
		var ax := Vector3(0, 0, -s)
		for i in pts.size():
			var rel: Vector3 = (pts[i] as Vector3) - sh
			var amt := clampf(absf(rel.x) / 1.4, 0.0, 1.0)
			pts[i] = sh + rel.rotated(ax, f * (0.35 + 0.65 * amt))
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# scalloped trailing edge: each panel sags toward the shoulder between two fingers
	var edge: Array = [pts[0]]
	for i in range(0, pts.size() - 1):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var sag := ((a + b) * 0.5).lerp(sh, 0.16)
		edge.append(sag)
		edge.append(b)
	for i in range(0, edge.size() - 1):
		var a2: Vector3 = edge[i]
		var b2: Vector3 = edge[i + 1]
		var nrm := (a2 - sh).cross(b2 - sh).normalized()
		if nrm.z > 0.0:
			nrm = -nrm
		im.surface_set_normal(nrm)
		im.surface_add_vertex(sh)
		im.surface_set_normal(nrm)
		im.surface_add_vertex(a2)
		im.surface_set_normal(nrm)
		im.surface_add_vertex(b2)
	im.surface_end()


func _rebuild_wings(o: float, f: float) -> void:
	_wing(_wing_mesh_l, -1.0, o, f)
	_wing(_wing_mesh_r, 1.0, o, f)


func set_open(amount: float, instant := false) -> void:
	open_target = clampf(amount, 0.0, 1.0)
	if instant:
		open = open_target
		_last_open = -1.0


func set_gait(amount: float) -> void:
	gait = clampf(amount, 0.0, 1.0)


func set_shine(amount: float) -> void:
	shine = maxf(amount, 0.0)


## Turn the head (only the head) toward a world point; pass null-like Vector3.INF to relax.
func look_toward(world_point: Vector3) -> void:
	if world_point == Vector3.INF:
		_head_yaw_target = 0.0
		return
	var local := to_local(world_point)
	_head_yaw_target = clampf(atan2(-local.x, -local.z), -1.1, 1.1)


func eye_position() -> Vector3:
	return global_transform * Vector3(0, EYE_Y, -0.3)


func _process(delta: float) -> void:
	_t += delta
	open = move_toward(open, open_target, delta * 1.6)
	var f := 0.0
	if flap > 0.01:
		f = sin(_t * 5.2) * 0.75 * flap
	elif open < 0.05:
		# a folded wing is never quite still
		f = sin(_t * 0.9) * 0.012 + sin(_t * 7.3) * 0.004
	if absf(open - _last_open) > 0.002 or absf(f) > 0.002:
		_rebuild_wings(open, f)
		_last_open = open
	# breathing and gait
	var breathe := sin(_t * 1.3) * 0.012
	_torso.position.y = breathe + absf(sin(_t * 3.6)) * 0.035 * gait
	_torso.rotation.z = sin(_t * 3.6) * 0.035 * gait
	for i in _legs.size():
		(_legs[i] as Node3D).rotation.x = sin(_t * 3.6 + PI * float(i)) * 0.42 * gait
	_head_yaw = lerp_angle(_head_yaw, _head_yaw_target, clampf(delta * 2.2, 0.0, 1.0))
	_head.rotation.y = _head_yaw
	_head.rotation.z = sin(_t * 0.37) * 0.06
	# eyes: brightest when they face the camera
	var cam := get_viewport().get_camera_3d()
	var facing := 1.0
	if cam != null:
		var to_cam := (cam.global_position - _head.global_position).normalized()
		var fwd := -_head.global_basis.z.normalized()
		facing = smoothstep(0.05, 0.6, fwd.dot(to_cam))
	var blink := 1.0 if fmod(_t, 7.3) > 0.12 else 0.0
	_eye_mat.set_shader_parameter("shine", shine * facing * blink)
	_glow.light_energy = 0.09 * shine * blink
