extends Node
## Autoplay harness entry point.
##   --autoplay=systems            core-systems check in the gray-box test room
##   --autoplay=house              walk-through of the farmhouse (points, stairs, doors, hiding)
##   --autoplay=farm               walk-through of the exterior (barn, shed, lane, fences, bounds)
##   --autoplay=ai                 the Mothman and the director keep their promises
##   --autoplay=best|partial|worst scripted critical path to that ending
##   --autoplay=beats              every checkpoint cold, failure + reload, the lane going wrong
##   --autoplay=all                all three endings back to back

var failures: Array[String] = []
var checks := 0


func _ready() -> void:
	var mode := String(Game.args.get("autoplay", "all"))
	if mode in ["systems", "house", "farm", "ai"]:
		var t: Node = load("res://tools/autoplay_%s.gd" % mode).new()
		add_child(t)
		await t.call("run", self)
	else:
		var scr: GDScript = load("res://tools/autoplay_story.gd")
		if scr == null or not scr.can_instantiate():
			print("[autoplay] FAILED: tools/autoplay_story.gd does not load")
			Game.quit(1)
			return
		var t2: Node = scr.new()
		add_child(t2)
		var list := ["best", "partial", "worst", "beats"] if mode in ["all", "1"] else [mode]
		for ending in list:
			await t2.call("run", self, ending)
	print("[autoplay] checks=%d failures=%d" % [checks, failures.size()])
	for f in failures:
		print("[autoplay] FAILED: ", f)
	if failures.is_empty():
		print("[autoplay] AUTOPLAY_OK ", mode)
	Game.quit(0 if failures.is_empty() else 1)


func check(cond: bool, what: String) -> bool:
	checks += 1
	if cond:
		print("[autoplay]   ok: ", what)
	else:
		failures.append(what)
		print("[autoplay]   FAIL: ", what)
	return cond


func load_scene(path: String) -> void:
	get_tree().change_scene_to_file(path)
	for i in 8:
		await get_tree().process_frame
	var tries := 0
	while (get_tree().current_scene == null or Game.player == null) and tries < 600:
		await get_tree().process_frame
		tries += 1
	for i in 6:
		await get_tree().physics_frame


func physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func hold(action: String, frames_n: int) -> void:
	Input.action_press(action)
	await physics(frames_n)
	Input.action_release(action)
	await physics(2)


## Walk (or sprint) in a straight line toward a point, steering every frame.
## Returns true when the player gets within `radius` (horizontal) before `max_frames`.
func walk_to(target: Vector3, max_frames := 1200, radius := 0.45, sprint := false) -> bool:
	var p: Player = Game.player
	Input.action_press("move_forward")
	if sprint:
		Input.action_press("sprint")
	var ok := false
	for i in max_frames:
		var d := target - p.global_position
		d.y = 0.0
		if d.length() < radius:
			ok = true
			break
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = 0.0
		p._apply_look()
		await get_tree().physics_frame
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await physics(2)
	if not ok:
		print("[autoplay]   (walk_to %s stopped at %s)" % [target, p.global_position])
	return ok


## Aim the player at a node/point and press interact.
func use(target: Variant) -> void:
	var p: Player = Game.player
	var point: Vector3 = target if target is Vector3 else (target as Node3D).global_position
	await p.look_at_point(point, 0.0)
	await physics(2)
	await get_tree().process_frame
	p.do_interact()
	await physics(2)
