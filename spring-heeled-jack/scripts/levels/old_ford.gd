extends Level
## Night 1: Old Ford and the Bearbinder Lane gate.
##
## Site plan (north is -Z):
##   The lane runs east-west along X, unpaved, with wheel ruts. One oil lamp
##   stands at the west corner, where Hobb's cab waits.
##   North of the lane: a seven-foot brick wall round a garden, with the iron
##   gate at x = 0 and a gravel strip in front of it. The kitchen step is
##   inside the gate.
##   South of the lane, across from the gate: Mrs. Dobbs's yard, with wet
##   sheets on lines, a copper boiler and a lamp behind the washing.
##   The wall walk: east along the lane to the corner of the wall, then north
##   along its outside to the rain barrel at the far corner. The only dark
##   stretch of the night.
##
## The night: Vale steps down from the cab at the corner. Hobb is at the gate.
## The gate holds five finds within a pace of each other. Maud is on the
## kitchen step and Mrs. Dobbs is in her yard. With Maud heard and three finds
## made, Hobb sends Vale round the wall, where something lands that is never
## seen, and Vale waits it out in the rain barrel. After that the flowerbed
## inside the far corner has a dent in it, Hobb waves it off, and the cab
## goes back to Islington.

const WALL_H := 2.13
const WALL_Z := -3.5
const WALL_WEST := -12.0
const WALL_EAST := 18.0
const WALL_NORTH := -27.5
const GATE_GAP := 2.14

## Centre of the claw gouges on the lane face of the east gatepost. The top
## gouge is at six foot one (1.854 m); the four are an inch and a half apart.
const GOUGES := Vector3(0.86, 1.784, -3.285)
const BARREL := Vector3(WALL_EAST + 0.75, 0.0, WALL_NORTH + 1.2)
## The dent in the flowerbed, just over the wall from the barrel.
const BED := Vector3(WALL_EAST - 1.1, 0.0, -24.6)
const CAB := Vector3(-21.6, 0.0, -1.3)
const KEY_FINDS := ["n1_gouges", "n1_oilcloth", "n1_coil", "n1_prints"]
## Seconds of the thing passing while Vale is in the barrel, breath held.
const PASS_SECONDS := 9.5
## What is heard from the barrel, and when.
const PASS_CUES := [[0.8, "drag_far"], [3.0, "drag_near"], [4.7, "tik"], [6.6, "spring"]]

var hobb: Figure
var maud: Figure
var dobbs: Figure

var _p: Player
var _busy := false
var _touches: Dictionary = {}
var _hobb_touch: Interactable
var _maud_touch: Interactable
var _dobbs_touch: Interactable
var _barrel_touch: Interactable
var _cab_touch: Interactable
var _bed_touch: Interactable
var _bed_mark: Node3D
var _cloth: Node3D
var _coil: Node3D
var _small_print: MeshInstance3D
var _plate: Node3D
var _wall_block: StaticBody3D
var _wall_said := 0.0

var _wind: AudioStreamPlayer
var _engine: AudioStreamPlayer3D
var _dogs_on := true
var _dog_in := 3.0
var _drip_in := 1.0
var _check_in := 0.0
var _scene_time := 0.0
var _muttered := false

## "", "landing", "open" (waiting for Vale to hide), "hiding", "done".
var _beat := ""
var _beat_time := 0.0
var _passing := 0.0
var _cue := 0
var _barrel_muttered := false

var _ends: Array[Area3D] = []
var _end_said := false


func build() -> void:
	fog_distance = 15.0
	ambient_color = Color(0.30, 0.34, 0.44)
	ambient_energy = 0.20
	# Vale steps down from the cab at the corner.
	spawn = marker(Vector3(-22.0, 0.0, 0.7), -90.0)

	_build_ground()
	_build_garden_wall()
	_build_garden()
	_build_dobbs_yard()
	_build_lane_dressing()
	_build_gate_finds()
	_build_people()
	_build_wall_walk()

	# A low moon: almost nothing, enough to tell wall from sky.
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.62, 0.80)
	moon.light_energy = 0.16
	moon.rotation_degrees = Vector3(-22.0, 140.0, 0.0)
	moon.shadow_enabled = false
	add_child(moon)

	# The sound of the place: wind, a factory engine ticking over behind the
	# green, dogs up the lane, and the drip from the barrel.
	_wind = AudioStreamPlayer.new()
	_wind.stream = Assets.sound("wind")
	_wind.volume_db = -20.0
	add_child(_wind)
	_wind.play()
	_engine = Assets.loop_at("engine", self, Vector3(27.0, 3.0, 7.0), -5.0, 70.0)


