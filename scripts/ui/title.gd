extends Control
## Title card and main menu. Dry, typed, "based on a true account".

var _menu: VBoxContainer
var _hum: AudioStreamPlayer
var _continue: Button


func _ready() -> void:
	Hud.set_gameplay(false)
	Hud.set_black(false)
	Hud.clear_card()
	Narration.stop()
	var bg := ColorRect.new()
	bg.color = Color(0.012, 0.013, 0.016)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var title := Label.new()
	title.text = "H A R L A N   R O A D"
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color(0.86, 0.84, 0.78))
	title.anchor_left = 0.08
	title.anchor_top = 0.2
	title.anchor_right = 0.95
	add_child(title)

	var sub := Label.new()
	sub.text = "The following is based on a true account.\nCalder County, West Virginia.  Late October."
	sub.add_theme_font_size_override("font_size", 17)
	sub.add_theme_color_override("font_color", Color(0.62, 0.62, 0.58))
	sub.anchor_left = 0.083
	sub.anchor_top = 0.34
	sub.anchor_right = 0.9
	add_child(sub)

	var rule := ColorRect.new()
	rule.color = Color(0.5, 0.1, 0.08, 0.9)
	rule.anchor_left = 0.083
	rule.anchor_right = 0.083
	rule.anchor_top = 0.315
	rule.anchor_bottom = 0.315
	rule.offset_right = 64
	rule.offset_bottom = 2
	add_child(rule)

	_menu = VBoxContainer.new()
	_menu.anchor_left = 0.083
	_menu.anchor_top = 0.56
	_menu.add_theme_constant_override("separation", 6)
	add_child(_menu)
	_button("Begin", _on_begin)
	_continue = _button("Continue", _on_continue)
	_continue.disabled = not Game.has_save()
	_button("Settings", func() -> void: Hud.open_settings())
	_button("Quit", func() -> void: Game.quit(0))
	(_menu.get_child(0) as Button).grab_focus()

	var foot := Label.new()
	foot.text = "Names have been changed.  Headphones recommended."
	# the night ends three ways; say how many of them this player has been told
	var seen := Game.endings_seen().size()
	if seen > 0:
		foot.text += "      Accounts on file: %d of 3." % mini(seen, 3)
	foot.add_theme_font_size_override("font_size", 13)
	foot.add_theme_color_override("font_color", Color(0.4, 0.4, 0.38))
	foot.anchor_left = 0.083
	foot.anchor_top = 0.93
	add_child(foot)

	_hum = Sfx.loop("amb_title_hum_loop", -14.0, "Ambience", self)
	Hud.menu_closed.connect(_on_menu_closed)


func _on_menu_closed() -> void:
	if is_inside_tree() and _menu.get_child_count() > 0:
		(_menu.get_child(2) as Button).grab_focus()


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(260, 36)
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", Color(0.75, 0.74, 0.7))
	b.add_theme_color_override("font_hover_color", Color(1, 0.97, 0.9))
	b.add_theme_color_override("font_focus_color", Color(1, 0.97, 0.9))
	b.add_theme_color_override("font_disabled_color", Color(0.3, 0.3, 0.3))
	b.pressed.connect(cb)
	_menu.add_child(b)
	return b


func _on_begin() -> void:
	Game.reset_run()
	Game.clear_save()
	_start()


func _on_continue() -> void:
	if Game.load_save():
		_start()


func _start() -> void:
	await Hud.fade_out(1.2)
	var scene := Game.SCENE_WORLD if ResourceLoader.exists(Game.SCENE_WORLD) else Game.SCENE_TEST_ROOM
	Game.goto_scene(scene)
