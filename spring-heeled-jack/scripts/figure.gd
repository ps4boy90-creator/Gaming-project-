class_name Figure
extends Node3D
## A low-poly person built from primitives: stiff, upright and a little wrong,
## the way people look in early 3D. The face is a tiny painted texture wrapped
## round the head. A figure only breathes, blinks and turns its head to watch.
##
## Nobody in this game speaks aloud. A figure never animates a mouth.
##
## Faces -Z. Every look is a row in CAST, so a character can be re-dressed
## without touching a level.

const CAST := {
	"hobb": {
		"height": 1.72, "build": 1.2,
		"coat": "coat_police", "coat_long": true, "legs": "cloth_blue",
		"hat": "top", "hat_tex": "leather",
		"face": {"skin": Color(0.62, 0.46, 0.38), "hair": Color(0.42, 0.40, 0.38), "age": 0.75, "whiskers": true, "moustache": true, "hair_low": 0.30},
	},
	"constable": {
		"height": 1.76, "build": 1.0,
		"coat": "coat_police", "coat_long": true, "legs": "cloth_blue",
		"hat": "top", "hat_tex": "leather",
		"face": {"skin": Color(0.68, 0.53, 0.44), "hair": Color(0.30, 0.18, 0.10), "age": 0.1},
	},
	"gentleman": {
		"height": 1.78, "build": 1.0,
		"coat": "coat_dark", "coat_long": true, "legs": "cloth_grey",
		"hat": "top", "hat_tex": "cloth_black",
		"face": {"skin": Color(0.68, 0.55, 0.47), "hair": Color(0.12, 0.10, 0.08), "age": 0.5, "whiskers": true},
	},
	"labourer": {
		"height": 1.70, "build": 1.1,
		"coat": "cloth_brown", "coat_long": false, "legs": "cloth_brown",
		"hat": "cap", "hat_tex": "cloth_grey",
		"face": {"skin": Color(0.60, 0.46, 0.38), "hair": Color(0.14, 0.10, 0.08), "age": 0.5, "beard": true},
	},
	"maid": {
		"height": 1.55, "build": 0.86,
		"coat": "cloth_grey", "skirt": "cloth_grey", "apron": true,
		"hat": "mob", "hat_tex": "linen",
		"face": {"skin": Color(0.70, 0.56, 0.48), "hair": Color(0.22, 0.13, 0.08), "age": 0.0, "hair_low": 0.26},
	},
	"woman": {
		"height": 1.60, "build": 1.1,
		"coat": "cloth_brown", "skirt": "cloth_brown", "apron": true, "shawl": "cloth_red",
		"hat": "mob", "hat_tex": "linen",
		"face": {"skin": Color(0.66, 0.50, 0.42), "hair": Color(0.40, 0.38, 0.36), "age": 0.8, "hair_low": 0.26},
	},
	"maud": {
		"height": 1.52, "build": 0.82,
		"coat": "cloth_grey", "skirt": "cloth_grey", "apron": true, "sleeve_rolled": true,
		"hat": "mob", "hat_tex": "linen",
		"face": {"skin": Color(0.72, 0.58, 0.50), "hair": Color(0.24, 0.14, 0.08), "age": 0.0, "hair_low": 0.26},
	},
	"dobbs": {
		"height": 1.58, "build": 1.22,
		"coat": "cloth_brown", "skirt": "cloth_brown", "apron": true, "shawl": "cloth_red",
		"hat": "mob", "hat_tex": "linen",
		"face": {"skin": Color(0.68, 0.50, 0.42), "hair": Color(0.44, 0.42, 0.40), "age": 0.85, "hair_low": 0.26},
	},
	"cabman": {
		"height": 1.70, "build": 1.15,
		"coat": "cloth_brown", "coat_long": true, "legs": "cloth_brown", "shawl": "cloth_grey",
		"hat": "top", "hat_tex": "cloth_brown",
		"face": {"skin": Color(0.60, 0.44, 0.36), "hair": Color(0.30, 0.26, 0.22), "age": 0.6, "beard": true},
	},
	"boy": {
		"height": 1.32, "build": 0.8,
		"coat": "cloth_brown", "coat_long": false, "legs": "cloth_grey",
		"hat": "cap", "hat_tex": "cloth_brown", "barefoot": true,
		"face": {"skin": Color(0.62, 0.50, 0.42), "hair": Color(0.16, 0.11, 0.08), "age": 0.0, "soot": 0.3},
	},
}

## Row of CAST to use.
var cast_id := "gentleman"
## Extra keys laid over the CAST row.
var overrides: Dictionary = {}
## Turn the head to watch Vale. Off for people with their back to him.
var watches := true
var watch_range := 9.0
var solid := true
## "stand" or "sit". A seated figure sits on something `seat` metres high.
var pose := "stand"
var seat := 0.46

var head: Node3D
var body: Node3D

var _look: Dictionary
var _head_mat: ShaderMaterial
var _face_open: Texture2D
var _face_shut: Texture2D
var _blink := 2.0
var _t := 0.0
var _torso: Node3D


