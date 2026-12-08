extends Node3D
## The Harlan farm. Builds everything in code: sky and fog, terrain, the house, the
## outbuildings, fields, lane and road. Story and AI attach to the references kept here.

var player: Player
var house: Dictionary
var farm: Dictionary
var terrain: Dictionary
var env: Environment
var moon: DirectionalLight3D
var sky_mat: ShaderMaterial
var graph: Waypoints
var mothman: Mothman
var director: Director
var ambience: Ambience
var _clock := 0.0
var _clock_tick := 0.0
var _base_fog := 0.0

## The colour distance fades to. The sky's horizon band uses the same value so far
## things sink into it instead of standing out against it.
const FOG_NIGHT := Color(0.03, 0.044, 0.054)
const MOON_NIGHT := 0.36
const AMBIENT_NIGHT := 0.13
const FOG_DAWN := Color(0.2, 0.21, 0.21)


func _ready() -> void:
	Game.world = self
	var t0 := Time.get_ticks_msec()
	Power.reset()
	_environment()
	terrain = Terrain.build(self)
	var t1 := Time.get_ticks_msec()
	house = House.build(self)
	var t2 := Time.get_ticks_msec()
	farm = Farm.build(self)
	var t3 := Time.get_ticks_msec()
	_fog_volumes()
	_wire_house()
	player = Player.new()
	add_child(player)
	player.teleport(House.POINTS["kitchen"] + Vector3(0, 0.05, 0), -90.0)
	graph = Waypoints.build(farm["points"])
	mothman = Mothman.new()
	add_child(mothman)
	mothman.setup(graph)
	if Game.args.has("loadtimes"):
		print("[load] terrain %d ms, house %d ms, farm %d ms, rest %d ms" % [t1 - t0, t2 - t1, t3 - t2, Time.get_ticks_msec() - t3])
	director = Director.new()
	add_child(director)
	director.setup(mothman)
	director.safe_point = House.POINTS["kitchen"] + Vector3(0, 0.05, 0)
	ambience = Ambience.new()
	add_child(ambience)
	# sandbox: --moth=siege|ambient lets the creature loose without the story
	match String(Game.args.get("moth", "")):
		"siege":
			director.set_mode(Director.Mode.SIEGE, 12.0)
		"ambient":
			director.set_mode(Director.Mode.AMBIENT, 8.0)
	if _wants_story():
		start_story()
	Hud.set_gameplay(true)
	Hud.debug_provider = _debug_text
	Settings.changed.connect(_apply_quality)
	_apply_quality()


## The story runs in the game itself and in the story autoplay modes. The sandbox
## (`--moth=`), the screenshot sets and the systems/house/farm/ai tests get the bare farm.
func _wants_story() -> bool:
	if Game.args.has("moth") or Game.args.has("nostory"):
		return false
	match Game.tool_mode:
		"shots", "perf":
			return Game.args.has("beat")
		"autoplay":
			return not (String(Game.args.get("autoplay", "")) in ["systems", "house", "farm", "ai", "walk"])
	return true


## Start the story at `beat` ("" = the saved checkpoint, `--beat=`, or the beginning).
func start_story(beat := "") -> void:
	if beat != "":
		Game.checkpoint = beat
	add_child(Story.new())


func _process(delta: float) -> void:
	# the sky's clock is stepped a few times a second: cloud drift is slow, and a steady
	# uniform keeps the sky from being re-rendered every frame
	_clock += delta
	_clock_tick += delta
	if _clock_tick > 0.12:
		_clock_tick = 0.0
		sky_mat.set_shader_parameter("clock", _clock)


func _environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	var n := NoiseTexture2D.new()
	n.width = 512
	n.height = 512
	n.seamless = true
	var fn := FastNoiseLite.new()
	fn.seed = 3
	fn.frequency = 0.008
	fn.fractal_octaves = 5
	n.noise = fn
	sky_mat.set_shader_parameter("noise_tex", n)
	sky_mat.set_shader_parameter("horizon", FOG_NIGHT)
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.42, 0.48)
	env.ambient_light_energy = AMBIENT_NIGHT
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
	# distance haze everywhere, thicker in the low ground
	env.fog_enabled = true
	env.fog_light_color = FOG_NIGHT
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.05
	env.fog_density = 0.0075
	env.fog_sky_affect = 0.0
	env.fog_height = 1.5
	env.fog_height_density = 0.02
	_base_fog = env.fog_density
	# volumetric fog close in: flashlight beam, moon shafts, the yard light's cone
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.006
	env.volumetric_fog_albedo = Color(0.82, 0.88, 0.92)
	env.volumetric_fog_emission = FOG_NIGHT
	env.volumetric_fog_emission_energy = 0.5
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_detail_spread = 1.6
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_temporal_reprojection_enabled = true
	we.environment = env
	add_child(we)
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Build.MOON
	moon.light_energy = MOON_NIGHT
	# low in the north-east: over the barn as seen from the yard
	moon.rotation_degrees = Vector3(-27, 142, 0)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 110.0
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	moon.light_angular_distance = 0.6
	moon.light_volumetric_fog_energy = 0.3
	add_child(moon)


