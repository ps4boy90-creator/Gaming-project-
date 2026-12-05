extends Node
## Persistent user settings + input map. Autoload: Settings.

signal changed

const PATH := "user://settings.cfg"

const DEFAULTS := {
	"quality": 1,            # 0 low, 1 medium, 2 high
	"fullscreen": false,
	"vsync": true,
	"vhs_enabled": true,
	"vhs_intensity": 0.7,    # 0..1
	"brightness": 1.0,       # 0.6..1.6
	"fov": 72.0,
	"mouse_sens": 0.25,      # 0.05..1.0
	"invert_y": false,
	"subtitles": true,
	"subtitle_size": 1,      # 0 small, 1 medium, 2 large
	"reduce_flashing": false,
	"reduce_shake": false,
	"vol_master": 0.9,
	"vol_sfx": 1.0,
	"vol_ambience": 1.0,
	"vol_voice": 1.0,
}

## action -> [label, default key (physical keycode), default mouse button, joy button, joy axis, axis sign]
const ACTIONS := {
	"move_forward": ["Move forward", KEY_W, 0, -1, JOY_AXIS_LEFT_Y, -1.0],
	"move_back": ["Move back", KEY_S, 0, -1, JOY_AXIS_LEFT_Y, 1.0],
	"move_left": ["Move left", KEY_A, 0, -1, JOY_AXIS_LEFT_X, -1.0],
	"move_right": ["Move right", KEY_D, 0, -1, JOY_AXIS_LEFT_X, 1.0],
	"sprint": ["Sprint", KEY_SHIFT, 0, JOY_BUTTON_LEFT_STICK, -1, 0.0],
	"crouch": ["Crouch", KEY_CTRL, 0, JOY_BUTTON_B, -1, 0.0],
	"interact": ["Interact", KEY_E, 0, JOY_BUTTON_A, -1, 0.0],
	"flashlight": ["Flashlight", KEY_F, 0, JOY_BUTTON_Y, -1, 0.0],
	"radio": ["Radio", KEY_R, 0, JOY_BUTTON_X, -1, 0.0],
	"phone": ["Phone", KEY_TAB, 0, JOY_BUTTON_BACK, -1, 0.0],
	"watch": ["Check watch", KEY_T, 0, JOY_BUTTON_DPAD_UP, -1, 0.0],
	"hold_breath": ["Hold breath", KEY_SPACE, 0, JOY_BUTTON_LEFT_SHOULDER, -1, 0.0],
	"shotgun": ["Shotgun out / away", KEY_1, 0, JOY_BUTTON_DPAD_RIGHT, -1, 0.0],
	"fire": ["Fire", 0, MOUSE_BUTTON_LEFT, -1, JOY_AXIS_TRIGGER_RIGHT, 1.0],
	"pause": ["Pause", KEY_ESCAPE, 0, JOY_BUTTON_START, -1, 0.0],
}
## Not remappable (debug / fixed).
const FIXED_ACTIONS := {
	"debug_overlay": KEY_F3,
	"look_left": [JOY_AXIS_RIGHT_X, -1.0],
	"look_right": [JOY_AXIS_RIGHT_X, 1.0],
	"look_up": [JOY_AXIS_RIGHT_Y, -1.0],
	"look_down": [JOY_AXIS_RIGHT_Y, 1.0],
}

var data: Dictionary = DEFAULTS.duplicate()
## action -> {"key": int, "mouse": int}
var bindings: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()
	_build_input_map()
	apply()


func get_v(key: String) -> Variant:
	return data.get(key, DEFAULTS.get(key))


func set_v(key: String, value: Variant, save_now := true) -> void:
	data[key] = value
	apply()
	if save_now:
		save()


func reset_defaults() -> void:
	data = DEFAULTS.duplicate()
	bindings.clear()
	_build_input_map()
	apply()
	save()


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for k in DEFAULTS.keys():
		if cfg.has_section_key("settings", k):
			var v: Variant = cfg.get_value("settings", k)
			if typeof(v) == typeof(DEFAULTS[k]):
				data[k] = v
	if cfg.has_section("bindings"):
		for a in cfg.get_section_keys("bindings"):
			if ACTIONS.has(a):
				var b: Variant = cfg.get_value("bindings", a)
				if b is Dictionary:
					bindings[a] = b


func save() -> void:
	var cfg := ConfigFile.new()
	for k in data.keys():
		cfg.set_value("settings", k, data[k])
	for a in bindings.keys():
		cfg.set_value("bindings", a, bindings[a])
	cfg.save(PATH)


