class_name TitleCard
extends Control
## White serif text on black. Every night opens on one, and the game ends on one.

var _title: Label
var _sub: Label
var _back: ColorRect


## Pin a control to a fraction of its parent, with no offsets.
static func pin(c: Control, left: float, top: float, right: float, bottom: float) -> void:
	# Far sides first: an anchor cannot be set past its opposite.
	c.set_anchor_and_offset(SIDE_RIGHT, right, 0.0)
	c.set_anchor_and_offset(SIDE_BOTTOM, bottom, 0.0)
	c.set_anchor_and_offset(SIDE_LEFT, left, 0.0)
	c.set_anchor_and_offset(SIDE_TOP, top, 0.0)


func _ready() -> void:
	pin(self, 0.0, 0.0, 1.0, 1.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back = ColorRect.new()
	_back.color = Color.BLACK
	add_child(_back)
	pin(_back, 0.0, 0.0, 1.0, 1.0)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = _label(46, 0.30, 0.50)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_sub = _label(24, 0.53, 0.90)
	_sub.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_sub.add_theme_color_override("font_color", Color(0.78, 0.78, 0.76))
	visible = false


func _label(size: int, top: float, bottom: float) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", Assets.serif())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	pin(l, 0.12, top, 0.88, bottom)
	return l


## Black, then the words, then black again. The caller fades the picture in after.
func show_card(card: Dictionary, hold := 3.2) -> void:
	_title.text = str(card.get("title", ""))
	_sub.text = str(card.get("sub", ""))
	_title.modulate.a = 0.0
	_sub.modulate.a = 0.0
	_back.modulate.a = 1.0
	visible = true
	var t := create_tween()
	t.tween_property(_title, "modulate:a", 1.0, 0.9)
	t.tween_property(_sub, "modulate:a", 1.0, 0.7)
	t.tween_interval(hold)
	t.tween_property(_title, "modulate:a", 0.0, 0.8)
	t.parallel().tween_property(_sub, "modulate:a", 0.0, 0.8)
	t.tween_interval(0.4)
	await t.finished


## Lift the black off whatever is underneath.
func clear(seconds := 0.0) -> void:
	if seconds > 0.0:
		var t := create_tween()
		t.tween_property(_back, "modulate:a", 0.0, seconds)
		await t.finished
	visible = false


## Fade whatever is on screen down to black.
func fade_black(seconds := 1.0) -> void:
	_title.text = ""
	_sub.text = ""
	_back.modulate.a = 0.0
	visible = true
	var t := create_tween()
	t.tween_property(_back, "modulate:a", 1.0, seconds)
	await t.finished


## A hard cut to black, with no words.
func black() -> void:
	_title.text = ""
	_sub.text = ""
	_back.modulate.a = 1.0
	visible = true
