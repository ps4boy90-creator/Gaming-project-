extends Node
## Captures fixed camera positions into build/screenshots/<set>_<name>.png.
## Usage: tools/screenshots.sh [set|all]

const Shots := preload("res://tools/shots.gd")
const OUT := "res://build/screenshots/"
const SETTLE := 14


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var which := String(Game.args.get("shots", "all"))
	var only := String(Game.args.get("only", ""))
	for set_name in Shots.SETS.keys():
		if which != "all" and which != "1" and which != set_name:
			continue
		var spec: Dictionary = Shots.SETS[set_name]
		if spec.has("flags"):
			for f in (spec["flags"] as Dictionary).keys():
				Game.set_flag(f, spec["flags"][f])
		if spec.has("beat"):
			Game.args["beat"] = spec["beat"]
			Game.checkpoint = String(spec["beat"])
		get_tree().change_scene_to_file(String(spec["scene"]))
		for i in 6:
			await get_tree().process_frame
		var tries := 0
		while get_tree().current_scene == null and tries < 200:
			await get_tree().process_frame
			tries += 1
		for i in 10:
			await get_tree().process_frame
		for shot in spec["shots"]:
			if only != "" and only != String(shot["name"]):
				continue
			await _take(set_name, shot)
	print("[shots] DONE")
	Game.quit(0)


func _take(set_name: String, shot: Dictionary) -> void:
	var p := Game.player
	if shot.has("setup") and Game.world != null and Game.world.has_method("debug_setup"):
		await Game.world.call("debug_setup", String(shot["setup"]))
	var w := Game.world
	if p != null and (shot.has("pos") or shot.has("at")):
		var pos: Vector3 = shot.get("pos", Vector3.ZERO)
		if shot.has("at"):
			pos = (w.call("point", String(shot["at"])) as Vector3) + (shot.get("off", Vector3.ZERO) as Vector3)
		if bool(shot.get("ground", false)):
			pos.y += Terrain.height(pos.x, pos.z)
		p.call("teleport", pos + Vector3(0, 0.05, 0) if shot.has("at") or shot.has("ground") else pos, 0.0)
		p.set("control_locked", true)
		p.set("crouching", bool(shot.get("crouch", false)))
		await get_tree().physics_frame
		await get_tree().process_frame
		if shot.has("look"):
			await p.call("look_at_point", shot["look"], 0.0)
		elif shot.has("look_at"):
			var tgt: Vector3 = (w.call("point", String(shot["look_at"])) as Vector3) + (shot.get("look_off", Vector3(0, 1.2, 0)) as Vector3)
			await p.call("look_at_point", tgt, 0.0)
	elif p != null and shot.has("look"):
		await p.call("look_at_point", shot["look"], 0.0)
	if shot.has("wait"):
		await get_tree().create_timer(float(shot["wait"])).timeout
	if String(shot.get("setup_hud", "")) == "settings":
		Hud.open_settings()
	if shot.has("fov") and p != null:
		(p.get("cam") as Camera3D).fov = float(shot["fov"])
	var plan_cam: Camera3D = null
	if shot.has("ortho"):
		# plan view: [centre (y = cut height), metres top to bottom, depth]; north is up
		var o: Array = shot["ortho"]
		plan_cam = Camera3D.new()
		plan_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		plan_cam.size = float(o[1])
		plan_cam.near = 0.01
		plan_cam.far = float(o[2])
		get_tree().current_scene.add_child(plan_cam)
		plan_cam.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), o[0])
		plan_cam.make_current()
	if not bool(shot.get("hud", false)):
		Hud.set_prompt("")
		Hud.set_objective("")
	for i in int(shot.get("frames", SETTLE)):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := OUT + "%s_%s.png" % [set_name, String(shot["name"])]
	img.save_png(path)
	print("[shots] saved ", path)
	if plan_cam != null:
		plan_cam.queue_free()
		(p.get("cam") as Camera3D).make_current()
	if shot.has("setup_hud"):
		Hud.settings_menu.call("close")
