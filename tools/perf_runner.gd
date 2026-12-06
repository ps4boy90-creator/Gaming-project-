extends Node
## Performance profile: tools/perf.sh
##
## Part 1 (this file, real renderer): at fixed camera positions, in the lighting state
## that is worst for that place, report what one frame costs the GPU in terms that do not
## depend on the machine — draw calls, primitives, objects (main pass and shadow passes),
## shadow-casting lamps lit near the camera — and check them against budgets chosen for a
## mid-range card at 1080p. Frame time is printed too, but under a software rasteriser it
## only means something relative to the other rows.
## Run it at a small window size on a machine without a GPU: the counts do not depend on
## resolution, but they do depend on frame time. The engine lets a shadow-atlas slot be
## taken over once it has gone unused for half a second, so at two frames a second every
## lamp is re-rendered every frame and the shadow columns come out five times too high
## (`--slow=450` reproduces that on purpose; the runner warns when frames are that long).
## `--perf=lamps` lists what each lit lamp costs per frame; `--perf=<a,b>` runs only the
## views whose names contain one of those words; `--series` prints frame-by-frame counts.
## Part 2 (tools/autoplay_runner.gd, no renderer): CPU frame times over a whole
## playthrough, to catch hitches in script and physics.

const WORLD := "res://scenes/world.tscn"
const SETTLE := 8
const SAMPLE := 6
## Budgets per frame at medium quality.
const MAX_DRAWS := 3000          # main pass
const MAX_SHADOW_DRAWS := 4500   # all shadow passes together
const MAX_PRIMS := 2500000       # main + shadow
const MAX_LAMPS := 16            # shadow-casting lamps lit within 25 m (the surge lights
                                # every lamp in the house at once: 14, by design)

const VIEWS := [
	{"name": "kitchen_evening", "pos": Vector3(0.7, 0.55, -2.9), "look": Vector3(3.6, 1.3, -0.6), "setup": "evening"},
	{"name": "hall_surge", "pos": Vector3(5.3, 0.55, 3.7), "look": Vector3(0.5, 1.5, 3.0), "setup": "all_on"},
	{"name": "living_surge", "pos": Vector3(-0.5, 0.55, 3.8), "look": Vector3(-4.6, 1.3, 0.9)},
	{"name": "upstairs_surge", "pos": Vector3(0.0, 3.55, 4.0), "look": Vector3(0.0, 4.7, -4.0)},
	{"name": "house_surge_outside", "pos": Vector3(3.0, 0.05, 17.0), "look": Vector3(0.0, 3.6, 4.5)},
	{"name": "yard_to_barn", "pos": Vector3(9.0, 0, 6.0), "ground": true, "look": Vector3(34, 5, -32), "setup": "evening,barn_lit"},
	{"name": "barn_inside_lit", "at": "barn_door_in", "look_at": "barn_aisle_n", "look_off": Vector3(0, 2.2, 0)},
	{"name": "barn_loft_torch", "at": "barn_stairs_top", "off": Vector3(-0.6, 0, -1.2), "look_at": "barn_roost", "look_off": Vector3(0, 1.0, 0), "setup": "dark"},
	{"name": "corn_edge", "pos": Vector3(-14.0, 0, -34.0), "ground": true, "look": Vector3(-30, 1.6, -46), "setup": "blackout"},
	{"name": "in_corn_torch", "at": "corn_deep", "look": Vector3(-48, 1.6, -72), "setup": "dark"},
	{"name": "pasture_wide", "pos": Vector3(-40, 0, 36), "ground": true, "look": Vector3(0, 3, 0), "setup": "blackout"},
	{"name": "pond", "at": "pond_shore", "off": Vector3(-3, 0, -2), "look": Vector3(54, -0.5, 23)},
	{"name": "lane_fog", "at": "drive_120", "look_at": "drive_180"},
	{"name": "lane_back_torch", "at": "drive_240", "look": Vector3(2, 4, 0), "setup": "dark"},
	{"name": "road_dawn", "at": "road", "off": Vector3(0, 0, 1.5), "look": Vector3(4, 6, 300), "setup": "blackout,dawn"},
]

