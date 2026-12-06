class_name Mothman
extends Node3D
## The Mothman. It knows three things about the player and nothing else:
##   * noises that reach it (NoiseSys, radius-limited from where it actually is),
##   * electric lights that are shining (Power.lit_sources()),
##   * what it can see: an unobstructed ray inside its sight range and field of view.
## Everything it does is telegraphed first: wing beats before it lands anywhere, a
## screech and a wind-up before any hunt, doors that rattle before they open.

signal state_changed(new_state: int)
signal caught(reason: String)
## Test/story hook: "thud", "land", "screech", "door", "rattle", "takeoff", "chitter".
signal telegraph(kind: String)
signal arrived(where: String)
signal lurk_ended(seen: bool)

enum S { ABSENT, LURK, INVESTIGATE, HUNT, RETREAT, SCRIPTED }
const STATE_NAMES := ["ABSENT", "LURK", "INVESTIGATE", "HUNT", "RETREAT", "SCRIPTED"]

const STALK_SPEED := 1.5
const WALK_SPEED := 2.0
const CHASE_SPEED := 4.3
const FLY_SPEED := 13.0
const CATCH_DIST := 1.6
const SIGHT_DARK := 14.0       # how far it sees a body in the dark
const SIGHT_LIT := 34.0        # ...someone carrying a lit torch, or standing in a lit room
const SIGHT_CORN := 4.0        # ...someone crouched in standing corn
const FOV_COS := 0.26          # ~75 degrees either side of where the head points
const NOTICE_TIME := 0.35      # seconds in view before it registers
const THUD_LEAD := 4.0         # wing beats are heard at least this long before it lands
const HUNT_LEAD := 6.0         # a hunt never starts closer than this many seconds of travel
const LISTEN_TIME := 2.0       # how long it stands listening at a hiding place
const SPOT_PAUSE := 1.0        # mid-hunt, it shrieks and holds this long when it first sees you
const FAR_EAR := 60.0          # when it is away from the farm, only this loud a noise reaches it

var state: int = S.ABSENT
var graph: Waypoints
var body: MothmanBody
var rng := RandomNumberGenerator.new()
## While under story control: keep turning to face the player.
var face_player := false
## Story control: 0 shuts its eyes (no shine at all), 1 is normal. Reset by place()/vanish().
var eyes := 1.0
## Chance that, having looked a room over, it walks up to a hiding place there and listens.
var sniff_chance := 0.65

## Graph node it stands on or last passed ("" while perched or in the air).
var node_at := ""
var perch_at := ""
var _legs: Array = []          # queued movement legs
var _leg: Dictionary = {}      # the leg in progress
var _leg_t := 0.0
var _leg_from := Vector3.ZERO
var _pause := 0.0              # stand still this long before the next leg
var _yaw := 0.0
var _scan := 0.0

# senses
var sees_player := false
var _see_acc := 0.0
var _since_seen := 99.0
var last_known := Vector3.INF  # last place it had reason to think the player was
var _known_spot: HideSpot = null
var _stim: Dictionary = {}     # strongest unhandled stimulus {pos, strength, kind}
var _ignore_noise := 0.0

# state data
var _state_t := 0.0
var _hunt_left := 0.0
var _windup := 0.0
var _search: Array[String] = []
var _structure := "out"
var _linger := 0.0
var _enter := false
var _lurk_left := 0.0
var _lurk_flee := 20.0
var _lurk_stare := 0.0
var _checking_spot := false
var _thud_t := 0.0
var _step_t := 0.0
var _chitter_t := 5.0
var _presence: AudioStreamPlayer3D
var _hit: StaticBody3D
var _door_wait := 0.0
var _door_rattled := false
var _sense_t := 0.0
var _replan_t := 0.0
var _retarget_cool := 0.0
var _blocked_t := 0.0
var _unseen := 99.0            # seconds since it last had the player in view (hunting)


func _ready() -> void:
	name = "Mothman"
	add_to_group("mothman")
	rng.seed = 190611
	body = MothmanBody.new()
	add_child(body)
	# something for a shotgun ray to hit (layer 4 = npc)
	_hit = StaticBody3D.new()
	_hit.collision_layer = 8
	_hit.collision_mask = 0
	_hit.add_to_group("mothman")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 2.3
	cs.shape = cap
	cs.position = Vector3(0, 1.15, 0)
	_hit.add_child(cs)
	add_child(_hit)
	_presence = Sfx.loop_at("amb_moth_presence_loop", self, -60.0, 20.0, Vector3(0, 1.6, 0))
	NoiseSys.emitted.connect(_on_noise)
	Game.mothman = self
	_set_present(false)


func _exit_tree() -> void:
	if Game.mothman == self:
		Game.mothman = null


func setup(g: Waypoints) -> void:
	graph = g
	var p := Game.player
	if p != null and p.has_signal("hid") and not p.is_connected("hid", _on_player_hid):
		p.connect("hid", _on_player_hid)


