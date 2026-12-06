extends Node
## Scripted critical path: a bot plays the whole night to one ending.
##   best     careful, finds Walt's keys          -> everyone reaches the road
##   partial  careful, never finds the keys       -> Eli and June climb the gate
##   worst    careful until the lane, then leaves the family behind
## The bot plays by the player's rules: it walks the same floors (routed over the waypoint
## graph), opens doors, aims at things and presses interact, hides and holds its breath.
## It reads the Mothman only the way a player can: whether it is there to be seen/heard.

var h: Node
var w: Node
var p: Player
var s: Story
var g: Waypoints
var m: Mothman
var aborted := false
## Beats that open with the creature standing somewhere: checked on a cold load too.
const COLD_PERCH := {"a2_loft": "barn_perch", "a4_shed": "house_ridge"}

var which := ""
var _breath := false
var _t0 := 0


func _physics_process(_delta: float) -> void:
	if _breath and is_instance_valid(p) and is_instance_valid(m):
		if p.is_hidden() and m.state != Mothman.S.ABSENT and m.global_position.distance_to(p.global_position) < 3.0:
			Input.action_press("hold_breath")
		else:
			Input.action_release("hold_breath")


func alive() -> bool:
	return not aborted and is_instance_valid(s) and Game.story == s and not s._failing


func fail(what: String) -> void:
	if not aborted:
		aborted = true
		h.check(false, "[%s] %s" % [which, what])
	Input.action_release("move_forward")
	Input.action_release("sprint")
	Input.action_release("hold_breath")


## A check that is skipped once the run has already failed (one failure, one line).
func ck(cond: bool, what: String) -> bool:
	if not aborted and not alive():
		fail("the run stopped: Eli was taken in %s" % (s.current if is_instance_valid(s) else "?"))
	if aborted:
		return false
	return h.check(cond, what)


func refs() -> void:
	w = Game.world
	p = Game.player
	s = Game.story
	g = w.get("graph")
	m = w.get("mothman")
	m.telegraph.connect(func(kind: String) -> void:
		if kind in ["screech", "sniff", "heard_hide", "saw_hide", "spotted", "enter"]:
			print("[autoplay]     (it: %s, %.1f m off, breath %.1f s)" % [kind, m.global_position.distance_to(p.global_position), p.breath_left]))
	m.caught.connect(func(reason: String) -> void:
		print("[autoplay]     (caught: %s in %s, it was %s, %.1f m off, breath %.1f s, hidden %s)" % [reason, s.current, m.state_name(),
			m.global_position.distance_to(p.global_position), p.breath_left, p.is_hidden()]))


## Start a run. `beat` "" = from the dinner table.
func start(beat := "", flags := {}, items := {}) -> void:
	aborted = false
	_breath = false
	Game.reset_run()
	for k in flags.keys():
		Game.set_flag(k, flags[k])
	for k in items.keys():
		Game.add_item(k, int(items[k]))
	Game.checkpoint = beat
	_t0 = Time.get_ticks_msec()
	await h.load_scene(Game.SCENE_WORLD)
	refs()
	await h.physics(4)


func frame() -> void:
	await get_tree().physics_frame


func until(cond: Callable, max_s: float, what := "") -> bool:
	var n := int(max_s * 60.0)
	while n > 0 and alive():
		if cond.call():
			return true
		n -= 1
		await frame()
	if alive() and what != "":
		fail("timed out waiting for: %s (beat %s, objective %s, at %s)" % [what, s.current, s.objective_id, p.global_position])
		for who in s.cast.keys():
			var f: FamilyMember = s.cast[who]
			print("[autoplay]     %s: present=%s at %s moving=%s pose=%s" % [who, f.present, f.global_position, f.is_moving(), f.pose])
	return false


func beat(id: String, max_s := 90.0) -> bool:
	var want := Story.BEATS.find(id)
	var ok: bool = await until(func() -> bool: return Story.BEATS.find(s.current) >= want, max_s, "beat " + id)
	if ok:
		print("[autoplay] %s  (%.0f s wall, %.0f s of the night)" % [id, (Time.get_ticks_msec() - _t0) / 1000.0, s.elapsed])
	return ok


