extends Node
## Global game state, scene flow, checkpoints and tool-mode dispatch. Autoload: Game.

signal flag_changed(flag: String, value: Variant)
signal item_changed(item: String, count: int)
signal scene_changed(path: String)

const SAVE_PATH := "user://save.json"
const ENDINGS_PATH := "user://accounts.json"
const SCENE_TITLE := "res://scenes/title.tscn"
const SCENE_WORLD := "res://scenes/world.tscn"
const SCENE_TEST_ROOM := "res://scenes/test_room.tscn"

## Command-line user args (after `--`), e.g. `--smoke`, `--beat=a2_barn`.
var args: Dictionary = {}
## "", "smoke", "shots", "autoplay", "perf"
var tool_mode := ""
## True while an automated run wants waits and narration shortened.
var fast := false

var flags: Dictionary = {}
var inventory: Dictionary = {}
var checkpoint := ""
## Flags and inventory as they stood when the checkpoint was taken (restored on failure).
var snapshot: Dictionary = {}

## Live references, set by the scenes that own them.
var player: Node3D = null
var world: Node = null
var story: Node = null
var mothman: Node3D = null
var director: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var s := a.trim_prefix("--")
		var eq := s.find("=")
		if eq >= 0:
			args[s.substr(0, eq)] = s.substr(eq + 1)
		else:
			args[s] = "1"
	for m in ["smoke", "shots", "autoplay", "perf"]:
		if args.has(m):
			tool_mode = m
	fast = tool_mode == "autoplay" or tool_mode == "smoke"
	get_tree().auto_accept_quit = false


func is_tool() -> bool:
	return tool_mode != ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit(0)


## Clean exit: stop every audio player first so no playback objects outlive the engine.
func quit(code := 0) -> void:
	get_tree().paused = false
	Sfx.closing = true          # nothing new may start while the old playbacks drain
	_stop_audio(get_tree().root)
	# the audio server releases playbacks on its own thread: give it real time, not frames
	for i in 4:
		await get_tree().process_frame
		OS.delay_msec(60)
	get_tree().quit(code)


func _stop_audio(n: Node) -> void:
	if n is AudioStreamPlayer or n is AudioStreamPlayer3D:
		n.call("stop")
		n.set("stream", null)
	for c in n.get_children():
		_stop_audio(c)


# ---------------------------------------------------------------- flags / items

func set_flag(flag: String, value: Variant = true) -> void:
	flags[flag] = value
	flag_changed.emit(flag, value)


func get_flag(flag: String, default: Variant = false) -> Variant:
	return flags.get(flag, default)


func add_flag(flag: String, amount := 1) -> void:
	set_flag(flag, int(flags.get(flag, 0)) + amount)


func add_item(item: String, count := 1) -> void:
	inventory[item] = int(inventory.get(item, 0)) + count
	item_changed.emit(item, inventory[item])


func take_item(item: String, count := 1) -> bool:
	if int(inventory.get(item, 0)) < count:
		return false
	inventory[item] = int(inventory[item]) - count
	item_changed.emit(item, inventory[item])
	return true


func has_item(item: String) -> bool:
	return int(inventory.get(item, 0)) > 0


func item_count(item: String) -> int:
	return int(inventory.get(item, 0))


# ---------------------------------------------------------------- time helpers

## Awaitable delay that respects pause and collapses in fast (automated) runs.
func wait(seconds: float) -> void:
	var t := seconds * (0.02 if fast else 1.0)
	if t <= 0.0:
		await get_tree().process_frame
		return
	await get_tree().create_timer(t, false).timeout


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


# ---------------------------------------------------------------- scenes

func goto_scene(path: String) -> void:
	player = null
	world = null
	story = null
	mothman = null
	director = null
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred(path)
	scene_changed.emit(path)


# ---------------------------------------------------------------- save

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_checkpoint(beat: String) -> void:
	checkpoint = beat
	snapshot = {"flags": flags.duplicate(true), "inventory": inventory.duplicate(true)}
	if is_tool():
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"checkpoint": beat, "flags": flags, "inventory": inventory}))


func load_save() -> bool:
	if not has_save():
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary):
		return false
	checkpoint = String(d.get("checkpoint", ""))
	flags = d.get("flags", {})
	inventory = {}
	var inv: Dictionary = d.get("inventory", {})
	for k in inv.keys():
		inventory[k] = int(inv[k])
	return checkpoint != ""


## Put flags and inventory back the way they were at the last checkpoint.
func restore_snapshot() -> void:
	if snapshot.is_empty():
		return
	flags = (snapshot["flags"] as Dictionary).duplicate(true)
	inventory = (snapshot["inventory"] as Dictionary).duplicate(true)


func clear_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


## Which endings this player has reached, kept apart from the save (it survives a new game).
func endings_seen() -> Array:
	if not FileAccess.file_exists(ENDINGS_PATH):
		return []
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(ENDINGS_PATH))
	return d if d is Array else []


func mark_ending(which: String) -> void:
	if is_tool():
		return
	var seen := endings_seen()
	if which in seen:
		return
	seen.append(which)
	var f := FileAccess.open(ENDINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(seen))


func reset_run() -> void:
	flags = {}
	inventory = {}
	checkpoint = ""
	snapshot = {}
