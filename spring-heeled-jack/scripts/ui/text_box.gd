class_name TextBox
extends Control
## Nobody in this game speaks aloud. Every line is read: the speaker's name in
## small capitals, one short line at a time, a key press between lines.
##
## Speakers: a name, "NOTEBOOK" for Vale's private thoughts, or "" for a
## stage direction such as (Lydia hums a street cry she has never heard.).

signal finished

const CHARS_PER_SECOND := 42.0

var active := false

var _name: Label
var _text: Label
var _mark: Label
var _lines: Array = []
var _index := 0
var _shown := 0.0
var _blip := 0.0


func _ready() -> void:
	TitleCard.pin(self, 0.0, 0.0, 1.0, 1.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name = _label(20, 0.765, 0.805)
	_name.add_theme_color_override("font_color", Color(0.80, 0.66, 0.40))
	_text = _label(30, 0.81, 0.96)
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_mark = _label(18, 0.945, 0.985)
	_mark.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	_mark.text = "·"
	visible = false


func _label(size: int, top: float, bottom: float) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", Assets.serif())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	TitleCard.pin(l, 0.14, top, 0.86, bottom)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


## Show a list of {speaker, text} lines and wait for the last key press.
func run(lines: Array) -> void:
	if lines.is_empty():
		return
	_lines = lines
	_index = 0
	active = true
	visible = true
	_show_line()
	await finished


func _show_line() -> void:
	var line: Dictionary = _lines[_index]
	var speaker := str(line.get("speaker", ""))
	var txt := str(line.get("text", ""))
	_text.add_theme_font_override("font", Assets.serif())
	_text.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	if speaker == "NOTEBOOK":
		# Vale's thoughts: italic, the colour of paper.
		_name.text = ""
		_text.add_theme_font_override("font", Assets.serif_italic())
		_text.add_theme_color_override("font_color", Assets.PAPER)
		Assets.play("page", -14.0)
	elif speaker == "":
		_name.text = ""
		_text.add_theme_font_override("font", Assets.serif_italic())
		_text.add_theme_color_override("font_color", Color(0.72, 0.72, 0.70))
	else:
		_name.text = _spaced(speaker)
	_text.text = txt
	_text.visible_characters = 0
	_shown = 0.0
	_mark.visible = false


## Letter-spaced capitals stand in for small caps.
func _spaced(s: String) -> String:
	return " ".join(s.to_upper().split(""))


func _process(delta: float) -> void:
	if not active:
		return
	var total := _text.text.length()
	if _text.visible_characters < total:
		_shown += delta * CHARS_PER_SECOND
		_text.visible_characters = mini(int(_shown), total)
		_blip -= delta
		if _blip <= 0.0 and _name.text != "":
			Assets.play("blip", -22.0, randf_range(0.92, 1.08))
			_blip = 0.07
	else:
		_mark.visible = fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.6


func _unhandled_input(event: InputEvent) -> void:
	if not active or not event.is_action_pressed("advance"):
		return
	get_viewport().set_input_as_handled()
	advance()


func advance() -> void:
	if not active:
		return
	if _text.visible_characters < _text.text.length():
		_text.visible_characters = _text.text.length()
		_shown = float(_text.text.length())
		return
	_index += 1
	if _index >= _lines.size():
		active = false
		visible = false
		finished.emit()
	else:
		_show_line()
