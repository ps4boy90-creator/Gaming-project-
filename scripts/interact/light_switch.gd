class_name LightSwitch
extends StaticBody3D
## Wall switch controlling one or more ElectricLights.

signal flipped(on: bool)

var targets: Array = []
var label := "Light switch"
var _nub: MeshInstance3D


static func make(parent: Node3D, pos: Vector3, yaw_deg: float, lights: Array) -> LightSwitch:
	var s := LightSwitch.new()
	s.name = "Switch_" + str(parent.get_child_count())
	s.position = pos
	s.rotation.y = deg_to_rad(yaw_deg)
	s.targets = lights
	s.collision_layer = 4
	s.collision_mask = 0
	Build.loose_box(s, Vector3(0, 0, 0.005), Vector3(0.075, 0.12, 0.01), Build.flat(Color(0.82, 0.8, 0.72), 0.6))
	s._nub = Build.loose_box(s, Vector3(0, 0, 0.014), Vector3(0.016, 0.03, 0.014), Build.flat(Color(0.9, 0.88, 0.8), 0.5))
	Build.add_box_shape(s, Vector3(0, 0, 0.02), Vector3(0.16, 0.2, 0.08))
	parent.add_child(s)
	s._sync()
	return s


func is_on() -> bool:
	return targets.size() > 0 and is_instance_valid(targets[0]) and bool(targets[0].switched_on)


func get_prompt() -> String:
	return label


func interact(_player: Node) -> void:
	var on := not is_on()
	for t in targets:
		if is_instance_valid(t):
			t.set_on(on)
	_sync()
	Sfx.play_at("switch_click", global_position, -8.0, 8.0)
	NoiseSys.emit_kind(global_position, "switch")
	flipped.emit(on)


func _sync() -> void:
	if _nub != null:
		_nub.rotation_degrees.x = -18.0 if is_on() else 18.0