func _build_ground() -> void:
	# The lane: mud, with two wheel ruts holding water.
	add_child(Kit.ground(Vector2(70.0, 5.0), "mud", "mud", Vector3(0, 0, 0)))
	for z in [-0.75, 0.75]:
		add_child(Kit.patch(Vector2(70.0, 0.22), "mud", Vector3(0, 0.0, z), "", Color(0.45, 0.47, 0.52)))
	# Verges.
	add_child(Kit.ground(Vector2(70.0, 1.2), "grass", "grass", Vector3(0, 0.01, -3.0)))
	add_child(Kit.ground(Vector2(70.0, 1.2), "grass", "grass", Vector3(0, 0.01, 3.0)))
	# The garden inside the wall.
	add_child(Kit.ground(Vector2(WALL_EAST - WALL_WEST, WALL_Z - WALL_NORTH), "grass", "grass", Vector3((WALL_EAST + WALL_WEST) * 0.5, 0.0, (WALL_Z + WALL_NORTH) * 0.5)))
	# The wall walk, outside the east wall, and the ground beyond the far corner.
	add_child(Kit.ground(Vector2(3.0, 28.0), "earth", "earth", Vector3(WALL_EAST + 1.5, 0.0, -16.5)))
	add_child(Kit.ground(Vector2(36.0, 3.0), "earth", "earth", Vector3(3.0, 0.0, WALL_NORTH - 1.5)))
	# Mrs. Dobbs's yard.
	add_child(Kit.ground(Vector2(14.0, 10.0), "earth", "earth", Vector3(0.0, 0.0, 8.6)))
	# Gravel in front of the gate, and the path to the kitchen step.
	add_child(Kit.patch(Vector2(3.4, 1.7), "gravel", Vector3(0, 0.02, -2.55), "gravel"))
	add_child(Kit.patch(Vector2(1.3, 9.0), "gravel", Vector3(0, 0.02, -8.3), "gravel"))


func _build_garden_wall() -> void:
	var half := GATE_GAP * 0.5
	# Lane side, either side of the gate.
	var west_len := -half - WALL_WEST
	place(Kit.wall(west_len, WALL_H), Vector3(WALL_WEST + west_len * 0.5, 0, WALL_Z))
	var east_len := WALL_EAST - half
	place(Kit.wall(east_len, WALL_H), Vector3(half + east_len * 0.5, 0, WALL_Z))
	var gate := Kit.iron_gate(1.3, 1.9)
	place(gate, Vector3(0, 0, WALL_Z))
	# The gate stands a little open, the way it was left.
	gate.get_node("Leaf").rotation.y = deg_to_rad(28.0)
	# An iron plate on the leaf, at the height of a tall man's mouth.
	_plate = Kit.box(Vector3(0.36, 0.36, 0.014), "iron", Vector3(0.98, 1.72, 0.0), false)
	gate.get_node("Leaf").add_child(_plate)
	_plate.add_child(Kit.decal("decal_scorch", Vector2(0.19, 0.19), Vector3(0, 0.058, 0.009)))

	# East side: the wall walk runs along the outside of this.
	var side_len := WALL_Z - WALL_NORTH
	place(Kit.wall(side_len, WALL_H), Vector3(WALL_EAST, 0, (WALL_Z + WALL_NORTH) * 0.5), 90.0)
	place(Kit.wall(side_len, WALL_H), Vector3(WALL_WEST, 0, (WALL_Z + WALL_NORTH) * 0.5), 90.0)
	place(Kit.wall(WALL_EAST - WALL_WEST, WALL_H), Vector3((WALL_EAST + WALL_WEST) * 0.5, 0, WALL_NORTH))
	# Hedge on the far side of the wall walk: it closes the path in.
	place(Kit.hedge(30.0, 2.4, 1.2), Vector3(WALL_EAST + 3.3, 0, -17.5), 90.0)
	place(Kit.hedge(38.0, 2.4, 1.2), Vector3(3.0, 0, WALL_NORTH - 3.3))

	# The rain barrel at the far corner, under a downpipe from nothing.
	place(Kit.barrel(), BARREL)
	_barrel_touch = touch("rain_barrel", Vector3(1.0, 1.3, 1.0), BARREL + Vector3(0, 0.65, 0), 2.4)
	_barrel_touch.interacted.connect(_on_barrel)


