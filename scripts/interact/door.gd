class_name Door
extends AnimatableBody3D
## Hinged door. The node origin is the hinge; the leaf extends along local +X.
## Motion is damped and driven in physics; it opens away from whoever uses it.

signal toggled(open: bool)
signal tried_locked

var door_id := ""
var is_open := false
var locked := false
var key_item := ""
var locked_prompt := "Locked"
var open_angle_deg := 96.0
var width := 0.9
var height := 2.03
var sfx_open := "door_open"
var sfx_close := "door_close"
var quiet := false
var label := "door"
## If set, the door only swings this way (+1 / -1); 0 = away from the user.
var fixed_swing := 0
var _angle := 0.0
var _target := 0.0
var _base_yaw := 0.0
var _vel := 0.0


static func make(parent: Node3D, hinge: Vector3, w: float, h: float, yaw_deg: float,
		material: Material, id := "", thickness := 0.045) -> Door:
	var d := Door.new()
	d.door_id = id
	d.name = "Door_" + (id if id != "" else str(parent.get_child_count()))
	d.width = w
	d.height = h
	d.position = hinge
	d._base_yaw = deg_to_rad(yaw_deg)
	d.rotation.y = d._base_yaw
	d.collision_layer = 1 | 4
	d.collision_mask = 0
	d.sync_to_physics = false
	d.set_meta("surface", "wood")
	Build.loose_box(d, Vector3(w * 0.5, h * 0.5, 0), Vector3(w, h, thickness), material)
	# rails for a panelled look
	var trim := material
	for y in [0.12, h * 0.48, h - 0.12]:
		Build.loose_box(d, Vector3(w * 0.5, y, 0), Vector3(w - 0.12, 0.1, thickness + 0.012), trim)
	var knob := Build.flat(Color(0.55, 0.47, 0.3), 0.35, 0.8)
	for z in [-0.05, 0.05]:
		var k := MeshInstance3D.new()
		k.mesh = Build.sphere_mesh(0.032, 8)
		k.material_override = knob
		k.position = Vector3(w - 0.07, 1.0, z)
		d.add_child(k)
	Build.add_box_shape(d, Vector3(w * 0.5, h * 0.5, 0), Vector3(w, h, thickness + 0.02))
	parent.add_child(d)
	return d


## A door with collision but no leaf mesh: the caller adds its own visuals as children
## (stall gates, the stock gate, barn doors). Local +X runs along the leaf from the hinge.
static func make_bare(parent: Node3D, hinge: Vector3, w: float, h: float, yaw_deg: float,
		id := "", thickness := 0.06, surface := "wood") -> Door:
	var d := Door.new()
	d.door_id = id
	d.name = "Door_" + (id if id != "" else str(parent.get_child_count()))
	d.width = w
	d.height = h
	d.position = hinge
	d._base_yaw = deg_to_rad(yaw_deg)
	d.rotation.y = d._base_yaw
	d.collision_layer = 1 | 4
	d.collision_mask = 0
	d.sync_to_physics = false
	d.set_meta("surface", surface)
	Build.add_box_shape(d, Vector3(w * 0.5, h * 0.5, 0), Vector3(w, h, thickness))
	parent.add_child(d)
	return d


func get_prompt() -> String:
	if locked:
		if key_item != "" and Game.has_item(key_item):
			return "Unlock " + label
		return locked_prompt
	return ("Close " if is_open else "Open ") + label


func interact(player: Node) -> void:
	if locked:
		if key_item != "" and Game.has_item(key_item):
			locked = false
			Sfx.play_at("padlock_open", global_position + Vector3(0, 1, 0), -4.0, 12.0)
		else:
			Sfx.play_at("door_locked", global_position + Vector3(0, 1, 0), -4.0, 12.0)
			NoiseSys.emit_kind(global_position, "door", 0.5)
			tried_locked.emit()
			return
	var from := Vector3.ZERO
	var soft := false
	if player is Node3D:
		from = (player as Node3D).global_position
		soft = bool(player.get("crouching")) if player.get("crouching") != null else false
	set_open(not is_open, from, soft)


## Open/close. `user_pos` picks the swing direction (away from the user).
func set_open(open: bool, user_pos := Vector3.ZERO, soft := false, silent := false) -> void:
	if open == is_open:
		return
	if not open and _blocked_by_player():
		return
	is_open = open
	if open:
		var dir := float(fixed_swing)
		if fixed_swing == 0:
			# which side of the closed leaf is the user on?
			var local := (user_pos - global_position).rotated(Vector3.UP, -_base_yaw - get_parent_node_3d().global_rotation.y)
			dir = -1.0 if local.z < 0.0 else 1.0
		_target = deg_to_rad(open_angle_deg) * dir
	else:
		_target = 0.0
	if not silent:
		var p := global_position + Vector3(0, 1, 0)
		Sfx.play_at(sfx_open if open else sfx_close, p, (-12.0 if soft or quiet else -5.0), 18.0)
		NoiseSys.emit_kind(p, "door", 0.4 if soft or quiet else 1.0)
	toggled.emit(is_open)


func snap(open: bool, swing := 1.0) -> void:
	is_open = open
	_target = deg_to_rad(open_angle_deg) * swing if open else 0.0
	_angle = _target
	rotation.y = _base_yaw + _angle


func _blocked_by_player() -> bool:
	var p := Game.player
	if p == null:
		return false
	var parent_yaw := get_parent_node_3d().global_rotation.y
	var axis := Vector3(1, 0, 0).rotated(Vector3.UP, _base_yaw + parent_yaw)
	var mid := global_position + axis * width * 0.5
	var d := p.global_position - mid
	d.y = 0.0
	return d.length() < 0.55


## Clearance between the leaf at `angle` and the player's body (negative = overlapping).
func _player_gap(angle: float) -> float:
	var p := Game.player
	if p == null or p.is_hidden():
		return INF
	var rel := p.global_position - global_position
	if rel.y > height or rel.y < -Player.HEIGHT_STAND:
		return INF
	var yaw := get_parent_node_3d().global_rotation.y + _base_yaw + angle
	var dir := Vector3(1, 0, 0).rotated(Vector3.UP, yaw)
	var along := clampf(rel.x * dir.x + rel.z * dir.z, 0.0, width)
	var off := Vector2(rel.x - dir.x * along, rel.z - dir.z * along).length()
	return off - Player.RADIUS - 0.06


func _physics_process(delta: float) -> void:
	if is_equal_approx(_angle, _target):
		return
	# critically-damped spring toward the target angle
	var k := 38.0
	var c := 11.0
	_vel += ((_target - _angle) * k - _vel * c) * delta
	var next := _angle + _vel * delta
	# a door stops against a body: it never shoves the player along or pins them behind it
	var gap_next := _player_gap(next)
	if gap_next < 0.0 and gap_next <= _player_gap(_angle):
		_vel = 0.0
		return
	_angle = next
	if absf(_target - _angle) < 0.003 and absf(_vel) < 0.02:
		_angle = _target
		_vel = 0.0
	rotation.y = _base_yaw + _angle
