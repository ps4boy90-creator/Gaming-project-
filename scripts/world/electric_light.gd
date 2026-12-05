class_name ElectricLight
extends Node3D
## A practical light source: wraps a Light3D (+ optional glowing bulb mesh), knows whether
## it is switched on and whether it has power, and can flicker. Registers with Power.

@export var light_id := ""
@export var group := "house"
## Mains lights die with the grid/breaker. Battery lights (flashlight, lantern) do not.
@export var needs_mains := true
@export var switched_on := true
## How strongly this light draws the Mothman (0 = ignored).
@export var attract := 1.0

var light: Light3D
var bulb: MeshInstance3D
var base_energy := 1.0
var bulb_energy := 3.0
var _flicker_t := 0.0
var _flicker_depth := 0.8
var _flicker_seed := 0.0
var broken := false
var _extra: Array = []   # extra Light3D nodes following the same state (e.g. fill)


static func make(parent: Node3D, pos: Vector3, color: Color, energy: float, range_m: float,
		id := "", grp := "house", shadows := false, spot := false) -> ElectricLight:
	var e := ElectricLight.new()
	e.light_id = id
	e.group = grp
	e.position = pos
	e.name = "Light_" + (id if id != "" else str(parent.get_child_count()))
	var l: Light3D
	if spot:
		var s := SpotLight3D.new()
		s.spot_range = range_m
		s.spot_angle = 55.0
		s.spot_attenuation = 1.2
		s.rotation_degrees.x = -90.0
		l = s
	else:
		var o := OmniLight3D.new()
		o.omni_range = range_m
		o.omni_attenuation = 1.3
		l = o
	l.light_color = color
	l.light_energy = energy
	l.shadow_enabled = shadows
	l.shadow_bias = 0.05
	l.shadow_blur = 1.5
	l.light_volumetric_fog_energy = 1.0
	e.add_child(l)
	e.light = l
	e.base_energy = energy
	parent.add_child(e)
	return e


## Attach a small emissive bulb/shade mesh that glows with the light.
func add_bulb(radius := 0.045, offset := Vector3.ZERO, color := Color(1, 0.8, 0.55)) -> ElectricLight:
	bulb = MeshInstance3D.new()
	bulb.mesh = Build.sphere_mesh(radius, 8)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.88, 0.8)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = bulb_energy
	bulb.material_override = m
	bulb.position = offset
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bulb)
	return self


func add_extra(l: Light3D) -> void:
	_extra.append([l, l.light_energy])


func _ready() -> void:
	Power.register(self)
	Power.power_changed.connect(_on_power)
	_flicker_seed = randf() * 100.0
	_refresh(1.0)
	set_process(false)


func _exit_tree() -> void:
	Power.unregister(self)


func is_lit() -> bool:
	return switched_on and not broken and (not needs_mains or Power.has_power())


func set_on(on: bool) -> void:
	if switched_on == on:
		return
	switched_on = on
	_refresh(1.0)
	Power.light_toggled.emit(self)


func toggle() -> void:
	set_on(not switched_on)


func flicker(duration: float, depth := 0.8) -> void:
	_flicker_t = duration
	_flicker_depth = depth * Settings.flash_scale()
	set_process(true)


func _on_power(_on: bool) -> void:
	_refresh(1.0)


func _process(delta: float) -> void:
	_flicker_t -= delta
	if _flicker_t <= 0.0:
		_refresh(1.0)
		set_process(false)
		return
	var t := Time.get_ticks_msec() / 1000.0 + _flicker_seed
	var n := sin(t * 37.0) * sin(t * 13.3 + 1.7) * sin(t * 71.0 + 0.3)
	var f := 1.0 - _flicker_depth * (0.5 + 0.5 * signf(n) * pow(absf(n), 0.3))
	_refresh(clampf(f, 0.02, 1.0))


func _refresh(factor: float) -> void:
	var on := is_lit()
	var e := base_energy * factor if on else 0.0
	if light != null:
		light.light_energy = e
		light.visible = on
	for x in _extra:
		(x[0] as Light3D).light_energy = float(x[1]) * factor if on else 0.0
		(x[0] as Light3D).visible = on
	if bulb != null:
		var m := bulb.material_override as StandardMaterial3D
		m.emission_energy_multiplier = bulb_energy * factor if on else 0.0
