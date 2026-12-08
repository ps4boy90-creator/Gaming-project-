extends Node
## Autoplay harness entry point.
##   --autoplay=systems            core-systems check in the gray-box test room
##   --autoplay=house              walk-through of the farmhouse (points, stairs, doors, hiding)
##   --autoplay=farm               walk-through of the exterior (barn, shed, lane, fences, bounds)
##   --autoplay=ai                 the Mothman and the director keep their promises
##   --autoplay=best|partial|worst scripted critical path to that ending
##   --autoplay=beats              every checkpoint cold, failure + reload, the lane going wrong
##   --autoplay=all                all three endings back to back

## With --frametimes: wall time of every frame (no renderer, so script + physics + servers),
## to find hitches. A frame slower than this outside a scene load is reported as one.
const HITCH_MS := 50.0
## ...and this share of frames has to fit a 60 fps frame with room left for the renderer.
const P99_MS := 8.0

var failures: Array[String] = []
var checks := 0
var _times := PackedFloat32Array()
var _slow: Array = []
var _last_us := 0
var _scene_id := 0
var _grace := 0


func _ready() -> void:
	var mode := String(Game.args.get("autoplay", "all"))
	if mode in ["systems", "house", "farm", "ai", "walk"]:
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
	if Game.args.has("frametimes"):
		_report_frames()
	print("[autoplay] checks=%d failures=%d" % [checks, failures.size()])
	for f in failures:
		print("[autoplay] FAILED: ", f)
	if failures.is_empty():
		print("[autoplay] AUTOPLAY_OK ", mode)
	Game.quit(0 if failures.is_empty() else 1)


func _process(_delta: float) -> void:
	if not Game.args.has("frametimes"):
		return
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0
	var first := _last_us == 0
	_last_us = now
	# a scene load (new game, checkpoint reload) is a loading screen, not a hitch
	var scene := get_tree().current_scene
	var id := scene.get_instance_id() if scene != null else 0
	if id != _scene_id or scene == null:
		_scene_id = id
		_grace = 30
	if _grace > 0:
		_grace -= 1
		if ms > HITCH_MS:
			print("[frames] load: %.0f ms" % ms)
		return
	if first:
		return
	_times.append(ms)
	if ms > HITCH_MS:
		var st: Node = Game.story
		_slow.append([ms, String(st.get("current")) if st != null else "-", float(st.get("elapsed")) if st != null else 0.0])


func _report_frames() -> void:
	var t := _times.duplicate()
	t.sort()
	var n := t.size()
	if n == 0:
		print("[frames] no frames recorded")
		return
	var sum := 0.0
	for v in t:
		sum += v
	var p99 := t[int(n * 0.99)]
	print("[frames] %d frames: mean %.2f ms, median %.2f, p99 %.2f, p99.9 %.2f, max %.1f" % [n, sum / n, t[n >> 1], p99, t[int(n * 0.999)], t[n - 1]])
	_slow.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for h in _slow.slice(0, 8):
		print("[frames] hitch: %.0f ms in %s at %.0f s" % h)
	if _slow.is_empty() and p99 <= P99_MS:
		print("[frames] FRAMES_OK (no frame over %.0f ms outside loads, p99 within %.0f ms)" % [HITCH_MS, P99_MS])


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