func _build_garden() -> void:
	# The house: two storeys, kitchen at the back of the garden path.
	var house := Kit.facade(11.0, 2, "brick_yellow", [1], 0.0, true)
	place(house, Vector3(-1.0, 0, -13.4))
	place(Kit.box(Vector3(11.0, 5.8, 8.0), "brick_yellow", Vector3(0, 2.9, -4.2)), Vector3(-1.0, 0, -13.4))
	# The kitchen step, where Maud sits.
	place(Kit.box(Vector3(1.7, 0.42, 0.6), "slate", Vector3(0, 0.21, 0), true, "cobble"), Vector3(-1.0, 0, -12.95))
	# Flowerbeds along the inside of the east wall.
	add_child(Kit.patch(Vector2(1.4, 18.0), "earth", Vector3(WALL_EAST - 1.1, 0.02, -15.0), "earth"))
	# A bare tree: three boxes. It only has to be a shape in the fog.
	place(Kit.box(Vector3(0.35, 3.4, 0.35), "wood_dark", Vector3(0, 1.7, 0)), Vector3(9.0, 0, -9.0))
	place(Kit.box(Vector3(0.14, 2.2, 0.14), "wood_dark", Vector3(0.7, 3.6, 0.1), false), Vector3(9.0, 0, -9.0)).rotation.z = -0.5
	place(Kit.box(Vector3(0.12, 1.9, 0.12), "wood_dark", Vector3(-0.6, 3.5, -0.2), false), Vector3(9.0, 0, -9.0)).rotation.z = 0.6


func _build_dobbs_yard() -> void:
	# A paling along the lane with a gap for the yard gate.
	place(Kit.fence(6.4), Vector3(-3.8, 0, 3.6))
	place(Kit.fence(5.0), Vector3(4.5, 0, 3.6))
	place(Kit.fence(10.0), Vector3(-7.0, 0, 8.6), 90.0)
	place(Kit.fence(10.0), Vector3(7.0, 0, 8.6), 90.0)
	place(Kit.cottage(7.0, 4.0, "plaster_soot", true), Vector3(-2.0, 0, 13.6), 180.0)
	# Four sheets and a shift on the line, and the lamp lit behind them.
	place(Kit.washing_line(6.0, 4), Vector3(-1.5, 0, 6.2))
	place(Kit.washing_line(4.0, 2), Vector3(-2.5, 0, 8.0))
	var lamp := OmniLight3D.new()
	lamp.light_color = Assets.LAMP
	lamp.light_energy = 1.6
	lamp.omni_range = 6.0
	lamp.omni_attenuation = 1.2
	lamp.shadow_enabled = true
	lamp.position = Vector3(-1.5, 1.5, 9.4)
	add_child(lamp)
	var flick := LampFlicker.new()
	flick.light = lamp
	flick.amount = 0.12
	lamp.add_child(flick)
	place(Kit.box(Vector3(0.14, 0.2, 0.14), "iron", Vector3(0, 0, 0), false), Vector3(-1.5, 1.35, 9.4))
	# The copper, on its brick setting.
	place(Kit.box(Vector3(1.0, 0.7, 1.0), "brick_soot", Vector3(0, 0.35, 0)), Vector3(3.8, 0, 6.4))
	place(Kit.cylinder(0.42, 0.36, 0.4, "copper", Vector3(0, 0.9, 0), 10), Vector3(3.8, 0, 6.4))
	# The privy.
	place(Kit.box(Vector3(1.2, 2.2, 1.3), "wood_dark", Vector3(0, 1.1, 0)), Vector3(5.6, 0, 11.6))


func _build_lane_dressing() -> void:
	# The corner where the cab waits: the one oil lamp in Old Ford.
	place(Kit.street_lamp(false, 2.9), Vector3(-20.5, 0, 2.9))
	# West of the garden: hedge on the north, cottages dark on the south.
	place(Kit.hedge(16.0, 2.2, 1.0), Vector3(WALL_WEST - 8.0, 0, -3.6))
	place(Kit.cottage(6.5, 4.0, "plaster_soot", false), Vector3(-13.0, 0, 6.8), 180.0)
	place(Kit.cottage(6.0, 4.0, "brick_soot", false), Vector3(-21.5, 0, 7.4), 180.0)
	place(Kit.fence(9.0), Vector3(-12.0, 0, 3.6))
	# East of the yard: hedge, then the back wall of a factory behind the green.
	place(Kit.hedge(9.0, 2.0, 1.0), Vector3(12.0, 0, 3.8))
	place(Kit.box(Vector3(18.0, 6.5, 0.6), "brick_soot", Vector3(0, 3.25, 0)), Vector3(26.0, 0, 4.4))
	place(Kit.box(Vector3(1.6, 14.0, 1.6), "brick_soot", Vector3(0, 7.0, 0)), Vector3(29.0, 0, 8.0))
	# It starts beyond the mouth of the wall walk, which must stay open.
	place(Kit.hedge(14.6, 2.2, 1.0), Vector3(28.7, 0, -3.6))
	# The fog is the edge of the map. These stop the feet.
	add_child(Kit.blocker(Vector3(0.5, 4.0, 12.0), Vector3(-25.5, 2.0, 0)))
	add_child(Kit.blocker(Vector3(0.5, 4.0, 12.0), Vector3(33.0, 2.0, 0)))
	for x in [-24.9, 32.4]:
		var a := Area3D.new()
		a.collision_layer = 0
		a.collision_mask = Game.LAYER_PLAYER
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(0.8, 3.0, 8.0)
		cs.shape = sh
		a.add_child(cs)
		a.position = Vector3(x, 1.5, 0)
		add_child(a)
		a.body_entered.connect(_on_lane_end)
		_ends.append(a)


