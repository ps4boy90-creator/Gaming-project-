class_name LampFlicker
extends Node
## Makes a fixed light breathe like a flame. A level can also tell a lamp to
## gutter, or to lean: the lamps that lean toward the chimneys are never explained.

var light: OmniLight3D
var amount := 0.08
var _base := 0.0
var _t := 0.0
var _gutter := 0.0


func _ready() -> void:
	_t = randf() * 20.0
	if light != null:
		_base = light.light_energy


func _process(delta: float) -> void:
	if light == null:
		return
	_t += delta
	_gutter = maxf(_gutter - delta, 0.0)
	var n := sin(_t * 8.3) * 0.5 + sin(_t * 19.1 + 0.7) * 0.3 + sin(_t * 2.9) * 0.2
	var e := _base * (1.0 + n * amount)
	if _gutter > 0.0:
		e *= 0.2 + 0.25 * absf(sin(_t * 29.0))
	light.light_energy = e


func gutter(seconds: float) -> void:
	_gutter = seconds
