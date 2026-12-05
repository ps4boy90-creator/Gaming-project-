class_name Drawer
extends AnimatableBody3D
## Sliding drawer. Origin = centre of the closed front face; slides along local +Z.
## Children (pickups) travel with it.

signal toggled(open: bool)

var is_open := false
var travel := 0.32
var _t := 0.0
var _target := 0.0
var _closed_pos := Vector3.ZERO
var size := Vector3(0.5, 0.14, 0.42)


static func make(parent: Node3D, front_center: Vector3, sz: Vector3, yaw_deg: float,
		material: Material) -> Drawer:
	var d := Drawer.new()
	d.name = "Drawer_" + str(parent.get_child_count())
	d.size = sz
	d.position = front_center
	d.rotation.y = deg_to_rad(yaw_deg)
	d._closed_pos = front_center
	d.travel = sz.z * 0.72
	d.collision_layer = 4
	d.collision_mask = 0
	d.sync_to_physics = false
	var w := sz.x
	var h := sz.y
	var dep := sz.z
	Build.loose_box(d, Vector3(0, 0, -0.01), Vector3(w, h, 0.02), material)                    # front
	Build.loose_box(d, Vector3(0, -h * 0.5 + 0.01, -dep * 0.5), Vector3(w - 0.03, 0.012, dep), material)  # bottom
	Build.loose_box(d, Vector3(-w * 0.5 + 0.015, -0.01, -dep * 0.5), Vector3(0.012, h - 0.03, dep), material)
	Build.loose_box(d, Vector3(w * 0.5 - 0.015, -0.01, -dep * 0.5), Vector3(0.012, h - 0.03, dep), material)
	Build.loose_box(d, Vector3(0, -0.01, -dep + 0.006), Vector3(w - 0.03, h - 0.03, 0.012), material)
	var pull := Build.flat(Color(0.5, 0.44, 0.3), 0.4, 0.7)
	Build.loose_box(d, Vector3(0, 0, 0.012), Vector3(0.12, 0.018, 0.02), pull)
	Build.add_box_shape(d, Vector3(0, 0, 0.0), Vector3(w, h, 0.05))
	parent.add_child(d)
	return d


## Local position inside the drawer for an item resting on its bottom.
func inside(x := 0.0, z_frac := 0.5) -> Vector3:
	return Vector3(x, -size.y * 0.5 + 0.03, -size.z * z_frac)


func get_prompt() -> String:
	return "Close drawer" if is_open else "Open drawer"


func interact(_player: Node) -> void:
	set_open(not is_open)


func set_open(open: bool, silent := false) -> void:
	if open == is_open:
		return
	is_open = open
	_target = 1.0 if open else 0.0
	if not silent:
		Sfx.play_at("drawer_open" if open else "drawer_close", global_position, -6.0, 12.0)
		NoiseSys.emit_kind(global_position, "drawer")
	toggled.emit(is_open)


func _physics_process(delta: float) -> void:
	if is_equal_approx(_t, _target):
		return
	_t = move_toward(_t, _target, delta * 3.2)
	var e := _t * _t * (3.0 - 2.0 * _t)
	position = _closed_pos + basis.z * (travel * e)