func objective(id: String, max_s := 90.0) -> bool:
	return await until(func() -> bool: return s.objective_id == id, max_s, "objective " + id)


func free_to_move(max_s := 90.0) -> bool:
	return await until(func() -> bool: return not p.control_locked, max_s, "control")


## Walk in a straight line to a point. `pace` is called every frame and may return false to
## stand still for that frame (waiting for someone, freezing while it goes by).
func walk(target: Vector3, radius := 0.45, max_s := 40.0, sprint := false, pace := Callable(), soft := false) -> bool:
	var n := int(max_s * 60.0)
	var ok := false
	var moving := false
	var last := p.global_position
	var still := 0
	var dodge := 0
	var dodges := 0
	while n > 0 and alive():
		var d := target - p.global_position
		d.y = 0.0
		if d.length() < radius:
			ok = true
			break
		var go_on := not p.control_locked and (not pace.is_valid() or bool(pace.call()))
		if go_on != moving:
			moving = go_on
			if moving:
				Input.action_press("move_forward")
				if sprint:
					Input.action_press("sprint")
			else:
				Input.action_release("move_forward")
				Input.action_release("sprint")
		if moving:
			p.yaw = atan2(-d.x, -d.z)
			if dodge > 0:
				# caught on a corner: step round it, one way then the other
				dodge -= 1
				p.yaw += 1.0 if dodges % 2 == 1 else -1.0
			p.pitch = 0.0
			p._apply_look()
			still = still + 1 if p.global_position.distance_to(last) < 0.004 else 0
			last = p.global_position
			if still > 20:
				still = 0
				dodges += 1
				dodge = 24
				if dodges > 6:
					break      # pressed against something: this is as close as it gets
		n -= 1
		await frame()
	Input.action_release("move_forward")
	Input.action_release("sprint")
	if not ok and alive() and not soft:
		fail("could not walk to %s (stopped at %s, beat %s)" % [target, p.global_position, s.current])
	return ok


func open_door(id: String) -> void:
	var d: Door = w.door(id)
	if d == null or d.is_open:
		return
	d.interact(p)
	await h.physics(4)
	if not d.is_open:
		fail("door '%s' would not open (%s)" % [id, d.get_prompt()])
		return
	await h.physics(34)


## Route over the graph to a named node, a named point or a position.
func go(to: Variant, sprint := false, pace := Callable()) -> bool:
	var target: Vector3
	var b := ""
	if to is String and g.has(to):
		b = to
		target = g.pos[to]
	elif to is String:
		target = w.point(to)
		b = g.nearest(target)
	else:
		target = to
		b = g.nearest(target)
	var a := g.nearest(p.global_position)
	var names := g.path(a, b)
	if names.size() >= 2:
		var n0: Vector3 = g.pos[names[0]]
		var n1: Vector3 = g.pos[names[1]]
		if p.global_position.distance_to(n1) < n0.distance_to(n1) and clear_to(n1):
			names.remove_at(0)
	var prev := a
	for n in names:
		if not alive():
			return false
		var did := g.door_between(prev, n) if prev != n else ""
		if did != "":
			await open_door(did)
		if not await walk(g.pos[n], 0.45, 60.0, sprint, pace):
			return false
		prev = n
	var d := target - p.global_position
	d.y = 0.0
	if d.length() > 0.5:
		return await walk(target, 0.4, 20.0, sprint, pace)
	return true


## Nothing solid between the player's knees and `at`.
func clear_to(at: Vector3) -> bool:
	var from := p.global_position + Vector3(0, 0.5, 0)
	var q := PhysicsRayQueryParameters3D.create(from, at + Vector3(0, 0.5, 0), 1)
	return p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Step up to something until it is within reach (or a counter is in the way).
func approach(node: Node3D, reach := 1.5) -> void:
	var d := node.global_position - p.global_position
	d.y = 0.0
	if d.length() > reach:
		await walk(node.global_position, reach, 12.0, false, Callable(), true)