## Local fog: none inside the house, pooled mist over the field, the pond and along the lane.
func _fog_volumes() -> void:
	var clear := FogMaterial.new()
	clear.density = -1.0
	_fog_box("FogClear_House", Vector3(0, 3.4, 0), Vector3(12.2, 12.0, 9.2), clear)
	var mist := FogMaterial.new()
	mist.density = 0.022
	mist.albedo = Color(0.8, 0.86, 0.9)
	mist.height_falloff = 1.2
	mist.edge_fade = 0.6
	var spots := [
		[Vector3(-46.0, 0.0, -58.0), Vector3(54.0, 5.0, 38.0)],     # standing corn
		[Vector3(-2.0, 0.0, -58.0), Vector3(40.0, 3.0, 34.0)],      # stubble
		[Vector3(Terrain.POND.x, -0.4, Terrain.POND.y), Vector3(34.0, 4.0, 34.0)],
		[Vector3(-44.0, 0.0, 40.0), Vector3(56.0, 3.5, 50.0)],      # south-west pasture
	]
	for s in spots:
		var c: Vector3 = s[0]
		_fog_box("Mist", Vector3(c.x, Terrain.height(c.x, c.z) + c.y + (s[1] as Vector3).y * 0.5 - 0.5, c.z), s[1], mist)
	var z := 90.0
	while z < Terrain.ROAD_Z:
		var x := Terrain.drive_x(z)
		_fog_box("Mist_Lane", Vector3(x, Terrain.height(x, z) + 1.6, z), Vector3(70.0, 4.2, 46.0), mist)
		z += 44.0


func _fog_box(node_name: String, pos: Vector3, size: Vector3, mat: FogMaterial) -> void:
	var fv := FogVolume.new()
	fv.name = node_name
	fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	fv.size = size
	fv.material = mat
	fv.position = pos
	add_child(fv)


func _apply_quality() -> void:
	var q := int(Settings.get_v("quality"))
	env.volumetric_fog_enabled = q >= 1
	env.fog_density = _base_fog * (1.5 if q == 0 else 1.0)
	env.ssao_enabled = q >= 1
	moon.directional_shadow_mode = (DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == 0
		else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)


## First gray light (0 = night, 1 = dawn), used by the last beat.
func set_dawn(t: float) -> void:
	sky_mat.set_shader_parameter("dawn", t)
	env.ambient_light_energy = lerpf(AMBIENT_NIGHT, 0.42, t)
	env.fog_light_color = FOG_NIGHT.lerp(FOG_DAWN, t)
	env.volumetric_fog_emission = FOG_NIGHT.lerp(FOG_DAWN, t)
	moon.light_energy = lerpf(MOON_NIGHT, 0.06, t)


