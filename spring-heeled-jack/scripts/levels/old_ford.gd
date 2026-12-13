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

const WALL_H := 2.13
const WALL_Z := -3.5
const WALL_WEST := -12.0
const WALL_EAST := 18.0
const WALL_NORTH := -27.5
const GATE_GAP := 2.14

var hobb: Figure
var _hobb_talked := false
var _wind: AudioStreamPlayer
var _ends: Array[Area3D] = []
var _end_said := false


func build() -> void:
	card_id = "night1"
	fog_distance = 15.0
	ambient_color = Color(0.30, 0.34, 0.44)
	ambient_energy = 0.20
	spawn = marker(Vector3(-22.6, 0.0, 0.2), -90.0)

	_build_ground()
	_build_garden_wall()
	_build_garden()
	_build_dobbs_yard()
	_build_lane_dressing()
	_build_people()

	# A low moon: almost nothing, enough to tell wall from sky.
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.62, 0.80)
	moon.light_energy = 0.16
	moon.rotation_degrees = Vector3(-22.0, 140.0, 0.0)
	moon.shadow_enabled = false
	add_child(moon)

	_wind = AudioStreamPlayer.new()
	_wind.stream = Assets.sound("wind")
	_wind.volume_db = -20.0
	add_child(_wind)
	_wind.play()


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
	var gate_touch := Interactable.make("gate", Vector3(1.4, 2.0, 0.5), Vector3(0, 1.0, WALL_Z))
	add_child(gate_touch)

	# East side: the wall walk runs along the outside of this.
	var side_len := WALL_Z - WALL_NORTH
	place(Kit.wall(side_len, WALL_H), Vector3(WALL_EAST, 0, (WALL_Z + WALL_NORTH) * 0.5), 90.0)
	place(Kit.wall(side_len, WALL_H), Vector3(WALL_WEST, 0, (WALL_Z + WALL_NORTH) * 0.5), 90.0)
	place(Kit.wall(WALL_EAST - WALL_WEST, WALL_H), Vector3((WALL_EAST + WALL_WEST) * 0.5, 0, WALL_NORTH))
	# Hedge on the far side of the wall walk: it closes the path in.
	place(Kit.hedge(30.0, 2.4, 1.2), Vector3(WALL_EAST + 3.3, 0, -17.5), 90.0)
	place(Kit.hedge(38.0, 2.4, 1.2), Vector3(3.0, 0, WALL_NORTH - 3.3))

	# The rain barrel at the far corner, under a downpipe from nothing.
	var barrel := Kit.barrel()
	place(barrel, Vector3(WALL_EAST + 0.75, 0, WALL_NORTH + 1.2))
	var barrel_touch := Interactable.make("rain_barrel", Vector3(1.0, 1.3, 1.0), Vector3(WALL_EAST + 0.75, 0.65, WALL_NORTH + 1.2))
	add_child(barrel_touch)


func _build_garden() -> void:
	# The house: two storeys, kitchen at the back of the garden path.
	var house := Kit.facade(11.0, 2, "brick_yellow", [1], 0.0, true)
	place(house, Vector3(-1.0, 0, -13.4))
	place(Kit.box(Vector3(11.0, 5.8, 8.0), "brick_yellow", Vector3(0, 2.9, -4.2)), Vector3(-1.0, 0, -13.4))
	# The kitchen step, where Maud sits.
	place(Kit.box(Vector3(1.6, 0.18, 0.6), "slate", Vector3(0, 0.09, 0), true, "cobble"), Vector3(-1.0, 0, -12.8))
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
	place(Kit.hedge(17.0, 2.2, 1.0), Vector3(27.5, 0, -3.6))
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


func _build_people() -> void:
	# Hobb has not moved from the gate.
	hobb = Figure.make("hobb")
	place(hobb, Vector3(-1.9, 0, -2.2), 150.0)
	var talk := Interactable.make("hobb", Vector3(0.8, 1.9, 0.8), Vector3(-1.9, 0.95, -2.2))
	talk.reach = 2.6
	add_child(talk)
	talk.interacted.connect(_on_hobb)


func _on_hobb(_p: Node3D) -> void:
	if _hobb_talked:
		return
	_hobb_talked = true
	await main.say("n1_hobb_gate")
	_hobb_talked = false


func _on_lane_end(_body: Node3D) -> void:
	if _end_said:
		return
	_end_said = true
	await main.think("n1_lane_end")
	await get_tree().create_timer(20.0).timeout
	_end_said = false
