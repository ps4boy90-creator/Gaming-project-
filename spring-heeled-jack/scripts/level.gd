class_name Level
extends Node3D
## Base for every place. A level builds itself from the Kit in build(), sets
## its fog (which is also its draw distance) and names where Vale starts.

## Fog end in metres: about 6 on the common, 15 on a road, off indoors.
var fog_distance := 15.0
var fog_begin := 1.5
var fog_color := Assets.FOG
var ambient_color := Color(0.30, 0.33, 0.42)
var ambient_energy := 0.16
var indoors := false
## Where Vale starts, facing -Z of this transform.
var spawn := Transform3D.IDENTITY
## Key into "cards" in story.json, shown before the level fades in.
var card_id := ""

## True where the only light to read by is Vale's own: with the lantern
## snuffed, the notebook cannot be read.
var needs_light := true
## False while something is happening that the notebook must not interrupt.
var notebook_ok := true

var env: Environment
var main: Node = null


func _ready() -> void:
	build()
	_make_environment()


## Override: assemble the place from Kit pieces.
func build() -> void:
	pass


## Override: called once Vale is standing in the level and the picture is up.
func begin(_player: Player) -> void:
	pass


func _make_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = fog_color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient_color
	env.ambient_light_energy = ambient_energy
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = not indoors
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = fog_color
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.0
	env.fog_density = 1.0
	env.fog_depth_begin = fog_begin
	env.fog_depth_end = fog_distance
	env.fog_depth_curve = 0.8
	env.fog_sky_affect = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


## Change the fog over time: the common closes in, a door lets it into a hall.
func set_fog(distance: float, seconds := 0.0) -> void:
	fog_distance = distance
	if seconds <= 0.0:
		env.fog_depth_end = distance
	else:
		create_tween().tween_property(env, "fog_depth_end", distance, seconds)
	if Game.player != null:
		Game.player.camera.far = distance + 3.0


## Add a kit piece at a spot. A piece that carries its own offset (a box
## built with its centre lifted off the ground) keeps it.
func place(node: Node3D, at: Vector3, yaw_degrees := 0.0) -> Node3D:
	node.position += at
	node.rotation.y = deg_to_rad(yaw_degrees)
	add_child(node)
	return node


func marker(at: Vector3, facing_degrees := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(facing_degrees)), at)


## Make a case-file find: it goes in the notebook, and Vale writes his line.
func find(id: String) -> void:
	if not Game.make_find(id):
		return
	Assets.play("pencil", -6.0)
	await main.say_lines(Story.at("finds.%s.note" % id, []))
	main.hint("notebook")


## Something to look at and use. `label` is a key into "labels" in story.json.
func touch(label: String, size: Vector3, at: Vector3, reach := 2.2) -> Interactable:
	var i := Interactable.make(label, size, at)
	i.reach = reach
	add_child(i)
	return i


## A box that notices Vale walking into it.
func zone(size: Vector3, at: Vector3) -> Area3D:
	var a := Area3D.new()
	a.collision_layer = 0
	a.collision_mask = Game.LAYER_PLAYER
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	a.add_child(cs)
	a.position = at
	add_child(a)
	return a


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout
