extends Node
## Global state: input map, story flags, settings and the save file.
## The six cross-night threads, Truth, Mercy and the cane all live in `flags`.

signal noise_made(position: Vector3, radius: float)
signal flag_changed(flag: String, value: Variant)
signal checkpoint_saved(id: String)
signal find_made(id: String)
signal note_added(text: String)

const SAVE_PATH := "user://save.json"
const SETTINGS_PATH := "user://settings.json"

const GAME_RES := Vector2i(480, 270)

# Collision layers.
const LAYER_WORLD := 1
const LAYER_INTERACT := 2
const LAYER_PLAYER := 4

var flags: Dictionary = {}
var settings: Dictionary = {
	"mouse_sensitivity": 0.0022,
	"invert_y": false,
	"master_volume": 1.0,
	"grain": 1.0,
	"wobble": 1.0,
}
var night := 1
var checkpoint := ""
var talk_log: Array = []
## The level the save file opens in.
var level_id := ""
## Case-file finds made so far: id -> true. Ids are keys of "finds" in story.json.
var finds: Dictionary = {}
## Finds that went into Vale's coat, to show to a witness.
var carried: Array = []
## Every NOTEBOOK line Vale has written: {night, text}.
var notes: Array = []
## Interview topics already asked: "witness.topic" -> true. Each can be asked once.
var asked: Dictionary = {}

var player: Node3D = null
var main: Node = null
## True while a text box, title card or the notebook has the player's attention.
var input_locked := false


func _enter_tree() -> void:
	_build_input_map()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()


# ------------------------------------------------------------------- input

func _build_input_map() -> void:
	_action("move_forward", [KEY_W, KEY_UP])
	_action("move_back", [KEY_S, KEY_DOWN])
	_action("move_left", [KEY_A, KEY_LEFT])
	_action("move_right", [KEY_D, KEY_RIGHT])
	_action("sprint", [KEY_SHIFT], [], [JOY_BUTTON_LEFT_STICK])
	_action("crouch", [KEY_CTRL, KEY_C], [], [JOY_BUTTON_B])
	_action("lean_left", [KEY_Q], [], [JOY_BUTTON_LEFT_SHOULDER])
	_action("lean_right", [KEY_E], [], [JOY_BUTTON_RIGHT_SHOULDER])
	_action("interact", [KEY_F], [MOUSE_BUTTON_LEFT], [JOY_BUTTON_A])
	_action("lantern", [KEY_L], [MOUSE_BUTTON_RIGHT], [JOY_BUTTON_Y])
	_action("hold_breath", [KEY_SPACE], [], [JOY_BUTTON_X])
	_action("advance", [KEY_SPACE, KEY_ENTER, KEY_F], [MOUSE_BUTTON_LEFT], [JOY_BUTTON_A])
	_action("notebook", [KEY_TAB], [], [JOY_BUTTON_BACK])
	_action("pause", [KEY_ESCAPE], [], [JOY_BUTTON_START])
	_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)
	for a in ["look_left", "look_right", "look_up", "look_down"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.2)
	_axis("look_left", JOY_AXIS_RIGHT_X, -1.0)
	_axis("look_right", JOY_AXIS_RIGHT_X, 1.0)
	_axis("look_up", JOY_AXIS_RIGHT_Y, -1.0)
	_axis("look_down", JOY_AXIS_RIGHT_Y, 1.0)


func _action(action: String, keys: Array, mouse: Array = [], pad: Array = []) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.3)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for b in mouse:
		var m := InputEventMouseButton.new()
		m.button_index = b
		InputMap.action_add_event(action, m)
	for b in pad:
		var j := InputEventJoypadButton.new()
		j.button_index = b
		InputMap.action_add_event(action, j)