# ============================================================================ queries

func state_name() -> String:
	return STATE_NAMES[state]


func is_present() -> bool:
	return state != S.ABSENT


func in_flight() -> bool:
	return not _leg.is_empty() and String(_leg.get("type", "")) == "fly"


func is_moving() -> bool:
	return not _leg.is_empty() or not _legs.is_empty()


## 0..1 closeness to `pos` (1 = on top of it, 0 = `max_range` away or not here at all).
func proximity(pos: Vector3, max_range: float) -> float:
	if state == S.ABSENT:
		return 0.0
	return clampf(1.0 - global_position.distance_to(pos) / max_range, 0.0, 1.0)


func distance_to_player() -> float:
	if Game.player == null or state == S.ABSENT:
		return INF
	return global_position.distance_to(Game.player.global_position)


# ============================================================================ commands

## Take it out of the world at once (story, failure, tests).
func vanish() -> void:
	_legs.clear()
	_leg = {}
	_pause = 0.0
	node_at = ""
	perch_at = ""
	_known_spot = null
	_checking_spot = false
	_stim = {}
	sees_player = false
	_see_acc = 0.0
	eyes = 1.0
	_set_state(S.ABSENT)
	_set_present(false)


## Put it somewhere, standing still, under story control.
func place(pos: Vector3, yaw_deg := 0.0, wings_open := 0.0) -> void:
	_legs.clear()
	_leg = {}
	node_at = ""
	perch_at = ""
	global_position = pos
	_yaw = deg_to_rad(yaw_deg)
	rotation.y = _yaw
	body.set_open(wings_open, true)
	body.flap = 0.0
	face_player = false
	eyes = 1.0
	_set_present(true)
	_set_state(S.SCRIPTED)


## Story control: fly from wherever it is to `pos` (it stays SCRIPTED).
func scripted_fly(pos: Vector3, speed := FLY_SPEED) -> void:
	_set_present(true)
	_set_state(S.SCRIPTED)
	_legs.clear()
	_leg = {}
	_legs.append({"type": "fly", "to": pos, "speed": speed, "node": "", "perch": ""})


## Story control: walk the graph to node `target`, opening doors on the way (stays SCRIPTED).
func scripted_walk(target: String, speed := WALK_SPEED) -> void:
	if graph == null or not graph.has(target):
		return
	_set_present(true)
	_set_state(S.SCRIPTED)
	if node_at == "" and perch_at == "":
		node_at = graph.nearest(global_position)
	_plan_to(target, speed)


## Stand somewhere and watch. `where` is a perch name. It never attacks from here; it
## leaves when the timer ends, when the player comes within `flee_dist`, or after being
## stared at. `fly_in` makes it arrive on the wing (heard) instead of simply being there.
func lurk(where: String, duration := 20.0, flee_dist := 20.0, fly_in := false) -> bool:
	if graph == null or not graph.perches.has(where):
		return false
	var pos: Vector3 = graph.perches[where]
	_legs.clear()
	_leg = {}
	_lurk_left = duration
	_lurk_flee = flee_dist
	_lurk_stare = 0.0
	if fly_in or state != S.ABSENT:
		if state == S.ABSENT:
			_spawn_far(pos)
		_legs.append({"type": "fly", "to": pos, "speed": FLY_SPEED, "node": "", "perch": where})
	else:
		global_position = pos
		node_at = ""
		perch_at = where
		_set_present(true)
		body.set_open(0.0, true)
		_face(Game.player.global_position if Game.player != null else pos + Vector3(0, 0, 1), true)
	_set_state(S.LURK)
	return true


## Go and look at something. With `enter` false it will not go inside a building: it
## comes to the nearest point outside instead.
func investigate(pos: Vector3, enter := true, linger := 5.0) -> void:
	if graph == null:
		return
	_enter = enter
	_linger = linger
	_structure = Waypoints.structure_at(pos)
	var target := ""
	if _structure != "out" and enter:
		target = _nearest_in(pos, _structure)
	else:
		target = graph.nearest(pos, "", true)
	if state == S.ABSENT:
		_spawn_far(graph.pos[target])
	last_known = pos if enter else last_known
	_plan_to(target, WALK_SPEED)
	_set_state(S.INVESTIGATE)


## Start a hunt: screech, wind-up, then search around `around` for `budget` seconds.
func hunt(around: Vector3, budget := 35.0) -> void:
	if graph == null:
		return
	if state == S.ABSENT:
		var entry := graph.nearest(around, "", true)
		_spawn_far(graph.pos[entry])
		_plan_to(entry, WALK_SPEED)
	_begin_hunt(around, budget)


## Leave. It walks out of whatever it is in, takes off and is gone.
func retreat() -> void:
	if state == S.ABSENT:
		return
	_checking_spot = false
	_known_spot = null
	_stim = {}
	if node_at == "" and not in_flight() and perch_at == "" and _leg.is_empty():
		node_at = graph.nearest(global_position)
	if node_at != "":
		var out := _nearest_exit(node_at)
		_plan_to(out, WALK_SPEED)
	else:
		_legs.clear()
	_legs.append({"type": "fly", "to": _away_point(), "speed": FLY_SPEED, "node": "", "perch": "", "vanish": true})
	_set_state(S.RETREAT)


