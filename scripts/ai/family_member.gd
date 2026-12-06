class_name FamilyMember
extends Node3D
## One of the Harlans (or Duke). The story only ever talks to this interface — place,
## set_pose, go_to, follow, face, say, leave — so the body can be swapped for a better
## model without touching the story: change BODIES (file + clip names) and nothing else.
##
## They walk the same named graph the Mothman uses, open doors as they come to them and
## never make noise the Mothman can hear: it hunts the player, not them.

signal arrived

## who -> [model file, walk speed m/s, height of the subtitle anchor]
const BODIES := {
	"walt": ["man.glb", 1.5],
	"ruth": ["woman.glb", 1.6],
	"june": ["girl.glb", 1.7],
	"duke": ["dog.glb", 2.4],
}
const MODELS := "res://assets/models/"
## Pose -> [clip, seconds into the clip to hold (-1 = play it looped), hip height in
## metres the body is lowered to (0 = wherever the clip puts it)]
const POSES := {
	"stand": ["Idle", -1.0, 0.0],
	"crouch": ["Crouch", 0.4, 0.0],
	"sit": ["Idle", 0.0, 0.57],
	"floor": ["Idle", 0.0, 0.14],
}
## What the clips do not have (nobody in the pack sits down): bends in degrees about the
## body's left-right axis, applied in this order on top of the held clip frame. A limb
## that hangs down swings forward with a negative angle; the spine leans forward with a
## positive one. Bones a replacement body does not have are skipped.
const BENDS := {
	"sit": [["Spine", 5.0], ["LeftUpLeg", -86.0], ["RightUpLeg", -86.0], ["LeftLeg", 84.0], ["RightLeg", 84.0],
		["LeftArm", -18.0], ["RightArm", -18.0], ["LeftForeArm", -62.0], ["RightForeArm", -62.0]],
	"floor": [["Spine", -12.0], ["LeftUpLeg", -88.0], ["RightUpLeg", -118.0], ["RightLeg", 96.0],
		["LeftArm", 14.0], ["RightArm", -30.0], ["RightForeArm", -50.0]],
}

var who := ""
var graph: Waypoints
var model: Node3D
var ap: AnimationPlayer
var speed := 1.6
var present := true
var pose := "stand"
var limp := false
var _path: Array = []          # [{pos: Vector3, door: String, out: bool}]
var _follow: Node3D = null
var _follow_dist := 2.2
var _replan := 0.0
var _yaw := 0.0
var _want_yaw := 0.0
var _clip := ""
var _door_wait := 0.0
var _step_t := 0.0
var _look: Node3D = null


static func make(parent: Node3D, who_id: String, g: Waypoints) -> FamilyMember:
	var f := FamilyMember.new()
	f.who = who_id
	f.name = who_id.capitalize()
	f.graph = g
	parent.add_child(f)
	return f


func _ready() -> void:
	var b: Array = BODIES.get(who, BODIES["walt"])
	speed = float(b[1])
	var path := MODELS + String(b[0])
	if ResourceLoader.exists(path):
		model = (load(path) as PackedScene).instantiate()
		add_child(model)
		ap = model.get_node_or_null("AnimationPlayer")
		if ap != null:
			for n in ["Idle", "Walk", "Run"]:
				if ap.has_animation(n):
					ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_dress(model)
	_play("Idle")


func _exit_tree() -> void:
	Build.drop_overrides(self)


