class_name Notebook
extends Control
## Vale's notebook: the only menu in the game, and it is a prop.
##
## The left-hand page of the first spread is tonight's case file. A find
## sketches itself in when Vale makes it. A find he has not made is a dashed
## blank, so he knows how many remain but not what they are. Hidden finds
## never get a blank. The pages after it hold what is in his coat, his notes,
## the pages he copied and every talk, to read again.
##
## Out of doors with the lantern snuffed, it cannot be read.

const PAGE := Vector2(452.0, 566.0)
const GUTTER := 46.0
const INK := Color(0.11, 0.09, 0.07)
const INK_SOFT := Color(0.30, 0.25, 0.19)
const PAPER_L := Color(0.73, 0.67, 0.54)
const PAPER_R := Color(0.76, 0.70, 0.57)
const ROW_H := 55.0

var is_open := false

var _spread := 0
var _pages: Array = []
var _dark := false
## Find id -> how much of its sketch has been drawn, 0 to 1.
var _drawn: Dictionary = {}
var _scratch := 0.0


func _ready() -> void:
	TitleCard.pin(self, 0.0, 0.0, 1.0, 1.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func open(dark: bool) -> void:
	_dark = dark
	_compose()
	_spread = clampi(_spread, 0, _spreads() - 1)
	is_open = true
	visible = true
	Assets.play("page", -6.0, 0.9)
	queue_redraw()


func close() -> void:
	is_open = false
	visible = false
	Assets.play("page", -10.0, 1.15)


func turn(by: int) -> void:
	var to := clampi(_spread + by, 0, _spreads() - 1)
	if to != _spread:
		_spread = to
		Assets.play("page", -8.0)
		queue_redraw()


func _spreads() -> int:
	# Spread 0 holds the case page and flow page 0. Each later spread holds two.
	return 1 + int(ceil(maxf(_pages.size() - 1, 0) / 2.0))


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("move_right") or event.is_action_pressed("ui_right"):
		turn(1)
	elif event.is_action_pressed("move_left") or event.is_action_pressed("ui_left"):
		turn(-1)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_open or _dark or _spread != 0:
		return
	# Sketches draw themselves in, one after another.
	for id: String in Story.at("nights.%d.finds" % Game.night, []):
		if Game.has_find(id) and float(_drawn.get(id, 0.0)) < 1.0:
			_drawn[id] = minf(float(_drawn.get(id, 0.0)) + delta * 0.9, 1.0)
			_scratch -= delta
			if _scratch <= 0.0:
				Assets.play("pencil", -14.0, randf_range(0.9, 1.1))
				_scratch = 0.5
			queue_redraw()
			break


# ---------------------------------------------------------------- the words

func _block(text: String, kind: String) -> Dictionary:
	return {"text": text, "kind": kind}


func _style(kind: String) -> Dictionary:
	match kind:
		"head":
			return {"font": Assets.serif(), "size": 17, "color": INK_SOFT, "gap": 8.0, "before": 16.0}
		"title":
			return {"font": Assets.serif_italic(), "size": 20, "color": INK_SOFT, "gap": 4.0, "before": 10.0}
		"small":
			return {"font": Assets.serif_italic(), "size": 17, "color": INK_SOFT, "gap": 8.0, "before": 0.0}
		_:
			return {"font": Assets.serif(), "size": 20, "color": INK, "gap": 7.0, "before": 0.0}


## Lay every block of text out into pages.
func _compose() -> void:
	var blocks: Array = []
	if not Game.carried.is_empty():
		blocks.append(_block(Story.text("ui.notebook_coat"), "head"))
		for id: String in Game.carried:
			blocks.append(_block(Story.text("finds.%s.name" % id), "body"))
	if not Game.notes.is_empty():
		blocks.append(_block(Story.text("ui.notebook_notes"), "head"))
		for n: Dictionary in Game.notes:
			blocks.append(_block(str(n["text"]), "body"))
	var copied: Array = []
	for id: String in Game.finds:
		for doc_id: String in Story.at("finds.%s.copied" % id, []):
			copied.append(doc_id)
	if not copied.is_empty():
		blocks.append(_block(Story.text("ui.notebook_copied"), "head"))
		for doc_id: String in copied:
			var doc: Dictionary = Story.at("docs." + doc_id, {})
			blocks.append(_block(str(doc.get("title", "")).capitalize(), "title"))
			blocks.append(_block(str(doc.get("text", "")), "body"))
			blocks.append(_block(str(doc.get("source", "")), "small"))
	var said: Array = []
	for t: Dictionary in Game.talk_log:
		if Story.opt("talks.%s.title" % t["id"]) != "":
			said.append(t)
	if not said.is_empty():
		blocks.append(_block(Story.text("ui.notebook_said"), "head"))
		for t: Dictionary in said:
			blocks.append(_block(Story.text("talks.%s.title" % t["id"]), "title"))
			for l: Dictionary in t["lines"]:
				var who := str(l.get("speaker", ""))
				if who == "NOTEBOOK":
					continue
				blocks.append(_block(("%s:  %s" % [who, l["text"]]) if who != "" else str(l["text"]), "body"))

	_pages = [[]]
	var y := 0.0
	for i in blocks.size():
		var b: Dictionary = blocks[i]
		var st := _style(b["kind"])
		var font: Font = st["font"]
		var h := font.get_multiline_string_size(b["text"], HORIZONTAL_ALIGNMENT_LEFT, PAGE.x, st["size"]).y
		var need: float = h + float(st["before"])
		# A heading never sits alone at the foot of a page.
		if b["kind"] in ["head", "title"]:
			need += 60.0
		if y > 0.0 and y + need > PAGE.y:
			_pages.append([])
			y = 0.0
		if y > 0.0:
			y += float(st["before"])
		(_pages[-1] as Array).append({"text": b["text"], "kind": b["kind"], "y": y})
		y += h + float(st["gap"])


# -------------------------------------------------------------- the drawing

func _draw() -> void:
	if not is_open:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.62))
	var book := Vector2(PAGE.x * 2.0 + GUTTER + 64.0, PAGE.y + 64.0)
	var origin := (size - book) * 0.5
	var left := origin + Vector2(32.0, 32.0)
	var right := left + Vector2(PAGE.x + GUTTER, 0.0)
	var k := 0.16 if _dark else 1.0
	# Cover, two pages and the shadow down the gutter.
	draw_rect(Rect2(origin - Vector2(8, 8), book + Vector2(16, 16)), Color(0.06, 0.045, 0.035))
	draw_rect(Rect2(origin, Vector2(book.x * 0.5, book.y)), _shade(PAPER_L, k))
	draw_rect(Rect2(origin + Vector2(book.x * 0.5, 0), Vector2(book.x * 0.5, book.y)), _shade(PAPER_R, k))
	for i in 6:
		var a := 0.20 - i * 0.03
		draw_rect(Rect2(origin + Vector2(book.x * 0.5 - 3.0 - i * 3.0, 0), Vector2(6.0 + i * 6.0, book.y)), Color(0, 0, 0, a * 0.35))
	if _dark:
		var f := Assets.serif_italic()
		draw_string(f, Vector2(0, size.y * 0.5 + book.y * 0.5 + 44.0), Story.text("ui.notebook_dark"), HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, Color(0.62, 0.62, 0.60))
		return
	if _spread == 0:
		_draw_case(left)
		_draw_flow(right, 0)
	else:
		_draw_flow(left, _spread * 2 - 1)
		_draw_flow(right, _spread * 2)
	var foot := Assets.serif_italic()
	if _spreads() > 1:
		draw_string(foot, Vector2(0, size.y * 0.5 + book.y * 0.5 + 44.0), "%s   %d / %d" % [Story.text("ui.notebook_turn"), _spread + 1, _spreads()], HORIZONTAL_ALIGNMENT_CENTER, size.x, 19, Color(0.62, 0.62, 0.60))