func _tv_refresh(_x: Variant = null) -> void:
	var tv: Dictionary = house["tv"]
	var lit := (tv["light"] as ElectricLight).is_lit()
	((tv["screen"] as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("on", 1.0 if lit else 0.0)


func _wire_house() -> void:
	var tv: Dictionary = house["tv"]
	var tv_light: ElectricLight = tv["light"]
	# (methods, not lambdas: a connection to an autoload has to die with this scene)
	Power.power_changed.connect(_tv_refresh)
	Power.light_toggled.connect(_tv_refresh)
	_tv_refresh()
	var tv_use: Interactable = house["use"]["tv"]
	tv_use.prompt_fn = func() -> String:
		if not Power.has_power():
			return ""
		return "Switch the TV off" if tv_light.switched_on else "Switch the TV on"
	tv_use.on_use = func(_p: Node) -> void:
		tv_light.toggle()
		Sfx.play_at("switch_click", tv_use.global_position, -6.0, 8.0)
		NoiseSys.emit_kind(tv_use.global_position, "switch")


func surface_at(pos: Vector3) -> String:
	return Terrain.surface_at(pos.x, pos.z)


func light(id: String) -> ElectricLight:
	var l: ElectricLight = house["lights"].get(id)
	return l if l != null else farm["lights"].get(id)


func door(id: String) -> Door:
	var d: Door = house["doors"].get(id)
	return d if d != null else farm["doors"].get(id)


func hide_spot(id: String) -> HideSpot:
	var h: HideSpot = house["hides"].get(id)
	return h if h != null else farm["hides"].get(id)


## Named standing point (feet position, world space): house first, then the farm.
func point(id: String) -> Vector3:
	if House.POINTS.has(id):
		return House.POINTS[id]
	return farm["points"].get(id, Vector3.ZERO)


func has_point(id: String) -> bool:
	return House.POINTS.has(id) or farm["points"].has(id)


func _debug_text() -> String:
	var lp := player.global_position
	return "pos %.1f %.1f %.1f  room %s\nnoise: %s r=%.1f age=%.1f\nstamina %.2f battery %.2f  surface %s  lit %d\nmoth %s at '%s' d=%.0f sees=%s   director %s tension %.2f heat %.2f quiet %.0f (%s)" % [
		lp.x, lp.y, lp.z, House.room_at(lp), NoiseSys.last_kind, NoiseSys.last_radius, NoiseSys.age(),
		player.stamina, player.battery, player.surface, Power.lit_sources().size(),
		mothman.state_name(), mothman.node_at if mothman.node_at != "" else mothman.perch_at,
		minf(mothman.distance_to_player(), 999.0), mothman.sees_player,
		director.mode_name(), director.tension, director.heat, director.quiet_left, director.last_kind]


## Screenshot / test hook.
func debug_setup(what: String) -> void:
	for part in what.split(","):
		if part.begins_with("moth:"):
			# moth:<perch or node>[:open] — stand it somewhere, watching the camera
			var bits := part.split(":")
			var where := String(bits[1])
			var at: Vector3 = graph.perches[where] if graph.perches.has(where) else graph.pos.get(where, Vector3.ZERO)
			mothman.place(at, 0.0, 1.0 if bits.size() > 2 and bits[2] == "open" else 0.0)
			mothman.face_player = true
			if graph.has(where):
				mothman.node_at = where
			continue
		if part.begins_with("story:"):
			# story:<beat> — load that checkpoint cold
			start_story(String(part.split(":")[1]))
			continue
		if part.begins_with("call:"):
			# call:<method>[:arg] — fire one of the story's set pieces
			var cb := part.split(":")
			if Game.story != null:
				if cb.size() > 2:
					Game.story.call(String(cb[1]), int(cb[2]) if String(cb[2]).is_valid_int() else String(cb[2]))
				else:
					Game.story.call(String(cb[1]))
			continue
		if part.begins_with("mothgo:"):
			# mothgo:<node> — walk it there from wherever "moth:" put it
			mothman.face_player = false
			mothman.scripted_walk(String(part.split(":")[1]))
			continue
		match part:
			"evening":
				Power.set_grid(true)
				Power.set_breaker(true)
				for id in house["lights"].keys():
					light(id).set_on(id in ["kitchen", "hall", "living_lamp", "tv", "porch", "up_hall", "kids", "nightlight"])
				for id in farm["lights"].keys():
					light(id).set_on(id == "barn_yard")
				player.set_flashlight(false, true)
			"barn_lit":
				for id in ["barn_a", "barn_b", "barn_c", "barn_loft", "shed"]:
					light(id).set_on(true)
			"night":
				env.ambient_light_energy = AMBIENT_NIGHT
				moon.light_energy = MOON_NIGHT
				moon.light_color = Build.MOON
				env.background_mode = Environment.BG_SKY
				env.fog_enabled = true
				env.volumetric_fog_enabled = int(Settings.get_v("quality")) >= 1
				set_dawn(0.0)
			"dawn":
				set_dawn(1.0)
			"flashlight":
				Game.add_item("flashlight")
				player.set_flashlight(true, true)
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
				env.background_mode = Environment.BG_COLOR
				env.background_color = Color(0.5, 0.6, 0.7)
				env.fog_enabled = false
				env.volumetric_fog_enabled = false
				moon.light_energy = 1.6
				moon.light_color = Color.WHITE
			"plan":
				# flat, shadowless light for top-down plan renders (tools only)
				env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
				env.ambient_light_color = Color.WHITE
				env.ambient_light_energy = 1.4
				env.background_mode = Environment.BG_COLOR
				env.background_color = Color(0.02, 0.02, 0.02)
				env.fog_enabled = false
				env.volumetric_fog_enabled = false
				moon.light_energy = 0.0
				Hud.vhs_rect.visible = false
			"blackout":
				Power.set_grid(false)
				player.set_flashlight(false, true)
			"doors_open":
				for id in house["doors"].keys():
					if id not in ["closet", "wardrobe", "bulkhead", "front", "back"]:
						door(id).snap(true)
