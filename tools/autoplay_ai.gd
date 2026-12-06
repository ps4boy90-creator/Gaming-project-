extends Node
## Creature check. The walk graph is sound, and the Mothman keeps its promises: it is heard
## before it lands, a hunt is announced and leaves time to hide, doors are opened audibly,
## a quiet hidden player is passed by, the shotgun only calls it, and the director leaves
## real gaps between visits and steps aside for set pieces.

var h: Node
var w: Node
var p: Player
var m: Mothman
var d: Director
var g: Waypoints
var frames := 0
var events: Array = []      # [seconds, kind] — everything the Mothman telegraphs
var catches: Array = []     # [seconds, reason]
var started: Array = []     # [seconds, kind] — director encounters
var ended: Array = []       # seconds
var lurk_seen: Array = []
var _locked: Dictionary = {}


func _physics_process(_delta: float) -> void:
	frames += 1


func now() -> float:
	return float(frames) / 60.0


## Wait (in simulated seconds) until `cond` is true. Returns the time waited, or -1.
func until(cond: Callable, max_s: float) -> float:
	var start := frames
	while frames - start < int(max_s * 60.0):
		if bool(cond.call()):
			return float(frames - start) / 60.0
		await get_tree().physics_frame
	return -1.0


func first(kind: String, after := -1.0) -> float:
	for e in events:
		if String(e[1]) == kind and float(e[0]) >= after:
			return float(e[0])
	return -1.0


func count(kind: String) -> int:
	var n := 0
	for e in events:
		if String(e[1]) == kind:
			n += 1
	return n


func doors() -> Dictionary:
	var out: Dictionary = {}
	for id in w.house["doors"].keys():
		out[id] = w.house["doors"][id]
	for id in w.farm["doors"].keys():
		out[id] = w.farm["doors"][id]
	return out


func reset(setup := "blackout") -> void:
	Input.action_release("hold_breath")
	d.set_mode(Director.Mode.OFF)
	d.held = false
	await until(func() -> bool: return not d._busy_fail, 10.0)
	m.vanish()
	if p.hidden_in != null:
		p.exit_hide(true)
	p.control_locked = false
	p.crouching = false
	m.sniff_chance = 0.65
	p.stamina = 1.0
	p.exhausted = false
	p.breath_left = Player.BREATH_MAX
	p.set_shotgun(false)
	Hud.set_black(false)
	var all := doors()
	for id in all.keys():
		var door: Door = all[id]
		door.locked = bool(_locked[id])
		if door.has_meta("barred"):
			door.remove_meta("barred")
		door.snap(false)
	w.debug_setup(setup)
	d.heat = 0.0
	d._noise_heat = 0.0
	d.probes_since_entry = 0
	d.encounters = 0
	d.tension = 0.0
	m.take_stimulus()
	await h.physics(6)
	events.clear()
	catches.clear()
	started.clear()
	ended.clear()
	lurk_seen.clear()


func look(at: Vector3) -> void:
	await p.look_at_point(at, 0.0)


func run(harness: Node) -> void:
	h = harness
	print("[autoplay] --- ai ---")
	Game.reset_run()
	await h.load_scene(Game.SCENE_WORLD)
	p = Game.player
	w = Game.world
	m = w.mothman
	d = w.director
	g = w.graph
	h.check(m != null and d != null and g != null and w.ambience != null, "world has a Mothman, a director, a graph and an ambience")
	m.telegraph.connect(func(kind: String) -> void: events.append([now(), kind]))
	m.caught.connect(func(reason: String) -> void: catches.append([now(), reason]))
	m.lurk_ended.connect(func(seen: bool) -> void: lurk_seen.append(seen))
	d.encounter_started.connect(func(kind: String) -> void: started.append([now(), kind]))
	d.encounter_ended.connect(func() -> void: ended.append(now()))
	var all := doors()
	for id in all.keys():
		_locked[id] = (all[id] as Door).locked
	await _graph()
	await _lurk()
	await _investigate()
	await _doors()
	await _hunt()
	await _hiding()
	await _shotgun()
	await _director()
	await reset()


# ------------------------------------------------------------------------------ graph