# ---------------------------------------------------------------- input map

func _build_input_map() -> void:
	for a in ACTIONS.keys():
		var spec: Array = ACTIONS[a]
		if InputMap.has_action(a):
			InputMap.erase_action(a)
		InputMap.add_action(a, 0.35)
		var b: Dictionary = bindings.get(a, {"key": spec[1], "mouse": spec[2]})
		if int(b.get("key", 0)) != 0:
			var ek := InputEventKey.new()
			ek.physical_keycode = int(b["key"]) as Key
			InputMap.action_add_event(a, ek)
		if int(b.get("mouse", 0)) != 0:
			var em := InputEventMouseButton.new()
			em.button_index = int(b["mouse"]) as MouseButton
			InputMap.action_add_event(a, em)
		if a == "crouch" and not bindings.has(a):
			var ec := InputEventKey.new()
			ec.physical_keycode = KEY_C
			InputMap.action_add_event(a, ec)
		if int(spec[3]) >= 0:
			var jb := InputEventJoypadButton.new()
			jb.button_index = int(spec[3]) as JoyButton
			InputMap.action_add_event(a, jb)
		if int(spec[4]) >= 0:
			var ja := InputEventJoypadMotion.new()
			ja.axis = int(spec[4]) as JoyAxis
			ja.axis_value = float(spec[5])
			InputMap.action_add_event(a, ja)
	for a in FIXED_ACTIONS.keys():
		if InputMap.has_action(a):
			InputMap.erase_action(a)
		InputMap.add_action(a, 0.2)
		var f: Variant = FIXED_ACTIONS[a]
		if f is Array:
			var ja2 := InputEventJoypadMotion.new()
			ja2.axis = int(f[0]) as JoyAxis
			ja2.axis_value = float(f[1])
			InputMap.action_add_event(a, ja2)
		else:
			var ek2 := InputEventKey.new()
			ek2.physical_keycode = int(f) as Key
			InputMap.action_add_event(a, ek2)


func rebind(action: String, event: InputEvent) -> bool:
	if not ACTIONS.has(action):
		return false
	var b := {"key": 0, "mouse": 0}
	if event is InputEventKey:
		b["key"] = int((event as InputEventKey).physical_keycode)
	elif event is InputEventMouseButton:
		b["mouse"] = int((event as InputEventMouseButton).button_index)
	else:
		return false
	bindings[action] = b
	_build_input_map()
	save()
	changed.emit()
	return true


func binding_text(action: String) -> String:
	if not InputMap.has_action(action):
		return "?"
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var pk := (ev as InputEventKey).physical_keycode
			var s := ""
			if DisplayServer.get_name() != "headless":
				s = OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(pk))
			if s == "":
				s = OS.get_keycode_string(pk)
			return s
		if ev is InputEventMouseButton:
			match (ev as InputEventMouseButton).button_index:
				MOUSE_BUTTON_LEFT: return "LMB"
				MOUSE_BUTTON_RIGHT: return "RMB"
				MOUSE_BUTTON_MIDDLE: return "MMB"
				_: return "Mouse %d" % (ev as InputEventMouseButton).button_index
	return "—"


# ---------------------------------------------------------------- apply

func apply() -> void:
	var win := get_window()
	if win != null and DisplayServer.get_name() != "headless":
		var want := Window.MODE_FULLSCREEN if bool(data["fullscreen"]) else Window.MODE_WINDOWED
		if win.mode != want and not OS.has_feature("editor_hint"):
			win.mode = want
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if bool(data["vsync"]) else DisplayServer.VSYNC_DISABLED)
	var vp := get_viewport()
	if vp != null:
		var q := int(data["quality"])
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = [0.6, 0.75, 0.85][clampi(q, 0, 2)]
		vp.positional_shadow_atlas_size = [1024, 2048, 4096][clampi(q, 0, 2)]
	_apply_bus("Master", float(data["vol_master"]))
	_apply_bus("SFX", float(data["vol_sfx"]))
	_apply_bus("Ambience", float(data["vol_ambience"]))
	_apply_bus("Voice", float(data["vol_voice"]))
	changed.emit()


func _apply_bus(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, v <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))


func shake_scale() -> float:
	return 0.25 if bool(data["reduce_shake"]) else 1.0


func flash_scale() -> float:
	return 0.3 if bool(data["reduce_flashing"]) else 1.0
