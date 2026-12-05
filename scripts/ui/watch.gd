extends Control
## Diegetic wristwatch: hold the watch key to glance at it.

var raised := false
var _t := 0.0
var _hour := 7.0
var _minute := 40.0
var _tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func set_clock(text: String) -> void:
	# "7:40 PM"
	var parts := text.split(" ")
	var hm := parts[0].split(":")
	if hm.size() == 2:
		_hour = float(hm[0].to_int() % 12)
		_minute = float(hm[1].to_int())
	queue_redraw()


func set_raised(on: bool) -> void:
	if raised == on:
		return
	raised = on
	if _tween != null:
		_tween.kill()
	visible = true
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_method(func(v: float) -> void:
		_t = v
		queue_redraw(), _t, 1.0 if on else 0.0, 0.25)
	if not on:
		_tween.tween_callback(func() -> void: visible = false)


func _draw() -> void:
	if _t <= 0.001:
		return
	var vs := get_viewport_rect().size
	var c := Vector2(vs.x * 0.24, lerpf(vs.y + 160.0, vs.y - 120.0, _t))
	# forearm + strap
	draw_set_transform(c, -0.35, Vector2.ONE)
	draw_rect(Rect2(-80, -30, 160, 420), Color(0.30, 0.22, 0.17))          # sleeve/arm
	draw_rect(Rect2(-84, -44, 168, 88), Color(0.07, 0.06, 0.05))           # strap
	draw_circle(Vector2.ZERO, 66.0, Color(0.42, 0.40, 0.36))               # case
	draw_circle(Vector2.ZERO, 58.0, Color(0.86, 0.84, 0.76))               # face
	for i in 12:
		var a := TAU * float(i) / 12.0
		var d := Vector2(sin(a), -cos(a))
		draw_line(d * 48.0, d * 55.0, Color(0.1, 0.1, 0.1), 3.0 if i % 3 == 0 else 1.5)
	var ma := TAU * _minute / 60.0
	var ha := TAU * (_hour + _minute / 60.0) / 12.0
	draw_line(Vector2.ZERO, Vector2(sin(ha), -cos(ha)) * 30.0, Color(0.08, 0.08, 0.08), 5.0)
	draw_line(Vector2.ZERO, Vector2(sin(ma), -cos(ma)) * 46.0, Color(0.08, 0.08, 0.08), 3.0)
	draw_circle(Vector2.ZERO, 4.0, Color(0.08, 0.08, 0.08))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