func _graph() -> void:
	await reset()
	var unreachable: Array = []
	for n in g.names:
		if g.path("kitchen_n", n).is_empty():
			unreachable.append(n)
	h.check(unreachable.is_empty(), "every one of the %d graph nodes can be reached from the kitchen %s" % [g.names.size(), unreachable])
	var bad_lurk: Array = []
	for n in g.lurks:
		if not g.perches.has(n):
			bad_lurk.append(n)
	h.check(bad_lurk.is_empty() and g.lurks.size() >= 6, "every lurk spot is a perch (%d) %s" % [g.lurks.size(), bad_lurk])
	var bad_door: Array = []
	for key in g._doors.keys():
		if w.door(String(g._doors[key])) == null:
			bad_door.append(g._doors[key])
	h.check(bad_door.is_empty(), "every door on the graph exists %s" % [bad_door])
	# nodes stand on something, and no edge runs through a wall (doors open for this)
	var all := doors()
	for id in all.keys():
		(all[id] as Door).snap(true)
	await h.physics(8)
	var space := p.get_world_3d().direct_space_state
	var floating: Array = []
	var blocked: Array = []
	for n in g.names:
		var a: Vector3 = g.pos[n]
		var down := PhysicsRayQueryParameters3D.create(a + Vector3(0, 0.7, 0), a - Vector3(0, 0.7, 0), 1)
		if space.intersect_ray(down).is_empty():
			floating.append(n)
		for nb in g.neighbours(n):
			if nb <= n:
				continue
			var b: Vector3 = g.pos[nb]
			var q := PhysicsRayQueryParameters3D.create(a + Vector3(0, 1.1, 0), b + Vector3(0, 1.1, 0), 1)
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and not (hit["collider"] is Door):
				blocked.append("%s-%s (%s at %.1v)" % [n, nb, (hit["collider"] as Node).get_path(), hit["position"]])
	h.check(floating.is_empty(), "every graph node stands on a floor %s" % [floating])
	h.check(blocked.is_empty(), "no graph edge passes through a wall %s" % [blocked])
	for id in all.keys():
		(all[id] as Door).snap(false)
	# the routes the story leans on
	for pair in [["porch", "breaker"], ["back_door_out", "kids"], ["barn_door_out", "barn_roost"],
			["front_yard", "road"], ["kitchen_n", "barn_aisle_n"], ["bulkhead_out", "cellar"]]:
		var path := g.path(String(pair[0]), String(pair[1]))
		h.check(path.size() >= 2, "route %s -> %s (%d nodes, %.0f m)" % [pair[0], pair[1], path.size(), g.path_length(path)])
	h.check(m.state == Mothman.S.ABSENT and not m.visible and m.proximity(p.global_position, 50.0) == 0.0,
		"it starts absent: not drawn, no proximity")


# ------------------------------------------------------------------------------- lurk

func _lurk() -> void:
	await reset()
	var P: Dictionary = w.farm["points"]
	p.teleport(P["duke_watch"] + Vector3(0, 0.1, 0), 0.0)
	await h.physics(10)
	var perch: Vector3 = g.perches["well_figure"]
	# look away from it: it stays and watches
	await look(p.global_position + (p.global_position - perch) + Vector3(0, 1.5, 0))
	h.check(m.lurk("well_figure", 30.0, 20.0, false), "lurk at the well is accepted")
	await h.physics(4)
	h.check(m.state == Mothman.S.LURK and m.visible and m.global_position.distance_to(perch) < 0.2, "it stands by the well, watching")
	h.check(m.proximity(p.global_position, 40.0) > 0.1, "its proximity is felt at %.0f m (%.2f)" % [m.distance_to_player(), m.proximity(p.global_position, 40.0)])
	await h.physics(240)
	h.check(m.state == Mothman.S.LURK and m.global_position.distance_to(perch) < 0.2, "unwatched, it does not move for four seconds")
	h.check(not m.can_see_player() or m.state == Mothman.S.LURK, "watching is not hunting")
	# walk at it: it leaves before you get close
	var closest := 999.0
	Input.action_press("move_forward")
	for i in 900:
		var to := perch - p.global_position
		p.yaw = atan2(-to.x, -to.z) + 0.6   # walk toward it, eyes off it
		p._apply_look()
		closest = minf(closest, m.distance_to_player())
		if m.state != Mothman.S.LURK:
			break
		await get_tree().physics_frame
	Input.action_release("move_forward")
	h.check(m.state == Mothman.S.RETREAT, "walking toward it makes it leave (%s)" % m.state_name())
	h.check(closest > 18.0, "it never lets you closer than its flee distance (closest %.1f m)" % closest)
	var gone := await until(func() -> bool: return m.state == Mothman.S.ABSENT, 20.0)
	h.check(gone >= 0.0 and not m.visible, "it flies off and is gone (%.1f s)" % gone)
	h.check(lurk_seen.size() == 1 and lurk_seen[0] == false, "lurk reported as unseen")
	h.check(catches.is_empty() and count("screech") == 0, "a lurk never hunts or catches")

	# stare at it: it lets you look, then it is not there
	await reset()
	p.teleport(P["duke_watch"] + Vector3(0, 0.1, 0), 0.0)
	await h.physics(10)
	m.lurk("well_figure", 30.0, 12.0, false)
	await h.physics(2)
	await look(m.body.eye_position())
	var stare := await until(func() -> bool: return m.state != Mothman.S.LURK, 10.0)
	h.check(stare > 1.8 and stare < 5.5, "stared at, it holds for a moment and then goes (%.1f s)" % stare)
	h.check(lurk_seen.size() == 1 and lurk_seen[0] == true, "lurk reported as seen")
	await until(func() -> bool: return m.state == Mothman.S.ABSENT, 20.0)

	# arriving on the wing is heard well before it lands
	await reset()
	p.teleport(P["duke_watch"] + Vector3(0, 0.1, 0), 0.0)
	await h.physics(10)
	await look(p.global_position + Vector3(10, 1.5, 6))
	m.lurk("well_figure", 6.0, 5.0, true)
	var landed := await until(func() -> bool: return first("land") >= 0.0, 30.0)
	h.check(landed >= 0.0, "it flies in and lands (%.1f s)" % landed)
	var lead := first("land") - first("thud")
	h.check(first("thud") >= 0.0 and lead >= Mothman.THUD_LEAD, "wing beats are heard %.1f s before it lands (>= %.0f)" % [lead, Mothman.THUD_LEAD])
	h.check(m.perch_at == "well_figure" and m.state == Mothman.S.LURK, "it landed on its perch")
	var left := await until(func() -> bool: return m.state == Mothman.S.ABSENT, 30.0)
	h.check(left > 5.0, "its watch runs out and it leaves on its own (%.1f s)" % left)
	# the ambience answers to it
	await reset()
	p.teleport(P["duke_watch"] + Vector3(0, 0.1, 0), 0.0)
	await h.physics(120)
	h.check(not w.ambience.is_hushed(), "with nothing about, the insects sing")
	m.place(p.global_position + Vector3(0, 0, -14.0), 180.0)
	var hush := await until(func() -> bool: return w.ambience.is_hushed(), 6.0)
	h.check(hush >= 0.0, "the insects stop when it is close (%.1f s)" % hush)
	Game.add_item("flashlight")
	p.set_flashlight(true, true)
	m.place(p.global_position + Vector3(0, 0, -2.5), 180.0)
	await h.physics(20)
	h.check(p.flashlight.base_energy < 4.0, "the flashlight all but dies right next to it (%.1f)" % p.flashlight.base_energy)
	m.vanish()
	await h.physics(20)
	h.check(p.flashlight.base_energy > 9.0, "and recovers when it is gone (%.1f)" % p.flashlight.base_energy)
	p.set_flashlight(false, true)
	var back := await until(func() -> bool: return not w.ambience.is_hushed(), 20.0)
	h.check(back > 1.0, "the insects take a while to come back (%.1f s)" % back)


