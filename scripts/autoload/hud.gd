extends Node
## All screen-space presentation: VHS pass, prompts, subtitles, objective line, fades,
## title cards, phone, watch, pause + settings menus, debug overlay. Autoload: Hud.

signal menu_closed

const PhoneUI := preload("res://scripts/ui/phone.gd")
const WatchUI := preload("res://scripts/ui/watch.gd")
const SettingsMenu := preload("res://scripts/ui/settings_menu.gd")

var layer_diegetic: CanvasLayer
var layer_vhs: CanvasLayer
var layer_ui: CanvasLayer
var layer_fade: CanvasLayer
var layer_menu: CanvasLayer

var vhs_rect: ColorRect
var vhs_mat: ShaderMaterial
var prompt_label: Label
var subtitle_label: Label
var objective_label: Label
var debug_label: Label
var fade_rect: ColorRect
var card_label: Label
var dot: ColorRect

var phone: Control
var watch: Control
var pause_panel: Control
var settings_menu: Control

var objective_text := ""
var clock_text := "7:40 PM"
var signal_bars := 1
var tension := 0.0
var _glitch := 0.0
var _objective_tween: Tween
var _fade_tween: Tween
var _sub_id := ""
var debug_on := false
var debug_provider: Callable
var gameplay_active := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer_diegetic = _layer(2)
	layer_vhs = _layer(5)
	layer_ui = _layer(10)
	layer_fade = _layer(12)
	layer_menu = _layer(20)
	_build_vhs()
	_build_ui()
	_build_fade()
	phone = PhoneUI.new()
	layer_diegetic.add_child(phone)
	watch = WatchUI.new()
	layer_diegetic.add_child(watch)
	_build_pause()
	Settings.changed.connect(_apply_settings)
	Narration.line_started.connect(_on_line_started)
	Narration.line_finished.connect(_on_line_finished)
	_apply_settings()


func _layer(n: int) -> CanvasLayer:
	var l := CanvasLayer.new()
	l.layer = n
	add_child(l)
	return l


func _full(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE


# ---------------------------------------------------------------- VHS

func _build_vhs() -> void:
	vhs_rect = ColorRect.new()
	_full(vhs_rect)
	vhs_mat = ShaderMaterial.new()
	vhs_mat.shader = load("res://shaders/vhs.gdshader")
	vhs_rect.material = vhs_mat
	layer_vhs.add_child(vhs_rect)


func _apply_settings() -> void:
	if vhs_mat == null:
		return
	var k := float(Settings.get_v("vhs_intensity")) if bool(Settings.get_v("vhs_enabled")) else 0.0
	vhs_mat.set_shader_parameter("intensity", k)
	vhs_mat.set_shader_parameter("brightness", float(Settings.get_v("brightness")))
	vhs_mat.set_shader_parameter("flash_scale", Settings.flash_scale())
	var fs: int = [17, 21, 27][clampi(int(Settings.get_v("subtitle_size")), 0, 2)]
	if subtitle_label != null:
		subtitle_label.add_theme_font_size_override("font_size", fs)


func set_tension(v: float) -> void:
	tension = clampf(v, 0.0, 1.0)


## One-shot tracking glitch (0..1 strength).
func glitch(strength := 1.0) -> void:
	_glitch = maxf(_glitch, strength)


func _process(delta: float) -> void:
	_glitch = maxf(0.0, _glitch - delta * 2.2)
	vhs_mat.set_shader_parameter("tension", tension)
	vhs_mat.set_shader_parameter("glitch", _glitch)
	if debug_on and debug_label.visible:
		var txt := "fps %d  draw %d  prim %d\n" % [Engine.get_frames_per_second(),
			int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))]
		if debug_provider.is_valid():
			txt += String(debug_provider.call())
		debug_label.text = txt


# ---------------------------------------------------------------- UI widgets