## Cross the map to the graph node nearest a thing; use() then steps up to it.
func go_by(node: Node3D) -> bool:
	return await go(vantage(node))


## The nearest graph node from which the player's own interact ray would land on `node`.
func vantage(node: Node3D) -> String:
	var at := node.global_position
	var list: Array = g.pos.keys()
	list.sort_custom(func(x: String, y: String) -> bool: return (g.pos[x] as Vector3).distance_to(at) < (g.pos[y] as Vector3).distance_to(at))
	var space := p.get_world_3d().direct_space_state
	for i in mini(8, list.size()):
		var eye: Vector3 = (g.pos[list[i]] as Vector3) + Vector3(0, Player.EYE_STAND, 0)
		var q := PhysicsRayQueryParameters3D.create(eye, at + (at - eye).normalized() * 0.4, 1 | 4 | 32)
		q.exclude = [p.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var n: Node = hit["collider"]
		for up in 4:
			if n == null:
				break
			if n == node:
				return list[i]
			n = n.get_parent()
	return list[0]


## Look at a thing and press interact: the player's own ray has to find it.
func press(node: Node3D, what: String, reach := 1.5) -> bool:
	if not alive():
		return false
	await approach(node, reach)
	if not alive():
		return false
	await h.use(node)
	return not is_instance_valid(node) or p._target == node


## press() with a check that it did what it should.
func use(node: Node3D, done: Callable, what: String, reach := 1.5) -> bool:
	if not alive():
		return false
	if node == null:
		fail("nothing to use for: " + what)
		return false
	await press(node, what, reach)
	await h.physics(3)
	if not alive():
		return false
	if done.call():
		return true
	# say what the ray found instead
	var saw := "nothing" if p._target == null else String((p._target as Node).name)
	fail("%s: looked at it from %s and pressed interact, hit %s" % [what, p.global_position, saw])
	return false


func hide_in(spot_id: String) -> bool:
	var spot: HideSpot = w.hide_spot(spot_id)
	p.set_flashlight(false, true)
	if not await walk(spot.exit_global(), 0.5, 20.0):
		return false
	await h.use(spot)
	await h.physics(3)
	if not p.is_hidden():
		# the prompt needs the ray on the trigger: try once more from where we stand
		spot.interact(p)
		await h.physics(3)
	_breath = true
	return h.check(p.is_hidden(), "[%s] hid: %s" % [which, spot_id])


func come_out() -> void:
	_breath = false
	Input.action_release("hold_breath")
	if is_instance_valid(p) and p.is_hidden():
		p.exit_hide()
	await h.physics(6)


func gone() -> bool:
	return m.state == Mothman.S.ABSENT


# ============================================================================ the run

func run(harness: Node, ending: String) -> void:
	h = harness
	which = ending
	if ending == "beats":
		await _beats()
		return
	print("[autoplay] === critical path: %s ===" % ending)
	await start()
	ck(s != null and s.started_at == "a1_dinner", "[%s] the night starts at the dinner table" % which)
	await _act1()
	await _act2()
	await _act3()
	await _act4()
	await _ending(ending)
	Input.action_release("hold_breath")


func _act1() -> void:
	await beat("a1_chickens")
	await free_to_move()
	ck(s.walt.present and s.ruth.present and s.june.present, "[%s] the family is at the table" % which)
	# feed scoop on the porch, then the hens
	await go("porch")
	await use(s._use("feed_bin"), func() -> bool: return Game.has_item("feed"), "feed bin")
	await objective("feed_hens", 10.0)
	await go("coop_gate")
	await open_door("coop_gate")
	await go("coop_in")
	await use(s._use("feed_hens"), func() -> bool: return s._ev.has("fed"), "hen feeder")
	await beat("a1_wash")
	await go("clothesline")
	for id in Story.WASH:
		var item: Pickup = s._pickup(id)
		var before := Game.item_count("wash")
		await use(item, func() -> bool: return Game.item_count("wash") > before, "wash " + id, 1.7)
	ck(Game.item_count("wash") == 4, "[%s] the wash is in" % which)
	await beat("a1_barn_light", 40.0)
	# the barn's yard light
	await go("barn_door_in")
	var sw: LightSwitch = w.get("farm")["switches"]["barn_yard"]
	var yard: ElectricLight = w.light("barn_yard")
	await until(func() -> bool: return s.walt.global_position.distance_to(p.global_position) < 8.0, 40.0, "Walt to walk out to the barn")
	await use(sw, func() -> bool: return yard.switched_on, "barn yard light switch")
	await beat("a1_june", 40.0)
	await go("hall")
	await objective("june_window", 40.0)
	await go("june_window")
	await until(func() -> bool: return m.state == Mothman.S.SCRIPTED, 10.0, "the figure under the window")
	if alive():
		var eye := m.body.eye_position()
		ck(eye.distance_to(p.global_position) > 9.0, "[%s] the figure under June's window is %.0f m off" % [which, eye.distance_to(p.global_position)])
		await p.look_at_point(eye, 0.0)
	await beat("a2_power", 60.0)
	ck(int(Game.get_flag("jump_scares", 0)) == 0, "[%s] Act 1 has no jump scare" % which)


func _act2() -> void:
	await objective("phone", 40.0)
	ck(not Power.grid_on, "[%s] the power is out" % which)
	var phone: Interactable = s._use("landline")
	await go_by(phone)
	await use(phone, func() -> bool: return s._ev.has("phone"), "landline", 1.4)
	await beat("a2_flashlight", 60.0)
	await free_to_move()
	ck(not s.walt.present, "[%s] Walt has gone out" % which)
	var house: Dictionary = w.get("house")
	var drawer: Drawer = house["drawers"]["flashlight"]
	await go_by(drawer)
	await use(drawer, func() -> bool: return drawer.is_open, "junk drawer", 1.3)
	await h.physics(40)
	await use(s._pickup("flashlight"), func() -> bool: return Game.has_item("flashlight"), "flashlight", 1.3)
	await beat("a2_to_barn", 20.0)
	p.set_flashlight(true)
	await go("barn_yard")
	await until(gone, 20.0, "the thing crossing the moon to pass")
	await go("barn_door_in")
	await beat("a2_barn", 20.0)
	var farm: Dictionary = w.get("farm")
	ck((farm["walt_lantern"] as Node3D).visible, "[%s] Walt's lantern is on the barn floor" % which)
	var radio: Pickup = s._pickup("walt_radio")
	await go_by(radio)
	await use(radio, func() -> bool: return Game.has_item("radio"), "Walt's radio")
	if which != "partial":
		var keys: Pickup = s._pickup("walt_keys")
		await go_by(keys)
		await use(keys, func() -> bool: return Game.has_item("walt_keys"), "Walt's keys")
		ck(bool(Game.get_flag("has_walt_keys", false)), "[%s] found Walt's keys" % which)
	await objective("loft", 30.0)
	await go("barn_stairs_top")
	await beat("a2_loft", 20.0)
	await go("barn_roost")
	if alive():
		ck(m.state == Mothman.S.SCRIPTED and m.eyes == 0.0, "[%s] it is already in the rafters, eyes shut" % which)
	await use(s._use("roost"), func() -> bool: return s._ev.has("roost"), "the roost", 1.8)
	await until(func() -> bool: return int(Game.get_flag("jump_scares", 0)) == 1, 30.0, "the rafters")
	if alive():
		var d := m.global_position.distance_to(p.global_position)
		ck(d > 6.0, "[%s] jump scare 1 (rafters) from %.1f m" % [which, d])
	await hide_in("loft_roost")
	await until(func() -> bool: return m.state == Mothman.S.HUNT, 6.0, "the loft hunt")
	await until(gone, 120.0, "it to leave the barn")
	await beat("a2_return", 20.0)
	ck(int(Game.get_flag("deaths", 0)) == 0, "[%s] hid in the loft and was passed over" % which)
	await come_out()
	p.set_flashlight(true)
	await go("back_door_out")
	await go("kitchen_ne")
	await objective("lock_back", 60.0)
	ck(w.door("front").locked, "[%s] Ruth bolted the front door" % which)
	# step clear of the back door so it can shut, then bolt it
	await go(Vector3(4.6, House.F1, -2.6))
	await use(s.uses["back_lock"], func() -> bool: return s._ev.has("back_locked"), "back door bolt", 1.9)
	await beat("a3_surge", 20.0)


func _act3() -> void:
	await beat("a3_breaker", 60.0)
	ck(Power.breaker_on and Power.grid_on, "[%s] every light in the house is on" % which)
	ck(w.door("back").locked and w.door("parents").locked, "[%s] back door bolted, bedroom barricaded" % which)
	p.set_flashlight(false)
	await go("breaker")
	var bk: Interactable = s._use("breaker")
	await use(bk, func() -> bool: return not Power.breaker_on, "main breaker", 1.6)
	if alive():
		ck(float(Game.get_flag("breaker_secs", -1.0)) >= 0.0 and float(Game.get_flag("breaker_secs", 0.0)) < Story.BREAKER_LIMIT,
			"[%s] breaker thrown %.0f s after the surge" % [which, float(Game.get_flag("breaker_secs", -1.0))])
	# back up through the mudroom into the kitchen
	await go("kitchen_n")
	await until(func() -> bool: return int(Game.get_flag("jump_scares", 0)) == 2, 90.0, "the kitchen window")
	await beat("a3_dark", 30.0)
	# it is in the house: the hall closet, and breathe when it is not listening
	await go("hall")
	await hide_in("closet")
	await until(func() -> bool: return m.state != Mothman.S.ABSENT, 5.0)
	await until(gone, 150.0, "it to finish searching the house")
	ck(int(Game.get_flag("deaths", 0)) == 0, "[%s] sat out the search in the closet" % which)
	await come_out()
	await go("stairs_top")
	await walk(w.point("parents_door_out"), 0.4, 15.0)
	await use(s.uses["knock"], func() -> bool: return s._ev.has("knock"), "knock twice", 1.2)
	await until(func() -> bool: return w.door("parents").is_open, 20.0, "Ruth to open the door")
	await h.physics(30)
	await walk(Vector3(-2.7, House.F2, 1.6), 0.5, 20.0)
	await beat("a3_exit", 60.0)
	await free_to_move()
	ck(Hud.clock_text == "5:52 AM", "[%s] the night is sat out to 5:52" % which)
	ck(m.state == Mothman.S.SCRIPTED and Waypoints.structure_at(m.global_position) == "house" and m.global_position.y > House.F3 - 0.5,
		"[%s] it is walking the attic" % which)
	var t0 := s.elapsed
	await go("bulkhead_out")
	await beat("a4_shed", 20.0)
	if alive():
		ck(s.elapsed - t0 < 80.0, "[%s] out through the bulkhead in %.0f s of the 85 s it paces" % [which, s.elapsed - t0])
		ck(int(Game.get_flag("loud_events", 0)) <= Story.LOUD_LIMIT, "[%s] Act 3 was kept quiet (%d loud)" % [which, int(Game.get_flag("loud_events", 0))])
		ck(int(Game.get_flag("light_hunts", 0)) <= 1, "[%s] the dark house drew no hunts" % which)


func _act4() -> void:
	# let Mom and June catch up before crossing
	await until(func() -> bool: return s.ruth.global_position.distance_to(p.global_position) < 6.0, 60.0, "Ruth to come out of the bulkhead")
	if alive():
		ck(s.june.global_position.distance_to(p.global_position) < 9.0, "[%s] June came out with her" % which)
		ck(m.state == Mothman.S.SCRIPTED and m.global_position.y > House.F3, "[%s] it is on the roof, watching" % which)
	await go("shed_in")
	await walk(s.walt.global_position, 3.0, 20.0)
	await objective("walt_up", 40.0)
	if which == "partial":
		# try the truck: it is dead, and it is loud
		var before := int(Game.get_flag("loud_events", 0))
		await go_by(s._use("pickup"))
		await use(s._use("pickup"), func() -> bool: return not s._use("pickup").enabled, "the pickup", 2.0)
		await h.physics(30)
		ck(int(Game.get_flag("loud_events", 0)) == before + 1, "[%s] the starter is one loud noise" % which)
		await go("shed_in")
		await walk(s.walt.global_position, 2.2, 20.0, false, Callable(), true)
	await use(s.uses["walt_help"], func() -> bool: return s._ev.has("walt_up"), "help Walt up", 1.6)
	await beat("a4_drive", 40.0)
	p.set_flashlight(false)
	var leave := which == "worst"
	var pace := func() -> bool:
		if m.state != Mothman.S.ABSENT:
			p.set_flashlight(false)
			return false                      # it is out there: stand still
		if leave or s.current != "a4_drive":
			return true
		return not s.walt.present or s.walt.global_position.distance_to(p.global_position) < 9.0
	for n in ["shed_front", "o_sw", "front_yard", "drive_start", "drive_60", "drive_120", "drive_180", "drive_240", "drive_300", "drive_360", "gate_in"]:
		if not await walk(g.pos[n], 1.2, 400.0, false, pace):
			return
	await beat("a4_gate", 60.0)
	if not alive():
		return
	ck(int(Game.get_flag("deaths", 0)) == 0, "[%s] walked the lane without being taken" % which)
	var gate: Door = w.door("stock_gate")
	match which:
		"best":
			ck(s._together() and s.walt.global_position.distance_to(p.global_position) < 14.0, "[%s] all four reached the gate together" % which)
			await use(gate, func() -> bool: return gate.is_open, "unlock the gate", 1.8)
			await h.physics(50)
		"partial":
			ck(gate.locked and not Game.has_item("walt_keys"), "[%s] the gate is chained and there are no keys" % which)
			await until(func() -> bool: return s._use("climb_gate").enabled, 60.0, "Walt to say go on")
			await use(s._use("climb_gate"), func() -> bool: return not s._use("climb_gate").enabled, "climb the gate", 1.6)
			await until(func() -> bool: return p.global_position.z > Farm.GATE_Z, 10.0, "the climb")
			await free_to_move()
			if alive():
				ck(bool(Game.get_flag("stayed_at_gate", false)) and s.walt.global_position.z < Farm.GATE_Z and s.ruth.global_position.z < Farm.GATE_Z,
					"[%s] Walt and Ruth stayed at the gate" % which)
				ck(s.june.present and s.june.global_position.z > Farm.GATE_Z, "[%s] June is over the gate with Eli" % which)
		"worst":
			ck(bool(Game.get_flag("abandoned_family", false)), "[%s] Eli left them on the lane (%.0f s out of reach)" % [which, float(Game.get_flag("far_secs", 0.0))])
			await use(gate, func() -> bool: return gate.is_open, "unlock the gate", 1.8)
			await h.physics(50)
	await walk(w.point("gate_out"), 0.8, 30.0)
	await beat("a4_reveal", 20.0)
	await walk(w.point("road"), 1.0, 40.0)


func _ending(want: String) -> void:
	await until(func() -> bool: return m.state == Mothman.S.SCRIPTED and m.global_position.y > 6.0, 30.0, "it on the pole")
	if alive():
		var d := m.global_position.distance_to(p.global_position)
		ck(d > 90.0, "[%s] the one clear look is from %.0f m" % [which, d])
		await p.look_at_point(m.global_position, 0.0)
	await until(func() -> bool: return bool(Game.get_flag("revealed", false)), 20.0, "the reveal")
	await until(func() -> bool: return s.done, 120.0, "the ending")
	if not alive():
		return
	ck(s.ending == want, "[%s] ending is '%s' (flags %s)" % [which, s.ending, Game.flags])
	ck(int(Game.get_flag("jump_scares", 0)) == 2, "[%s] exactly two jump scares in the whole night" % which)
	ck(int(Game.get_flag("deaths", 0)) == 0, "[%s] never caught" % which)
	ck(w.get("env") != null and s._dawn >= 0.99, "[%s] it is morning" % which)
	var lines := Story.ending_lines(s.ending, Game.flags)
	match want:
		"partial":
			ck(lines.has("E_PART_03_KEYS"), "[%s] the narrator says why: no keys" % which)
		"worst":
			ck(lines.has("E_WORST_02_RAN"), "[%s] the narrator says why: he ran" % which)
	for id in lines:
		ck(Narration.lines.has(id), "[%s] line %s exists" % [which, id])
	var alone := bool(Game.get_flag("abandoned_family", false))
	var reveal := "N_A4_REVEAL_ALONE" if alone else "N_A4_REVEAL"
	ck(Narration.history.has(reveal) and not Narration.history.has("N_A4_REVEAL" if alone else "N_A4_REVEAL_ALONE"),
		"[%s] the reveal is told %s" % [which, "alone" if alone else "with June beside him"])
	for id in ["CARD_CREDITS_1", "CARD_CREDITS_2", "CARD_CREDITS_3"]:
		ck(Narration.text_of(id) != "" and Narration.text_of(id) != id, "[%s] credits card %s has text" % [which, id])


# ============================================================================ checkpoints

## Every beat loads cold; failure reloads the checkpoint; the lane can go wrong two ways.
func _beats() -> void:
	which = "beats"
	print("[autoplay] === checkpoints ===")
	for b in Story.BEATS:
		await start(b)
		await h.physics(30)
		var ok: bool = alive() and s.started_at == b and Story.BEATS.find(s.current) >= Story.BEATS.find(b)
		var y0 := p.global_position.y
		await h.physics(30)
		var settled: bool = absf(p.global_position.y - y0) < 0.05 and p.global_position.y > House.F0 - 0.5
		h.check(ok and settled, "checkpoint %s loads cold (player at %s, now in %s)" % [b, p.global_position, s.current])
		if COLD_PERCH.has(b):
			var perch: Vector3 = s.graph.perches[COLD_PERCH[b]]
			h.check(s.moth.state == Mothman.S.SCRIPTED and s.moth.global_position.distance_to(perch) < 0.5,
				"  it is on its perch (%s) at %s" % [COLD_PERCH[b], b])
		for n in s.cast.keys():
			var f: FamilyMember = s.cast[n]
			if f.present and Waypoints.structure_at(f.global_position) == "out":
				var gy := Terrain.height(f.global_position.x, f.global_position.z)
				h.check(absf(f.global_position.y - gy) < 0.6, "  %s stands on the ground at %s" % [n, b])
	await _table()
	await _failure()
	await _lane("loud", {"has_walt_keys": true, "loud_events": 9, "breaker_secs": 30.0}, "partial", "E_PART_03_LOUD")
	await _lane("gun", {"has_walt_keys": true, "fired_shotgun": true, "breaker_secs": 400.0}, "worst", "E_WORST_02_GUN")


func _table() -> void:
	var ok := {"breaker_secs": 40.0, "has_walt_keys": true}
	var cases := [
		[ok, "best"],
		[{"breaker_secs": 40.0}, "partial"],
		[{"breaker_secs": 40.0, "has_walt_keys": true, "loud_events": 7}, "partial"],
		[{"breaker_secs": 40.0, "has_walt_keys": true, "loud_events": 6}, "best"],
		[{"breaker_secs": 40.0, "has_walt_keys": true, "fired_shotgun": true}, "partial"],
		[{"breaker_secs": 200.0, "has_walt_keys": true}, "partial"],
		[{"breaker_secs": 40.0, "has_walt_keys": true, "light_hunts": 2}, "partial"],
		[{"breaker_secs": 200.0, "has_walt_keys": true, "fired_shotgun": true}, "worst"],
		[{"breaker_secs": 40.0, "light_hunts": 3, "fired_shotgun": true}, "worst"],
		[{"breaker_secs": 40.0, "has_walt_keys": true, "abandoned_family": true}, "worst"],
	]
	for c in cases:
		h.check(Story.decide_ending(c[0]) == c[1], "ending table: %s -> %s" % [c[0], c[1]])
	h.check(not Story.careless(ok) and Story.careless({"breaker_secs": 40.0, "loud_events": 9}), "a careful night without keys is not 'careless'")


## Stand in the upstairs hall with the light on while it hunts: taken, a fragment over
## black, and the night picks up again from the same checkpoint with the same pockets.
func _failure() -> void:
	await start("a3_dark", {"has_walt_keys": true, "breaker_secs": 22.0}, {"walt_keys": 1})
	await free_to_move(10.0)
	var before := Game.flags.duplicate(true)
	p.teleport(House.POINTS["up_hall"] + Vector3(0, 0.05, 0), 90.0)
	p.set_flashlight(true)
	Game.set_flag("loud_events", 5)          # something done after the checkpoint
	var old := s
	var left := 60 * 60
	while left > 0 and is_instance_valid(s) and not s._failing:
		left -= 1
		await frame()
	var caught: bool = is_instance_valid(s) and s._failing
	h.check(caught, "standing in its way with the light on gets Eli taken")
	h.check(Hud.is_black(), "the screen cuts to black: nothing is shown")
	var n := 60 * 30
	while n > 0 and (Game.story == old or Game.story == null or Game.player == null):
		n -= 1
		await get_tree().process_frame
	await h.physics(20)
	refs()
	aborted = false
	h.check(s != old and s.started_at == "a3_dark", "the night picks up again from the checkpoint (%s)" % s.started_at)
	h.check(int(Game.get_flag("deaths", 0)) == 1, "the failure is counted once")
	h.check(int(Game.get_flag("loud_events", 0)) == int(before.get("loud_events", 0)) and Game.has_item("walt_keys") and bool(Game.get_flag("has_walt_keys", false)),
		"pockets and choices are as they were at the checkpoint")
	h.check(not Power.breaker_on and w.door("parents").locked, "the house is as it was: dark, bedroom barred")


## The careless night: at the second pole it stops keeping pace.
func _lane(label: String, flags: Dictionary, want: String, why: String) -> void:
	which = "lane-" + label
	await start("a4_drive", flags, {"walt_keys": 1})
	await free_to_move(10.0)
	h.check(s.walt.present and s.walt.limp, "[%s] the family sets off down the lane" % which)
	var pace := func() -> bool:
		if m.state != Mothman.S.ABSENT:
			p.set_flashlight(false)
			return false
		return bool(Game.get_flag("lane_lost", false)) or s.walt.global_position.distance_to(p.global_position) < 9.0
	for n in ["drive_start", "drive_60", "drive_120", "drive_180", "drive_240", "drive_300", "drive_360", "gate_in"]:
		if bool(Game.get_flag("lane_lost", false)) and g.pos[n].z < p.global_position.z:
			continue
		if not await walk(g.pos[n], 1.2, 400.0, false, pace):
			return
	h.check(bool(Game.get_flag("lane_lost", false)), "[%s] it stopped keeping pace at the second pole" % which)
	h.check(not s.walt.present and not s.ruth.present, "[%s] Walt and Ruth are gone from the lane" % which)
	h.check(s.june.present == (want == "partial"), "[%s] June %s" % [which, "is still with Eli" if want == "partial" else "is gone too"])
	await beat("a4_gate", 30.0)
	var gate: Door = w.door("stock_gate")
	await use(gate, func() -> bool: return gate.is_open, "unlock the gate", 1.8)
	await h.physics(50)
	await walk(w.point("gate_out"), 0.8, 30.0)
	await beat("a4_reveal", 20.0)
	await walk(w.point("road"), 1.0, 40.0)
	await until(func() -> bool: return m.state == Mothman.S.SCRIPTED and m.global_position.y > 6.0, 30.0, "it on the pole")
	if alive():
		await p.look_at_point(m.global_position, 0.0)
	await until(func() -> bool: return s.done, 120.0, "the ending")
	if alive():
		h.check(s.ending == want, "[%s] ending is '%s'" % [which, s.ending])
		h.check(Story.ending_lines(s.ending, Game.flags).has(why), "[%s] the narrator says why (%s)" % [which, why])