# ------------------------------------------------------------------------ investigate

## Run until it has gone again. Returns {closest: to `point`, inside: bool, hunted: bool, t: seconds}.
func _watch(point: Vector3, max_s: float) -> Dictionary:
	var out := {"closest": 999.0, "inside": false, "hunted": false, "t": -1.0, "max_tension": 0.0}
	var start := frames
	while frames - start < int(max_s * 60.0):
		if m.state == Mothman.S.ABSENT:
			out["t"] = float(frames - start) / 60.0
			break
		out["closest"] = minf(float(out["closest"]), m.global_position.distance_to(point))
		if House.room_at(m.global_position) != "" and House.room_at(m.global_position) != "porch":
			out["inside"] = true
		if m.state == Mothman.S.HUNT:
			out["hunted"] = true
		out["max_tension"] = maxf(float(out["max_tension"]), d.tension)
		await get_tree().physics_frame
	return out


func _investigate() -> void:
	await reset()
	# the player is upstairs, in the dark, making no sound
	p.teleport(House.POINTS["parents"] + Vector3(0, 0.05, 0), 0.0)
	await h.physics(20)
	var kitchen: Vector3 = House.POINTS["kitchen"]
	m.investigate(kitchen, true, 4.0)
	h.check(m.state == Mothman.S.INVESTIGATE and m.distance_to_player() > 60.0, "sent to look at the kitchen, it starts far away (%.0f m)" % m.distance_to_player())
	h.check(m.global_position.z < 30.0, "it does not come from the road (z=%.0f)" % m.global_position.z)
	var r := await _watch(kitchen, 150.0)
	var lead := first("land") - first("thud")
	h.check(first("land") >= 0.0 and lead >= Mothman.THUD_LEAD, "wing beats %.1f s before it lands by the house" % lead)
	h.check(first("door_open") > first("land"), "it opens a door to come in, and that is heard")
	h.check(bool(r["inside"]) and float(r["closest"]) < 2.5, "it walks into the kitchen (closest %.1f m)" % float(r["closest"]))
	h.check(not bool(r["hunted"]) and count("screech") == 0, "it never noticed the player upstairs: no hunt")
	h.check(float(r["t"]) > 0.0, "it looks the place over and leaves (%.0f s in all)" % float(r["t"]))
	h.check(catches.is_empty(), "nobody was caught")
	h.check(count("chitter") >= 1, "it is audible while it searches (%d chitters)" % count("chitter"))

	# enter = false: it comes to the outside of the house and no further
	await reset()
	p.teleport(House.POINTS["parents"] + Vector3(0, 0.05, 0), 0.0)
	await h.physics(20)
	m.investigate(kitchen, false, 4.0)
	r = await _watch(kitchen, 120.0)
	h.check(not bool(r["inside"]) and float(r["closest"]) < 12.0 and count("door_open") == 0,
		"told to stay out, it stalks past outside (closest %.1f m, no doors)" % float(r["closest"]))
	h.check(float(r["t"]) > 0.0 and catches.is_empty(), "and leaves again (%.0f s)" % float(r["t"]))

	# a noise while it is here pulls it over
	await reset()
	p.teleport(House.POINTS["parents"] + Vector3(0, 0.05, 0), 0.0)
	await h.physics(20)
	m.investigate(kitchen, true, 30.0)
	await until(func() -> bool: return m.state == Mothman.S.INVESTIGATE and not m.is_moving(), 90.0)
	var living: Vector3 = House.POINTS["living"]
	NoiseSys.emit(living, 12.0, "prop")
	var went := await until(func() -> bool: return m.global_position.distance_to(living) < 2.5, 30.0)
	h.check(went >= 0.0, "a thump in the living room draws it there (%.1f s)" % went)
	h.check(m.state == Mothman.S.INVESTIGATE, "an unseen noise is investigated, not hunted")
	# a quiet noise far away is not heard at all
	var before := m.last_known
	NoiseSys.emit(House.POINTS["attic"], 2.0, "step")
	await h.physics(5)
	h.check(m.last_known == before, "a faint sound two floors up does not reach it")
	m.vanish()


