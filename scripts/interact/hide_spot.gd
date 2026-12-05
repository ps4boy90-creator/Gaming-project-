class_name HideSpot
extends StaticBody3D
## A place to hide (closet, under a bed, behind bales). All offsets are local to this node.
## Local +Z is the way out. The camera sits at `cam_local` and by default looks along
## local +Z (towards the way out); `cam_yaw_deg` turns it from there. It can turn/peek a little.

signal entered(player: Node)
signal left(player: Node)

var spot_id := ""
var label := "Hide"
var cam_local := Vector3(0, 1.2, 0)
var cam_yaw_deg := 0.0
var yaw_range_deg := 50.0
var pitch_range_deg := 25.0
## Sideways camera travel (metres, local X of the view) when peeking with A/D.
var peek_dist := 0.35
var exit_local := Vector3(0, 0, 1.0)
var occupied := false
var enabled := true
## Optional door that closes behind the player (closets).
var door: Door


static func make(parent: Node3D, pos: Vector3, yaw_deg: float, trigger_size: Vector3,
		id: String, label_text := "Hide") -> HideSpot:
	var h := HideSpot.new()
	h.name = "Hide_" + id
	h.spot_id = id
	h.label = label_text
	h.position = pos
	h.rotation.y = deg_to_rad(yaw_deg)
	h.collision_layer = 4
	h.collision_mask = 0
	Build.add_box_shape(h, Vector3(0, trigger_size.y * 0.5, 0), trigger_size)
	h.add_to_group("hide_spots")
	parent.add_child(h)
	return h


func get_prompt() -> String:
	if not enabled or occupied:
		return ""
	return label


func interact(player: Node) -> void:
	if not enabled or occupied:
		return
	if player.has_method("enter_hide"):
		player.call("enter_hide", self)


func cam_global() -> Vector3:
	return to_global(cam_local)


func exit_global() -> Vector3:
	return to_global(exit_local)


func cam_yaw_global() -> float:
	return global_rotation.y + deg_to_rad(cam_yaw_deg) + PI