static func make(id: String, extra: Dictionary = {}) -> Figure:
	var f := Figure.new()
	f.cast_id = id
	f.overrides = extra
	return f


## A figure sitting on something `seat_height` metres off its own origin.
static func seated(id: String, seat_height := 0.46, extra: Dictionary = {}) -> Figure:
	var f := make(id, extra)
	f.pose = "sit"
	f.seat = seat_height
	return f


func _ready() -> void:
	_look = CAST.get(cast_id, CAST["gentleman"]).duplicate(true)
	for k in overrides:
		_look[k] = overrides[k]
	_t = randf() * 10.0
	_blink = randf_range(1.0, 5.0)
	_build()


func _mat(tex: String, tint := Color.WHITE) -> ShaderMaterial:
	return Assets.mat(tex, 1.0, tint, false, true)


func _cyl(parent: Node3D, top: float, bottom: float, h: float, at: Vector3, material: Material, sides := 6, squash := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = sides
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = material
	mi.position = at
	mi.scale = Vector3(1.0, 1.0, squash)
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = material
	mi.position = at
	parent.add_child(mi)
	return mi


func _build() -> void:
	var height: float = _look.get("height", 1.75)
	var build: float = _look.get("build", 1.0)
	body = Node3D.new()
	body.scale = Vector3.ONE * (height / 1.75)
	add_child(body)

	var coat := _mat(str(_look.get("coat", "coat_dark")))
	var skin_col: Color = _look["face"].get("skin", Color(0.66, 0.52, 0.42))
	var skin := _mat("skin", skin_col / Color(0.66, 0.52, 0.42))
	var has_skirt: bool = _look.has("skirt")
	var w := build

	var sit := pose == "sit"
	if has_skirt:
		var skirt := _mat(str(_look["skirt"]))
		if sit:
			# The lap: the skirt runs forward over the knees, then falls.
			_box(body, Vector3(0.40 * w, 0.20, 0.50), Vector3(0, seat - 0.02, -0.20), skirt)
			_cyl(body, 0.24 * w, 0.30 * w, seat, Vector3(0, seat * 0.5, -0.36), skirt, 8, 0.7)
			if _look.get("apron", false):
				_box(body, Vector3(0.26 * w, 0.02, 0.40), Vector3(0, seat + 0.085, -0.22), _mat("linen"))
		else:
			_cyl(body, 0.17 * w, 0.36 * w, 0.98, Vector3(0, 0.50, 0), skirt, 8, 0.85)
			if _look.get("apron", false):
				_box(body, Vector3(0.26 * w, 0.72, 0.02), Vector3(0, 0.56, -0.24 * w), _mat("linen"))
	else:
		var legs := _mat(str(_look.get("legs", "cloth_black")))
		for side in [-1.0, 1.0]:
			if sit:
				var thigh := _cyl(body, 0.085 * w, 0.075 * w, 0.44, Vector3(side * 0.10 * w, seat + 0.05, -0.20), legs, 6)
				thigh.rotation.x = PI * 0.5
				_cyl(body, 0.07 * w, 0.065 * w, seat, Vector3(side * 0.10 * w, seat * 0.5 + 0.03, -0.42), legs, 6)
				_box(body, Vector3(0.11, 0.08, 0.27), Vector3(side * 0.10 * w, 0.04, -0.47), _mat("leather"))
				continue
			_cyl(body, 0.085 * w, 0.065 * w, 0.86, Vector3(side * 0.10 * w, 0.49, 0), legs, 6)
			if _look.get("barefoot", false):
				_box(body, Vector3(0.09, 0.05, 0.22), Vector3(side * 0.10 * w, 0.03, -0.04), skin)
			else:
				_box(body, Vector3(0.11, 0.08, 0.27), Vector3(side * 0.10 * w, 0.04, -0.04), _mat("leather"))
		if _look.get("coat_long", false):
			if sit:
				_box(body, Vector3(0.44 * w, 0.14, 0.40), Vector3(0, seat + 0.07, -0.14), coat)
			else:
				_cyl(body, 0.19 * w, 0.25 * w, 0.48, Vector3(0, 0.76, 0), coat, 8, 0.72)

	# Torso: a tapered tube, wider at the shoulder, flattened front to back.
	_torso = Node3D.new()
	_torso.position = Vector3(0, seat + 0.03 if sit else 0.95, 0)
	body.add_child(_torso)
	_cyl(_torso, 0.215 * w, 0.175 * w, 0.56, Vector3(0, 0.28, 0), coat, 8, 0.66)
	# Shoulders.
	_cyl(_torso, 0.10 * w, 0.215 * w, 0.06, Vector3(0, 0.59, 0), coat, 8, 0.66)
	if _look.has("shawl"):
		_cyl(_torso, 0.12 * w, 0.26 * w, 0.26, Vector3(0, 0.50, 0), _mat(str(_look["shawl"])), 8, 0.72)

	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.255 * w, 0.56, 0)
		arm.rotation.z = side * 0.07
		if sit:
			# Hands in the lap.
			arm.rotation.x = 0.62
			arm.rotation.z = side * -0.10
		_torso.add_child(arm)
		_cyl(arm, 0.062 * w, 0.048 * w, 0.60, Vector3(0, -0.30, 0), coat, 6)
		_box(arm, Vector3(0.06, 0.09, 0.075), Vector3(0, -0.645, 0), skin)
		if side < 0.0 and _look.get("sleeve_rolled", false):
			# One sleeve rolled above a bound forearm.
			_cyl(arm, 0.050 * w, 0.046 * w, 0.26, Vector3(0, -0.47, 0), skin, 6)
			_cyl(arm, 0.056 * w, 0.054 * w, 0.12, Vector3(0, -0.44, 0), _mat("linen"), 6)
			_cyl(arm, 0.070 * w, 0.068 * w, 0.05, Vector3(0, -0.33, 0), _mat("linen"), 6)

	_cyl(_torso, 0.05, 0.058, 0.10, Vector3(0, 0.65, 0), skin, 6)

	# Head: a low sphere with the face painted on.
	head = Node3D.new()
	head.position = Vector3(0, 0.665, 0)
	_torso.add_child(head)
	var hm := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.112
	sm.height = 0.265
	sm.radial_segments = 8
	sm.rings = 5
	hm.mesh = sm
	hm.position = Vector3(0, 0.125, 0)
	hm.scale = Vector3(0.92, 1.0, 1.0)
	_face_open = Assets.face(cast_id + str(overrides.get("face_key", "")), _look["face"], false)
	_face_shut = Assets.face(cast_id + str(overrides.get("face_key", "")), _look["face"], true)
	_head_mat = ShaderMaterial.new()
	_head_mat.shader = Assets.SURFACE_SHADER
	_head_mat.set_shader_parameter("albedo_tex", _face_open)
	_head_mat.set_shader_parameter("triplanar", false)
	_head_mat.set_shader_parameter("uv_scale", 1.0)
	_head_mat.set_shader_parameter("wobble_scale", 0.6)
	hm.material_override = _head_mat
	head.add_child(hm)
	# Nose: one small wedge so the face is not flat in profile.
	_box(head, Vector3(0.024, 0.045, 0.03), Vector3(0, 0.105, -0.112), skin)
	_build_hat()

	if solid:
		var sb := StaticBody3D.new()
		sb.collision_layer = Game.LAYER_WORLD
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.28 * build
		var tall := height if not sit else height * 0.5 + seat
		cap.height = tall
		cs.shape = cap
		cs.position.y = tall * 0.5
		sb.add_child(cs)
		add_child(sb)