# ------------------------------------------------------------------------------ doors

func _doors() -> void:
	# locked: it rattles the door, then forces it
	await reset()
	p.teleport(House.POINTS["parents"] + Vector3(0, 0.05, 0), 0.0)
	await h.physics(20)
	for id in ["front", "back", "bulkhead"]:
		w.door(id).locked = true
	var kitchen: Vector3 = House.POINTS["kitchen"]
	m.investigate(kitchen, true, 3.0)
	var r := await _watch(kitchen, 150.0)
	var rattle := first("rattle")
	var opened := first("door_open", rattle)
	h.check(rattle >= 0.0 and opened - rattle >= 2.5, "a locked door is rattled for %.1f s before it gives" % (opened - rattle))
	h.check(bool(r["inside"]), "then it comes in anyway")

	# barred: it cannot get through, and gives up
	await reset()
	p.teleport(House.POINTS["parents"] + Vector3(0, 0.05, 0), 0.0)
	await h.physics(20)
	for id in ["front", "back", "bulkhead"]:
		w.door(id).set_meta("barred", true)
	m.investigate(kitchen, true, 3.0)
	r = await _watch(kitchen, 150.0)
	h.check(first("rattle") >= 0.0 and count("door_open") == 0, "a barred door is tried and holds")
	h.check(not bool(r["inside"]) and float(r["t"]) > 0.0, "it never gets inside, and leaves (%.0f s)" % float(r["t"]))
	h.check(catches.is_empty(), "nobody was caught")


# ------------------------------------------------------------------------------- hunt