## The shotgun. It does nothing — except tell it exactly where you are.
func on_shot() -> void:
	telegraph.emit("shot")
	if Game.player == null or state == S.SCRIPTED:
		return
	last_known = Game.player.global_position
	if state == S.HUNT:
		_search.clear()
		_replan_t = 0.0
	elif state != S.ABSENT:
		_begin_hunt(last_known, 30.0)


# ============================================================================ internals

func _set_state(s: int) -> void:
	if s == state:
		return
	state = s
	_state_t = 0.0
	state_changed.emit(s)


func _set_present(on: bool) -> void:
	visible = on
	_hit.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	(_hit.get_child(0) as CollisionShape3D).disabled = not on
	if not on:
		global_position = Vector3(0, -200, 0)
		if _presence != null:
			Sfx.set_base_db(_presence, -60.0)


## Start a flight from well away, high up, on the far side from the player.
func _spawn_far(dest: Vector3) -> void:
	var away := Vector3(0, 0, -1)
	if Game.player != null:
		away = dest - Game.player.global_position
		away.y = 0.0
		if away.length() < 1.0:
			away = Vector3(0, 0, -1)
		away = away.normalized()
	# never from the south: the lane is the way out, and it does not come from the road
	if away.z > 0.3:
		away = Vector3(signf(away.x) if absf(away.x) > 0.1 else 1.0, 0, -0.4).normalized()
	global_position = dest + away * 85.0 + Vector3(0, 26.0, 0)
	node_at = ""
	perch_at = ""
	_set_present(true)
	body.set_open(1.0, true)


func _away_point() -> Vector3:
	var dir := Vector3(0.3, 0, -1).normalized()
	if Game.player != null:
		var d := global_position - Game.player.global_position
		d.y = 0.0
		if d.length() > 1.0:
			dir = d.normalized()
	if dir.z > 0.2:
		dir = Vector3(signf(dir.x) if absf(dir.x) > 0.1 else 1.0, 0, -0.5).normalized()
	return global_position + dir * 95.0 + Vector3(0, 30.0, 0)


func _nearest_in(pos: Vector3, structure: String) -> String:
	var best := ""
	var best_d := INF
	for a in Waypoints.areas_of(structure):
		var n := graph.nearest(pos, String(a))
		if n == "":
			continue
		var q: Vector3 = graph.pos[n]
		var d := Vector2(q.x - pos.x, q.z - pos.z).length() + absf(q.y - pos.y) * 3.0
		if d < best_d:
			best_d = d
			best = n
	return best if best != "" else graph.nearest(pos)


## Closest outdoor node by walking distance.
func _nearest_exit(from: String) -> String:
	if graph.is_outdoor(from):
		return from
	var best := ""
	var best_d := INF
	for n in graph.names:
		if not graph.is_outdoor(n):
			continue
		if (graph.pos[n] as Vector3).distance_to(graph.pos[from]) > 45.0:
			continue
		var p := graph.path(from, n)
		if p.is_empty():
			continue
		var d := graph.path_length(p)
		if d < best_d:
			best_d = d
			best = n
	return best if best != "" else graph.nearest(global_position, "", true)


## Queue the legs that take it to graph node `target`.
func _plan_to(target: String, speed: float) -> void:
	_legs.clear()
	if target == "" or not graph.has(target):
		return
	var start := node_at
	if not _leg.is_empty() and String(_leg.get("type", "")) == "walk":
		# mid-edge: carry on to the node it was heading for (or back to the one it left)
		var nxt := String(_leg.get("node", ""))
		if nxt != "" and (start == "" or global_position.distance_to(graph.pos[nxt]) < global_position.distance_to(graph.pos[start])):
			start = nxt
		_leg = {}
		if start != "":
			_legs.append({"type": "walk", "to": graph.pos[start], "speed": speed, "node": start, "door": ""})
	elif not _leg.is_empty():
		# in the air: let the flight finish at wherever it was going, then walk on
		var land := String(_leg.get("node", ""))
		if land == "":
			_leg = {}
		else:
			start = land
	if start == "" and perch_at == "" and visible and _grounded():
		# on its feet but off the graph (it left it to chase, or to reach a hiding place)
		start = _nearest_in(global_position, Waypoints.structure_at(global_position))
		_legs.append({"type": "walk", "to": graph.pos[start], "speed": speed, "node": start, "door": ""})
	elif start != "" and _leg.is_empty() and _legs.is_empty() and global_position.distance_to(graph.pos[start]) > 0.3:
		_legs.append({"type": "walk", "to": graph.pos[start], "speed": speed, "node": start, "door": ""})
	if start == "":
		# perched or airborne: land at the outdoor node with the shortest walk to the target
		var land_at := target
		if not graph.is_outdoor(target):
			land_at = _nearest_exit(target)
		_legs.append({"type": "fly", "to": graph.pos[land_at], "speed": FLY_SPEED, "node": land_at, "perch": ""})
		start = land_at
	var p := graph.path(start, target)
	if p.size() < 2:
		return
	# a long open-air stretch is flown, not walked
	var last_out := 0
	while last_out + 1 < p.size() and graph.is_outdoor(p[last_out + 1]):
		last_out += 1
	var first := 1
	if graph.is_outdoor(p[0]) and last_out > 0:
		var stretch: Array[String] = []
		for i in range(0, last_out + 1):
			stretch.append(p[i])
		if graph.path_length(stretch) > 24.0:
			_legs.append({"type": "fly", "to": graph.pos[p[last_out]], "speed": FLY_SPEED, "node": p[last_out], "perch": ""})
			first = last_out + 1
	for i in range(first, p.size()):
		_legs.append({"type": "walk", "to": graph.pos[p[i]], "speed": speed, "node": p[i],
			"door": graph.door_between(p[i - 1], p[i])})


