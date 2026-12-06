class_name Interactable
extends StaticBody3D
## Generic "use" spot. Connect to `used` or set `on_use`.

signal used(player: Node)

var prompt := "Use"
## A disabled one has no collision at all, so it never blocks the interact ray.
var enabled := true:
	set(v):
		enabled = v
		collision_layer = 4 if v else 0
var one_shot := false
var on_use: Callable
## Optional dynamic prompt: Callable() -> String ("" hides the prompt).
var prompt_fn: Callable


static func make(parent: Node3D, pos: Vector3, size: Vector3, prompt_text: String,
		node_name := "Use") -> Interactable:
	var i := Interactable.new()
	i.name = node_name
	i.prompt = prompt_text
	i.position = pos
	i.collision_layer = 4
	i.collision_mask = 0
	Build.add_box_shape(i, Vector3.ZERO, size)
	parent.add_child(i)
	return i


func get_prompt() -> String:
	if not enabled:
		return ""
	if prompt_fn.is_valid():
		return String(prompt_fn.call())
	return prompt


func interact(player: Node) -> void:
	if not enabled:
		return
	if one_shot:
		enabled = false
	if on_use.is_valid():
		on_use.call(player)
	used.emit(player)
