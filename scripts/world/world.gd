extends Node3D
## The Harlan farm. Builds everything in code: environment, ground, house (and from M3 the
## outbuildings, fields and road). Story and AI attach to the references kept here.

var player: Player
var house: Dictionary
var env: Environment
var moon: DirectionalLight3D


func _ready() -> void:
	Game.world = self
	Power.reset()
	_environment()
	_ground()
	house = House.build(self)
	_wire_house()
	player = Player.new()
	add_child(player)
	player.teleport(House.POINTS["kitchen"] + Vector3(0, 0.05, 0), -90.0)
	Hud.set_gameplay(true)
	Hud.debug_provider = _debug_text


func _environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.006, 0.01, 0.014)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.42, 0.48)
	env.ambient_light_energy = 0.1
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.4
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.0
	env.ssao_enabled = true
	env.ssao_radius = 0.6
	env.ssao_intensity = 1.6
	we.environment = env
	add_child(we)
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Build.MOON
	moon.light_energy = 0.22
	moon.rotation_degrees = Vector3(-38, 140, 0)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 90.0
	moon.light_angular_distance = 0.6
	add_child(moon)


## Flat placeholder ground with the cellar and bulkhead left open (M3 replaces it).
func _ground() -> void:
	var g := Kit.new(self, "Ground", Vector3.ZERO, 0.0, "grass")
	var m := Build.mat("grass", Color(0.55, 0.6, 0.5), 0.35)
	var e := 80.0
	var rects := [
		[-e, -6.15, -e, e], [-6.15, e, -e, -4.65], [-6.15, e, 4.65, e],
		[6.15, e, -4.65, -1.75], [6.15, e, -0.25, 4.65], [9.85, e, -1.75, -0.25],
	]
	for r in rects:
		var x0 := float(r[0])
		var x1 := float(r[1])
		var z0 := float(r[2])
		var z1 := float(r[3])
		g.box(Vector3((x0 + x1) * 0.5, -0.25, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.5, z1 - z0), m)


func _wire_house() -> void:
	var tv: Dictionary = house["tv"]
	var tv_light: ElectricLight = tv["light"]
	var screen: MeshInstance3D = tv["screen"]
	var upd := func(_x: Variant = null) -> void:
		(screen.material_override as ShaderMaterial).set_shader_parameter("on", 1.0 if tv_light.is_lit() else 0.0)
	Power.power_changed.connect(upd)
	Power.light_toggled.connect(upd)
	upd.call()
	var tv_use: Interactable = house["use"]["tv"]
	tv_use.prompt_fn = func() -> String:
		if not Power.has_power():
			return ""
		return "Switch the TV off" if tv_light.switched_on else "Switch the TV on"
	tv_use.on_use = func(_p: Node) -> void:
		tv_light.toggle()
		Sfx.play_at("switch_click", tv_use.global_position, -6.0, 8.0)
		NoiseSys.emit_kind(tv_use.global_position, "switch")


func surface_at(_pos: Vector3) -> String:
	return "grass"


func light(id: String) -> ElectricLight:
	return house["lights"].get(id)


func door(id: String) -> Door:
	return house["doors"].get(id)


func _debug_text() -> String:
	var lp := player.global_position
	return "pos %.1f %.1f %.1f  room %s\nnoise: %s r=%.1f age=%.1f\nstamina %.2f battery %.2f  surface %s  lit %d" % [
		lp.x, lp.y, lp.z, House.room_at(lp), NoiseSys.last_kind, NoiseSys.last_radius, NoiseSys.age(),
		player.stamina, player.battery, player.surface, Power.lit_sources().size()]


## Screenshot / test hook.
func debug_setup(what: String) -> void:
	for part in what.split(","):
		match part:
			"evening":
				Power.set_grid(true)
				Power.set_breaker(true)
				for id in house["lights"].keys():
					light(id).set_on(id in ["kitchen", "hall", "living_lamp", "tv", "porch", "up_hall", "kids", "nightlight"])
				player.set_flashlight(false, true)
			"all_on":
				Power.set_grid(true)
				Power.set_breaker(true)
				Power.set_group("", true)
				player.set_flashlight(false, true)
			"dark":
				Power.set_grid(false)
				Game.add_item("flashlight")
				player.set_flashlight(true, true)
			"day":
				env.ambient_light_energy = 1.0
				env.background_color = Color(0.5, 0.6, 0.7)
				moon.light_energy = 1.6
				moon.light_color = Color.WHITE
			"blackout":
				Power.set_grid(false)
				player.set_flashlight(false, true)
			"doors_open":
				for id in house["doors"].keys():
					if id not in ["closet", "wardrobe", "bulkhead", "front", "back"]:
						door(id).snap(true)
