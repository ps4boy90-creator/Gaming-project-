class_name Lantern
extends Node3D
## Vale's oil lantern: the only moving light in the game.
##
## One flask burns for about eight minutes. The light shrinks as the oil drops.
## Snuffing it hides Vale and saves oil. A blue flicker means spirit flame is
## near, and levels drive that through `spirit`.

signal lit_changed(is_lit: bool)
signal oil_empty

const BURN_SECONDS := 480.0
const RANGE_FULL := 9.5
const RANGE_EMPTY := 3.2
const ENERGY_FULL := 2.3
const ENERGY_EMPTY := 0.9
const STRIKE_TIME := 0.55
const MATCH_SECONDS := 7.0

## 1.0 is a full flask.
var oil := 1.0
var lit := true
## 0 is lamp oil, 1 is spirit blue. Set by levels, never by the player.
var spirit := 0.0
## 0..1, how hard a draught is pulling the flame sideways.
var draught := 0.0
## Held low to the ground for a careful look.
var held_low := false
## Set while Vale has his face close to something: the lantern comes back to
## his shoulder so its light falls on the thing and not behind it.
var close_work := false
## Slower hand while carrying someone.
var burning := true

var _light: OmniLight3D
var _glass: Node3D
var _dark_glass: Node3D
var _glass_mat: ShaderMaterial
var _body: Node3D
var _hiss: AudioStreamPlayer
var _t := 0.0
var _striking := 0.0
var _flare := 0.0
var _gutter := 0.0
var _match := 0.0
var _base_pos := Vector3.ZERO
var _sway := Vector3.ZERO


func _ready() -> void:
	_base_pos = position
	_build_model()
	_light = OmniLight3D.new()
	_light.light_color = Assets.LAMP
	_light.omni_range = RANGE_FULL
	_light.omni_attenuation = 1.1
	_light.light_energy = ENERGY_FULL
	_light.shadow_enabled = true
	_light.shadow_bias = 0.06
	_light.light_specular = 0.0
	# The light sits a little ahead of the glass so the frame does not swallow it.
	_light.position = Vector3(-0.05, 0.10, -0.18)
	add_child(_light)
	_hiss = AudioStreamPlayer.new()
	_hiss.stream = Assets.sound("lamp_hiss")
	_hiss.volume_db = -34.0
	add_child(_hiss)
	_hiss.play()


func _build_model() -> void:
	_body = Node3D.new()
	add_child(_body)
	var brass := Assets.mat("brass", 6.0)
	var iron := Assets.mat("iron", 6.0)
	_part(Vector3(0.10, 0.025, 0.10), Vector3(0, -0.085, 0), brass)
	_part(Vector3(0.11, 0.02, 0.11), Vector3(0, 0.085, 0), brass)
	_part(Vector3(0.06, 0.035, 0.06), Vector3(0, 0.11, 0), iron)
	for x in [-0.045, 0.045]:
		for z in [-0.045, 0.045]:
			_part(Vector3(0.012, 0.16, 0.012), Vector3(x, 0, z), iron)
	# The bail and the hand that is never seen.
	_part(Vector3(0.012, 0.09, 0.012), Vector3(-0.05, 0.16, 0), iron)
	_part(Vector3(0.012, 0.09, 0.012), Vector3(0.05, 0.16, 0), iron)
	_part(Vector3(0.112, 0.012, 0.012), Vector3(0, 0.205, 0), iron)
	# Smoked glass on four sides with the flame painted behind it, so the
	# lantern reads as burning from any angle.
	_glass = Node3D.new()
	_body.add_child(_glass)
	_dark_glass = Node3D.new()
	_dark_glass.visible = false
	_body.add_child(_dark_glass)
	_glass_mat = Assets.unlit("lantern_pane", Color.WHITE, 1.0)
	_glass_mat.set_shader_parameter("flicker", 0.35)
	var dark := Assets.mat("soot", 4.0, Color.WHITE, false)
	for i in 4:
		for lit_pane in [true, false]:
			var pane := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(0.085, 0.15)
			pane.mesh = q
			pane.material_override = _glass_mat if lit_pane else dark
			pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pane.rotation.y = i * PI * 0.5
			pane.position = Vector3(0, 0, 0.0425).rotated(Vector3.UP, i * PI * 0.5)
			(_glass if lit_pane else _dark_glass).add_child(pane)
	_body.scale = Vector3.ONE * 0.8


func _part(size: Vector3, at: Vector3, material: Material) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = material
	m.position = at
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body.add_child(m)


