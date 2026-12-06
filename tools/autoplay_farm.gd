extends Node
## Walk-through check of the exterior: every named point is standable, the paths between
## the buildings can actually be walked, the barn loft can be climbed, gates, hide spots
## and switches work, ground surfaces are named correctly and the map borders hold.

## Points that are not places to stand (perches, markers, item spots on furniture).
const NOT_STANDABLE := ["glint", "silo_top", "barn_perch", "barn_loft_door", "transformer",
	"poles", "hens", "cows_paddock", "barn_lantern", "barn_radio", "barn_keys"]


func run(h: Node) -> void:
	print("[autoplay] --- farm ---")
	Game.reset_run()
	await h.load_scene(Game.SCENE_WORLD)
	var p: Player = Game.player
	var w: Node = Game.world
	var farm: Dictionary = w.farm
	var P: Dictionary = farm["points"]
	h.check(p != null and not farm.is_empty(), "world loads with the farm")

	# 1. named points
	for id in P.keys():
		if id in NOT_STANDABLE:
			continue
		var pt: Vector3 = P[id]
		p.teleport(pt + Vector3(0, 0.25, 0), 0.0)
		await h.physics(30)
		var dy := p.global_position.y - pt.y
		var drift := Vector2(p.global_position.x - pt.x, p.global_position.z - pt.z).length()
		h.check(p.is_on_floor() and absf(dy) < 0.2 and drift < 0.25,
			"can stand at %s (dy=%.2f drift=%.2f)" % [id, dy, drift])

	# 2. house -> barn on foot
	p.teleport(House.POINTS["front_yard"] + Vector3(0, 0.1, 0), 0.0)
	await h.physics(10)
	h.check(await h.walk_to(P["yard"], 600), "walks from the front walk into the yard")
	await h.walk_to(Vector3(13.0, 0, -1.0), 600, 0.6)
	h.check(await h.walk_to(P["duke_watch"], 900, 0.6), "walks round the east side of the house, past the bulkhead")
	h.check(await h.walk_to(P["barn_yard"], 1500, 0.6), "walks across to the barn yard")
	h.check(await h.walk_to(P["barn_door_out"], 300), "reaches the barn doors")
	h.check(await h.walk_to(P["barn_door_in"], 300), "walks in through the gap in the barn doors")
	h.check(p.surface == "dirt" or p.surface == "wood", "barn floor has a footstep surface (%s)" % p.surface)
	h.check(await h.walk_to(P["barn_aisle"], 500), "walks up the aisle")
	h.check(await h.walk_to(P["barn_stairs_foot"], 500), "reaches the loft stairs")
	h.check(await h.walk_to(P["barn_stairs_top"], 700), "climbs to the loft (y=%.2f)" % p.global_position.y)
	h.check(absf(p.global_position.y - (P["barn_loft"] as Vector3).y) < 0.12, "is standing on the loft floor")
	h.check(await h.walk_to(P["barn_loft"], 500), "crosses the loft")
	h.check(await h.walk_to(P["barn_loft_west"], 600), "walks round the open bay")
	h.check(await h.walk_to(P["barn_roost"], 600, 0.9), "reaches the roost corner")
	h.check(p.surface == "wood", "loft boards sound like wood (%s)" % p.surface)
	# the open bay is railed: walking at it must not drop you
	p.teleport(P["barn_loft_west"] + Vector3(0, 0.1, 0), 0.0)
	await h.walk_to(P["barn_loft_west"] + Vector3(6.0, 0, 5.0), 240)
	h.check(p.global_position.y > (P["barn_loft"] as Vector3).y - 0.3, "loft rail stops a fall into the bay (y=%.2f)" % p.global_position.y)
	# back down and out of the north door into the paddock
	p.teleport(P["barn_stairs_top"] + Vector3(0, 0.1, 0), 0.0)
	h.check(await h.walk_to(P["barn_stairs_foot"], 700), "walks back down from the loft")
	h.check(await h.walk_to(P["barn_aisle_n"], 700), "walks to the north end of the aisle")
	h.check(await h.walk_to(P["barn_north_out"], 400), "walks out of the north door")
	h.check(await h.walk_to(P["paddock"], 800, 0.6), "walks into the paddock")
	h.check(await h.walk_to(P["paddock_gate"], 900, 0.8), "leaves the paddock by the west gap")

	# 3. farm doors and gates
	for id in farm["doors"].keys():
		var d: Door = farm["doors"][id]
		d.snap(false)
		var yaw := d.global_rotation.y
		var axis := Vector3(cos(yaw), 0, -sin(yaw))
		var nrm := Vector3(sin(yaw), 0, cos(yaw))
		var mid := d.global_position + axis * d.width * 0.5
		var side := 1.0
		p.teleport(mid + nrm * 0.9 + Vector3(0, 0.25, 0), 0.0)
		await h.physics(15)
		if not p.is_on_floor() or (p.global_position - (mid + nrm * 0.9)).length() > 0.6:
			side = -1.0
			p.teleport(mid - nrm * 0.9 + Vector3(0, 0.25, 0), 0.0)
			await h.physics(15)
		await h.use(mid + Vector3(0, minf(1.0, d.height * 0.6), 0))
		if d.locked:
			h.check(not d.is_open, "'%s' is locked" % id)
			continue
		h.check(d.is_open, "'%s' opens" % id)
		await h.physics(60)
		await h.use(mid + Vector3(0, minf(1.0, d.height * 0.6), 0))
		if d.is_open:
			await h.use(d.global_position + d.global_transform.basis.x * d.width * 0.5 + Vector3(0, minf(1.0, d.height * 0.6), 0))
		h.check(not d.is_open, "'%s' closes (side %d)" % [id, int(side)])
		await h.physics(40)
	# barn side door: walk through it
	var side_door: Door = farm["doors"]["barn_side"]
	p.teleport(P["barn_side_out"] + Vector3(0, 0.2, 0), 0.0)
	await h.physics(10)
	await h.use(side_door.global_position + side_door.global_transform.basis.x * 0.45 + Vector3(0, 1.0, 0))
	await h.physics(70)
	h.check(side_door.is_open and await h.walk_to(P["barn_side_in"], 400), "walks in through the barn's side door")
	# stock gate: chained until you hold the keys
	var gate: Door = farm["doors"]["stock_gate"]
	gate.snap(false)
	var gmid := gate.global_position + gate.global_transform.basis.x * gate.width * 0.5 + Vector3(0, 0.9, 0)
	var gstand := Vector3(gmid.x, (P["gate_in"] as Vector3).y + 0.2, gmid.z - 1.3)
	p.teleport(gstand, 0.0)
	await h.physics(10)
	await h.use(gmid)
	h.check(not gate.is_open, "stock gate is chained without the keys")
	h.check(not await h.walk_to(P["gate_out"], 240), "and cannot be walked through")
	Game.add_item("walt_keys")
	p.teleport(gstand, 0.0)
	await h.physics(10)
	await h.use(gmid)
	h.check(gate.is_open, "the keys open the stock gate")
	await h.physics(90)
	h.check(await h.walk_to(P["gate_out"], 500), "walks out through the gate")
	h.check(await h.walk_to(P["road"], 900, 0.6), "reaches the county road")
	h.check(p.surface == "concrete", "road sounds hard underfoot (%s)" % p.surface)

	# 4. hide spots
	for id in farm["hides"].keys():
		var spot: HideSpot = farm["hides"][id]
		p.teleport(spot.exit_global() + Vector3(0, 0.1, 0), 0.0)
		await h.physics(15)
		p.enter_hide(spot)
		await h.physics(20)
		h.check(p.is_hidden() and p.hidden_in == spot, "hides in '%s'" % id)
		var ex := spot.exit_global()
		p.exit_hide()
		await h.physics(30)
		var d2 := Vector2(p.global_position.x - ex.x, p.global_position.z - ex.z).length()
		h.check(not p.is_hidden() and p.is_on_floor() and d2 < 0.35 and absf(p.global_position.y - ex.y) < 0.15,
			"comes back out of '%s' (drift=%.2f dy=%.2f)" % [id, d2, p.global_position.y - ex.y])

	# 5. switches and pickups
	Power.set_grid(true)
	Power.set_breaker(true)
	var barn_a: ElectricLight = farm["lights"]["barn_a"]
	barn_a.set_on(false)
	var sw: LightSwitch = farm["switches"]["barn_inside"]
	p.teleport(P["barn_door_in"] + Vector3(2.6, 0.1, 0.3), 0.0)
	await h.physics(10)
	await h.use(sw)
	h.check(barn_a.is_lit(), "barn switch by the doors turns the barn lights on")
	h.check(Power.lit_count("barn") >= 3, "barn lights register with the power system (%d lit)" % Power.lit_count("barn"))
	await h.use(sw)
	h.check(not barn_a.is_lit(), "and off again")
	var yard_l: ElectricLight = farm["lights"]["barn_yard"]
	yard_l.set_on(false)
	await h.use(farm["switches"]["barn_yard"])
	h.check(yard_l.is_lit(), "yard light switch works")
	Power.set_grid(false)
	await h.physics(2)
	h.check(not yard_l.is_lit(), "grid failure kills the yard light")
	Power.set_grid(true)
	var shed_l: ElectricLight = farm["lights"]["shed"]
	shed_l.set_on(false)
	var ssw: LightSwitch = farm["switches"]["shed"]
	p.teleport(ssw.global_position + Vector3(-0.9, 0, 0) - Vector3(0, 1.25, 0), 0.0)
	await h.physics(15)
	await h.use(ssw)
	h.check(shed_l.is_lit(), "shed light switch works")
	var before := Game.item_count("battery")
	p.teleport(P["barn_bench"] + Vector3(0, 0.1, -0.6), 0.0)
	await h.physics(10)
	await h.use(farm["pickups"]["battery_barn"])
	h.check(Game.item_count("battery") == before + 1, "batteries can be taken from the barn bench")

	# 6. shed, coop, well, pond on foot
	p.teleport(P["drive_start"] + Vector3(0, 0.1, 0), 180.0)
	await h.physics(10)
	await h.hold("move_forward", 40)
	h.check(p.surface == "gravel", "the drive is gravel (%s)" % p.surface)
	h.check(await h.walk_to(P["shed_front"], 1500, 0.6), "walks the spur to the machine shed")
	h.check(await h.walk_to(P["shed_in"], 500, 0.6), "walks into the shed")
	h.check(await h.walk_to(P["pickup_door"], 500, 0.7), "reaches the pickup's door")
	p.teleport(P["pasture"] + Vector3(0, 0.1, 0), 0.0)
	await h.physics(10)
	await h.hold("move_forward", 30)
	h.check(p.surface == "grass", "the pasture is grass (%s)" % p.surface)
	p.teleport(P["yard"] + Vector3(0, 0.1, 0), 0.0)
	await h.physics(10)
	h.check(await h.walk_to(P["clothesline"], 600, 0.7), "walks to the clothesline")
	p.teleport(P["duke_watch"] + Vector3(0, 0.1, 0), 0.0)
	h.check(await h.walk_to(P["well"], 1200, 0.7), "walks to the well")
	h.check(await h.walk_to(P["corn_edge"], 1500, 0.7), "walks to the edge of the corn")
	h.check(await h.walk_to(P["corn_deep"], 1500, 0.8), "pushes into the standing corn")
	h.check(Terrain.in_corn(p.global_position.x, p.global_position.z), "Terrain.in_corn agrees")
	p.teleport(P["pond_shore"] + Vector3(0, 0.1, 0), 0.0)
	await h.walk_to(Vector3(Terrain.POND.x, 0, Terrain.POND.y), 600, 0.3)
	var depth := Terrain.pond_water_y() - p.global_position.y
	h.check(depth < 0.75, "the pond can only be waded, not walked under (depth %.2f)" % depth)
	h.check(await h.walk_to(P["pond_shore"], 600, 0.8), "and you can walk back out")

	# 7. the lane, start to gate
	p.teleport(P["drive_start"] + Vector3(0, 0.1, 0), 0.0)
	await h.physics(10)
	var lane_ok := true
	for z in [60, 120, 180, 240, 300, 360]:
		lane_ok = lane_ok and await h.walk_to(P["drive_%d" % z], 1700, 0.8)
	h.check(lane_ok, "walks the whole lane (z=%.1f)" % p.global_position.z)
	h.check(p.surface == "gravel", "the lane is gravel all the way (%s)" % p.surface)

	# 8. borders
	var probes := [
		["north", Vector3(-40, 0, -70), Vector3(-40, 0, -140), "z", Farm.BOUND_N - 0.5, -1.0],
		["west", Vector3(-66, 0, 10), Vector3(-140, 0, 10), "x", Farm.BOUND_W - 0.5, -1.0],
		["south", Vector3(-40, 0, 62), Vector3(-40, 0, 140), "z", Farm.BOUND_S + 0.5, 1.0],
		["east (creek)", Vector3(60, 0, -20), Vector3(140, 0, -20), "x", Terrain.creek_x(-20.0) + 5.0, 1.0],
		["lane west", Vector3(Terrain.drive_x(200.0), 0, 200), Vector3(-90, 0, 200), "x", Farm.LANE_W - 0.5, -1.0],
		["lane east", Vector3(Terrain.drive_x(200.0), 0, 200), Vector3(90, 0, 200), "x", Farm.LANE_E + 0.5, 1.0],
		["road west", Vector3(0, 0, Terrain.ROAD_Z), Vector3(-120, 0, Terrain.ROAD_Z), "x", -40.5, -1.0],
		["road east", Vector3(0, 0, Terrain.ROAD_Z), Vector3(120, 0, Terrain.ROAD_Z), "x", 46.5, 1.0],
		["road south", Vector3(0, 0, Terrain.ROAD_Z), Vector3(0, 0, Terrain.ROAD_Z + 80.0), "z", Terrain.ROAD_Z + 8.0, 1.0],
	]
	for pr in probes:
		var from: Vector3 = pr[1]
		from.y = Terrain.height(from.x, from.z) + 0.2
		p.teleport(from, 0.0)
		await h.physics(10)
		p.stamina = 1.0
		await h.walk_to(pr[2], 1300, 0.5, true)
		var v := p.global_position.x if String(pr[3]) == "x" else p.global_position.z
		var limit := float(pr[4])
		var inside := v < limit if float(pr[5]) > 0.0 else v > limit
		h.check(inside and p.is_on_floor(), "border holds: %s (%s=%.1f)" % [pr[0], pr[3], v])

	# 9. story hooks exist and are waiting for the story to enable them
	for id in ["feed_hens", "pickup", "climb_gate", "roost"]:
		h.check(farm["use"].has(id) and not (farm["use"][id] as Interactable).enabled, "'%s' exists and is disabled until its beat" % id)
	for id in ["wash_1", "wash_2", "wash_3", "wash_4"]:
		h.check(farm["pickups"].has(id) and not (farm["pickups"][id] as Pickup).enabled, "'%s' is on the line, not yet collectable" % id)
	Power.set_group("", false)
