class_name Reader
extends Control
## A readable prop held up to the light: a station sheet, a letter, a page of
## a ledger. Dark ink on paper, three sentences at most, one key to put it down.

signal closed

var active := false

var _dim: ColorRect
var _page: ColorRect
var _title: Label
var _body: Label
var _source: Label
var _guard := 0.0


func _ready() -> void:
	TitleCard.pin(self, 0.0, 0.0, 1.0, 1.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.55)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	TitleCard.pin(_dim, 0.0, 0.0, 1.0, 1.0)
	_page = ColorRect.new()
	_page.color = Color(0.70, 0.64, 0.50)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_page)
	TitleCard.pin(_page, 0.27, 0.13, 0.73, 0.83)
	_title = _label(22, Assets.serif(), 0.08, 0.07, 0.92, 0.17)
	_body = _label(27, Assets.serif(), 0.10, 0.22, 0.90, 0.80)
	_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_source = _label(19, Assets.serif_italic(), 0.08, 0.83, 0.92, 0.95)
	_source.add_theme_color_override("font_color", Color(0.26, 0.21, 0.15))
	visible = false


func _label(font_size: int, font: Font, left: float, top: float, right: float, bottom: float) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color(0.10, 0.08, 0.06))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(l)
	TitleCard.pin(l, left, top, right, bottom)
	return l


## Hold up a document from "docs" in story.json and wait until it is put down.
func show_doc(doc: Dictionary) -> void:
	_title.text = " ".join(str(doc.get("title", "")).split(""))
	_body.text = str(doc.get("text", ""))
	_source.text = str(doc.get("source", ""))
	_page.rotation = deg_to_rad(randf_range(-1.2, 1.2))
	_page.pivot_offset = _page.size * 0.5
	visible = true
	active = true
	_guard = 0.35
	Assets.play("page", -8.0)
	await closed


func close() -> void:
	if not active:
		return
	active = false
	visible = false
	Assets.play("page", -12.0, 1.1)
	closed.emit()


func _process(delta: float) -> void:
	_guard = maxf(_guard - delta, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event.is_action_pressed("advance") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if _guard <= 0.0:
			close()