# ------------------------------------------------------------------ finds

## The five things the gate holds, all within a pace of each other.
func _build_gate_finds() -> void:
	# Claw gouges, high on the lane face of the east post.
	add_child(Kit.decal("decal_gouges", Vector2(0.203, 0.203), GOUGES + Vector3(0, 0, 0.006)))
	_find_touch("n1_gouges", "gatepost", Vector3(0.42, 0.5, 0.12), GOUGES + Vector3(0, 0, 0.03), 1.7, _on_gouges)

	# The latch keep on the inner face of the same post, and what caught on it.
	place(Kit.box(Vector3(0.05, 0.07, 0.09), "iron", Vector3.ZERO, false), Vector3(0.63, 1.06, -3.40))
	_cloth = Kit.quad("oilcloth", Vector2(0.06, 0.24), Vector3(0.615, 0.95, -3.36))
	_cloth.rotation.y = -0.5
	(_cloth as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cloth)
	var back := _cloth.duplicate()
	back.position = Vector3.ZERO
	back.rotation.y = PI
	_cloth.add_child(back)
	_find_touch("n1_oilcloth", "latch", Vector3(0.22, 0.42, 0.22), Vector3(0.60, 0.98, -3.36), 1.7, _on_oilcloth)

	# A snapped coil, half under the foot of the post.
	_coil = Kit.coil()
	_coil.position = Vector3(0.97, 0.062, -3.16)
	_coil.rotation = Vector3(1.4, 0.6, 0.2)
	add_child(_coil)
	_find_touch("n1_coil", "coil", Vector3(0.34, 0.22, 0.34), Vector3(0.97, 0.11, -3.14), 2.2, _on_coil)

	# Two sets of prints in the gravel: the big boot, and beside it a small bare foot.
	for i in 3:
		var boot := Kit.decal("decal_boot", Vector2(0.13, 0.31), Vector3(-0.18 + (i % 2) * 0.26, 0.045, -2.25 - i * 0.34), true)
		boot.rotation.y = 0.12 - (i % 2) * 0.24
		add_child(boot)
	_small_print = Kit.decal("decal_bare", Vector2(0.075, 0.185), Vector3(0.52, 0.045, -2.62), true)
	_small_print.rotation.y = -0.5
	add_child(_small_print)
	_find_touch("n1_prints", "prints", Vector3(1.3, 0.12, 1.2), Vector3(0.15, 0.06, -2.55), 2.4, _on_prints)

	# The scorch ring: only a second look, with the light on it, finds it.
	var scorch := Interactable.make("scorch", Vector3(0.36, 0.38, 0.12), Vector3(0, 0, 0.03))
	scorch.reach = 1.6
	_plate.add_child(scorch)
	scorch.interacted.connect(_on_scorch)
	_touches["n1_scorch"] = scorch

	# The flowerbed, inside the far corner. Nothing is there until after the barrel.
	_bed_mark = Kit.decal("decal_dent", Vector2(0.95, 0.72), BED + Vector3(0, 0.047, 0), true)
	_bed_mark.visible = false
	add_child(_bed_mark)
	_bed_touch = _find_touch("n1_flowerbed", "flowerbed", Vector3(1.5, 0.3, 1.5), BED + Vector3(0, 0.15, 0), 2.6, _on_flowerbed)
	_bed_touch.enabled = false


func _find_touch(find_id: String, label: String, size: Vector3, at: Vector3, reach: float, action: Callable) -> Interactable:
	var t := touch(label, size, at, reach)
	t.interacted.connect(action)
	_touches[find_id] = t
	return t


