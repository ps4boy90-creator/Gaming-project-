extends Node
## Development only. Runs a scripted plan and saves screenshots, so a build
## step can be checked without a person at the keyboard.
##
##   SHJ_PLAN=/path/plan.json  a list of steps (see _run)
##   SHJ_SKIP_CARDS=1          skip the title cards
##   SHJ_LEVEL=old_ford        start in a given level

var _steps: Array = []
var _out := ""
var _early := false


func _ready() -> void:
	var path := OS.get_environment("SHJ_PLAN")
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Harness: cannot read plan %s" % path)
		get_tree().quit(2)
		return
	var plan: Variant = JSON.parse_string(f.get_as_text())
	_steps = plan.get("steps", [])
	_out = str(plan.get("out", "user://shots"))
	_early = bool(plan.get("early", false))
	DirAccess.make_dir_recursive_absolute(_out)
	_run()


func _run() -> void:
	var main := get_parent()
	while not _early and (main.player == null or Game.input_locked):
		await get_tree().process_frame
	for step: Dictionary in _steps:
		var p: Player = main.player
		if step.has("wait"):
			await get_tree().create_timer(float(step["wait"])).timeout
		if step.has("tp"):
			var v: Array = step["tp"]
			p.global_position = Vector3(v[0], v[1], v[2])
			p.velocity = Vector3.ZERO
		if step.has("yaw"):
			p.rotation.y = deg_to_rad(float(step["yaw"]))
		if step.has("pitch"):
			p.pitch = deg_to_rad(float(step["pitch"]))
		if step.has("press"):
			Input.action_press(str(step["press"]))
			await get_tree().create_timer(float(step.get("time", 0.1))).timeout
			Input.action_release(str(step["press"]))
		if step.has("hold"):
			Input.action_press(str(step["hold"]))
		if step.has("release"):
			Input.action_release(str(step["release"]))
		if step.has("say"):
			main.say(str(step["say"]))
		if step.has("advance"):
			main.text_box.advance()
		if step.has("set"):
			var s: Dictionary = step["set"]
			for k in s:
				match k:
					"oil": p.lantern.oil = float(s[k])
					"spirit": p.lantern.spirit = float(s[k])
					"draught": p.lantern.draught = float(s[k])
					"lit": p.lantern.lit = bool(s[k])
		if step.has("print"):
			print("HARNESS ", step["print"], " pos=", p.global_position, " oil=%.3f" % p.lantern.oil,
				" lit=", p.lantern.lit, " stamina=%.2f" % p.stamina, " lungs=%.2f" % p.lungs,
				" crouch=", p.crouching, " lean=%.2f" % p.lean, " focus=", p.focus.label() if p.focus else "-",
				" floor=", p.floor_surface(), " fps=", Engine.get_frames_per_second())
		if step.has("shot") and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_png("%s/%s.png" % [_out, step["shot"]])
		if step.has("quit"):
			break
	get_tree().quit(0)
