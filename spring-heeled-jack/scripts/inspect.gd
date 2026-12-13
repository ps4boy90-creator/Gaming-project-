class_name Inspect
extends Node3D
## Hands-on looking. Two kinds so far:
##
##   rule: the view goes close on a mark and Vale's pocket rule appears. The
##         player slides the rule until it lies against the mark.
##   turn: Vale picks a thing up and the player turns it until the side that
##         matters faces him.
##
## Either ends with done(true) when the thing is read, or done(false) if the
## player puts it away first (the pause or crouch key).

signal done(ok: bool)

const HOLD := 0.45

var mode := ""
var player: Player

var _ending := false
var _held := 0.0
var _ready_to_use := false

# rule
var _rule: Node3D
var _mark := Vector3.ZERO
var _right := Vector3.RIGHT
var _normal := Vector3.BACK
var _offset := Vector2(0.21, -0.17)
var _target := Vector2(0.125, 0.0)

# turn
var _item: Node3D
var _item_home: Node
var _item_at := Transform3D.IDENTITY


## Lay the pocket rule on a mark. `mark` is the centre of the mark in the
## world and `normal` points out of the surface it is on.
static func rule(level: Node, p: Player, mark: Vector3, normal: Vector3) -> Inspect:
	var i := Inspect.new()
	i.mode = "rule"
	i.player = p
	i._mark = mark
	i._normal = normal.normalized()
	level.add_child(i)
	return i


## Pick `item` up and turn it. It is read when its local -Y faces the eye.
static func turn(level: Node, p: Player, item: Node3D) -> Inspect:
	var i := Inspect.new()
	i.mode = "turn"
	i.player = p
	i._item = item
	level.add_child(i)
	return i


func _ready() -> void:
	Game.main.inspect = self
	if mode == "rule":
		_begin_rule()
	else:
		_begin_turn()


func _begin_rule() -> void:
	var look := Basis.looking_at(-_normal, Vector3.UP)
	_right = look.x
	await player.lock_view(Transform3D(look, _mark + _normal * 0.44 + Vector3(0.05, -0.02, 0.0)), 0.7)
	_rule = Node3D.new()
	_rule.basis = look
	add_child(_rule)
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	# One six-inch leg of a folding boxwood rule.
	q.size = Vector2(0.1524, 0.026)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = Assets.SURFACE_SHADER
	m.set_shader_parameter("albedo_tex", Assets.texture("rule"))
	m.set_shader_parameter("triplanar", false)
	m.set_shader_parameter("uv_scale", 1.0)
	m.set_shader_parameter("wobble_scale", 0.0)
	mi.material_override = m
	mi.rotation.z = PI * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rule.add_child(mi)
	_place_rule()
	Assets.play("pickup", -10.0, 1.3)
	_ready_to_use = true


func _place_rule() -> void:
	_rule.global_position = _mark + _right * _offset.x + Vector3.UP * _offset.y + _normal * 0.012


func _begin_turn() -> void:
	# He stands still with it: the hands are busy.
	player.can_move = false
	player.can_look = false
	player.lantern.close_work = true
	_item_home = _item.get_parent()
	_item_at = _item.transform
	_item.reparent(player.camera, true)
	Assets.play("pickup", -6.0)
	var t := create_tween().set_trans(Tween.TRANS_SINE)
	t.tween_property(_item, "position", Vector3(0.0, -0.02, -0.30), 0.45)
	t.parallel().tween_property(_item, "scale", Vector3.ONE * 1.7, 0.45)
	t.parallel().tween_property(_item, "rotation", Vector3(0.30, 0.2, 0.35), 0.45)
	await t.finished
	_ready_to_use = true


func _input(event: InputEvent) -> void:
	if not _ready_to_use or _ending:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_move(Vector2(event.relative.x, -event.relative.y) * 0.0011)
	elif event.is_action_pressed("pause") or event.is_action_pressed("crouch"):
		_finish(false)


func _process(delta: float) -> void:
	if not _ready_to_use or _ending:
		return
	var keys := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	keys += Input.get_vector("look_left", "look_right", "look_down", "look_up")
	if keys.length_squared() > 0.0:
		_move(keys * delta * (0.16 if mode == "rule" else 0.115))
	var on := false
	if mode == "rule":
		on = absf(_offset.x - _target.x) < 0.05 and absf(_offset.y - _target.y) < 0.05
	else:
		on = (_item.basis.orthonormalized() * Vector3.DOWN).dot(Vector3.BACK) > 0.86
	_held = _held + delta if on else 0.0
	if _held >= HOLD:
		if mode == "rule":
			_offset = _target
			_place_rule()
			Assets.play("tik", -12.0, 0.6)
		_finish(true)


func _move(by: Vector2) -> void:
	if mode == "rule":
		_offset = (_offset + by).clamp(Vector2(-0.30, -0.24), Vector2(0.30, 0.24))
		_place_rule()
	else:
		# Turning in the hand: left and right spin it, up and down tip it over.
		_item.basis = Basis(Vector3.UP, by.x * 14.0) * Basis(Vector3.RIGHT, -by.y * 14.0) * _item.basis


func _finish(ok: bool) -> void:
	_ending = true
	if mode == "rule":
		await get_tree().create_timer(0.7 if ok else 0.1).timeout
		_rule.queue_free()
		await player.unlock_view()
	else:
		await get_tree().create_timer(0.9 if ok else 0.1).timeout
		if ok:
			# Into the coat.
			_item.queue_free()
		else:
			_item.reparent(_item_home, false)
			_item.transform = _item_at
		player.can_move = true
		player.can_look = true
		player.lantern.close_work = false
	Game.main.inspect = null
	done.emit(ok)
	queue_free()