## Toy-bright skins are pulled down to something a night scene can carry.
func _dress(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for i in mi.get_surface_override_material_count():
			var m := mi.get_active_material(i)
			if m is StandardMaterial3D:
				var c := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				c.albedo_color = c.albedo_color * Color(0.62, 0.6, 0.58)
				c.roughness = 0.9
				c.metallic_specular = 0.2
				mi.set_surface_override_material(i, c)
	for ch in n.get_children():
		_dress(ch)


# ---------------------------------------------------------------- interface

## Put them somewhere, standing still. `at` is a graph node, a named point or a position.
func place(at: Variant, yaw_deg := INF, new_pose := "stand") -> void:
	_path.clear()
	_follow = null
	global_position = _resolve(at)
	if yaw_deg != INF:
		_yaw = deg_to_rad(yaw_deg)
		_want_yaw = _yaw
		rotation.y = _yaw
	set_present(true)
	set_pose(new_pose)
	reset_physics_interpolation()


func set_present(on: bool) -> void:
	present = on
	visible = on
	set_physics_process(on)


## Out of the scene (gone to the barn, upstairs behind a door, lost).
func leave() -> void:
	_path.clear()
	_follow = null
	set_present(false)


func set_pose(new_pose: String) -> void:
	pose = new_pose if POSES.has(new_pose) else "stand"
	if _path.is_empty():
		_apply_pose()


## Walk to a graph node, a named point or a position. `arrived` fires when they get there.
func go_to(at: Variant, new_speed := -1.0) -> void:
	_follow = null
	if new_speed > 0.0:
		speed = new_speed
	if not present:
		set_present(true)
	_plan(_resolve(at))


## Keep within `dist` metres of something that moves (the player, another Harlan).
func follow(target: Node3D, dist := 2.2, new_speed := -1.0) -> void:
	_follow = target
	_follow_dist = dist
	_replan = 0.0
	if new_speed > 0.0:
		speed = new_speed
	if not present:
		set_present(true)


func stop() -> void:
	_follow = null
	_path.clear()
	_apply_pose()


func is_moving() -> bool:
	return not _path.is_empty()


## Turn to face a point (or keep facing a node, e.g. the player, with `watch`).
func face(point: Vector3) -> void:
	var d := point - global_position
	if Vector2(d.x, d.z).length() > 0.05:
		_want_yaw = atan2(d.x, d.z)


func watch(target: Node3D) -> void:
	_look = target


## Speak a line (subtitle + voice file). Not awaited: the story does its own timing.
func say(id: String) -> void:
	Narration.say(id)


# ---------------------------------------------------------------- internals

func _resolve(at: Variant) -> Vector3:
	if at is Vector3:
		return at
	var s := String(at)
	if graph != null and graph.has(s):
		return graph.pos[s]
	if Game.world != null and bool(Game.world.call("has_point", s)):
		return Game.world.call("point", s)
	push_warning("FamilyMember: unknown place '%s'" % s)
	return global_position


func _outdoors(p: Vector3) -> bool:
	return Waypoints.structure_at(p) == "out"


func _direct_ok(target: Vector3) -> bool:
	var d := target - global_position
	if absf(d.y) > 0.6:
		return false
	var flat := Vector2(d.x, d.z).length()
	var out := _outdoors(global_position) and _outdoors(target)
	if flat > (40.0 if out else 6.0):
		return false
	return _clear(target)


func _clear(target: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.5, 0), target + Vector3(0, 0.5, 0), 1)
	return space.intersect_ray(q).is_empty()


func _plan(target: Vector3) -> void:
	# already walking the graph: finish the stretch they are on, then go on from there
	# (replanning from "the nearest node" mid-stair would turn them round forever)
	var first: Dictionary = {}
	if not _path.is_empty() and String(_path[0].get("name", "")) != "":
		first = _path[0]
	_path.clear()
	if graph == null or _direct_ok(target):
		_path.append({"pos": target, "door": "", "out": _outdoors(target), "name": ""})
		return
	var a: String = String(first["name"]) if not first.is_empty() else graph.nearest(global_position)
	var b := graph.nearest(target)
	var names := graph.path(a, b)
	# already past the first node? don't walk back to it
	if first.is_empty() and names.size() >= 2:
		var n0: Vector3 = graph.pos[names[0]]
		var n1: Vector3 = graph.pos[names[1]]
		if global_position.distance_to(n1) < n0.distance_to(n1) and _clear(n1):
			names.remove_at(0)
	var prev := a
	for n in names:
		if n == a and not first.is_empty():
			_path.append(first)
		else:
			_path.append({"pos": graph.pos[n], "door": graph.door_between(prev, n) if prev != n else "", "out": graph.is_outdoor(n), "name": n})
		prev = n
	if (graph.pos[b] as Vector3).distance_to(target) > 0.3:
		_path.append({"pos": target, "door": "", "out": _outdoors(target), "name": ""})


func _play(clip: String, at := -1.0) -> void:
	if ap == null or not ap.has_animation(clip):
		return
	if at >= 0.0:
		ap.play(clip)
		ap.seek(minf(at, ap.get_animation(clip).length - 0.01), true)
		ap.pause()
		_clip = clip + "@"
		return
	if _clip == clip:
		return
	_clip = clip
	if model != null:
		model.position.y = 0.0
	ap.play(clip, 0.2)
	ap.speed_scale = 1.0