func _on_gouges(_who: Node3D) -> void:
	if _busy:
		return
	_busy = true
	main.hint("rule")
	var ins := Inspect.rule(self, _p, GOUGES, Vector3.BACK)
	var ok: bool = await ins.done
	if ok:
		_touches["n1_gouges"].enabled = false
		await find("n1_gouges")
	_busy = false


func _on_oilcloth(_who: Node3D) -> void:
	if _busy:
		return
	_busy = true
	Assets.play("pickup", -6.0)
	_cloth.queue_free()
	_touches["n1_oilcloth"].enabled = false
	await find("n1_oilcloth")
	_busy = false


func _on_coil(_who: Node3D) -> void:
	if _busy:
		return
	_busy = true
	_touches["n1_coil"].enabled = false
	main.hint("turn")
	var ins := Inspect.turn(self, _p, _coil)
	var ok: bool = await ins.done
	if ok:
		main.caption(Story.text("finds.n1_coil.stamp"), 5.0)
		await find("n1_coil")
	else:
		_touches["n1_coil"].enabled = true
	_busy = false


func _on_prints(_who: Node3D) -> void:
	if _busy:
		return
	_busy = true
	if not (_p.crouching and _p.lantern.gives_light()):
		await main.think("n1_prints_high")
		if not _p.lantern.gives_light():
			main.hint("lantern")
		main.hint("crouch")
		_busy = false
		return
	_touches["n1_prints"].enabled = false
	# Down close, the soot on the small one shines: it is still wet.
	_small_print.material_override = Assets.decal("decal_bare_wet")
	var eye := Vector3(0.22, 0.66, -2.05)
	await _p.lock_view(Transform3D(Basis.looking_at(Vector3(0.22, 0.0, -2.62) - eye, Vector3.UP), eye), 0.8)
	await wait(0.6)
	await find("n1_prints")
	await _p.unlock_view()
	_busy = false


func _on_scorch(_who: Node3D) -> void:
	if _busy:
		return
	_busy = true
	if not _p.lantern.gives_light():
		await main.think("n1_scorch_dark")
		main.hint("lantern")
		_busy = false
		return
	_touches["n1_scorch"].enabled = false
	var out := _plate.global_transform.basis.z.normalized()
	var mark := _plate.global_position + Vector3(0, 0.058, 0)
	await _p.lock_view(Transform3D(Basis.looking_at(-out, Vector3.UP), mark + out * 0.40 + Vector3(0, -0.03, 0)), 0.8)
	await wait(0.8)
	await find("n1_scorch")
	await _p.unlock_view()
	_busy = false


func _on_flowerbed(_who: Node3D) -> void:
	if _busy:
		return
	_busy = true
	_bed_touch.enabled = false
	await find("n1_flowerbed")
	_busy = false


# ----------------------------------------------------------------- people

func _build_people() -> void:
	# Hobb has not moved from the gate, and will not.
	hobb = Figure.make("hobb")
	place(hobb, Vector3(-1.9, 0, -2.2), 150.0)
	_hobb_touch = touch("hobb", Vector3(0.8, 1.9, 0.8), Vector3(-1.9, 0.95, -2.2), 2.6)
	_hobb_touch.interacted.connect(_on_hobb)
	# The first conversation starts itself as Vale comes up to the gate.
	zone(Vector3(7.0, 3.0, 4.6), Vector3(-0.6, 1.5, -1.0)).body_entered.connect(_on_gate_reached)

	# Maud, on the kitchen step with her sleeve rolled and a lamp she will not put out.
	maud = Figure.seated("maud", 0.42)
	place(maud, Vector3(-1.0, 0, -12.80), 180.0)
	place(Kit.oil_lamp(1.3, 5.0), Vector3(-0.42, 0.42, -12.95))
	_maud_touch = touch("maud", Vector3(0.8, 1.3, 0.9), Vector3(-1.0, 0.75, -12.55), 2.6)
	_maud_touch.interacted.connect(_on_maud)

	# Mrs. Dobbs, where she stood last night: by her washing, the lamp behind it.
	dobbs = Figure.make("dobbs")
	place(dobbs, Vector3(2.4, 0, 6.9), 27.0)
	_dobbs_touch = touch("dobbs", Vector3(0.9, 1.8, 0.9), Vector3(2.4, 0.9, 6.9), 2.6)
	_dobbs_touch.interacted.connect(_on_dobbs)
	zone(Vector3(8.0, 3.0, 4.0), Vector3(1.0, 1.5, 6.2)).body_entered.connect(_on_yard_entered)

	# The cab at the corner, and its driver, who has seen nothing and says so by not turning round.
	var cab := Kit.cab()
	place(cab, CAB, -90.0)
	var driver := Figure.seated("cabman", 0.46)
	driver.solid = false
	driver.watches = false
	driver.position = (cab.get_meta("driver_seat") as Vector3) - Vector3(0, 0.46, 0)
	cab.add_child(driver)
	_cab_touch = touch("cab", Vector3(2.4, 2.3, 1.9), CAB + Vector3(-0.3, 1.2, 0), 2.6)
	_cab_touch.enabled = false
	_cab_touch.interacted.connect(_on_cab)


