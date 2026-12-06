class_name Animal
extends Node3D
## Livestock: hens and cattle. They stand, peck or shuffle about a home point; when
## `uneasy` they bunch up, stop eating and all face the same way. Purely set dressing —
## the sound of them comes from Ambience.

const MODELS := "res://assets/models/"

var kind := "cow"
var home := Vector3.ZERO
var roam := 0.0
var uneasy := false
var stare := Vector3.INF      # what the uneasy ones face
var ap: AnimationPlayer
var rng := RandomNumberGenerator.new()
var _to := Vector3.INF
var _wait := 0.0
var _yaw := 0.0
var _clip := ""


static func make(parent: Node3D, animal: String, pos: Vector3, yaw_deg := 0.0, roam_m := 0.0, seed_v := 1) -> Animal:
	var a := Animal.new()
	a.kind = animal
	a.name = animal.capitalize()
	a.home = pos
	a.roam = roam_m
	a.rng.seed = 9001 + seed_v * 77
	a._yaw = deg_to_rad(yaw_deg)
	parent.add_child(a)
	a.global_position = pos
	a.rotation.y = a._yaw
	return a


func _ready() -> void:
	var path := MODELS + kind + ".glb"
	if not ResourceLoader.exists(path):
		return
	var model: Node3D = (load(path) as PackedScene).instantiate()
	add_child(model)
	Farm._weather(model, Color(0.6, 0.57, 0.54))
	ap = model.get_node_or_null("AnimationPlayer")
	if ap != null:
		for n in ["Idle", "Idle2", "Walk", "WalkSlow", "Eat"]:
			if ap.has_animation(n):
				ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_wait = rng.randf_range(0.5, 5.0)
	_play("Idle")
	if ap != null:
		ap.seek(rng.randf_range(0.0, 1.0), true)


func _exit_tree() -> void:
	Build.drop_overrides(self)


func set_present(on: bool) -> void:
	visible = on
	set_physics_process(on)


## Stand at `pos` facing `look_at_point`, uneasy.
func huddle(pos: Vector3, look: Vector3) -> void:
	uneasy = true
	stare = look
	home = pos
	_to = Vector3.INF
	global_position = pos
	var d := look - pos
	_yaw = atan2(d.x, d.z) + rng.randf_range(-0.15, 0.15)
	rotation.y = _yaw
	_play("Idle")


func _play(clip: String) -> void:
	if ap == null or _clip == clip or not ap.has_animation(clip):
		return
	_clip = clip
	ap.play(clip, 0.3)


func _physics_process(delta: float) -> void:
	if uneasy or roam <= 0.0:
		return
	if _to == Vector3.INF:
		_wait -= delta
		if _wait > 0.0:
			return
		if rng.randf() < 0.45 and kind == "chicken":
			_play("Eat" if rng.randf() < 0.6 else "Idle2")
			_wait = rng.randf_range(2.0, 5.0)
			return
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.3, roam)
		_to = home + Vector3(cos(a) * r, 0, sin(a) * r)
		_play("WalkSlow" if kind == "cow" else "Walk")
		return
	var d := _to - global_position
	d.y = 0.0
	var v := 0.35 if kind == "chicken" else 0.5
	if d.length() < v * delta + 0.02:
		_to = Vector3.INF
		_wait = rng.randf_range(2.0, 7.0)
		_play("Idle")
		return
	global_position += d.normalized() * v * delta
	_yaw = lerp_angle(_yaw, atan2(d.x, d.z), 1.0 - exp(-delta * 4.0))
	rotation.y = _yaw