func _hunt() -> void:
	# standing in a lit room, doing nothing: it finds you, announces itself, and takes you
	await reset("evening")
	d.safe_point = House.POINTS["kitchen"] + Vector3(0, 0.05, 0)
	var living: Vector3 = House.POINTS["living"]
	p.teleport(living + Vector3(0, 0.05, 0), 0.0)
	await h.physics(20)
	m.investigate(living, true, 6.0)
	var t0 := now()
	var got := await until(func() -> bool: return not catches.is_empty(), 150.0)
	h.check(got >= 0.0 and String(catches[0][1]) == "seen", "standing in the light, the player is caught (%.0f s after it set out)" % got)
	var screech := first("screech")
	h.check(screech >= t0, "a screech announces the hunt")
	var lead := float(catches[0][0]) - screech if not catches.is_empty() else 0.0
	h.check(lead >= Mothman.HUNT_LEAD - 0.2, "from the screech the player had %.1f s (>= %.0f)" % [lead, Mothman.HUNT_LEAD])
	h.check(first("thud") >= 0.0 and first("land") - first("thud") >= Mothman.THUD_LEAD, "and heard it land before that")
	h.check(int(Game.get_flag("deaths", 0)) == 1, "the failure is counted")
	h.check(p.control_locked, "control is taken away at the cut to black")
	var back := await until(func() -> bool: return not d._busy_fail, 12.0)
	h.check(back >= 0.0 and not p.control_locked and p.global_position.distance_to(d.safe_point) < 1.0,
		"after the cut the player is back at the safe point with control (%.1f s)" % back)
	h.check(m.state == Mothman.S.ABSENT, "and it is gone")
	h.check(d.quiet_left >= Director.QUIET_MIN - 0.5, "with a full quiet gap ahead (%.0f s)" % d.quiet_left)

	# the same, but the player runs: sprinting away from the screech is enough to live
	await reset("evening")
	p.teleport(living + Vector3(0, 0.05, 0), 0.0)
	await h.physics(20)
	m.investigate(living, true, 6.0)
	var heard := await until(func() -> bool: return first("screech") >= 0.0, 150.0)
	h.check(heard >= 0.0, "second hunt begins")
	# out through the mudroom and the kitchen, away from wherever it came in
	var from_front := m.global_position.z > 0.0
	var route: Array = [Vector3(-4.5, 0.5, 0.5), Vector3(-4.5, 0.5, -1.7), Vector3(-1.0, 0.5, -2.3), Vector3(1.9, 0.5, -2.7), Vector3(4.6, 0.5, -2.6)]
	if not from_front:
		route = [Vector3(-0.7, 0.5, 2.5), Vector3(0.0, 0.5, 3.1), Vector3(2.6, 0.5, 3.3), Vector3(5.2, 0.5, 2.6)]
	for id in ["living_mudroom", "kitchen_mudroom", "kitchen_hall"]:
		w.door(id).snap(true)
	for pt in route:
		await h.walk_to(pt, 400, 0.5, true)
	# upstairs and into the wardrobe
	await h.walk_to(House.POINTS["stairs_foot"], 400, 0.5, true)
	await h.walk_to(House.POINTS["stairs_top"], 600, 0.5, true)
	h.check(catches.is_empty(), "running from the screech, the player reaches the stairs alive")
	m.vanish()

	# already hunting, it finds the player standing in the dark: it shrieks first
	await reset()
	p.teleport(House.POINTS["kitchen"] + Vector3(0, 0.05, 0), 0.0)
	await h.physics(10)
	m.hunt(House.POINTS["kitchen"], 30.0)
	got = await until(func() -> bool: return not catches.is_empty() or m.state == Mothman.S.ABSENT, 150.0)
	var spotted := first("spotted")
	h.check(not catches.is_empty() and spotted >= 0.0, "hunting the dark kitchen, it spots the player standing there")
	if not catches.is_empty() and spotted >= 0.0:
		h.check(float(catches[0][0]) - spotted >= Mothman.SPOT_PAUSE, "from the shriek to the catch: %.1f s (>= %.1f)" % [float(catches[0][0]) - spotted, Mothman.SPOT_PAUSE])
	await until(func() -> bool: return not d._busy_fail, 12.0)

	# outdoors: crouched in the standing corn it cannot find you
	await reset()
	var P: Dictionary = w.farm["points"]
	p.teleport(P["corn_deep"] + Vector3(0, 0.1, 0), 0.0)
	Input.action_press("crouch")
	await h.physics(20)
	h.check(p.crouching and Terrain.in_corn(p.global_position.x, p.global_position.z), "player is crouched deep in the corn")
	m.hunt(P["corn_edge"], 25.0)
	var ever_seen := false
	var nearest := 999.0
	var start := frames
	while frames - start < 150 * 60 and m.state != Mothman.S.ABSENT and catches.is_empty():
		ever_seen = ever_seen or m.sees_player
		if not m.in_flight():
			nearest = minf(nearest, m.distance_to_player())
		await get_tree().physics_frame
	Input.action_release("crouch")
	h.check(not ever_seen and catches.is_empty() and m.state == Mothman.S.ABSENT, "it searches the field edge (%.0f m away) and gives up" % nearest)
	await h.physics(10)

	# outdoors, standing in the open with the flashlight on: it sees you from a long way off
	await reset()
	p.teleport(P["yard"] + Vector3(0, 0.1, 0), 0.0)
	Game.add_item("flashlight")
	p.set_flashlight(true, true)
	await h.physics(10)
	m.hunt(P["duke_watch"], 30.0)
	got = await until(func() -> bool: return not catches.is_empty() or m.state == Mothman.S.ABSENT, 150.0)
	h.check(not catches.is_empty(), "standing in the yard with a light, the player is found and caught")
	var warn := first("screech")
	if not catches.is_empty():
		h.check(float(catches[0][0]) - warn >= Mothman.HUNT_LEAD, "with %.1f s of warning from the first screech" % (float(catches[0][0]) - warn))
		h.check(first("spotted") >= 0.0 and float(catches[0][0]) - first("spotted") >= Mothman.SPOT_PAUSE, "and a shriek when it saw the light")
	p.set_flashlight(false, true)
	await until(func() -> bool: return not d._busy_fail, 12.0)


# ----------------------------------------------------------------------------- hiding

func _hold_breath_near(dist: float) -> void:
	if m.distance_to_player() < dist:
		Input.action_press("hold_breath")
	else:
		Input.action_release("hold_breath")


