class_name Ambience
extends Node
## The farm's sound. Beds cross-fade between outdoors and indoors, fixed sources sit in the
## world (fridge, creek, corn, cattle, hens, the cellar drip), and sparse one-shots fill
## the gaps (a far dog, an owl, the house settling). Silence is the alarm: when the
## Mothman is near, the insects stop, and the animals nearest to it panic. Anything
## electric gives it away too: the television snows up and lamps near it stutter.

const HOUSE_CREAK_SPOTS := [Vector3(-3.0, 4.2, 2.0), Vector3(2.5, 4.2, -2.0), Vector3(0.5, 6.6, 0.0),
	Vector3(4.5, 1.0, 3.0), Vector3(-4.0, 1.0, -3.0), Vector3(0.0, 3.6, 3.5)]

## 0..1 multipliers the story can set (dawn thins the crickets, Act 1 has calm animals).
var crickets_scale := 1.0
var wind_scale := 1.0
var livestock := true
var hens := true
var far_dog := true
## Seconds of forced hush (scripted "everything stops").
var hush_left := 0.0
## How many times a lamp has stuttered because it was near (tests read this).
var stutters := 0

var rng := RandomNumberGenerator.new()
var _inside := 0.0
var _hush := 0.0
var _crickets: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _room: AudioStreamPlayer
var _drone: AudioStreamPlayer
var _fridge: AudioStreamPlayer3D
var _corn: AudioStreamPlayer3D
var _cattle: AudioStreamPlayer3D
var _hen_panic: AudioStreamPlayer3D
var _tv: AudioStreamPlayer3D
var _tv_light: ElectricLight
var _tv_screen: ShaderMaterial
var _stutter_t := 0.0
var _anchors: Node3D
var _corn_anchor: Node3D
var _t: Dictionary = {}
var _barn_pos := Vector3.ZERO
var _coop_pos := Vector3.ZERO
var _cellar_drip := Vector3(-3.6, House.F0 + 0.1, -1.2)


func _ready() -> void:
	name = "Ambience"
	rng.seed = 412
	_anchors = Node3D.new()
	_anchors.name = "AmbienceAnchors"
	add_child(_anchors)
	var bed := "amb_crickets_field_loop" if Sfx.has("amb_crickets_field_loop") else "amb_crickets_loop"
	_crickets = Sfx.loop(bed, -60.0, "Ambience", self)
	_wind = Sfx.loop("amb_wind_loop", -60.0, "Ambience", self)
	_room = Sfx.loop("amb_room_tone_loop", -60.0, "Ambience", self)
	_drone = Sfx.loop("amb_dread_drone_loop", -60.0, "Ambience", self)
	_barn_pos = Vector3(Farm.BARN.x, Terrain.pad_height("barn") + 1.0, Farm.BARN.y - 4.0)
	_coop_pos = Vector3(Farm.COOP.x, Terrain.pad_height("coop") + 0.8, Farm.COOP.y)
	_fridge = Sfx.loop_at("amb_fridge_hum_loop", _anchor(Vector3(0.5, House.F1 + 1.0, -4.0)), -18.0, 7.0)
	for z in [-45.0, 5.0, 50.0]:
		var cx := Terrain.creek_x(z)
		Sfx.loop_at("amb_creek_loop", _anchor(Vector3(cx, Terrain.height(cx, z) + 0.2, z)), -15.0, 30.0)
	_corn_anchor = _anchor(Vector3(-45, 1.5, -58))
	_corn = Sfx.loop_at("amb_corn_rustle_loop", _corn_anchor, -16.0, 24.0)
	_cattle = Sfx.loop_at("amb_cattle_shuffle_loop", _anchor(_barn_pos + Vector3(-4.0, 0, 0)), -17.0, 22.0)
	_hen_panic = Sfx.loop_at("amb_chicken_panic_loop", _anchor(_coop_pos), -60.0, 34.0)
	var w := Game.world
	if w != null and w.get("house") is Dictionary and (w.get("house") as Dictionary).has("tv"):
		var tv: Dictionary = w.get("house")["tv"]
		_tv_light = tv["light"]
		_tv_screen = (tv["screen"] as MeshInstance3D).material_override as ShaderMaterial
		_tv = Sfx.loop_at("amb_tv_static_loop", _anchor(_tv_light.global_position), -60.0, 13.0)
	for k in ["gust", "dog", "owl", "creak", "moo", "cluck", "drip", "panic"]:
		_t[k] = rng.randf_range(6.0, 30.0)
	_t["drip"] = 2.0


