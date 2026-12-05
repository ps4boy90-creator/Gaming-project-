extends Node
## Smoke test: instantiate every scene under res://scenes for a few frames.
## The shell wrapper (tools/smoke.sh) fails the run on any ERROR/WARNING line.

const FRAMES_PER_SCENE := 12


func _ready() -> void:
	await get_tree().process_frame
	var scenes := _find("res://scenes")
	scenes.sort()
	var failed := 0
	for path in scenes:
		if path.ends_with("main.tscn"):
			continue
		print("[smoke] loading ", path)
		var ps: Resource = load(path)
		if ps == null or not (ps is PackedScene):
			printerr("ERROR: [smoke] could not load ", path)
			failed += 1
			continue
		var inst: Node = (ps as PackedScene).instantiate()
		get_tree().root.add_child(inst)
		for i in FRAMES_PER_SCENE:
			await get_tree().process_frame
		await get_tree().physics_frame
		inst.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
		print("[smoke] ok ", path)
	if failed == 0:
		print("[smoke] SMOKE_OK scenes=", scenes.size())
	get_tree().quit(1 if failed > 0 else 0)


func _find(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(dir_path)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".tscn"):
			out.append(dir_path + "/" + f)
	for sub in d.get_directories():
		out.append_array(_find(dir_path + "/" + sub))
	return out
