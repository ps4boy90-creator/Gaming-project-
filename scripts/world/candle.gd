class_name Candle
extends Node3D
## A stub of candle in a jar: the light the Harlans have once the power is gone. It is a
## flame, not a bulb: it is not on the mains, it does not register with Power, and the
## Mothman takes no notice of it.

var _light: OmniLight3D
var _flame: MeshInstance3D
var _t := 0.0
var _base := 0.55


static func make(parent: Node3D, pos: Vector3) -> Candle:
	var c := Candle.new()
	c.name = "Candle"
	c.position = pos
	parent.add_child(c)
	return c


func _ready() -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.75, 0.8, 0.78, 0.28)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.15
	var jar := MeshInstance3D.new()
	var jm := CylinderMesh.new()
	jm.top_radius = 0.042
	jm.bottom_radius = 0.042
	jm.height = 0.11
	jm.radial_segments = 12
	jar.mesh = jm
	jar.material_override = glass
	jar.position.y = 0.055
	jar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(jar)
	var wax := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.03
	wm.bottom_radius = 0.032
	wm.height = 0.05
	wm.radial_segments = 10
	wax.mesh = wm
	wax.material_override = Build.flat(Color(0.86, 0.82, 0.7), 0.6)
	wax.position.y = 0.03
	add_child(wax)
	_flame = MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.011
	fm.height = 0.04
	fm.radial_segments = 8
	fm.rings = 4
	_flame.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.82, 0.45)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.7, 0.3)
	fmat.emission_energy_multiplier = 3.0
	_flame.material_override = fmat
	_flame.position.y = 0.078
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flame)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.66, 0.34)
	_light.light_energy = _base
	_light.omni_range = 4.6
	_light.omni_attenuation = 1.5
	_light.shadow_enabled = true
	_light.position.y = 0.14
	add_child(_light)


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	# a slow breathing with the odd gutter
	var n := sin(_t * 7.3) * 0.5 + sin(_t * 12.9 + 1.3) * 0.3 + sin(_t * 23.0) * 0.2
	_light.light_energy = _base * (1.0 + n * 0.09)
	_flame.scale = Vector3(1.0, 1.0 + n * 0.12, 1.0)
