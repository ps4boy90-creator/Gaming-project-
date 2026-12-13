class_name TopicMenu
extends Control
## A short list to choose from: the questions Vale can put to a witness, and
## the two words on the title screen. Up and down to move, the advance key to
## choose. Like every other line in the game, it is only text.

signal picked(index: int)

var active := false

var _box: VBoxContainer
var _rows: Array[Label] = []
var _options: Array = []
var _index := 0


func _ready() -> void:
	TitleCard.pin(self, 0.0, 0.0, 1.0, 1.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = VBoxContainer.new()
	_box.alignment = BoxContainer.ALIGNMENT_END
	_box.add_theme_constant_override("separation", 4)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	visible = false


## Show the options and wait for one. Returns its index.
func ask(options: Array, middle := false) -> int:
	_options = options
	_index = 0
	for r in _rows:
		r.queue_free()
	_rows.clear()
	if middle:
		TitleCard.pin(_box, 0.25, 0.40, 0.75, 0.62)
		_box.alignment = BoxContainer.ALIGNMENT_CENTER
	else:
		TitleCard.pin(_box, 0.14, 0.60, 0.86, 0.96)
		_box.alignment = BoxContainer.ALIGNMENT_END
	for o in options:
		var l := Label.new()
		l.add_theme_font_override("font", Assets.serif_italic())
		l.add_theme_font_size_override("font_size", 28)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
		l.add_theme_constant_override("outline_size", 8)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.text = str(o)
		_box.add_child(l)
		_rows.append(l)
	_paint()
	visible = true
	# A beat, so the key that opened the list does not also choose from it.
	await get_tree().create_timer(0.15).timeout
	active = true
	var i: int = await picked
	return i


func _paint() -> void:
	for i in _rows.size():
		var on := i == _index
		_rows[i].text = ("›  %s  ‹" % _options[i]) if on else str(_options[i])
		_rows[i].add_theme_color_override("font_color", Color(0.97, 0.94, 0.86) if on else Color(0.60, 0.58, 0.54))


func move(by: int) -> void:
	if not active or _options.is_empty():
		return
	_index = posmod(_index + by, _options.size())
	Assets.play("blip", -20.0, 0.8)
	_paint()


## Choose a row. With no argument, the row the marker is on.
func choose(index := -1) -> void:
	if not active:
		return
	if index >= 0:
		_index = clampi(index, 0, _options.size() - 1)
	active = false
	visible = false
	picked.emit(_index)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event.is_action_pressed("move_forward") or event.is_action_pressed("ui_up"):
		move(-1)
	elif event.is_action_pressed("move_back") or event.is_action_pressed("ui_down"):
		move(1)
	elif event.is_action_pressed("advance"):
		choose()
	else:
		return
	get_viewport().set_input_as_handled()