func _process(delta: float) -> void:
	_t += delta
	if _striking > 0.0:
		_striking -= delta
		if _striking <= 0.0:
			_finish_strike()
	_flare = maxf(_flare - delta * 2.5, 0.0)
	_gutter = maxf(_gutter - delta, 0.0)
	_match = maxf(_match - delta, 0.0)

	if lit and burning:
		oil = maxf(oil - delta / BURN_SECONDS, 0.0)
		if oil <= 0.0:
			lit = false
			Assets.play("snuff", -10.0, 0.8)
			lit_changed.emit(false)
			oil_empty.emit()

	# Flicker: two slow waves and a fast shiver, deeper when the flask is low.
	var low := clampf(1.0 - oil / 0.15, 0.0, 1.0)
	var n := sin(_t * 9.1) * 0.5 + sin(_t * 23.7 + 1.3) * 0.3 + sin(_t * 3.3) * 0.2
	var flick := 1.0 + n * (0.05 + low * 0.22 + spirit * 0.18 + draught * 0.25)
	if _gutter > 0.0:
		flick *= 0.25 + 0.3 * absf(sin(_t * 31.0))

	var k := pow(oil, 0.6)
	var target_energy := lerpf(ENERGY_EMPTY, ENERGY_FULL, k) * flick if lit else 0.0
	target_energy += _flare * 1.6
	# A dry flask: the match alone, for as long as it lasts.
	if not lit and _match > 0.0:
		target_energy += 0.55 * minf(_match, 1.0) * (0.85 + 0.15 * sin(_t * 19.0))
	_light.light_energy = lerpf(_light.light_energy, target_energy, clampf(delta * 18.0, 0.0, 1.0))
	_light.omni_range = lerpf(RANGE_EMPTY, RANGE_FULL, k) * (0.97 + 0.03 * flick) if lit else 2.5
	_light.light_color = Assets.LAMP.lerp(Assets.SPIRIT, spirit)
	_light.visible = _light.light_energy > 0.01
	_light.position = Vector3(-0.05, 0.10, -0.18) + Vector3(sin(_t * 13.0), sin(_t * 17.0), 0.0) * 0.006

	var burning_now := lit or _flare > 0.05 or _match > 0.0
	_glass.visible = burning_now
	_dark_glass.visible = not burning_now
	var warm := Color.WHITE.lerp(Assets.SPIRIT * 1.2, spirit)
	_glass_mat.set_shader_parameter("tint", warm)
	_glass_mat.set_shader_parameter("energy", (0.7 + k * 0.5) * flick * (1.0 - draught * 0.3))

	_hiss.volume_db = -34.0 if lit else -80.0

	var target := _base_pos + _sway
	if held_low:
		target += Vector3(-0.08, -0.22, -0.12)
	if close_work:
		target = _base_pos + Vector3(-0.06, 0.05, 0.55)
	elif not lit:
		target += Vector3(0.03, -0.07, 0.03)
	position = position.lerp(target, clampf(delta * 7.0, 0.0, 1.0))


## Called by the player each frame with its walk bob so the lantern swings.
func set_sway(v: Vector3) -> void:
	_sway = v


func toggle() -> void:
	if _striking > 0.0:
		return
	if lit:
		snuff()
	else:
		strike()


func snuff() -> void:
	if not lit:
		return
	lit = false
	Assets.play("snuff", -8.0)
	lit_changed.emit(false)


## Strike a match. The lantern catches a moment later, if there is oil.
func strike() -> void:
	if lit or _striking > 0.0:
		return
	_striking = STRIKE_TIME
	_flare = 0.6
	Assets.play("match", -6.0)
	Game.make_noise(global_position, 3.0)


func _finish_strike() -> void:
	_flare = 1.0
	if oil > 0.0:
		lit = true
		lit_changed.emit(true)
	else:
		_match = MATCH_SECONDS


## True while there is any flame to see by: the lamp, or a match when the
## flask is dry. A dry flask never shuts Vale out of a find.
func gives_light() -> bool:
	return lit or _match > 0.0


func refill(amount := 1.0) -> void:
	oil = clampf(oil + amount, 0.0, 1.0)
	Assets.play("slosh", -8.0)


## A scripted gutter: the flame all but dies for `seconds`.
func gutter(seconds: float) -> void:
	_gutter = seconds


## How far Vale can be seen by his own light, for the guards' sight model.
func visibility_radius() -> float:
	return _light.omni_range if lit else 0.0


func save_state() -> Dictionary:
	return {"oil": oil, "lit": lit}


func load_state(d: Dictionary) -> void:
	oil = float(d.get("oil", 1.0))
	lit = bool(d.get("lit", true))