func _face(point: Vector3, instant := false) -> void:
	var d := point - global_position
	d.y = 0.0
	if d.length() < 0.05:
		return
	var want := atan2(-d.x, -d.z)
	if instant:
		_yaw = want
	else:
		_yaw = lerp_angle(_yaw, want, 0.12)
	rotation.y = _yaw


# ---------------------------------------------------------------------------- hearing

func _on_noise(pos: Vector3, radius: float, kind: String) -> void:
	if state == S.SCRIPTED or _ignore_noise > 0.0:
		return
	var from := global_position
	var d := from.distance_to(pos) if state != S.ABSENT else FAR_EAR
	if d > radius:
		return
	# noise from an occupied hiding place gives the place away
	var p := Game.player
	if p != null and p.get("hidden_in") != null:
		var spot: HideSpot = p.get("hidden_in")
		if spot.global_position.distance_to(pos) < 1.3 or p.global_position.distance_to(pos) < 0.6:
			if state == S.HUNT or state == S.INVESTIGATE:
				_known_spot = spot
				last_known = spot.exit_global()
				telegraph.emit("heard_hide")
				return
	if state == S.ABSENT or state == S.LURK:
		# the director decides whether a noise brings it in; remember the loudest
		if _stim.is_empty() or radius > float(_stim["strength"]):
			_stim = {"pos": pos, "strength": radius, "kind": kind}
		return
	if state == S.RETREAT and radius < NoiseSys.LOUD_RADIUS:
		return
	last_known = pos
	if state == S.HUNT:
		if not sees_player:
			_search.clear()
			_replan_t = 0.0
	elif _retarget_cool <= 0.0 or radius >= NoiseSys.LOUD_RADIUS:
		# retarget an investigation (or pull a retreat back) toward the new sound
		_retarget_cool = 1.5
		investigate(pos, _enter or radius >= NoiseSys.LOUD_RADIUS or Waypoints.structure_at(pos) == Waypoints.structure_at(global_position), 5.0)


## The loudest thing it has heard while it was not acting on noises. Cleared when read.
func take_stimulus() -> Dictionary:
	var s := _stim
	_stim = {}
	return s


func _on_player_hid(spot: HideSpot) -> void:
	if (state == S.HUNT or state == S.INVESTIGATE) and (sees_player or _since_seen < 0.8):
		_known_spot = spot
		telegraph.emit("saw_hide")


# ---------------------------------------------------------------------------- sight

func _player_lit(p: Node3D) -> bool:
	for s in Power.lit_sources():
		if (s["node"] as Node) == p.get("flashlight"):
			return true
		if float(s["strength"]) > 0.0 and (s["pos"] as Vector3).distance_to(p.global_position + Vector3(0, 1.2, 0)) < 5.0:
			return true
	return false


func _look_dir() -> Vector3:
	var a := _yaw + body._head_yaw
	return Vector3(-sin(a), 0, -cos(a))


func can_see_player() -> bool:
	var p := Game.player
	if p == null or state == S.ABSENT:
		return false
	if bool(p.call("is_hidden")):
		return false
	var eye := body.eye_position()
	var tgt: Vector3 = p.call("eye_position") - Vector3(0, 0.25, 0)
	var to := tgt - eye
	var d := to.length()
	var rng_m := SIGHT_LIT if _player_lit(p) else SIGHT_DARK
	if bool(p.get("crouching")) and Terrain.in_corn(p.global_position.x, p.global_position.z):
		rng_m = minf(rng_m, SIGHT_CORN)
	if d > rng_m:
		return false
	if d > 2.2:
		var flat := Vector3(to.x, 0, to.z).normalized()
		if flat.dot(_look_dir()) < FOV_COS:
			return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(eye, tgt, 1)
	var hit := space.intersect_ray(q)
	return hit.is_empty()