func _label(size: int, color := Color(0.92, 0.9, 0.84)) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_ui() -> void:
	# centre dot: appears only when something can be interacted with
	dot = ColorRect.new()
	dot.color = Color(0.9, 0.88, 0.8, 0.75)
	dot.custom_minimum_size = Vector2(4, 4)
	dot.size = Vector2(4, 4)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.position -= Vector2(2, 2)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.visible = false
	layer_ui.add_child(dot)

	prompt_label = _label(17)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.anchor_left = 0.2
	prompt_label.anchor_right = 0.8
	prompt_label.anchor_top = 0.56
	prompt_label.anchor_bottom = 0.62
	prompt_label.visible = false
	layer_ui.add_child(prompt_label)

	subtitle_label = _label(21)
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle_label.anchor_left = 0.14
	subtitle_label.anchor_right = 0.86
	subtitle_label.anchor_top = 0.72
	subtitle_label.anchor_bottom = 0.93
	subtitle_label.visible = false
	layer_fade.add_child(subtitle_label)   # above fades so failure fragments stay readable
	subtitle_label.z_index = 5

	objective_label = _label(16, Color(0.85, 0.84, 0.78))
	objective_label.anchor_left = 0.035
	objective_label.anchor_top = 0.05
	objective_label.anchor_right = 0.6
	objective_label.modulate.a = 0.0
	layer_ui.add_child(objective_label)

	debug_label = _label(13, Color(0.6, 1.0, 0.6))
	debug_label.anchor_left = 0.01
	debug_label.anchor_top = 0.12
	debug_label.visible = false
	layer_ui.add_child(debug_label)


func set_prompt(text: String) -> void:
	if text == "":
		prompt_label.visible = false
		dot.visible = false
		return
	prompt_label.text = text
	prompt_label.visible = true
	dot.visible = true


func _on_line_started(id: String, speaker: String, text: String) -> void:
	_sub_id = id
	if not bool(Settings.get_v("subtitles")):
		subtitle_label.visible = false
		return
	var col := Color(0.93, 0.9, 0.82)
	var shown := text
	match speaker:
		"", "NARRATOR":
			col = Color(0.96, 0.93, 0.84)
		"RADIO":
			col = Color(0.72, 0.9, 0.78)
			shown = "[radio]  " + text
		_:
			shown = speaker.capitalize() + ":  " + text
	subtitle_label.add_theme_color_override("font_color", col)
	subtitle_label.text = shown
	subtitle_label.visible = true


func _on_line_finished(id: String) -> void:
	if id == "" or id == _sub_id:
		subtitle_label.visible = false


## Show the current objective briefly; it stays available on the phone.
func set_objective(text: String) -> void:
	objective_text = text
	if phone != null:
		phone.call("set_reminder", text)
	if _objective_tween != null:
		_objective_tween.kill()
	if text == "":
		objective_label.modulate.a = 0.0
		return
	objective_label.text = text
	_objective_tween = create_tween()
	_objective_tween.tween_property(objective_label, "modulate:a", 1.0, 0.8)
	_objective_tween.tween_interval(6.0)
	_objective_tween.tween_property(objective_label, "modulate:a", 0.0, 2.0)


# ---------------------------------------------------------------- fades / cards

func _build_fade() -> void:
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0, 0, 0, 0)
	_full(fade_rect)
	layer_fade.add_child(fade_rect)
	card_label = _label(26, Color(0.88, 0.86, 0.8))
	card_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	card_label.anchor_left = 0.15
	card_label.anchor_right = 0.85
	card_label.anchor_top = 0.3
	card_label.anchor_bottom = 0.7
	card_label.modulate.a = 0.0
	layer_fade.add_child(card_label)


func is_black() -> bool:
	return fade_rect.color.a > 0.98


func fade_out(dur := 1.0) -> void:
	await _fade_to(1.0, dur)


func fade_in(dur := 1.0) -> void:
	await _fade_to(0.0, dur)


func set_black(on: bool) -> void:
	if _fade_tween != null:
		_fade_tween.kill()
	fade_rect.color.a = 1.0 if on else 0.0


