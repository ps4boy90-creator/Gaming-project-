extends Node
## Walk-through check of the farmhouse: every named point is standable, the three
## staircases can be climbed, doors open, hide spots let you in and back out, switches,
## the flashlight drawer and the power system all work.


func run(h: Node) -> void:
	print("[autoplay] --- house ---")
	Game.reset_run()
	await h.load_scene(Game.SCENE_WORLD)
	var p: Player = Game.player
	var house: Dictionary = Game.world.house
	h.check(p != null and not house.is_empty(), "world loads with the house")

	# 1. named points
	for pt_name in House.POINTS.keys():
		if pt_name == "dinner_seat":
			continue
		var pt: Vector3 = House.POINTS[pt_name]
		p.teleport(pt + Vector3(0, 0.08, 0), 0.0)
		await h.physics(25)
		var dy := p.global_position.y - pt.y
		var drift := Vector2(p.global_position.x - pt.x, p.global_position.z - pt.z).length()
		h.check(p.is_on_floor() and absf(dy) < 0.12 and drift < 0.2,
			"can stand at %s (dy=%.2f drift=%.2f)" % [pt_name, dy, drift])

	# 2. stairs
	p.teleport(House.POINTS["stairs_foot"] + Vector3(0, 0.05, 0), 90.0)
	await h.hold("move_forward", 170)
	h.check(absf(p.global_position.y - House.F2) < 0.1 and p.global_position.x < 0.9,
		"climbs the main stairs (x=%.2f y=%.2f)" % [p.global_position.x, p.global_position.y])
	p.teleport(House.POINTS["stairs_top"] + Vector3(0, 0.05, 0), -90.0)
	await h.hold("move_forward", 170)
	h.check(absf(p.global_position.y - House.F1) < 0.1 and p.global_position.x > 4.8,
		"walks back down the main stairs (x=%.2f y=%.2f)" % [p.global_position.x, p.global_position.y])
	var cellar_door: Door = house["doors"]["cellar"]
	p.teleport(House.POINTS["cellar_door"] + Vector3(0, 0.05, 0), 90.0)
	await h.use(cellar_door.global_position + Vector3(0, 1.0, -0.45))
	h.check(cellar_door.is_open, "cellar door opens")
	await h.physics(60)
	await h.hold("move_forward", 230)
	h.check(absf(p.global_position.y - House.F0) < 0.1 and p.global_position.x < -4.3,
		"walks down the cellar stairs (x=%.2f y=%.2f)" % [p.global_position.x, p.global_position.y])
	h.check(p.surface == "concrete", "cellar floor sounds like concrete (%s)" % p.surface)
	p.teleport(Vector3(-5.1, House.F0 + 0.05, -3.88), -90.0)
	await h.hold("move_forward", 230)
	h.check(absf(p.global_position.y - House.F1) < 0.1 and p.global_position.x > -1.3,
		"climbs back out of the cellar (x=%.2f y=%.2f)" % [p.global_position.x, p.global_position.y])
	p.teleport(House.POINTS["attic_foot"] + Vector3(0, 0.05, 0), 180.0)
	await h.hold("move_forward", 190)
	h.check(absf(p.global_position.y - House.F3) < 0.1,
		"climbs the attic stairs (z=%.2f y=%.2f)" % [p.global_position.z, p.global_position.y])
	p.teleport(House.POINTS["bulkhead_out"] + Vector3(0, 0.05, 0), 90.0)
	await h.hold("move_forward", 200)
	h.check(absf(p.global_position.y - House.F0) < 0.12,
		"bulkhead steps lead down to the cellar door (x=%.2f y=%.2f)" % [p.global_position.x, p.global_position.y])

	# 3. doors
	for id in house["doors"].keys():
		var d: Door = house["doors"][id]
		if id == "wardrobe":
			continue
		d.snap(false)
		var yaw := d.global_rotation.y
		var axis := Vector3(cos(yaw), 0, -sin(yaw))
		var nrm := Vector3(sin(yaw), 0, cos(yaw))
		var mid := d.global_position + axis * d.width * 0.5
		p.teleport(mid + nrm * 0.85 + Vector3(0, 0.05, 0), 0.0)
		await h.physics(10)
		await h.use(mid + Vector3(0, 1.0, 0))
		if d.locked:
			h.check(not d.is_open, "door '%s' is locked" % id)
			continue
		h.check(d.is_open, "door '%s' opens" % id)
		await h.physics(50)
		await h.use(mid + Vector3(0, 1.0, 0) + nrm * 0.0)
		if d.is_open:
			# the open leaf may be between us and the frame: use the leaf itself
			await h.use(d.global_position + (d.global_transform.basis.x * d.width * 0.5) + Vector3(0, 1.0, 0))
		h.check(not d.is_open, "door '%s' closes" % id)
		await h.physics(40)
	# walk out of the front door
	var front: Door = house["doors"]["front"]
	p.teleport(House.POINTS["front_door_in"] + Vector3(0, 0.05, 0), 180.0)
	await h.use(front.global_position + Vector3(0.45, 1.0, 0))
	await h.physics(70)
	await h.hold("move_forward", 46)
	h.check(p.global_position.z > 5.2, "walks out through the front door (z=%.2f)" % p.global_position.z)
	h.check(House.room_at(p.global_position) == "porch", "room_at reports the porch")

	# 4. hide spots
	for id in house["hides"].keys():
		var spot: HideSpot = house["hides"][id]
		p.teleport(spot.exit_global() + Vector3(0, 0.05, 0), 0.0)
		await h.physics(10)
		p.enter_hide(spot)
		await h.physics(20)
		h.check(p.is_hidden() and p.hidden_in == spot, "hides in '%s'" % id)
		var ex := spot.exit_global()
		p.exit_hide()
		await h.physics(30)
		var d2 := Vector2(p.global_position.x - ex.x, p.global_position.z - ex.z).length()
		h.check(not p.is_hidden() and p.is_on_floor() and d2 < 0.35 and absf(p.global_position.y - ex.y) < 0.15,
			"comes back out of '%s' (drift=%.2f dy=%.2f)" % [id, d2, p.global_position.y - ex.y])

	# 5. kitchen: switch, drawer, flashlight
	var kitchen: ElectricLight = house["lights"]["kitchen"]
	var sw: LightSwitch = null
	for c in house["root"].get_children():
		if c is LightSwitch and (c as LightSwitch).targets.has(kitchen):
			sw = c
	h.check(sw != null, "kitchen has a light switch")
	if sw != null:
		kitchen.set_on(true)
		p.teleport(Vector3(4.5, House.F1 + 0.05, 0.1), 0.0)
		await h.physics(5)
		await h.use(sw)
		h.check(not kitchen.is_lit(), "kitchen switch turns the light off")
		await h.use(sw)
		h.check(kitchen.is_lit(), "and back on")
	var dr: Drawer = house["drawers"]["flashlight"]
	p.teleport(Vector3(3.6, House.F1 + 0.05, -2.9), 0.0)
	await h.physics(5)
	await h.use(dr)
	h.check(dr.is_open, "junk drawer opens")
	await h.physics(50)
	await h.use(house["pickups"]["flashlight"])
	h.check(Game.has_item("flashlight"), "flashlight taken from the drawer")

	# 6. power
	Power.set_group("house", true)
	await h.physics(2)
	h.check(Power.lit_count("house") >= 10, "house lights on (%d lit)" % Power.lit_count("house"))
	Power.set_grid(false)
	await h.physics(2)
	h.check(Power.lit_count("house") == 0 and Power.lit_count("porch") == 0, "grid failure kills every mains light")
	p.set_flashlight(true, true)
	await h.physics(2)
	h.check(Power.lit_sources().size() == 1, "flashlight still works without mains")
	Power.set_grid(true)
	Power.set_breaker(false)
	await h.physics(2)
	h.check(Power.lit_count("house") == 0, "main breaker kills the house lights")
	Power.set_breaker(true)
	p.set_flashlight(false, true)