func _update_sight(delta: float) -> void:
	_sense_t -= delta
	if _sense_t > 0.0:
		return
	_sense_t = 0.1
	var raw := can_see_player()
	if raw:
		_see_acc = minf(_see_acc + 0.1, 2.0)
	else:
		_see_acc = maxf(_see_acc - 0.25, 0.0)
	var was := sees_player
	sees_player = raw and _see_acc >= NOTICE_TIME
	if sees_player:
		_since_seen = 0.0
		last_known = Game.player.global_position
	elif was:
		_since_seen = 0.0


# ---------------------------------------------------------------------------- hunting

func _begin_hunt(around: Vector3, budget: float) -> void:
	last_known = around
	_hunt_left = budget
	_search.clear()
	_checking_spot = false
	_unseen = 0.0 if sees_player else 99.0
	_structure = Waypoints.structure_at(around)
	# the contract: a screech, and never less than HUNT_LEAD seconds from the player
	var travel := maxf(0.0, distance_to_player() - CATCH_DIST) / CHASE_SPEED
	_windup = maxf(1.4, HUNT_LEAD + 0.3 - travel)
	var far := distance_to_player() > 22.0
	Sfx.play_at("screech_far" if far else "screech_near", global_position + Vector3(0, 2, 0), 2.0 if far else 0.0, 120.0, 0.03)
	_ignore_noise = 0.2
	telegraph.emit("screech")
	Hud.glitch(0.5)
	body.set_open(0.75)
	_set_state(S.HUNT)
	# whatever it was walking toward, it stops and turns
	if in_flight() or _pending_fly():
		pass
	else:
		_legs.clear()
		if not _leg.is_empty():
			var nxt := String(_leg.get("node", ""))
			if nxt != "":
				_legs.append({"type": "walk", "to": graph.pos[nxt], "speed": CHASE_SPEED, "node": nxt, "door": String(_leg.get("door", ""))})
			_leg = {}


func _hunt_tick(delta: float) -> void:
	if _windup > 0.0:
		_windup -= delta
		if Game.player != null:
			_face(last_known)
			body.look_toward(last_known)
		if _windup <= 0.0:
			body.set_open(0.0)
		return
	_hunt_left -= delta
	var p := Game.player
	# a fresh sighting is announced: it rears and shrieks before it comes
	if sees_player:
		if _unseen > 2.5 and not _checking_spot:
			_unseen = 0.0
			_windup = SPOT_PAUSE
			_legs.clear()
			if String(_leg.get("type", "")) == "wait" or (String(_leg.get("type", "")) == "walk" and String(_leg.get("door", "")) == ""):
				_leg = {}
			body.set_open(0.75)
			body.set_gait(0.0)
			Sfx.play_at("screech_near", global_position + Vector3(0, 2, 0), -1.0, 90.0, 0.05)
			_ignore_noise = 0.2
			Hud.glitch(0.4)
			telegraph.emit("spotted")
			return
		_unseen = 0.0
	else:
		_unseen += delta
	# catch
	if p != null and not _checking_spot:
		var d := global_position.distance_to(p.global_position)
		if d < CATCH_DIST and sees_player and absf(global_position.y - p.global_position.y) < 1.5:
			_catch("seen")
			return
	# a hiding place it knows about
	if _known_spot != null:
		if not _known_spot.occupied:
			_known_spot = null
			_checking_spot = false
		elif not _checking_spot:
			_checking_spot = true
			var near := _nearest_in(_known_spot.exit_global(), Waypoints.structure_at(_known_spot.global_position))
			_plan_to(near, CHASE_SPEED)
			_legs.append({"type": "walk", "to": _known_spot.exit_global(), "speed": WALK_SPEED, "node": "", "door": "", "back": near})
			_legs.append({"type": "wait", "time": 1.3, "check_spot": true})
			return
		else:
			return
	if sees_player and p != null:
		# straight at them when the floor between is clear; round the furniture when it is
		# not (and over it, if going round gets it nowhere)
		var lt := String(_leg.get("type", ""))
		var clear := _clear_run(p.global_position)
		if clear:
			_blocked_t = 0.0
		if clear or _blocked_t > 0.8:
			_legs.clear()
			if (lt == "walk" and String(_leg.get("door", "")) == "") or lt == "wait":
				_leg = {}
				body.look_toward(Vector3.INF)
			if _leg.is_empty():
				var tgt := p.global_position
				var step := CHASE_SPEED * delta
				var to := tgt - global_position
				if to.length() > 0.4:
					global_position += to.normalized() * minf(step, to.length())
				_face(tgt)
				body.set_gait(1.0)
				node_at = ""
		else:
			if lt == "wait":
				_leg = {}
			_replan_t -= delta
			if not is_moving():
				_blocked_t += delta
			if _replan_t <= 0.0:
				_replan_t = 0.5
				var near_p := _nearest_in(p.global_position, Waypoints.structure_at(p.global_position))
				var heading := String(_legs[-1].get("node", "")) if not _legs.is_empty() else String(_leg.get("node", node_at))
				if near_p != heading:
					_plan_to(near_p, CHASE_SPEED)
		return
	if hunt_over():
		retreat()
		return
	if is_moving():
		return
	# lost them: go to where they were last, then search the rooms round about
	if node_at == "":
		node_at = _nearest_in(global_position, Waypoints.structure_at(global_position))
		_legs.append({"type": "walk", "to": graph.pos[node_at], "speed": WALK_SPEED, "node": node_at, "door": ""})
		return
	if _search.is_empty():
		_structure = Waypoints.structure_at(last_known) if last_known != Vector3.INF else Waypoints.structure_at(global_position)
		var first := _nearest_in(last_known, _structure) if last_known != Vector3.INF else node_at
		_search.append(first)
		var others := graph.rooms_in(Waypoints.areas_of(_structure), last_known if last_known != Vector3.INF else global_position)
		var n := 0
		for o in others:
			if o != first and n < 3:
				_search.append(o)
				n += 1
		if _structure == "out":
			# open ground has no rooms: it casts about the nearest paths instead
			for o2 in graph.neighbours(first):
				if graph.is_outdoor(o2) and n < 2:
					_search.append(o2)
					n += 1
		_search.append("__done__")
	var nxt2 := _search[0]
	_search.remove_at(0)
	if nxt2 == "__done__":
		retreat()
		return
	_plan_to(nxt2, WALK_SPEED)
	_legs.append({"type": "wait", "time": rng.randf_range(2.2, 3.6), "scan": true})
	# it does not know where anyone is hiding, but it knows where people hide: sometimes it
	# goes right up to one such place and listens. Breathing there is what gives you away.
	var spot := _spot_near(graph.pos[nxt2])
	if spot != null and rng.randf() < sniff_chance:
		_legs.append({"type": "walk", "to": _listen_point(spot), "speed": STALK_SPEED, "node": "", "door": "", "back": nxt2, "sniff": true})
		_legs.append({"type": "wait", "time": LISTEN_TIME})
		_legs.append({"type": "walk", "to": graph.pos[nxt2], "speed": WALK_SPEED, "node": nxt2, "door": ""})