var over: Array[String] = []
var _warned := false


func _ready() -> void:
	var quality := int(Settings.get_v("quality"))
	print("[perf] quality preset %d, window %s, 3D scale %.2f" % [quality, get_window().size, get_viewport().scaling_3d_scale])
	# how long the world takes to build (this is also the length of a checkpoint reload)
	var t0 := Time.get_ticks_msec()
	get_tree().change_scene_to_file(WORLD)
	var tries := 0
	while (get_tree().current_scene == null or Game.player == null or Game.world == null) and tries < 2000:
		await get_tree().process_frame
		tries += 1
	print("[perf] world built in %d ms (first load)" % (Time.get_ticks_msec() - t0))
	# ...and again with everything cached: what a checkpoint reload costs
	Game.world = null
	t0 = Time.get_ticks_msec()
	get_tree().change_scene_to_file(WORLD)
	tries = 0
	while (get_tree().current_scene == null or Game.player == null or Game.world == null) and tries < 2000:
		await get_tree().process_frame
		tries += 1
	print("[perf] world rebuilt in %d ms (checkpoint reload)" % (Time.get_ticks_msec() - t0))
	for i in 10:
		await get_tree().process_frame
	if String(Game.args.get("perf", "")) == "lamps":
		await _lamp_costs()
		Game.quit(0)
		return
	print("[perf] %-22s %7s %7s %9s %7s %6s %8s" % ["view", "draws", "shadow", "prims", "objects", "lamps", "ms/frame"])
	# --perf=<a,b>: only the views whose names contain one of these
	var only := String(Game.args.get("perf", "1"))
	for v in VIEWS:
		var take := only == "1"
		for part in only.split(","):
			take = take or String(v["name"]).contains(part)
		if take:
			await _measure(v)
	print("[perf] budgets: draws <= %d, shadow draws <= %d, primitives <= %d, lamps <= %d" % [MAX_DRAWS, MAX_SHADOW_DRAWS, MAX_PRIMS, MAX_LAMPS])
	for o in over:
		print("[perf] OVER: ", o)
	if over.is_empty():
		print("[perf] PERF_OK views=%d" % VIEWS.size())
	Game.quit(0 if over.is_empty() else 1)


func _process(_delta: float) -> void:
	# --slow=<ms>: stretch every frame (see the note on shadow-atlas thrash in tools/perf.sh)
	if Game.args.has("slow"):
		OS.delay_msec(int(Game.args["slow"]))


