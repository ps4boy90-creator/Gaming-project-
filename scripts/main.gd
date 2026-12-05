extends Node
## Boot scene: dispatches tool modes (smoke/shots/autoplay/perf) or opens the title.

const TOOLS := {
	"smoke": "res://tools/smoke_runner.gd",
	"shots": "res://tools/screenshot_runner.gd",
	"autoplay": "res://tools/autoplay_runner.gd",
	"perf": "res://tools/perf_runner.gd",
}


func _ready() -> void:
	if Game.is_tool():
		var path: String = TOOLS[Game.tool_mode]
		if not ResourceLoader.exists(path):
			push_error("Tool script missing: %s" % path)
			get_tree().quit(2)
			return
		var runner := Node.new()
		runner.name = "ToolRunner"
		runner.set_script(load(path))
		get_tree().root.add_child.call_deferred(runner)
		return
	if Game.args.has("beat") or Game.args.has("world"):
		Game.goto_scene(Game.SCENE_WORLD)
	elif Game.args.has("testroom"):
		Game.goto_scene(Game.SCENE_TEST_ROOM)
	else:
		Game.goto_scene(Game.SCENE_TITLE)
