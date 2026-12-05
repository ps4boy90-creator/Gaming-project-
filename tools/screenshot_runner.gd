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
	if p != null and shot.has("pos"):
		p.call("teleport", shot["pos"], 0.0)
		p.set("control_locked", true)
		p.set("crouching", bool(shot.get("crouch", false)))
		await get_tree().physics_frame
		await get_tree().process_frame
		if shot.has("look"):
			await p.call("look_at_point", shot["look"], 0.0)
	if String(shot.get("setup_hud", "")) == "settings":
		Hud.open_settings()
	if shot.has("fov") and p != null:
		(p.get("cam") as Camera3D).fov = float(shot["fov"])
	Hud.set_prompt("")
	Hud.set_objective("")
	for i in int(shot.get("frames", SETTLE)):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := OUT + "%s_%s.png" % [set_name, String(shot["name"])]
	img.save_png(path)
	print("[shots] saved ", path)
	if shot.has("setup_hud"):
		Hud.settings_menu.call("close")