func _measure(v: Dictionary) -> void:
	var p: Player = Game.player
	var w: Node3D = Game.world
	if v.has("setup"):
		await w.call("debug_setup", String(v["setup"]))
	var pos: Vector3 = v.get("pos", Vector3.ZERO)
	if v.has("at"):
		pos = (w.call("point", String(v["at"])) as Vector3) + (v.get("off", Vector3.ZERO) as Vector3)
	if bool(v.get("ground", false)):
		pos.y += Terrain.height(pos.x, pos.z)
	p.teleport(pos + Vector3(0, 0.05, 0) if v.has("at") or v.has("ground") else pos, 0.0)
	p.control_locked = true
	await get_tree().physics_frame
	await get_tree().process_frame
	var tgt: Vector3 = v.get("look", Vector3.ZERO)
	if v.has("look_at"):
		tgt = (w.call("point", String(v["look_at"])) as Vector3) + (v.get("look_off", Vector3(0, 1.2, 0)) as Vector3)
	await p.look_at_point(tgt, 0.0)
	Hud.set_prompt("")
	Hud.set_objective("")
	for i in SETTLE:
		await get_tree().process_frame
	var rid := get_viewport().get_viewport_rid()
	var draws := 0
	var sdraws := 0
	var prims := 0
	var objects := 0
	var ms := 0.0
	var series := []
	for i in SAMPLE:
		var t := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		ms += (Time.get_ticks_usec() - t) / 1000.0
		var vis := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
		var sh := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
		draws = maxi(draws, RenderingServer.viewport_get_render_info(rid, vis, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		sdraws = maxi(sdraws, RenderingServer.viewport_get_render_info(rid, sh, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		prims = maxi(prims, RenderingServer.viewport_get_render_info(rid, vis, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			+ RenderingServer.viewport_get_render_info(rid, sh, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
		series.append(RenderingServer.viewport_get_render_info(rid, sh, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		objects = maxi(objects, RenderingServer.viewport_get_render_info(rid, vis, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME))
	var lamps := _lamps(w, (p.get("cam") as Camera3D).global_position)
	print("[perf] %-22s %7d %7d %9d %7d %6d %8.0f" % [v["name"], draws, sdraws, prims, objects, lamps, ms / SAMPLE])
	if ms / SAMPLE > 400.0 and not _warned:
		_warned = true
		print("[perf] NOTE: frames are over 400 ms: shadow counts are inflated, use a smaller window (PERF_RES)")
	if Game.args.has("series"):
		print("[perf]   shadow draws per frame: ", series)
	var n := String(v["name"])
	if draws > MAX_DRAWS:
		over.append("%s: %d draw calls" % [n, draws])
	if sdraws > MAX_SHADOW_DRAWS:
		over.append("%s: %d shadow draw calls" % [n, sdraws])
	if prims > MAX_PRIMS:
		over.append("%s: %d primitives" % [n, prims])
	if lamps > MAX_LAMPS:
		over.append("%s: %d shadow-casting lamps lit nearby" % [n, lamps])


## Shadow-casting omni and spot lights that are lit and within 25 m.
func _lamps(n: Node, from: Vector3) -> int:
	var c := 0
	if (n is OmniLight3D or n is SpotLight3D) and (n as Light3D).is_visible_in_tree():
		var l := n as Light3D
		if l.shadow_enabled and l.light_energy > 0.01 and l.global_position.distance_to(from) < 25.0:
			c += 1
	for ch in n.get_children():
		c += _lamps(ch, from)
	return c


## --perf=lamps: what each lit lamp costs in shadow draw calls per frame with the camera
## standing still (every light on, seen from the hall). A lamp whose shadow map is cached
## costs nothing; one that is redrawn every frame has something animated in its range.
func _lamp_costs() -> void:
	var w: Node3D = Game.world
	await w.call("debug_setup", "all_on,barn_lit")
	Game.player.teleport(Vector3(5.3, 0.55, 3.7), 0.0)
	Game.player.control_locked = true
	await Game.player.look_at_point(Vector3(0.5, 1.5, 3.0), 0.0)
	var series := []
	var rid := get_viewport().get_viewport_rid()
	for i in 16:
		await RenderingServer.frame_post_draw
		series.append(RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	print("[perf] shadow draw calls, 16 consecutive frames: ", series)
	var base := await _shadow_draws(10)
	print("[perf] every lamp on, camera still: %d shadow draw calls per frame" % base)
	var moon: DirectionalLight3D = w.get("moon")
	moon.shadow_enabled = false
	var no_moon := await _shadow_draws(4)
	print("[perf]   %-16s %6d" % ["(moon)", base - no_moon])
	for l in Power.lights:
		var el := l as ElectricLight
		if el == null or not el.is_lit() or el.light == null or not el.light.shadow_enabled:
			continue
		el.light.shadow_enabled = false
		var d := await _shadow_draws(3)
		el.light.shadow_enabled = true
		await _shadow_draws(2)
		print("[perf]   %-16s %6d" % [el.name, no_moon - d])
	moon.shadow_enabled = true


func _shadow_draws(settle: int) -> int:
	for i in settle:
		await get_tree().process_frame
	var rid := get_viewport().get_viewport_rid()
	var best := 1 << 30
	for i in 3:
		await RenderingServer.frame_post_draw
		best = mini(best, RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	return best