func _anchor(pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	_anchors.add_child(n)
	return n


## Scripted silence: everything living stops for `seconds`.
func hush(seconds: float) -> void:
	hush_left = maxf(hush_left, seconds)


func is_hushed() -> bool:
	return _hush > 0.5


func _fade(p: AudioStreamPlayer, db: float, delta: float, rate := 2.5) -> void:
	if p != null:
		p.volume_db = lerpf(p.volume_db, db, clampf(delta * rate, 0.0, 1.0))


func _due(key: String, delta: float, lo: float, hi: float) -> bool:
	_t[key] = float(_t[key]) - delta
	if float(_t[key]) > 0.0:
		return false
	_t[key] = rng.randf_range(lo, hi)
	return true


func _process(delta: float) -> void:
	var p := Game.player
	if p == null:
		return
	var pos: Vector3 = p.global_position
	var room := House.room_at(pos)
	var indoors := room != "" and room != "porch"
	var in_barn := Waypoints.structure_at(pos) == "barn"
	_inside = move_toward(_inside, 1.0 if indoors else (0.55 if in_barn else 0.0), delta * 1.5)
	# how close is it? insects go quiet first, well before you can see anything
	var prox := 0.0
	var moth: Node3D = Game.mothman
	if moth != null and moth.has_method("proximity"):
		prox = float(moth.call("proximity", pos, 55.0))
	hush_left = maxf(0.0, hush_left - delta)
	var want_hush := 1.0 if hush_left > 0.0 else smoothstep(0.1, 0.55, prox)
	_hush = move_toward(_hush, want_hush, delta * (0.9 if want_hush > _hush else 0.12))
	var alive := 1.0 - _hush
	var tension := Hud.tension

	_fade(_crickets, lerpf(-60.0, lerpf(-15.0, -31.0, _inside), alive * crickets_scale), delta, 1.2)
	_fade(_wind, lerpf(-60.0, lerpf(-20.0, -33.0, _inside), clampf(wind_scale, 0.0, 1.0)), delta)
	_fade(_room, lerpf(-60.0, -29.0, _inside), delta)
	_fade(_drone, lerpf(-60.0, -17.0, smoothstep(0.3, 0.95, tension)), delta, 0.8)
	Sfx.set_base_db(_fridge, -18.0 if Power.has_power() else -60.0)

	# electrics: the television hisses louder and snows up as it nears; lit lamps close to
	# it stutter (the flashlight handles itself)
	if _tv != null:
		var tv_prox := 0.0
		if moth != null and moth.has_method("proximity"):
			tv_prox = float(moth.call("proximity", _tv_light.global_position, 30.0))
		Sfx.set_base_db(_tv, lerpf(-27.0, -8.0, pow(tv_prox, 0.8)) if _tv_light.is_lit() else -60.0)
		_tv_screen.set_shader_parameter("snow", lerpf(0.22, 1.0, smoothstep(0.1, 0.8, tv_prox)))
	_stutter_t -= delta
	if _stutter_t <= 0.0:
		_stutter_t = 0.35
		if prox > 0.0 and moth != null:
			for src in Power.lit_sources():
				var l: ElectricLight = src["node"]
				if l == p.get("flashlight"):
					continue
				var dl := (src["pos"] as Vector3).distance_to(moth.global_position)
				if dl < 14.0 and rng.randf() < 0.55:
					l.flicker(rng.randf_range(0.15, 0.6), 0.35 + 0.55 * (1.0 - dl / 14.0))
					stutters += 1

	# corn: the emitter follows you along the edge of the standing corn
	var c := Terrain.CORN
	_corn_anchor.global_position = Vector3(clampf(pos.x, c[0] + 2.0, Terrain.CORN_STANDING_X1 - 1.0), 1.6,
		clampf(pos.z, c[2] + 2.0, c[3] - 1.0))

	# livestock: restless when it is anywhere near them, frantic when it is on top of them
	var barn_prox := 0.0
	var coop_prox := 0.0
	if moth != null and moth.has_method("proximity"):
		barn_prox = float(moth.call("proximity", _barn_pos, 45.0))
		coop_prox = float(moth.call("proximity", _coop_pos, 34.0))
	Sfx.set_base_db(_cattle, lerpf(-17.0, -7.0, barn_prox) if livestock else -60.0)
	Sfx.set_base_db(_hen_panic, lerpf(-60.0, -8.0, smoothstep(0.35, 0.7, coop_prox)) if hens else -60.0)
	if livestock:
		if barn_prox > 0.45:
			if _due("panic", delta, 3.0, 7.0):
				Sfx.play_at("cow_panic_0%d" % rng.randi_range(1, 2), _barn_pos, -3.0, 70.0)
		elif _due("moo", delta, 45.0, 110.0) and alive > 0.5:
			Sfx.play_at("cow_moo_0%d" % rng.randi_range(1, 3), _barn_pos, -12.0, 60.0)
	if hens and coop_prox < 0.3 and alive > 0.5 and _due("cluck", delta, 20.0, 55.0):
		Sfx.play_at("chicken_cluck_0%d" % rng.randi_range(1, 4), _coop_pos, -14.0, 26.0)

	# sparse one-shots; none of the living ones while it is about
	if _due("gust", delta, 18.0, 46.0) and wind_scale > 0.2:
		Sfx.play("amb_wind_gust_0%d" % rng.randi_range(1, 2), lerpf(-14.0, -26.0, _inside), 1.0, "Ambience")
	if far_dog and alive > 0.7 and _due("dog", delta, 55.0, 130.0):
		Sfx.play_at("dog_bark_0%d" % rng.randi_range(1, 3), Vector3(-150, 4, 120), -4.0, 400.0)
	if alive > 0.7 and _due("owl", delta, 70.0, 160.0):
		Sfx.play_at("owl_hoot", Vector3(rng.randf_range(-60, 40), 10, Farm.BOUND_N - 10.0), -8.0, 220.0)
	if indoors and _due("creak", delta, 28.0, 70.0):
		var spot: Vector3 = HOUSE_CREAK_SPOTS[rng.randi_range(0, HOUSE_CREAK_SPOTS.size() - 1)]
		if spot.distance_to(pos) > 3.0:
			Sfx.play_at("creak_wood_0%d" % rng.randi_range(1, 4), spot, -17.0, 16.0)
	if room == "cellar" and _due("drip", delta, 2.5, 7.0):
		Sfx.play_at("drip_0%d" % rng.randi_range(1, 3), _cellar_drip, -14.0, 10.0)