func _hiding() -> void:
	# hidden before it arrives, quiet while it is near: it searches and goes
	await reset()
	var closet: HideSpot = w.hide_spot("closet")
	p.teleport(closet.exit_global() + Vector3(0, 0.05, 0), 0.0)
	await h.physics(10)
	p.enter_hide(closet)
	await h.physics(10)
	h.check(p.is_hidden() and closet.occupied, "player is in the hall closet")
	m.sniff_chance = 1.0        # the hard case: it comes right up to the door and listens
	m.hunt(House.POINTS["hall"], 22.0)
	h.check(first("screech") >= 0.0, "a hunt on the house starts with a screech, even from far off")
	var min_breath := p.breath_left
	var closest := 999.0
	var start := frames
	var searched := false
	while frames - start < 150 * 60 and m.state != Mothman.S.ABSENT and catches.is_empty():
		closest = minf(closest, m.distance_to_player())
		if House.room_at(m.global_position) != "":
			searched = true
		_hold_breath_near(2.4)
		min_breath = minf(min_breath, p.breath_left)
		await get_tree().physics_frame
	Input.action_release("hold_breath")
	h.check(min_breath > 1.0, "holding breath only while it is within 2.4 m never ran the lungs out (%.1f s spare)" % min_breath)
	h.check(searched and closest < 1.4 and count("sniff") >= 1, "it searched the house and stood listening %.1f m from the closet" % closest)
	h.check(catches.is_empty() and m.state == Mothman.S.ABSENT, "hidden and holding breath, the player is passed by (%s)" % m.state_name())
	h.check(count("saw_hide") == 0 and count("heard_hide") == 0, "it never learned of the hiding place")

	# breathing while it stands outside the closet door gives the place away
	await reset()
	p.teleport(closet.exit_global() + Vector3(0, 0.05, 0), 0.0)
	await h.physics(10)
	p.enter_hide(closet)
	await h.physics(10)
	m.sniff_chance = 1.0
	m.hunt(House.POINTS["hall"], 40.0)
	var found := await until(func() -> bool: return not catches.is_empty() or m.state == Mothman.S.ABSENT, 200.0)
	h.check(found >= 0.0 and not catches.is_empty() and String(catches[0][1]) == "hide", "breathing with it at the door, the player is found (%s)" % [catches])
	h.check(count("heard_hide") >= 1 and first("heard_hide") > first("sniff") and first("sniff") >= 0.0, "because it came to listen and heard the breathing")
	var heard_t := first("heard_hide")
	if not catches.is_empty():
		h.check(float(catches[0][0]) - heard_t >= 1.2, "even then there were %.1f s between being heard and being taken" % (float(catches[0][0]) - heard_t))
	await until(func() -> bool: return not d._busy_fail, 12.0)

	# out of breath: a winded player is heard from further off, and hiding gets the breath back
	await reset()
	p.stamina = 0.2
	p._regen_wait = 0.0
	p.teleport(closet.exit_global() + Vector3(0, 0.05, 0), 0.0)
	await h.physics(4)
	p.enter_hide(closet)
	var loud := 0.0
	for i in 90:
		await get_tree().physics_frame
		if NoiseSys.last_kind == "breath":
			loud = maxf(loud, NoiseSys.last_radius)
	h.check(loud > NoiseSys.R["breath"] * 2.0, "hiding out of breath is loud (heard at %.1f m)" % loud)
	await h.physics(60 * 5)
	h.check(p.stamina > 0.9, "a few seconds in hiding and the breath is back (stamina %.2f)" % p.stamina)
	await h.physics(90)
	h.check(NoiseSys.last_kind == "breath" and NoiseSys.last_radius <= NoiseSys.R["breath"] + 0.01, "and the breathing is quiet again (%.1f m)" % NoiseSys.last_radius)

	# seen going in: hiding in front of it does not work
	await reset("evening")
	var couch: HideSpot = w.hide_spot("couch")
	p.teleport(couch.exit_global() + Vector3(0, 0.05, 0), 0.0)
	await h.physics(10)
	m.investigate(House.POINTS["living"], true, 6.0)
	var seen := await until(func() -> bool: return m.state == Mothman.S.HUNT and m.sees_player, 150.0)
	h.check(seen >= 0.0, "it sees the player in the living room")
	p.enter_hide(couch)
	await h.physics(3)
	h.check(count("saw_hide") == 1, "it watched the player duck behind the couch")
	found = await until(func() -> bool: return not catches.is_empty() or m.state == Mothman.S.ABSENT, 60.0)
	h.check(not catches.is_empty() and String(catches[0][1]) == "hide", "and takes them from the hiding place")
	await until(func() -> bool: return not d._busy_fail, 12.0)

	# seen, but the player breaks line of sight and then hides: that works
	await reset("evening")
	Power.set_grid(false)
	p.teleport(House.POINTS["up_hall"] + Vector3(0, 0.05, 0), 0.0)
	await h.physics(10)
	var bed: HideSpot = w.hide_spot("bed_parents")
	w.door("parents").snap(true)
	m.hunt(House.POINTS["hall"], 18.0)
	await until(func() -> bool: return House.room_at(m.global_position) != "", 120.0)
	await h.walk_to(bed.exit_global(), 600, 0.6)
	p.enter_hide(bed)
	start = frames
	while frames - start < 150 * 60 and m.state != Mothman.S.ABSENT and catches.is_empty():
		_hold_breath_near(2.4)
		await get_tree().physics_frame
	Input.action_release("hold_breath")
	h.check(catches.is_empty() and m.state == Mothman.S.ABSENT, "hiding upstairs before it gets there works (%s)" % [catches])