## Where it stands to listen at a hiding place: just outside it, on the way out.
func _listen_point(spot: HideSpot) -> Vector3:
	var c := spot.global_position
	var e := spot.exit_global()
	var dir := Vector3(e.x - c.x, 0, e.z - c.z)
	if dir.length() < 0.05:
		return e
	var at := c + dir.normalized() * minf(1.1, dir.length())
	at.y = e.y
	return at


## The nearest hiding place it can walk straight to from `from` (same floor, clear floor).
func _spot_near(from: Vector3) -> HideSpot:
	var best: HideSpot = null
	var best_d := 4.5
	var space := get_world_3d().direct_space_state
	for n in get_tree().get_nodes_in_group("hide_spots"):
		var spot := n as HideSpot
		if spot == null or not spot.enabled:
			continue
		var at := _listen_point(spot)
		if absf(at.y - from.y) > 0.8:
			continue
		var d := from.distance_to(at)
		if d >= best_d:
			continue
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(from + Vector3(0, 0.45, 0), at + Vector3(0, 0.45, 0), 1)
			if not space.intersect_ray(q).is_empty():
				continue
		best_d = d
		best = spot
	return best


## Is the floor between it and `to` free of furniture? (Sight passes over a table; legs do not.)
func _clear_run(to: Vector3) -> bool:
	if Waypoints.structure_at(global_position) == "out":
		return true
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.45, 0), to + Vector3(0, 0.45, 0), 1)
	return space.intersect_ray(q).is_empty()


func _pending_fly() -> bool:
	return not _legs.is_empty() and String(_legs[0].get("type", "")) == "fly"


func _grounded() -> bool:
	if Waypoints.structure_at(global_position) != "out":
		return true
	return global_position.y < Terrain.height(global_position.x, global_position.z) + 1.2


func hunt_over() -> bool:
	return _hunt_left <= 0.0 and not sees_player and not _checking_spot


func _catch(reason: String) -> void:
	_legs.clear()
	_leg = {}
	_set_state(S.SCRIPTED)
	telegraph.emit("catch")
	caught.emit(reason)


# ---------------------------------------------------------------------------- movement