func _fade_to(a: float, dur: float) -> void:
	if _fade_tween != null:
		_fade_tween.kill()
	if Game.fast or dur <= 0.0:
		fade_rect.color.a = a
		await get_tree().process_frame
		return
	_fade_tween = create_tween()
	_fade_tween.tween_property(fade_rect, "color:a", a, dur)
	await _fade_tween.finished


## Text card on black (title cards, "twenty minutes later"). Screen should already be black.
func card(text: String, hold := 3.0, size := 26) -> void:
	card_label.text = text
	card_label.add_theme_font_size_override("font_size", size)
	if Game.fast:
		await get_tree().process_frame
		return
	var tw := create_tween()
	tw.tween_property(card_label, "modulate:a", 1.0, 1.0)
	tw.tween_interval(hold)
	tw.tween_property(card_label, "modulate:a", 0.0, 1.0)
	await tw.finished


func clear_card() -> void:
	card_label.modulate.a = 0.0


# ---------------------------------------------------------------- phone / watch

func set_clock(text: String) -> void:
	clock_text = text
	phone.call("set_clock", text)
	watch.call("set_clock", text)


func set_signal(bars: int) -> void:
	signal_bars = bars
	phone.call("set_signal", bars)


func add_message(sender: String, text: String, incoming := true, failed := false) -> void:
	phone.call("add_message", sender, text, incoming, failed)
	if incoming and gameplay_active:
		Sfx.play("phone_buzz", -8.0)


func clear_messages() -> void:
	phone.call("clear_messages")


func toggle_phone() -> void:
	phone.call("set_raised", not bool(phone.get("raised")))


func lower_phone() -> void:
	phone.call("set_raised", false)


func show_watch(on: bool) -> void:
	watch.call("set_raised", on)


# ---------------------------------------------------------------- pause / menus

func _build_pause() -> void:
	pause_panel = Control.new()
	pause_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_panel.visible = false
	layer_menu.add_child(pause_panel)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pause_panel.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(300, 0)
	box.position = Vector2(-150, -120)
	box.add_theme_constant_override("separation", 10)
	pause_panel.add_child(box)
	var title := _label(24)
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	box.add_child(_menu_button("Resume", close_pause))
	box.add_child(_menu_button("Settings", func() -> void: open_settings()))
	box.add_child(_menu_button("Reload checkpoint", func() -> void:
		close_pause()
		if Game.story != null and Game.story.has_method("reload_checkpoint"):
			Game.story.call("reload_checkpoint")))
	box.add_child(_menu_button("Quit to title", func() -> void:
		close_pause()
		Game.goto_scene(Game.SCENE_TITLE)))
	settings_menu = SettingsMenu.new()
	settings_menu.visible = false
	layer_menu.add_child(settings_menu)
	settings_menu.connect("closed", _on_settings_closed)


func _menu_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 40)
	b.pressed.connect(cb)
	return b


func in_menu() -> bool:
	return pause_panel.visible or settings_menu.visible


func open_pause() -> void:
	if not gameplay_active:
		return
	pause_panel.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	(pause_panel.get_child(1).get_child(1) as Button).grab_focus()


func close_pause() -> void:
	pause_panel.visible = false
	settings_menu.visible = false
	get_tree().paused = false
	if gameplay_active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	menu_closed.emit()


func open_settings() -> void:
	settings_menu.call("open")


func _on_settings_closed() -> void:
	if pause_panel.visible:
		(pause_panel.get_child(1).get_child(2) as Button).grab_focus()
	menu_closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if settings_menu.visible:
			settings_menu.call("close")
		elif pause_panel.visible:
			close_pause()
		elif gameplay_active:
			open_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("debug_overlay") and OS.is_debug_build():
		debug_on = not debug_on
		debug_label.visible = debug_on


## Called by scenes when gameplay starts/stops (captures the mouse, enables pause).
func set_gameplay(on: bool) -> void:
	gameplay_active = on
	if not on:
		set_prompt("")
		lower_phone()
		show_watch(false)
		set_objective("")
		set_tension(0.0)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