func _on_gate_reached(_body: Node3D) -> void:
	if _p == null:
		return
	if Game.has_flag("n1_hobb_gate"):
		return
	_on_hobb(_p)


## The one thing Hobb has to say right now, or "" if he has nothing.
func _hobb_line() -> String:
	if not Game.has_flag("n1_hobb_gate"):
		return "n1_hobb_gate"
	if Game.has_flag("n1_barrel"):
		if not Game.has_flag("n1_hobb_barrel"):
			return "n1_hobb_barrel"
		if Game.has_find("n1_flowerbed") and not Game.has_flag("n1_hobb_coal"):
			return "n1_hobb_coal"
		return ""
	if Game.has_find("n1_prints") and not Game.has_flag("n1_hobb_print"):
		return "n1_hobb_print"
	var heard_maud := Game.was_asked("maud", "_opening")
	# Three finds and the girl's account are enough to finish the night.
	if heard_maud and Game.find_count(1) >= 3 and not Game.has_flag("n1_hobb_wall"):
		return "n1_hobb_wall"
	if not heard_maud and not Game.has_flag("n1_hobb_maud"):
		return "n1_hobb_maud"
	if not Game.was_asked("dobbs", "see") and not Game.has_flag("n1_hobb_dobbs"):
		return "n1_hobb_dobbs"
	return ""


func _on_hobb(_who: Node3D) -> void:
	var id := _hobb_line()
	if id == "" or _busy:
		return
	_busy = true
	# The flag for a thing Hobb has said is the id of the talk.
	Game.set_flag(id)
	await main.say(id)
	match id:
		"n1_hobb_wall":
			_wall_block.queue_free()
			_wall_block = null
			main.hint("run")
		"n1_hobb_barrel":
			_cab_touch.enabled = true
	_busy = false


func _on_maud(_who: Node3D) -> void:
	if _busy:
		return
	_busy = true
	await main.interview("maud")
	_busy = false


func _on_dobbs(_who: Node3D) -> void:
	if _busy:
		return
	_busy = true
	await main.interview("dobbs")
	_busy = false


func _on_yard_entered(_body: Node3D) -> void:
	if _p == null:
		return
	if not Game.has_flag("n1_rumour_dobbs"):
		Game.set_flag("n1_rumour_dobbs")
		main.caption_id("n1_rumour_dobbs")


func _on_cab(_who: Node3D) -> void:
	if _busy:
		return
	_busy = true
	Game.set_flag("n1_done")
	Game.save_checkpoint("n1_done")
	Assets.play("door", -6.0, 1.2)
	main.end_night("night1_end")


# ----------------------------------------------------- the wall and the barrel

func _build_wall_walk() -> void:
	# Until Hobb sends him, Vale has no reason to leave the gate.
	_wall_block = Kit.blocker(Vector3(3.6, 3.0, 0.4), Vector3(WALL_EAST + 1.5, 1.5, -4.6))
	add_child(_wall_block)
	zone(Vector3(3.6, 3.0, 1.4), Vector3(WALL_EAST + 1.5, 1.5, -3.6)).body_entered.connect(_on_wall_early)
	# The far corner.
	zone(Vector3(3.6, 3.0, 5.0), Vector3(WALL_EAST + 1.5, 1.5, -24.6)).body_entered.connect(_on_far_corner)


func _on_wall_early(_body: Node3D) -> void:
	if _p == null:
		return
	if _wall_block == null or _wall_said > 0.0:
		return
	_wall_said = 20.0
	main.think("n1_wall_early")


func _on_far_corner(_body: Node3D) -> void:
	if _p == null:
		return
	if _beat == "" and not Game.has_flag("n1_barrel"):
		_run_landing()