func _start_leg() -> void:
	_leg = _legs[0]
	_legs.remove_at(0)
	_leg_t = 0.0
	_leg_from = global_position
	_door_wait = 0.0
	_door_rattled = false
	match String(_leg["type"]):
		"fly":
			var dist := _leg_from.distance_to(_leg["to"])
			var dur := maxf(dist / float(_leg["speed"]), 0.6)
			# heard coming: at least THUD_LEAD seconds of wing beats before it lands near you
			if Game.player != null and (_leg["to"] as Vector3).distance_to(Game.player.global_position) < 45.0 and state != S.RETREAT:
				dur = maxf(dur, THUD_LEAD + 0.3)
			_leg["dur"] = dur
			_leg["arc"] = clampf(dist * 0.22, 2.5, 14.0)
			body.set_open(1.0)
			body.flap = 1.0
			body.set_gait(0.0)
			node_at = ""
			perch_at = ""
			_thud_t = 0.0
			telegraph.emit("takeoff")
			Sfx.play_at("wing_flurry", global_position + Vector3(0, 1.5, 0), -4.0, 40.0)
			_ignore_noise = 0.1
		"walk":
			body.flap = 0.0
			body.set_open(0.0)
			if bool(_leg.get("sniff", false)):
				telegraph.emit("sniff")
				Sfx.play_at("moth_chitter_0%d" % rng.randi_range(1, 2), global_position + Vector3(0, 1.8, 0), -6.0, 22.0)
		"wait":
			body.set_gait(0.0)
			_scan = 0.0


func _end_leg() -> void:
	var l := _leg
	_leg = {}
	match String(l["type"]):
		"fly":
			body.flap = 0.0
			body.set_open(0.0)
			node_at = String(l.get("node", ""))
			perch_at = String(l.get("perch", ""))
			if bool(l.get("vanish", false)):
				vanish()
				return
			telegraph.emit("land")
			var roof := perch_at != "" and (perch_at.contains("ridge") or perch_at.contains("roof") or perch_at == "silo_top")
			Sfx.play_at("roof_thump_01" if roof else "wing_flurry", global_position, -2.0 if roof else -6.0, 55.0)
			_ignore_noise = 0.1
			arrived.emit(perch_at if perch_at != "" else node_at)
		"walk":
			var n := String(l.get("node", ""))
			if n != "":
				node_at = n
			elif l.has("back"):
				node_at = ""
			if _legs.is_empty():
				body.set_gait(0.0)
				arrived.emit(node_at)
		"wait":
			if bool(l.get("check_spot", false)):
				if _known_spot != null and _known_spot.occupied:
					_catch("hide")
					return
				_known_spot = null
				_checking_spot = false


func _move(delta: float) -> void:
	if _pause > 0.0:
		_pause -= delta
		return
	if _leg.is_empty():
		if _legs.is_empty():
			return
		_start_leg()
	match String(_leg["type"]):
		"fly":
			_leg_t += delta
			var dur := float(_leg["dur"])
			var t := clampf(_leg_t / dur, 0.0, 1.0)
			var e := t * t * (3.0 - 2.0 * t)
			var to: Vector3 = _leg["to"]
			var pos := _leg_from.lerp(to, e)
			pos.y += sin(PI * e) * float(_leg["arc"])
			_face(to if e < 0.92 else to + (to - _leg_from))
			global_position = pos
			body.flap = 1.0 if t < 0.9 else 0.4
			_thud_t -= delta
			if _thud_t <= 0.0:
				_thud_t = 0.78
				Sfx.play_at("wing_thud_0%d" % rng.randi_range(1, 3), global_position, 3.0, 90.0, 0.08)
				telegraph.emit("thud")
			if t >= 1.0:
				_end_leg()
		"walk":
			var door_id := String(_leg.get("door", ""))
			if door_id != "" and not _pass_door(door_id, delta):
				body.set_gait(0.0)
				return
			var to2: Vector3 = _leg["to"]
			var d := to2 - global_position
			var step := float(_leg["speed"]) * delta
			body.set_gait(clampf(float(_leg["speed"]) / CHASE_SPEED + 0.35, 0.0, 1.0))
			if d.length() <= step:
				global_position = to2
				_end_leg()
			else:
				global_position += d.normalized() * step
				_face(to2)
				_footfalls(delta, float(_leg["speed"]))
		"wait":
			_leg_t += delta
			if bool(_leg.get("scan", false)):
				_scan += delta
				body.look_toward(global_position + Vector3(-sin(_yaw + sin(_scan * 1.4) * 1.2), 0, -cos(_yaw + sin(_scan * 1.4) * 1.2)) * 3.0 + Vector3(0, 1.8, 0))
			if _leg_t >= float(_leg["time"]):
				body.look_toward(Vector3.INF)
				_end_leg()