func _build_hat() -> void:
	var hat := str(_look.get("hat", "none"))
	var m := _mat(str(_look.get("hat_tex", "cloth_black")))
	match hat:
		"top":
			_cyl(head, 0.098, 0.092, 0.17, Vector3(0, 0.285, 0), m, 8)
			_cyl(head, 0.15, 0.15, 0.014, Vector3(0, 0.198, 0), m, 8)
		"cap":
			_cyl(head, 0.10, 0.108, 0.05, Vector3(0, 0.215, 0.005), m, 8)
			_box(head, Vector3(0.12, 0.012, 0.07), Vector3(0, 0.195, -0.11), m)
		"mob":
			_cyl(head, 0.085, 0.118, 0.09, Vector3(0, 0.205, 0.02), m, 8)
			_cyl(head, 0.125, 0.125, 0.02, Vector3(0, 0.165, 0.02), m, 8)
		"bonnet":
			_cyl(head, 0.115, 0.125, 0.13, Vector3(0, 0.16, 0.03), m, 8)


func _process(delta: float) -> void:
	_t += delta
	# Breathing: the chest rises a hair, the weight shifts.
	_torso.scale.y = 1.0 + sin(_t * 1.4) * 0.006
	_torso.rotation.z = sin(_t * 0.37) * 0.008

	_blink -= delta
	if _blink <= 0.0:
		var shut: bool = _head_mat.get_shader_parameter("albedo_tex") == _face_shut
		_head_mat.set_shader_parameter("albedo_tex", _face_open if shut else _face_shut)
		_blink = randf_range(2.0, 6.0) if shut else 0.12

	var yaw := 0.0
	var tilt := 0.0
	if watches and Game.player != null:
		var p: Player = Game.player
		var eye := p.camera.global_position
		var local: Vector3 = _torso.to_local(eye) - head.position
		var dist := Vector2(local.x, local.z).length()
		if dist < watch_range / body.scale.x:
			var a := atan2(-local.x, -local.z)
			if absf(a) < 1.9:
				yaw = clampf(a, -1.15, 1.15)
				tilt = clampf(atan2(local.y - 0.115, dist), -0.35, 0.35)
	head.rotation.y = lerp_angle(head.rotation.y, yaw, clampf(delta * 2.2, 0.0, 1.0))
	head.rotation.x = lerpf(head.rotation.x, tilt, clampf(delta * 2.2, 0.0, 1.0))
