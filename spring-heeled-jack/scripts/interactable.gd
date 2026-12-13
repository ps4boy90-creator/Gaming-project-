class_name Interactable
extends Area3D
## Anything Vale can look at and use. There are no markers: the only cue is a
## word at the foot of the screen while he is looking straight at the thing.

signal interacted(player: Node3D)

## Key into "labels" in story.json.
@export var label_id := ""
@export var enabled := true
## How close Vale has to stand.
@export var reach := 2.2


static func make(label: String, size: Vector3, at: Vector3 = Vector3.ZERO) -> Interactable:
	var i := Interactable.new()
	i.label_id = label
	i.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	i.add_child(shape)
	return i


func _init() -> void:
	collision_layer = Game.LAYER_INTERACT
	collision_mask = 0
	monitoring = false
	monitorable = true


func label() -> String:
	return Story.label(label_id) if label_id != "" else ""


func interact(player: Node3D) -> void:
	if enabled:
		interacted.emit(player)
