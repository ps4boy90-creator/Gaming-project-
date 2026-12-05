extends Control
## Settings menu: graphics, VHS, brightness, FOV, mouse, audio, subtitles, accessibility,
## and key remapping. Built in code; works with mouse, keyboard and gamepad focus.

signal closed

var _rows: VBoxContainer
var _rebind_action := ""
var _rebind_button: Button
var _bind_buttons: Dictionary = {}
var _first: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.86)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + s, 220)
	margin.add_theme_constant_override("margin_top", 40)
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	margin.add_child(outer)
	var title := Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", 24)
	outer.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	outer.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows)

	_section("Picture")
	_first = _option("Graphics quality", "quality", ["Low", "Medium", "High"])
	_check("Fullscreen", "fullscreen")
	_check("V-Sync", "vsync")
	_check("VHS effect", "vhs_enabled")
	_slider("VHS intensity", "vhs_intensity", 0.0, 1.0, 0.05)
	_slider("Brightness", "brightness", 0.6, 1.6, 0.05)
	_slider("Field of view", "fov", 60.0, 95.0, 1.0)
	_section("Controls")
	_slider("Mouse sensitivity", "mouse_sens", 0.05, 1.0, 0.01)
	_check("Invert Y", "invert_y")
	_section("Sound")
	_slider("Master volume", "vol_master", 0.0, 1.0, 0.05)
	_slider("Effects volume", "vol_sfx", 0.0, 1.0, 0.05)
	_slider("Ambience volume", "vol_ambience", 0.0, 1.0, 0.05)
	_slider("Voice volume", "vol_voice", 0.0, 1.0, 0.05)
	_section("Subtitles and accessibility")
	_check("Subtitles", "subtitles")
	_option("Subtitle size", "subtitle_size", ["Small", "Medium", "Large"])
	_check("Reduce flashing", "reduce_flashing")
	_check("Reduce screen shake", "reduce_shake")
	_section("Key bindings (click, then press a key or mouse button)")
	for a in Settings.ACTIONS.keys():
		_bind_row(a)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	outer.add_child(bottom)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(160, 38)
	back.pressed.connect(close)
	bottom.add_child(back)
	var reset := Button.new()
	reset.text = "Reset to defaults"
	reset.custom_minimum_size = Vector2(200, 38)
	reset.pressed.connect(func() -> void:
		Settings.reset_defaults()
		_rebuild())
	bottom.add_child(reset)


func _rebuild() -> void:
	var was_visible := visible
	for c in get_children():
		c.queue_free()
	_bind_buttons.clear()
	await get_tree().process_frame
	_ready()
	visible = was_visible
	if visible and _first != null:
		_first.grab_focus()


func open() -> void:
	visible = true
	if _first != null:
		_first.grab_focus()


func close() -> void:
	_rebind_action = ""
	visible = false
	closed.emit()


func _section(text: String) -> void:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color(0.6, 0.62, 0.6))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 8)
	_rows.add_child(sp)
	_rows.add_child(l)
	_rows.add_child(HSeparator.new())


func _row(text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(300, 0)
	h.add_child(l)
	_rows.add_child(h)
	return h


func _slider(text: String, key: String, lo: float, hi: float, step: float) -> Control:
	var h := _row(text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(Settings.get_v(key))
	s.custom_minimum_size = Vector2(320, 24)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var val := Label.new()
	val.custom_minimum_size = Vector2(60, 0)
	val.text = _fmt(s.value, step)
	s.value_changed.connect(func(v: float) -> void:
		Settings.set_v(key, v, false)
		val.text = _fmt(v, step))
	s.drag_ended.connect(func(_c: bool) -> void: Settings.save())
	s.focus_exited.connect(func() -> void: Settings.save())
	h.add_child(s)
	h.add_child(val)
	return s


func _fmt(v: float, step: float) -> String:
	return str(int(v)) if step >= 1.0 else "%.2f" % v


func _check(text: String, key: String) -> Control:
	var h := _row(text)
	var c := CheckButton.new()
	c.button_pressed = bool(Settings.get_v(key))
	c.toggled.connect(func(on: bool) -> void: Settings.set_v(key, on))
	h.add_child(c)
	return c


func _option(text: String, key: String, items: Array) -> Control:
	var h := _row(text)
	var o := OptionButton.new()
	for it in items:
		o.add_item(String(it))
	o.selected = int(Settings.get_v(key))
	o.custom_minimum_size = Vector2(180, 0)
	o.item_selected.connect(func(i: int) -> void: Settings.set_v(key, i))
	h.add_child(o)
	return o


func _bind_row(action: String) -> void:
	var h := _row(String(Settings.ACTIONS[action][0]))
	var b := Button.new()
	b.text = Settings.binding_text(action)
	b.custom_minimum_size = Vector2(180, 30)
	b.pressed.connect(func() -> void:
		_rebind_action = action
		_rebind_button = b
		b.text = "press a key…")
	h.add_child(b)
	_bind_buttons[action] = b


func _input(event: InputEvent) -> void:
	if not visible or _rebind_action == "":
		return
	var ok := false
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).physical_keycode == KEY_ESCAPE:
			_rebind_button.text = Settings.binding_text(_rebind_action)
			_rebind_action = ""
			get_viewport().set_input_as_handled()
			return
		ok = Settings.rebind(_rebind_action, event)
	elif event is InputEventMouseButton and event.pressed:
		ok = Settings.rebind(_rebind_action, event)
	if ok:
		_rebind_button.text = Settings.binding_text(_rebind_action)
		_rebind_action = ""
		get_viewport().set_input_as_handled()