## Returns true when the way through `door_id` is open. Closed doors cost time and are
## heard: a locked one rattles first.
func _pass_door(door_id: String, delta: float) -> bool:
	if Game.world == null or not Game.world.has_method("door"):
		return true
	var d: Door = Game.world.call("door", door_id)
	if d == null or d.is_open:
		return true
	var mid := d.global_position + d.global_transform.basis.x * d.width * 0.5
	var flat := Vector3(mid.x - global_position.x, 0, mid.z - global_position.z)
	if flat.length() > 1.3:
		return true        # not at it yet
	_door_wait += delta
	if d.locked or bool(d.get_meta("barred", false)):
		if not _door_rattled:
			_door_rattled = true
			_ignore_noise = 0.2
			Sfx.play_at("door_locked", mid + Vector3(0, 1, 0), 0.0, 30.0)
			telegraph.emit("rattle")
		if bool(d.get_meta("barred", false)):
			# it cannot get through: give up on this way
			if _door_wait > 3.0:
				_legs.clear()
				_leg = {}
				if state == S.HUNT:
					_hunt_left = minf(_hunt_left, 6.0)
				else:
					retreat()
			return false
		if _door_wait < 2.6:
			return false
		d.locked = false
	if _door_wait < 0.9:
		if not _door_rattled:
			_door_rattled = true
			telegraph.emit("door")
		return false
	_ignore_noise = 0.3
	d.set_open(true, global_position, false, true)
	Sfx.play_at(d.sfx_open, mid + Vector3(0, 1, 0), -2.0, 26.0)
	telegraph.emit("door_open")
	return true


func _footfalls(delta: float, speed: float) -> void:
	_step_t -= delta * speed
	if _step_t > 0.0:
		return
	_step_t = 1.15
	var st := Waypoints.structure_at(global_position)
	if st == "house" or (st == "barn" and global_position.y > 2.0):
		Sfx.play_at("claws_wood_0%d" % rng.randi_range(1, 2), global_position, -9.0 if speed < 3.0 else -4.0, 16.0)


# ---------------------------------------------------------------------------- frame

func _physics_process(delta: float) -> void:
	_ignore_noise = maxf(0.0, _ignore_noise - delta)
	_retarget_cool = maxf(0.0, _retarget_cool - delta)
	_since_seen += delta
	if state == S.ABSENT:
		return
	_state_t += delta
	_update_sight(delta)
	match state:
		S.LURK:
			_lurk_tick(delta)
		S.INVESTIGATE:
			_investigate_tick(delta)
		S.HUNT:
			_hunt_tick(delta)
	if state != S.ABSENT and (state != S.HUNT or _windup <= 0.0 or in_flight() or (_leg.is_empty() and _pending_fly())):
		_move(delta)
	if state == S.ABSENT:
		return
	# sound: a low presence close up, the odd chitter while it searches
	var near := state in [S.INVESTIGATE, S.HUNT] and not in_flight()
	if _presence != null:
		Sfx.set_base_db(_presence, -16.0 if near else (-26.0 if state == S.LURK else -60.0))
	if near:
		_chitter_t -= delta
		if _chitter_t <= 0.0:
			_chitter_t = rng.randf_range(5.0, 11.0)
			Sfx.play_at("moth_chitter_0%d" % rng.randi_range(1, 2), global_position + Vector3(0, 1.8, 0), -8.0, 22.0)
			telegraph.emit("chitter")
	body.set_shine((1.35 if state == S.LURK else 1.0) * eyes)
	if state != S.HUNT or _windup <= 0.0:
		if sees_player and Game.player != null:
			body.look_toward(Game.player.global_position + Vector3(0, 1.5, 0))
	if state == S.SCRIPTED and face_player and Game.player != null and not in_flight():
		_face(Game.player.global_position, true)
		body.look_toward(Game.player.global_position + Vector3(0, 1.5, 0))


func _lurk_tick(delta: float) -> void:
	if in_flight() or not _legs.is_empty():
		return
	var p := Game.player
	if p == null:
		return
	_face(p.global_position)
	body.look_toward(p.global_position + Vector3(0, 1.5, 0))
	_lurk_left -= delta
	var d := global_position.distance_to(p.global_position)
	# being looked at: it lets you look for a moment, then it is not there any more
	var cam: Camera3D = p.get("cam")
	var stared := false
	if cam != null:
		var to := (body.eye_position() - cam.global_position).normalized()
		if (-cam.global_basis.z).dot(to) > 0.985:
			_lurk_stare += delta
			stared = _lurk_stare > (2.2 if d < 45.0 else 4.5)
	if _lurk_left <= 0.0 or d < _lurk_flee or stared:
		lurk_ended.emit(_lurk_stare > 0.6)
		_legs.clear()
		_legs.append({"type": "fly", "to": _away_point(), "speed": FLY_SPEED, "node": "", "perch": "", "vanish": true})
		_set_state(S.RETREAT)


func _investigate_tick(delta: float) -> void:
	if sees_player and not in_flight():
		_begin_hunt(Game.player.global_position, 30.0)
		return
	if _known_spot != null and not in_flight():
		# it heard something breathe in there
		var spot := _known_spot
		_begin_hunt(spot.exit_global(), 20.0)
		_known_spot = spot
		return
	if is_moving():
		return
	# arrived: look the place over, then go
	_linger -= delta
	_scan += delta
	body.look_toward(global_position + Vector3(-sin(_yaw + sin(_scan * 1.1) * 1.3), 0, -cos(_yaw + sin(_scan * 1.1) * 1.3)) * 3.0 + Vector3(0, 1.7, 0))
	if _linger <= 0.0:
		body.look_toward(Vector3.INF)
		retreat()
