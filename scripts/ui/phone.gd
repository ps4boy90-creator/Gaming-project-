extends Control
## Diegetic phone: slides up from the bottom of the frame. Clock, signal, one message
## thread, and Eli's own reminder note (the current objective).

var raised := false
var _panel: PanelContainer
var _clock: Label
var _signal: Label
var _thread: VBoxContainer
var _reminder: Label
var _tween: Tween
var _msgs: Array = []
const W := 300.0
const H := 520.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.035, 0.04)
	sb.set_corner_radius_all(26)
	sb.set_border_width_all(6)
	sb.border_color = Color(0.008, 0.008, 0.01)
	sb.set_content_margin_all(18)
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_size = 12
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.custom_minimum_size = Vector2(W, H)
	_panel.size = Vector2(W, H)
	_panel.rotation_degrees = -4.0
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	_clock = _lab(15, Color(0.85, 0.87, 0.9))
	_clock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_clock)
	_signal = _lab(13, Color(0.7, 0.72, 0.75))
	top.add_child(_signal)
	var sep := HSeparator.new()
	v.add_child(sep)
	var head := _lab(13, Color(0.55, 0.58, 0.62))
	head.text = "Messages"
	v.add_child(head)
	_thread = VBoxContainer.new()
	_thread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_thread.alignment = BoxContainer.ALIGNMENT_END
	_thread.add_theme_constant_override("separation", 6)
	v.add_child(_thread)
	v.add_child(HSeparator.new())
	var rh := _lab(12, Color(0.55, 0.58, 0.62))
	rh.text = "Note to self"
	v.add_child(rh)
	_reminder = _lab(15, Color(0.95, 0.9, 0.7))
	_reminder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reminder.custom_minimum_size = Vector2(W - 50, 44)
	v.add_child(_reminder)
	set_clock("7:40 PM")
	set_signal(1)
	_place(0.0)
	get_viewport().size_changed.connect(func() -> void: _place(1.0 if raised else 0.0))


func _lab(size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _place(t: float) -> void:
	var vs := get_viewport_rect().size
	var x := vs.x * 0.62
	var y_down := vs.y + 30.0
	var y_up := vs.y - H + 40.0
	_panel.position = Vector2(x, lerpf(y_down, y_up, t))
	_panel.visible = t > 0.001


func set_raised(on: bool) -> void:
	if raised == on:
		return
	raised = on
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_method(_place, 0.0 if on else 1.0, 1.0 if on else 0.0, 0.3)


func set_clock(text: String) -> void:
	_clock.text = text


func set_signal(bars: int) -> void:
	_signal.text = "No service" if bars <= 0 else "▂ 1 bar  LTE"


func set_reminder(text: String) -> void:
	_reminder.text = text


func clear_messages() -> void:
	_msgs.clear()
	for c in _thread.get_children():
		c.queue_free()


func add_message(sender: String, text: String, incoming: bool, failed: bool) -> void:
	_msgs.append([sender, text, incoming, failed])
	var bubble := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.14, 0.16) if incoming else Color(0.10, 0.22, 0.34)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(8)
	bubble.add_theme_stylebox_override("panel", sb)
	bubble.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if incoming else Control.SIZE_SHRINK_END
	var l := _lab(13, Color(0.9, 0.9, 0.9))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(200, 0)
	var t := (sender + ": " if incoming else "") + text
	if failed:
		t += "\n! Not delivered"
		l.add_theme_color_override("font_color", Color(0.95, 0.6, 0.55))
	l.text = t
	bubble.add_child(l)
	_thread.add_child(bubble)
	while _thread.get_child_count() > 5:
		var first := _thread.get_child(0)
		_thread.remove_child(first)
		first.queue_free()