# ---------------------------------------------------------------------------- shotgun

func _shotgun() -> void:
	await reset()
	var P: Dictionary = w.farm["points"]
	p.teleport(P["yard"] + Vector3(0, 0.1, 0), 0.0)
	await h.physics(10)
	Game.add_item("shotgun")
	Game.add_item("shells", 2)
	p.set_shotgun(true)
	# it is standing off, looking at something else
	m.investigate(P["duke_watch"], false, 40.0)
	await until(func() -> bool: return m.state == Mothman.S.INVESTIGATE and not m.is_moving(), 60.0)
	h.check(m.state == Mothman.S.INVESTIGATE, "it is out in the yard (%.0f m away)" % m.distance_to_player())
	if m.state == Mothman.S.HUNT:
		m._windup = 99.0
	await look(m.global_position + Vector3(0, 1.3, 0))
	await h.physics(2)
	p.fire()
	await h.physics(3)
	h.check(count("shot") == 1, "the shot hits it")
	h.check(m.state == Mothman.S.HUNT and m.visible, "it is not hurt, and now it is hunting (%s)" % m.state_name())
	h.check(m.last_known.distance_to(p.global_position) < 1.0, "it knows exactly where the shot came from")
	h.check(bool(Game.get_flag("fired_shotgun", false)), "firing is remembered for the ending")
	m.vanish()
	# fired with nothing about, during the siege: the quiet is over
	await reset()
	p.teleport(House.POINTS["kitchen"] + Vector3(0, 0.05, 0), 0.0)
	d.set_mode(Director.Mode.SIEGE, 60.0)
	await h.physics(30)
	await h.physics(120)                 # the pump: it cannot be fired again at once
	p.set_shotgun(true)
	p.fire()
	var came := await until(func() -> bool: return not started.is_empty(), 6.0)
	h.check(came >= 0.0 and came < 4.0 and String(started[0][1]) == "noise", "a gunshot in the quiet brings it at once (%.1f s, %s)" % [came, started])
	h.check(m.state == Mothman.S.INVESTIGATE, "it comes to where the shot was")
	d.set_mode(Director.Mode.OFF)


# --------------------------------------------------------------------------- director