## The fear beat. The tell is silence: the dogs stop, and the engine with them.
## Then the slow sound overhead, the lantern guttering, and something soft and
## heavy coming down on the far side of the wall. Only its shadow is seen.
func _run_landing() -> void:
	_beat = "landing"
	notebook_ok = false
	_dogs_on = false
	var quiet := create_tween().set_parallel(true)
	quiet.tween_property(_engine, "volume_db", -70.0, 1.0)
	quiet.tween_property(_wind, "volume_db", -44.0, 1.0)
	await wait(2.4)
	var overhead := Vector3(WALL_EAST - 0.4, 3.4, _p.global_position.z + 1.5)
	Assets.play_at("tik", self, overhead, 0.0, 0.80, 40.0)
	await wait(1.15)
	Assets.play_at("tik", self, overhead, 0.0, 0.74, 40.0)
	await wait(1.35)
	Assets.play_at("spring_wet", self, overhead, 4.0, 1.0, 40.0)
	# The flame gutters for the one-second beat and stands up again as it lands.
	_p.lantern.gutter(1.2)
	await wait(1.1)
	Assets.play_at("thud_soft", self, BED + Vector3(0, 0.3, 0), 8.0, 1.0, 40.0)
	await wait(0.45)
	_sweep_shadow()
	_barrel_touch.label_id = "rain_barrel_hide"
	_beat = "open"
	_beat_time = 0.0