func _apply_pose() -> void:
	var p: Array = POSES[pose]
	if model != null:
		model.position.y = 0.0
	_play(String(p[0]), float(p[1]))
	var sk := _skeleton(model)
	if sk == null:
		return
	# skeleton space -> this node's space, so "left-right" means the body's, whatever
	# way up the armature was exported
	var to_body := (global_transform.affine_inverse() * sk.global_transform).basis.orthonormalized()
	var axis := (to_body.inverse() * Vector3.RIGHT).normalized()
	for b in BENDS.get(pose, []):
		var i := sk.find_bone(String(b[0]))
		if i < 0:
			continue
		var g := sk.get_bone_global_pose(i)
		g.basis = Basis(axis, deg_to_rad(float(b[1]))) * g.basis
		var parent := sk.get_bone_parent(i)
		var local := g if parent < 0 else sk.get_bone_global_pose(parent).affine_inverse() * g
		sk.set_bone_pose_rotation(i, local.basis.get_rotation_quaternion())
	var hip := sk.find_bone("Hips")
	if float(p[2]) > 0.0 and hip >= 0:
		var at := global_transform.affine_inverse() * sk.global_transform * sk.get_bone_global_pose(hip).origin
		model.position.y = float(p[2]) - at.y


func _skeleton(n: Node) -> Skeleton3D:
	if n == null or n is Skeleton3D:
		return n as Skeleton3D
	for ch in n.get_children():
		var sk := _skeleton(ch)
		if sk != null:
			return sk
	return null


func _physics_process(delta: float) -> void:
	if _follow != null and is_instance_valid(_follow):
		_follow_tick(delta)
	if _look != null and is_instance_valid(_look) and _path.is_empty() and not BENDS.has(pose):
		face(_look.global_position)
	_yaw = lerp_angle(_yaw, _want_yaw, 1.0 - exp(-delta * 7.0))
	rotation.y = _yaw
	if _path.is_empty():
		return
	if _door_wait > 0.0:
		_door_wait -= delta
		return
	var seg: Dictionary = _path[0]
	var to: Vector3 = seg["pos"]
	var door_id := String(seg["door"])
	if door_id != "" and Game.world != null:
		var d: Door = Game.world.call("door", door_id)
		if d != null and not d.is_open and not d.locked:
			if global_position.distance_to(d.global_position) < 1.9:
				d.set_open(true, global_position, true, true)
				Sfx.play_at(d.sfx_open, d.global_position + Vector3(0, 1, 0), -16.0, 12.0)
				_door_wait = 0.55
				return
	var v := speed * (0.62 if limp else 1.0)
	var d3 := to - global_position
	var step := v * delta
	var out := bool(seg["out"])
	# outdoors they walk the ground: distance is measured flat, height comes from the land
	# (or from the step/stoop they are walking up to)
	var left := Vector2(d3.x, d3.z).length() if out else d3.length()
	if left <= step:
		global_position = to
		_path.remove_at(0)
		if _path.is_empty():
			_apply_pose()
			arrived.emit()
			return
	elif out:
		global_position.x += d3.x / left * step
		global_position.z += d3.z / left * step
		if _outdoors(global_position):
			var ground := Terrain.height(global_position.x, global_position.z)
			var built := absf(to.y - Terrain.height(to.x, to.z)) > 0.1
			global_position.y = lerpf(to.y, ground, clampf((left - step) / 1.2, 0.0, 1.0)) if built else ground
		else:
			global_position.y = move_toward(global_position.y, to.y, step)
	else:
		global_position += d3.normalized() * step
	if Vector2(d3.x, d3.z).length() > 0.05:
		_want_yaw = atan2(d3.x, d3.z)
	if model != null:
		model.position.y = 0.0
	_play("Walk")
	if ap != null:
		ap.speed_scale = clampf(v / 1.5, 0.6, 1.6)
	_step_t -= delta
	if _step_t <= 0.0 and who != "duke":
		_step_t = 0.52 / clampf(v / 1.5, 0.6, 1.6)
		var surf := "wood"
		if _outdoors(global_position) and Game.world != null:
			surf = String(Game.world.call("surface_at", global_position))
		elif global_position.y < House.F1 - 0.5:
			surf = "concrete"
		Sfx.play_at("step_" + surf, global_position + Vector3(0, 0.05, 0), -15.0, 12.0, 0.08)


func _follow_tick(delta: float) -> void:
	var tp := _follow.global_position
	var d := tp - global_position
	var flat := Vector2(d.x, d.z).length()
	var near := flat < _follow_dist and absf(d.y) < 1.2
	if near:
		if not _path.is_empty():
			_path.clear()
			_apply_pose()
		face(tp)
		return
	_replan -= delta
	if _door_wait <= 0.0 and _replan <= 0.0 and (flat > _follow_dist + 0.5 or absf(d.y) >= 1.2):
		_replan = 0.45
		_plan(tp)