func _axis(action: String, axis: int, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	InputMap.action_add_event(action, e)


# ------------------------------------------------------------------- flags

func set_flag(flag: String, value: Variant = true) -> void:
	if flags.get(flag) == value:
		return
	flags[flag] = value
	flag_changed.emit(flag, value)


func has_flag(flag: String) -> bool:
	return bool(flags.get(flag, false))


func get_flag(flag: String, fallback: Variant = null) -> Variant:
	return flags.get(flag, fallback)


## Truth: Pell's ledger, the Wager Book leaf (torn or copied) and the inquest file.
func truth() -> bool:
	return has_flag("evidence_ledger") and has_flag("evidence_wager_leaf") and has_flag("evidence_inquest")


## Mercy: Ruth carried out of Hobb's house in Night 6.
func mercy() -> bool:
	return has_flag("mercy")


func has_cane() -> bool:
	return has_flag("cane_carried")


func make_noise(position: Vector3, radius: float) -> void:
	noise_made.emit(position, radius)


## Keep a talk so it can be read again from the notebook. NOTEBOOK lines in
## it are Vale's own, and go on the notes page as well.
func log_talk(id: String, lines: Array) -> void:
	for l: Dictionary in lines:
		if str(l.get("speaker", "")) == "NOTEBOOK":
			add_note(str(l.get("text", "")))
	if id == "":
		return
	for t: Dictionary in talk_log:
		if t["id"] == id:
			return
	talk_log.append({"id": id, "night": night, "lines": lines})


# ------------------------------------------------------------------- finds

func has_find(id: String) -> bool:
	return finds.has(id)


## Record a find. False if Vale already had it.
func make_find(id: String) -> bool:
	if finds.has(id):
		return false
	finds[id] = true
	if bool(Story.at("finds.%s.carried" % id, false)):
		carried.append(id)
	find_made.emit(id)
	return true


## How many of a night's finds Vale has, optionally only of some tiers.
func find_count(of_night: int, tiers: Array = []) -> int:
	var n := 0
	for id: String in finds:
		var f: Dictionary = Story.at("finds." + id, {})
		if int(f.get("night", 0)) == of_night and (tiers.is_empty() or tiers.has(f.get("tier", ""))):
			n += 1
	return n


func add_note(text: String) -> void:
	if text == "":
		return
	for n: Dictionary in notes:
		if n["text"] == text:
			return
	notes.append({"night": night, "text": text})
	note_added.emit(text)


func ask(witness: String, topic: String) -> void:
	asked["%s.%s" % [witness, topic]] = true


func was_asked(witness: String, topic: String) -> bool:
	return asked.has("%s.%s" % [witness, topic])


## A new investigation: nothing found, nothing said.
func reset() -> void:
	flags = {}
	finds = {}
	carried = []
	notes = []
	asked = {}
	talk_log = []
	night = 1
	checkpoint = ""
	level_id = ""


# -------------------------------------------------------------------- save

func save_checkpoint(id: String) -> void:
	checkpoint = id
	var d := {
		"version": 1,
		"night": night,
		"checkpoint": checkpoint,
		"level": level_id,
		"flags": flags,
		"finds": finds,
		"carried": carried,
		"notes": notes,
		"asked": asked,
		"talk_log": talk_log,
	}
	if player != null and player.has_method("save_state"):
		d["player"] = player.save_state()
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d))
	checkpoint_saved.emit(id)


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func load_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var d: Variant = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return {}
	night = int(d.get("night", 1))
	checkpoint = str(d.get("checkpoint", ""))
	level_id = str(d.get("level", ""))
	flags = d.get("flags", {})
	finds = d.get("finds", {})
	carried = d.get("carried", [])
	notes = d.get("notes", [])
	asked = d.get("asked", {})
	talk_log = d.get("talk_log", [])
	return d


func save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(settings))


func load_settings() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
		var d: Variant = JSON.parse_string(f.get_as_text())
		if typeof(d) == TYPE_DICTIONARY:
			for k in d:
				settings[k] = d[k]
	apply_settings()


func apply_settings() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(float(settings["master_volume"]), 0.0001, 1.0)))
	RenderingServer.global_shader_parameter_set("wobble_amount", float(settings["wobble"]))