## A black shape crosses the ground in the lantern light, from the wall to the
## hedge, a little ahead of wherever Vale is looking.
func _sweep_shadow() -> void:
	var ahead := -_p.global_transform.basis.z
	ahead.y = 0.0
	var at := _p.global_position + ahead.normalized() * 1.9
	at.x = WALL_EAST - 0.6
	at.y = 0.06
	var shadow := Kit.decal("decal_shadow", Vector2(1.7, 2.6), at, true, Color.BLACK)
	shadow.rotation.y = 0.35
	add_child(shadow)
	var t := create_tween()
	t.tween_property(shadow, "position:x", WALL_EAST + 4.2, 1.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.parallel().tween_property(shadow, "scale", Vector3(0.7, 1.5, 1.0), 1.25)
	t.tween_callback(shadow.queue_free)
	# It passes between the flame and the ground: the light itself dips.
	var dip := create_tween()
	dip.tween_interval(0.3)
	dip.tween_callback(_p.lantern.gutter.bind(0.5))


func _on_barrel(_who: Node3D) -> void:
	if _beat != "open":
		return
	_beat = "hiding"
	_passing = 0.0
	_cue = 0
	_barrel_touch.enabled = false
	Assets.play("slosh", -3.0)
	_p.lantern.snuff()
	# Down among the staves, looking back along the wall through a split.
	_p.seat(BARREL, PI, 0.90)
	main.set_slit(1.0, 0.5)
	main.hint("breath")
	if not _p.gasped.is_connected(_on_gasp):
		_p.gasped.connect(_on_gasp)


## A gasp is heard. Whatever it is comes back along the wall.
func _on_gasp() -> void:
	if _beat != "hiding":
		return
	_passing = maxf(_passing - 2.5, 0.0)
	_cue = 0
	while _cue < PASS_CUES.size() and float(PASS_CUES[_cue][0]) <= _passing:
		_cue += 1


func _update_beat(delta: float) -> void:
	match _beat:
		"open":
			# It is on the other side of the wall, and Vale is standing in the open.
			_beat_time += delta
			if fmod(_beat_time, 4.5) < delta:
				Assets.play_at("drag_soft", self, BED + Vector3(0.6, 0.3, -1.0), 4.0, 0.9, 30.0)
				_p.lantern.gutter(2.5)
			_p.heart_strain = clampf(_beat_time / 14.0, 0.0, 0.6)
			if _beat_time > 12.0 and not _barrel_muttered:
				_barrel_muttered = true
				main.caption(Story.text("lines.n1_barrel_mutter.text"), 4.0)
		"hiding":
			# With his breath held it passes. Breathing, it lingers.
			_passing += delta * (1.0 if _p.holding_breath else 0.4)
			while _cue < PASS_CUES.size() and _passing >= float(PASS_CUES[_cue][0]):
				_play_cue(str(PASS_CUES[_cue][1]))
				_cue += 1
			var near := clampf(1.0 - absf(_passing - 4.8) / 4.8, 0.0, 1.0)
			_p.heart_strain = near * (0.7 if _p.holding_breath else 1.0)
			if _passing >= PASS_SECONDS:
				_end_hide()


func _play_cue(cue: String) -> void:
	var corner := Vector3(WALL_EAST - 0.5, 0.4, WALL_NORTH + 1.0)
	match cue:
		"drag_far":
			Assets.play_at("drag_soft", self, BED + Vector3(0, 0.3, 0), 6.0, 0.9, 30.0)
		"drag_near":
			Assets.play_at("drag_soft", self, corner, 9.0, 0.8, 30.0)
		"tik":
			Assets.play_at("tik", self, corner + Vector3(0, 1.8, 0), -3.0, 0.7, 30.0)
		"spring":
			Assets.play_at("spring_wet", self, corner + Vector3(0, 3.0, 0), 3.0, 1.0, 40.0)


## It has gone. A dog starts up again, a long way off, and Vale climbs out.
func _end_hide() -> void:
	_beat = "done"
	_p.heart_strain = 0.0
	Game.set_flag("n1_barrel")
	await wait(2.0)
	_dogs_on = true
	_dog_in = 0.1
	var back := create_tween().set_parallel(true)
	back.tween_property(_engine, "volume_db", -5.0, 4.0)
	back.tween_property(_wind, "volume_db", -20.0, 4.0)
	await wait(1.6)
	main.set_slit(0.0, 0.7)
	Assets.play("slosh", -5.0, 0.9)
	_p.unseat(BARREL + Vector3(0.1, 0.0, 1.15))
	notebook_ok = true
	_barrel_touch.label_id = "rain_barrel"
	_show_flowerbed()
	Game.save_checkpoint("n1_after_barrel")


func _show_flowerbed() -> void:
	_bed_mark.visible = true
	_bed_touch.enabled = not Game.has_find("n1_flowerbed")


# ------------------------------------------------------------------ the night

func begin(p: Player) -> void:
	_p = p
	Game.night = 1
	p.lantern.burning = true
	if not Game.has_flag("n1_arrived"):
		Game.set_flag("n1_arrived")
		p.lantern.lit = false
		Game.save_checkpoint("n1_old_ford")
	_apply_state()
	main.hint("lantern")


## Put the place the way the flags say it is: after a Continue, or after any
## find. What is in Vale's coat is no longer on the ground.
func _apply_state() -> void:
	for id: String in _touches:
		if Game.has_find(id):
			(_touches[id] as Interactable).enabled = false
	if Game.has_find("n1_oilcloth") and is_instance_valid(_cloth):
		_cloth.queue_free()
	if Game.has_find("n1_coil") and is_instance_valid(_coil):
		_coil.queue_free()
	if Game.has_find("n1_prints"):
		_small_print.material_override = Assets.decal("decal_bare_wet")
	if Game.has_flag("n1_hobb_wall") and _wall_block != null:
		_wall_block.queue_free()
		_wall_block = null
	if Game.has_flag("n1_barrel"):
		_beat = "done"
		_show_flowerbed()
	_cab_touch.enabled = Game.has_flag("n1_hobb_barrel")


func _process(delta: float) -> void:
	if _p == null:
		return
	_wall_said = maxf(_wall_said - delta, 0.0)
	_update_beat(delta)

	# Dogs up the lane, never near. They stop when something is wrong.
	_dog_in -= delta
	if _dog_in <= 0.0 and _dogs_on:
		_dog_in = randf_range(4.0, 11.0)
		var where := Vector3(randf_range(-40.0, 45.0), 1.0, randf_range(14.0, 30.0) * (1.0 if randf() < 0.7 else -1.0))
		Assets.play_at("dog", self, where, 6.0, randf_range(0.85, 1.15), 90.0)
	_drip_in -= delta
	if _drip_in <= 0.0:
		_drip_in = randf_range(1.5, 2.6)
		Assets.play_at("drip", self, BARREL + Vector3(0, 1.0, 0), -2.0, randf_range(0.9, 1.1), 12.0)

	# People stop being something to speak to when they have nothing left to say.
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = 0.3
		_hobb_touch.enabled = _hobb_line() != ""
		_maud_touch.enabled = not main.interview_done("maud")
		_dobbs_touch.enabled = not main.interview_done("dobbs")

	# Eight minutes with a Key find unfound: one line, aimed at the room.
	if not Game.input_locked:
		_scene_time += delta
	if _scene_time > 480.0 and not _muttered:
		_muttered = true
		for id: String in KEY_FINDS:
			if not Game.has_find(id):
				main.caption(Story.text("lines.n1_gate_again.text"), 5.0)
				break


func _on_lane_end(_body: Node3D) -> void:
	if _p == null:
		return
	if _end_said:
		return
	_end_said = true
	await main.think("n1_lane_end")
	await get_tree().create_timer(20.0).timeout
	_end_said = false
