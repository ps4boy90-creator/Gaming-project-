extends Node
## Core-systems check in the gray-box test room (M1 verification).


func run(h: Node) -> void:
	print("[autoplay] --- systems ---")
	Game.reset_run()
	await h.load_scene(Game.SCENE_TEST_ROOM)
	var p: Player = Game.player
	var room: Node3D = get_tree().current_scene.get_node("Room")
	h.check(p != null, "player spawned")
	await h.physics(30)
	h.check(p.is_on_floor(), "player rests on the floor (y=%.2f)" % p.global_position.y)

	# walking + footstep noise
	var noises: Array = []
	var cb := func(pos: Vector3, r: float, kind: String) -> void: noises.append(kind)
	NoiseSys.emitted.connect(cb)
	var start := p.global_position
	p.teleport(Vector3(-2, 0.05, 2.5), 0.0)
	await h.hold("move_forward", 90)
	var walked := start.distance_to(p.global_position)
	h.check(walked > 3.0 and walked < 5.5, "walks ~3 m/s (moved %.2f m in 1.5 s)" % walked)
	h.check(noises.has("step_walk"), "walking emits footstep noise")
	h.check(p.surface == "wood", "surface under feet = wood (got %s)" % p.surface)

	# sprint drains stamina and is faster
	p.teleport(Vector3(-5.5, 0.05, 4.5), 0.0)
	Input.action_press("sprint")
	var s0 := p.global_position
	await h.hold("move_forward", 60)
	Input.action_release("sprint")
	var sprinted := s0.distance_to(p.global_position)
	h.check(sprinted > 4.0, "sprints faster (moved %.2f m in 1 s)" % sprinted)
	h.check(p.stamina < 0.95, "sprinting drains stamina (%.2f)" % p.stamina)
	h.check(noises.has("step_sprint"), "sprinting emits louder noise kind")

	# crouch
	p.teleport(Vector3(-2, 0.05, 2.5), 0.0)
	Input.action_press("crouch")
	await h.physics(20)
	h.check(p.crouching, "crouch engages")
	Input.action_release("crouch")
	await h.physics(20)
	h.check(not p.crouching, "stands back up")

	# stairs
	p.teleport(Vector3(0.2, 0.05, -4.0), 90.0)
	await h.hold("move_forward", 150)
	h.check(p.global_position.y > 0.9 and p.global_position.x < -4.2, "climbs the stairs (y=%.2f)" % p.global_position.y)

	# door
	var door: Door = room.get_node("Door_test")
	p.teleport(Vector3(1.8, 0.05, 0.0), -90.0)
	await h.use(door.global_position + Vector3(0, 1.0, 0.45))
	h.check(door.is_open, "door opens on interact")
	await h.physics(60)
	p.teleport(Vector3(1.6, 0.05, 0.0), -90.0)
	await h.hold("move_forward", 110)
	h.check(p.global_position.x > 3.5, "can walk through the open doorway (x=%.2f)" % p.global_position.x)
	await h.physics(5)
	h.check(p.surface == "concrete", "surface in side room = concrete (got %s)" % p.surface)

	# light switch
	var lit0 := Power.lit_count()
	p.teleport(Vector3(2.2, 0.05, 1.0), -90.0)
	var sw: Node3D = null
	for c in room.get_children():
		if c is LightSwitch and c.position.x < 3.0:
			sw = c
	await h.use(sw)
	h.check(Power.lit_count() == lit0 - 1, "wall switch turns the lamp off (%d -> %d)" % [lit0, Power.lit_count()])
	await h.use(sw)
	h.check(Power.lit_count() == lit0, "and back on")
	Power.set_breaker(false)
	h.check(Power.lit_count("house") == 0, "main breaker kills every mains light")
	Power.set_breaker(true)

	# pickup + flashlight
	p.teleport(Vector3(-2.2, 0.05, -1.4), 0.0)
	await h.use(Vector3(-2.2, 0.80, -2.5))
	h.check(Game.has_item("flashlight"), "picks up the flashlight")
	p.set_flashlight(true)
	await h.physics(3)
	h.check(p.flashlight.is_lit(), "flashlight switches on")
	var has_fl := false
	for s in Power.lit_sources():
		if s["node"] == p.flashlight:
			has_fl = true
	h.check(has_fl, "flashlight is reported to the light registry")
	p.set_flashlight(false)

	# drawer + battery
	var drawer: Drawer = null
	for c in room.get_children():
		if c is Drawer:
			drawer = c
	p.teleport(Vector3(-5.2, 0.05, 0.0), 90.0)
	await h.use(drawer.global_position)
	h.check(drawer.is_open, "drawer opens")
	await h.physics(40)
	var bat: Node3D = null
	for c in drawer.get_children():
		if c is Pickup:
			bat = c
	await h.use(bat)
	h.check(Game.has_item("battery"), "takes the battery out of the open drawer")

	# hiding
	var hs: HideSpot = room.get_node("Hide_test_closet")
	var closet_door: Door = room.get_node("Door_closet")
	closet_door.set_open(true, Vector3(2.2, 0, 2.0), true, true)
	await h.physics(50)
	p.teleport(Vector3(2.27, 0.05, 2.9), 180.0)
	await h.use(hs.global_position + Vector3(0, 1.0, 0))
	h.check(p.is_hidden(), "enters the hiding spot")
	noises.clear()
	await h.physics(150)
	h.check(noises.has("breath"), "breathing makes noise while hidden")
	noises.clear()
	Input.action_press("hold_breath")
	await h.physics(150)
	h.check(p.holding_breath and not noises.has("breath"), "holding breath is silent")
	Input.action_release("hold_breath")
	await h.physics(5)
	p.do_interact()
	await h.physics(5)
	h.check(not p.is_hidden(), "leaves the hiding spot")

	# loose prop noise
	noises.clear()
	for c in room.get_children():
		if c is PhysProp:
			(c as PhysProp).apply_central_impulse(Vector3(0, 0.2, 1.5) * (c as PhysProp).mass)
	await h.physics(90)
	h.check(noises.has("prop"), "knocked-over props make noise")
	NoiseSys.emitted.disconnect(cb)

	# shotgun: loud, and flagged
	Game.add_item("shotgun")
	Game.add_item("shells", 1)
	p.set_shotgun(true)
	p.fire()
	h.check(bool(Game.get_flag("fired_shotgun")), "firing the shotgun is tracked")
	h.check(NoiseSys.last_radius >= 80.0, "gunshot is the loudest noise (r=%.0f)" % NoiseSys.last_radius)
	await h.physics(90)