func _director() -> void:
	# AMBIENT: it only ever watches
	await reset()
	var P: Dictionary = w.farm["points"]
	p.teleport(P["yard"] + Vector3(0, 0.1, 0), 0.0)
	await h.physics(10)
	d.set_mode(Director.Mode.AMBIENT, 3.0)
	var began := await until(func() -> bool: return not started.is_empty(), 10.0)
	h.check(began >= 2.5 and String(started[0][1]) == "lurk", "ambient mode: after the first gap it comes to watch (%.1f s)" % began)
	h.check(m.state == Mothman.S.LURK and m.distance_to_player() > 30.0, "from a distance (%.0f m, %s)" % [m.distance_to_player(), m.perch_at])
	var over := await until(func() -> bool: return not ended.is_empty(), 60.0)
	h.check(over >= 0.0 and catches.is_empty() and count("screech") == 0, "and goes without hunting (%.0f s)" % over)
	var again := await until(func() -> bool: return started.size() >= 2, 120.0)
	var gap := float(started[1][0]) - float(ended[0]) if started.size() >= 2 else -1.0
	h.check(again >= 0.0 and gap >= Director.QUIET_MIN, "the quiet between visits is %.0f s (>= %.0f)" % [gap, Director.QUIET_MIN])
	# a set piece takes it away
	d.hold(true)
	h.check(not d.in_encounter, "hold() ends the director's encounter")
	m.place(P["well_figure"], 0.0)
	var n := started.size()
	await h.physics(60 * 100)
	h.check(started.size() == n and m.state == Mothman.S.SCRIPTED, "held for 100 s: the director starts nothing and leaves it where the story put it")
	d.hold(false)
	h.check(m.state == Mothman.S.ABSENT and d.quiet_left >= Director.QUIET_MIN, "released: it is gone and a full quiet gap follows (%.0f s)" % d.quiet_left)

	# SIEGE, dark and quiet: it circles outside first, and only later comes in
	await reset()
	var attic: HideSpot = w.hide_spot("attic")
	p.teleport(attic.exit_global() + Vector3(0, 0.05, 0), 0.0)
	await h.physics(10)
	p.enter_hide(attic)
	Input.action_press("hold_breath")   # the test does not model breathing; see _hiding()
	d.set_mode(Director.Mode.SIEGE, 2.0)
	var kinds: Array = []
	var gaps: Array = []
	var start := frames
	var breath_t := 0
	while frames - start < 60 * 420 and started.size() < 3:
		# breathe in the gaps, hold it while it is in the house
		if m.state == Mothman.S.ABSENT or m.distance_to_player() > 9.0:
			Input.action_release("hold_breath")
		else:
			Input.action_press("hold_breath")
		breath_t += 1
		await get_tree().physics_frame
	Input.action_release("hold_breath")
	for s in started:
		kinds.append(s[1])
	for i in range(1, started.size()):
		if i - 1 < ended.size():
			gaps.append(float(started[i][0]) - float(ended[i - 1]))
	h.check(kinds.size() >= 3 and kinds[0] == "stalk" and kinds[1] == "stalk" and kinds[2] == "enter",
		"siege in the dark: two passes outside, then it comes in %s" % [kinds])
	var min_gap := 999.0
	for gp in gaps:
		min_gap = minf(min_gap, float(gp))
	h.check(gaps.size() >= 2 and min_gap >= Director.QUIET_MIN, "every gap is at least %.0f s (%s)" % [Director.QUIET_MIN, gaps])
	h.check(d.heat < 0.05, "dark and quiet keeps the heat down (%.2f)" % d.heat)
	var out := await until(func() -> bool: return m.state == Mothman.S.ABSENT or not catches.is_empty(), 200.0)
	h.check(out >= 0.0 and catches.is_empty(), "the hunt through the dark house ends without finding the attic (%s)" % [catches])
	h.check(d.tension < 0.75 or m.state == Mothman.S.ABSENT, "tension follows it")

	# SIEGE with the lights on: it goes for the light, and heat climbs
	await reset("evening")
	p.teleport(attic.exit_global() + Vector3(0, 0.05, 0), 0.0)
	await h.physics(10)
	p.enter_hide(attic)
	w.light("barn_yard").set_on(false)
	d.set_mode(Director.Mode.SIEGE, 30.0)
	await h.physics(60 * 20)
	h.check(d.light_pressure() > 0.5 and d.heat > 0.5, "lit windows raise the heat (pressure %.2f, heat %.2f)" % [d.light_pressure(), d.heat])
	var lit := await until(func() -> bool: return not started.is_empty(), 20.0)
	h.check(lit >= 0.0 and String(started[0][1]) == "light_enter", "with the house lit it comes straight in for the light (%s)" % [started])
	var snow_peak := 0.0
	var tv_seen := w.ambience._tv_screen as ShaderMaterial
	var hot_gap := d.gap()
	h.check(hot_gap < Director.QUIET_MAX - 20.0 and hot_gap >= Director.QUIET_MIN, "a lit house shortens the quiet, never below the minimum (%.0f s)" % hot_gap)
	var peak := 0.0
	var inside := false
	start = frames
	while frames - start < 60 * 150 and m.state != Mothman.S.ABSENT and catches.is_empty():
		peak = maxf(peak, d.tension)
		snow_peak = maxf(snow_peak, float(tv_seen.get_shader_parameter("snow")))
		if House.room_at(m.global_position) != "" and House.room_at(m.global_position) != "porch":
			inside = true
		_hold_breath_near(2.4)
		await get_tree().physics_frame
	Input.action_release("hold_breath")
	h.check(inside and catches.is_empty(), "it went into the lit house, and the attic stayed safe")
	h.check(snow_peak > 0.8, "the television went to snow while it was near (%.2f)" % snow_peak)
	h.check(w.ambience.stutters > 3, "lamps stuttered as it passed them (%d times)" % w.ambience.stutters)
	h.check(float(w.ambience._tv_screen.get_shader_parameter("snow")) < 0.3, "the television picture settles once it has gone")
	h.check(peak >= 0.6, "tension rose while it was in the house (peak %.2f)" % peak)
	# killing the breaker cools things down
	Power.set_breaker(false)
	h.check(d.light_pressure() == 0.0, "with the breaker off there is no light to draw it")
	d.set_mode(Director.Mode.OFF)

	# a light left on somewhere else is a decoy
	await reset()
	p.teleport(House.POINTS["kitchen"] + Vector3(0, 0.05, 0), 0.0)
	for id in w.house["lights"].keys():
		w.light(id).set_on(false)
	for id in w.farm["lights"].keys():
		w.light(id).set_on(id == "barn_yard")
	Power.set_grid(true)
	Power.set_breaker(true)
	await h.physics(10)
	h.check(Power.lit_sources().size() == 1, "only the barn's yard light is burning")
	d.set_mode(Director.Mode.SIEGE, 2.0)
	await until(func() -> bool: return not started.is_empty(), 10.0)
	var lamp: Vector3 = w.light("barn_yard").global_position
	var r := await _watch(Vector3(lamp.x, P["barn_yard"].y, lamp.z), 120.0)
	h.check(String(started[0][1]).begins_with("light") and float(r["closest"]) < 8.0 and not bool(r["inside"]),
		"it goes to the barn light and leaves the dark house alone (%s, closest %.1f m)" % [started[0][1], float(r["closest"])])
	d.set_mode(Director.Mode.OFF)
	h.check(m.state == Mothman.S.ABSENT, "turning the director off removes it")
