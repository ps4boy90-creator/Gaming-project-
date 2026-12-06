class_name Pickup
extends StaticBody3D
## Something that can be taken. Visual meshes are added as children by the builder.

signal picked(player: Node)

var item := ""
var count := 1
var prompt := "Take"
var sfx := "pickup_generic"
## A disabled one has no collision at all, so it never blocks the interact ray.
var enabled := true:
	set(v):
		enabled = v
		collision_layer = 4 if v else 0
var consume := true


static func make(parent: Node3D, pos: Vector3, item_id: String, prompt_text: String,
		size := Vector3(0.22, 0.18, 0.22)) -> Pickup:
	var p := Pickup.new()
	p.name = "Pickup_" + item_id
	p.item = item_id
	p.prompt = prompt_text
	p.position = pos
	p.collision_layer = 4
	p.collision_mask = 0
	Build.add_box_shape(p, Vector3.ZERO, size)
	parent.add_child(p)
	return p


func get_prompt() -> String:
	return prompt if enabled else ""


func interact(player: Node) -> void:
	if not enabled:
		return
	enabled = false
	if item != "":
		Game.add_item(item, count)
	Sfx.play_at(sfx, global_position, -6.0, 8.0)
	NoiseSys.emit_kind(global_position, "pickup")
	picked.emit(player)
	if consume:
		queue_free()