func _shade(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k)


func _draw_flow(at: Vector2, page: int) -> void:
	if page < 0 or page >= _pages.size():
		return
	for b: Dictionary in _pages[page]:
		var st := _style(b["kind"])
		var font: Font = st["font"]
		var text := str(b["text"])
		if b["kind"] == "head":
			text = " ".join(text.split(""))
			draw_line(at + Vector2(0, float(b["y"]) + 24.0), at + Vector2(PAGE.x, float(b["y"]) + 24.0), Color(INK_SOFT, 0.35), 1.0)
		draw_multiline_string(font, at + Vector2(0, float(b["y"]) + font.get_ascent(st["size"])), text, HORIZONTAL_ALIGNMENT_LEFT, PAGE.x, st["size"], -1, st["color"])


## Tonight's case file: the question, then one row for each find.
func _draw_case(at: Vector2) -> void:
	var serif := Assets.serif()
	var italic := Assets.serif_italic()
	var info: Dictionary = Story.at("nights.%d" % Game.night, {})
	draw_string(serif, at + Vector2(0, 22), str(info.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, PAGE.x, 22, INK)
	draw_line(at + Vector2(0, 32), at + Vector2(PAGE.x, 32), Color(INK_SOFT, 0.5), 1.0)
	draw_multiline_string(italic, at + Vector2(0, 58), str(info.get("question", "")), HORIZONTAL_ALIGNMENT_LEFT, PAGE.x, 19, -1, INK_SOFT)
	var y := 100.0
	for id: String in info.get("finds", []):
		var f: Dictionary = Story.at("finds." + id, {})
		var box := Rect2(at + Vector2(0, y), Vector2(74, ROW_H - 9.0))
		if Game.has_find(id):
			_draw_sketch(str(f.get("sketch", "")), box, float(_drawn.get(id, 0.0)))
			draw_string(serif, at + Vector2(92, y + 20), str(f.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, PAGE.x - 92, 20, INK)
			draw_string(italic, at + Vector2(92, y + 40), str(f.get("where", "")), HORIZONTAL_ALIGNMENT_LEFT, PAGE.x - 92, 16, INK_SOFT)
		elif str(f.get("tier", "")) != "hidden":
			_dashed_rect(box, Color(INK_SOFT, 0.55))
			draw_dashed_line(at + Vector2(92, y + 24), at + Vector2(PAGE.x - 40, y + 24), Color(INK_SOFT, 0.45), 1.0, 6.0)
		else:
			continue
		y += ROW_H


func _dashed_rect(r: Rect2, c: Color) -> void:
	var p := [r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)]
	for i in 4:
		draw_dashed_line(p[i], p[(i + 1) % 4], c, 1.0, 5.0)


## Pencil strokes for a find, in a unit square.
func _strokes(kind: String) -> Array:
	var out: Array = []
	match kind:
		"gouges":
			for i in 4:
				out.append([Vector2(0.22, 0.14 + i * 0.2), Vector2(0.78, 0.26 + i * 0.2)])
		"oilcloth":
			out.append([Vector2(0.3, 0.08), Vector2(0.62, 0.1), Vector2(0.7, 0.42), Vector2(0.6, 0.6), Vector2(0.68, 0.92), Vector2(0.46, 0.8), Vector2(0.36, 0.94), Vector2(0.4, 0.52), Vector2(0.28, 0.34), Vector2(0.3, 0.08)])
			out.append([Vector2(0.36, 0.18), Vector2(0.6, 0.2)])
		"coil":
			var c: Array = []
			for i in 33:
				var a := i / 8.0 * TAU
				c.append(Vector2(0.14 + i * 0.022, 0.5 + sin(a) * 0.3))
			out.append(c)
			out.append([Vector2(0.84, 0.3), Vector2(0.92, 0.2)])
		"prints":
			out.append(_oval(Vector2(0.32, 0.36), Vector2(0.17, 0.27), 12))
			out.append([Vector2(0.2, 0.72), Vector2(0.44, 0.72), Vector2(0.44, 0.92), Vector2(0.2, 0.92), Vector2(0.2, 0.72)])
			out.append(_oval(Vector2(0.74, 0.6), Vector2(0.09, 0.17), 10))
			out.append([Vector2(0.68, 0.34), Vector2(0.71, 0.3), Vector2(0.75, 0.33), Vector2(0.78, 0.29), Vector2(0.82, 0.34)])
		"scorch":
			out.append(_oval(Vector2(0.5, 0.5), Vector2(0.34, 0.4), 16))
			out.append(_oval(Vector2(0.5, 0.5), Vector2(0.22, 0.27), 9).slice(0, 7))
		"sheet":
			out.append([Vector2(0.2, 0.06), Vector2(0.8, 0.06), Vector2(0.8, 0.94), Vector2(0.2, 0.94), Vector2(0.2, 0.06)])
			for i in 4:
				out.append([Vector2(0.3, 0.26 + i * 0.16), Vector2(0.7 - (i % 2) * 0.12, 0.26 + i * 0.16)])
		"letter":
			out.append([Vector2(0.12, 0.2), Vector2(0.88, 0.2), Vector2(0.88, 0.84), Vector2(0.12, 0.84), Vector2(0.12, 0.2)])
			out.append([Vector2(0.12, 0.2), Vector2(0.5, 0.56), Vector2(0.88, 0.2)])
		"dent":
			out.append(_oval(Vector2(0.5, 0.52), Vector2(0.38, 0.26), 14))
			out.append(_oval(Vector2(0.5, 0.56), Vector2(0.24, 0.13), 8).slice(4, 9))
			for i in 4:
				out.append([Vector2(0.34 + i * 0.1, 0.44), Vector2(0.3 + i * 0.1, 0.6)])
		_:
			out.append(_oval(Vector2(0.5, 0.5), Vector2(0.3, 0.3), 10))
	return out


func _oval(centre: Vector2, r: Vector2, n: int) -> Array:
	var pts: Array = []
	for i in n + 1:
		var a := float(i) / n * TAU
		pts.append(centre + Vector2(cos(a) * r.x, sin(a) * r.y))
	return pts


func _draw_sketch(kind: String, box: Rect2, amount: float) -> void:
	var strokes := _strokes(kind)
	var total := 0
	for s: Array in strokes:
		total += s.size() - 1
	var budget := int(round(total * clampf(amount, 0.0, 1.0)))
	for s: Array in strokes:
		for i in s.size() - 1:
			if budget <= 0:
				return
			budget -= 1
			var a: Vector2 = box.position + (s[i] as Vector2) * box.size
			var b: Vector2 = box.position + (s[i + 1] as Vector2) * box.size
			draw_line(a, b, INK, 1.6, true)
