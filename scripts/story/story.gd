class_name Story
extends Node
## The night, beat by beat. Each beat is a checkpoint: its id is saved when it starts, and
## STATE holds the world as it stands at that moment (power, lights, doors, who is where),
## so any beat can be loaded cold — after a failure, from the title screen's Continue, by
## the autoplay harness, or with `--beat=<id>`.
##
## Every wait in here rides on this node's own `tick` signal, so when the scene is thrown
## away (a checkpoint reload) nothing is left running.

signal tick(delta: float)
signal beat_started(id: String)
signal finished(ending_id: String)

const BEATS := [
	"a1_dinner", "a1_chickens", "a1_wash", "a1_barn_light", "a1_june",
	"a2_power", "a2_flashlight", "a2_to_barn", "a2_barn", "a2_loft", "a2_return",
	"a3_surge", "a3_breaker", "a3_dark", "a3_walt", "a3_exit",
	"a4_shed", "a4_drive", "a4_gate", "a4_reveal", "ending",
]
const OBJ := {
	"feed_scoop": "Fill the feed scoop — the bin on the porch",
	"feed_hens": "Feed the hens",
	"wash": "Bring in the wash from the line",
	"barn_light": "The barn's yard light is out — the switch is inside the barn door",
	"go_in": "Head back inside",
	"june_window": "Look out June's window — upstairs, the back bedroom",
	"phone": "Try the phone in the kitchen",
	"flashlight": "Get the flashlight — the junk drawer in the kitchen counter",
	"find_walt": "Find Dad. He went to the barn",
	"barn_search": "Look for Dad",
	"loft": "Check the hayloft",
	"hide": "Hide",
	"back_house": "Get back to the house",
	"lock_back": "Lock the back door",
	"breaker": "Throw the main breaker — in the cellar",
	"upstairs": "Get upstairs to Mom and June. Knock twice",
	"exit": "Lead Mom and June out through the cellar bulkhead",
	"shed": "Cross to the machine shed. Stay dark",
	"walt_up": "Help Dad up",
	"lane": "Walk the lane to the county road. Stay together",
	"gate": "The gate is chained",
	"road": "Get to the road",
}
## Objective id -> [input action, what it does]: shown under the objective.
const HINTS := {
	"feed_scoop": ["interact", "use"],
	"feed_hens": ["sprint", "run"],
	"barn_light": ["phone", "phone: messages and reminders"],
	"june_window": ["crouch", "crouch"],
	"find_walt": ["flashlight", "flashlight"],
	"loft": ["radio", "radio on / off"],
	"hide": ["hold_breath", "hold your breath while hidden"],
	"upstairs": ["radio", "radio: the static is how close it is"],
	"lane": ["flashlight", "flashlight"],
}
const EVENING := ["kitchen", "hall", "living_lamp", "tv", "porch", "up_hall", "kids", "nightlight"]
const WASH := ["wash_1", "wash_2", "wash_3", "wash_4"]
const F1 := House.F1
const F2 := House.F2
## Best ending allows this many bursts of loud noise in Acts 3-4.
const LOUD_LIMIT := 6
## ...and needs the breaker thrown within this many seconds of being told to.
const BREAKER_LIMIT := 150.0
const FAR_DIST := 35.0
## Walt's best pace on the lane, before the limp takes its share.
const WALT_PACE := 2.2
## Where Walt sits in the shed, from the `shed_walt` point: on the floor, back to the shelves.
## How far he leans in for the one clear look: it is 120 m off and stays small.
const REVEAL_ZOOM := 3.0
const WALT_SEAT := Vector3(-1.05, 0, 0.5)
const FAR_LIMIT := 25.0

var current := ""
var started_at := ""
var objective_id := ""
var ending := ""
var done := false
var act := 1
var elapsed := 0.0
var w: Node3D
var player: Player
var moth: Mothman
var dir: Director
var amb: Ambience
var graph: Waypoints
var walt: FamilyMember
var ruth: FamilyMember
var june: FamilyMember
var duke: FamilyMember
var cast: Dictionary = {}
var hens: Array[Animal] = []
var cows: Array[Animal] = []
var uses: Dictionary = {}
var STATE: Dictionary = {}
var _ev: Dictionary = {}
var _said: Dictionary = {}
var _loud_t := -100.0
var _want_bar := false
var _pacing := false
var _pass_active := false
var _pace_off := 30.0
var _pace_side := -1.0
var _dawn := 0.0
var _dresser_z := 3.5
var _growl: AudioStreamPlayer3D
var _failing := false
var _shy := 0.0


func _ready() -> void:
	name = "Story"
	Game.story = self
	w = Game.world
	player = w.get("player")
	moth = w.get("mothman")
	dir = w.get("director")
	amb = w.get("ambience")
	graph = w.get("graph")
	_build_cast()
	_build_spots()
	_wire()
	STATE = _states()
	var start := Game.checkpoint
	if start == "":
		start = String(Game.args.get("beat", BEATS[0]))
	if not BEATS.has(start):
		start = BEATS[0]
	_begin.call_deferred(start)


func _exit_tree() -> void:
	if Game.story == self:
		Game.story = null


func _process(delta: float) -> void:
	elapsed += delta
	_track(delta)
	tick.emit(delta)


# ============================================================================ helpers

## Pacing delay: collapses in automated runs.
func wait(sec: float) -> void:
	var t := sec * (0.02 if Game.fast else 1.0)
	while t > 0.0:
		t -= await tick


## Gameplay time: a window the player is being given. Never shortened.
func hold_for(sec: float) -> void:
	var t := sec
	while t > 0.0:
		t -= await tick


## Wait for `cond`. With a timeout (game seconds) returns false if it ran out.
func until(cond: Callable, timeout := -1.0) -> bool:
	var t := timeout
	while not cond.call():
		var d: float = await tick
		if timeout > 0.0:
			t -= d
			if t <= 0.0:
				return false
	return true


func ev(event_name: String) -> Callable:
	return func() -> bool: return _ev.has(event_name)


## Speak a line and wait it out.
func say(id: String, gap := 0.35) -> void:
	Narration.say(id)
	await wait(Narration.play_time(id) + gap)


## Speak a line without waiting. `once` lines are never repeated in a run.
func line(id: String, once := true) -> void:
	if once and _said.has(id):
		return
	_said[id] = true
	Narration.say(id)


func card(id: String, hold := 3.0, size := 26) -> void:
	Hud.card(Narration.text_of(id), hold, size)
	await wait(hold + 2.1)
	Hud.clear_card()


## Set the objective. The first time a control matters, its key is shown with it.
func obj(id: String) -> void:
	objective_id = id
	var text := String(OBJ.get(id, ""))
	if HINTS.has(id) and text != "":
		text += "\n[%s]  %s" % [Settings.binding_text(String(HINTS[id][0])), String(HINTS[id][1])]
	Hud.set_objective(text)


func ppos() -> Vector3:
	return player.global_position


func near(p: Vector3, r: float) -> bool:
	var d := p - ppos()
	return Vector2(d.x, d.z).length() < r and absf(d.y) < 1.7


func at(point_id: String, r := 1.5) -> bool:
	return near(w.call("point", point_id), r)


func room() -> String:
	return House.room_at(ppos())


func in_house() -> bool:
	return Waypoints.structure_at(ppos()) == "house"


func looking_at(p: Vector3, cos_limit := 0.92) -> bool:
	var cam := player.cam
	return (-cam.global_basis.z).dot((p - cam.global_position).normalized()) > cos_limit


func door(id: String) -> Door:
	return w.call("door", id)


func pt(id: String) -> Vector3:
	return w.call("point", id)


func _msg(id: String, quiet := false) -> void:
	var e: Dictionary = Narration.lines.get(id, {})
	var d := String(e.get("dir", "in"))
	if quiet:
		Hud.phone.call("add_message", String(e.get("from", "")), String(e.get("text", "")), d == "in", d == "failed")
	else:
		Hud.add_message(String(e.get("from", "")), String(e.get("text", "")), d == "in", d == "failed")


func _show_phone() -> void:
	Hud.phone.call("set_raised", true)


## A named piece of set dressing the story shows or hides (house first, then the farm).
func _thing(id: String) -> Node3D:
	var house: Dictionary = w.get("house")
	return house[id] if house.has(id) else w.get("farm")[id]


func _pickup(id: String) -> Pickup:
	var p: Variant = w.get("house")["pickups"].get(id)
	if p == null:
		p = w.get("farm")["pickups"].get(id)
	return p if p != null and is_instance_valid(p) else null


func _use(id: String) -> Interactable:
	if uses.has(id):
		return uses[id]
	var u: Variant = w.get("house")["use"].get(id)
	if u == null:
		u = w.get("farm")["use"].get(id)
	return u


func _enable(key: String, on: bool) -> void:
	if key.begins_with("pick:"):
		var p := _pickup(key.substr(5))
		if p != null:
			p.enabled = on
			p.visible = true
		return
	var u := _use(key)
	if u != null:
		u.enabled = on


# ============================================================================ set-up

func _build_cast() -> void:
	walt = FamilyMember.make(w, "walt", graph)
	ruth = FamilyMember.make(w, "ruth", graph)
	june = FamilyMember.make(w, "june", graph)
	duke = FamilyMember.make(w, "duke", graph)
	cast = {"walt": walt, "ruth": ruth, "june": june, "duke": duke}
	var farm: Dictionary = w.get("farm")
	var i := 0
	for hp in farm["points"].get("hens", []):
		hens.append(Animal.make(w, "chicken", hp, 40.0 * i, 0.8, i))
		i += 1
	var paddock: Vector3 = farm["points"]["paddock"]
	for c in 6:
		var p := paddock + Vector3(3.0 + (c % 3) * 1.7, 0, -5.0 + floorf(c / 3.0) * 2.3 + (c % 2) * 0.5)
		p.y = Terrain.height(p.x, p.z)
		cows.append(Animal.make(w, "cow", p, 0.0, 0.0, 20 + c))
	_growl = Sfx.loop_at("amb_dog_growl_loop", duke, -60.0, 30.0, Vector3(0, 0.4, 0))


func _spot(id: String, pos: Vector3, size: Vector3, prompt: String) -> Interactable:
	var i := Interactable.make(w, pos, size, prompt, "Story_" + id)
	i.enabled = false
	uses[id] = i
	return i


func _build_spots() -> void:
	_spot("back_lock", Vector3(4.8, F1 + 1.05, -4.28), Vector3(0.95, 1.7, 0.16), "Lock the back door")
	_spot("knock", Vector3(-1.04, F2 + 1.1, 1.55), Vector3(0.16, 1.7, 0.95), "Knock twice")
	_spot("walt_help", pt("shed_walt") + WALT_SEAT + Vector3(0.3, 0.5, 0), Vector3(1.2, 1.0, 1.0), "Help him up")
	_dresser_z = (w.get("house")["dresser"] as Kit).root.position.z


func _wire() -> void:
	var house: Dictionary = w.get("house")
	var farm: Dictionary = w.get("farm")
	(house["use"]["feed_bin"] as Interactable).on_use = func(_p: Node) -> void:
		Game.add_item("feed")
		Sfx.play_at("feed_pour", _use("feed_bin").global_position, -6.0, 10.0)
		_enable("feed_bin", false)
	(farm["use"]["feed_hens"] as Interactable).on_use = func(_p: Node) -> void:
		Game.take_item("feed")
		Sfx.play_at("feed_pour", _use("feed_hens").global_position, -4.0, 14.0)
		_enable("feed_hens", false)
		_ev["fed"] = true
	(house["use"]["landline"] as Interactable).on_use = func(_p: Node) -> void:
		Sfx.play_at("switch_click", _use("landline").global_position, -8.0, 6.0)
		_ev["phone"] = true
	var bk: Interactable = house["use"]["breaker"]
	bk.prompt_fn = func() -> String:
		return "Throw the main breaker" if Power.breaker_on else "Put the main back on"
	bk.on_use = func(_p: Node) -> void:
		_set_breaker(not Power.breaker_on, true)
	(farm["use"]["roost"] as Interactable).on_use = func(_p: Node) -> void:
		_enable("roost", false)
		_ev["roost"] = true
	(farm["use"]["pickup"] as Interactable).on_use = func(_p: Node) -> void:
		_enable("pickup", false)
		_truck()
	(farm["use"]["climb_gate"] as Interactable).on_use = func(_p: Node) -> void:
		_enable("climb_gate", false)
		_climb()
	(uses["back_lock"] as Interactable).on_use = func(_p: Node) -> void:
		_enable("back_lock", false)
		_bolt("back")
		_ev["back_locked"] = true
	(uses["knock"] as Interactable).on_use = func(_p: Node) -> void:
		_enable("knock", false)
		var kp: Vector3 = uses["knock"].global_position
		Sfx.play_at("door_knock_soft", kp, -4.0, 14.0)
		NoiseSys.emit_kind(kp, "knock")
		_ev["knock"] = true
	(uses["walt_help"] as Interactable).on_use = func(_p: Node) -> void:
		_enable("walt_help", false)
		_ev["walt_up"] = true
	var keys := _pickup("walt_keys")
	if keys != null:
		keys.picked.connect(func(_p: Node) -> void:
			Game.set_flag("has_walt_keys", true)
			line("N_A2_KEYS"))
	var gun := _pickup("shotgun")
	if gun != null:
		gun.picked.connect(func(_p: Node) -> void:
			Game.add_item("shells", 2)
			line("N_A3_GUN"))
	player.fired.connect(func() -> void:
		Game.set_flag("fired_shotgun", true)
		line("N_A3_SHOT"))
	NoiseSys.emitted.connect(_on_noise)
	dir.encounter_started.connect(func(kind: String) -> void:
		if act == 3 and kind.begins_with("light") and Game.get_flag("breaker_secs", -1.0) >= 0.0:
			Game.add_flag("light_hunts"))
	door("bulkhead").toggled.connect(func(open: bool) -> void:
		if open and current == "a3_exit":
			line("N_A3_BOLT"))
	door("stock_gate").toggled.connect(func(open: bool) -> void:
		if open and act == 4:
			line("N_A4_GATE_KEYS"))
	moth.arrived.connect(func(where: String) -> void:
		if _pacing and moth.state == Mothman.S.SCRIPTED:
			moth.scripted_walk("attic" if where == "attic_top" else "attic_top", Mothman.STALK_SPEED))


func _on_noise(_pos: Vector3, radius: float, kind: String) -> void:
	if act < 3 or radius < 9.0 or kind == "breaker" or _failing:
		return
	if elapsed - _loud_t < 6.0:
		return
	_loud_t = elapsed
	Game.add_flag("loud_events")


## Things that are true for stretches of the night rather than at one moment.
func _track(delta: float) -> void:
	if current == "a3_breaker" and Power.breaker_on:
		Game.set_flag("surge_secs", float(Game.get_flag("surge_secs", 0.0)) + delta)
	# the barricade goes up as soon as nobody is standing in the way
	if _want_bar and room() != "parents" and not ruth.is_moving() and not june.is_moving():
		_want_bar = false
		_barricade(true)
	if _shy > 0.0:
		if moth.state != Mothman.S.SCRIPTED:
			_shy = 0.0
		elif moth.global_position.distance_to(ppos()) < _shy:
			_shy = 0.0
			moth.vanish()
	if act == 4:
		# first gray light comes up with the walk
		var want := clampf((ppos().z - 20.0) / 380.0, 0.0, 1.0) * 0.55
		if want > _dawn:
			_set_dawn(want)
		if _pass_active:
			var z := ppos().z + 6.0
			var x := Terrain.drive_x(z) + _pace_side * _pace_off
			moth.global_position = Vector3(x, Terrain.height(x, z), z)
		_track_family(delta)
	if _growl != null:
		Sfx.set_base_db(_growl, -8.0 if _pass_active and duke.present else -60.0)


func _track_family(delta: float) -> void:
	if not (current in ["a4_drive", "a4_gate"]) or not walt.present:
		return
	if bool(Game.get_flag("abandoned_family", false)) or bool(Game.get_flag("lane_lost", false)):
		if walt.global_position.distance_to(ppos()) > 60.0:
			_cast_leave(["walt", "ruth", "june", "duke"])
		return
	if walt.global_position.distance_to(ppos()) > FAR_DIST:
		var far := float(Game.get_flag("far_secs", 0.0)) + delta
		Game.set_flag("far_secs", far)
		if far > 8.0:
			line("N_A4_ALONE")
		if far >= FAR_LIMIT:
			_abandon()


func _abandon() -> void:
	Game.set_flag("abandoned_family", true)
	for n in ["walt", "ruth", "june", "duke"]:
		(cast[n] as FamilyMember).stop()


func _set_dawn(t: float) -> void:
	_dawn = t
	w.call("set_dawn", t)


func _set_breaker(on: bool, by_hand := false) -> void:
	Power.set_breaker(on)
	var bp: Dictionary = w.get("house")["breaker"]
	(bp["lever"] as Node3D).position.y = 0.27 if on else 0.19
	if by_hand:
		var p: Vector3 = (bp["use"] as Node3D).global_position
		Sfx.play_at("breaker_clunk", p, 0.0, 30.0)
		NoiseSys.emit_kind(p, "breaker")
		if not on and float(Game.get_flag("breaker_secs", -1.0)) < 0.0:
			Game.set_flag("breaker_secs", float(Game.get_flag("surge_secs", 0.0)))


## Shut a door and bolt it (waits for the doorway to clear).
func _bolt(id: String) -> void:
	var d := door(id)
	d.locked_prompt = "Bolted"
	while d.is_open:
		d.set_open(false)
		await tick
	d.locked = true
	Sfx.play_at("door_locked", d.global_position + Vector3(0, 1, 0), -6.0, 12.0)


## Ruth's barricade: the bedroom door shut and barred, the dresser dragged across it.
## "in" = barred with Eli inside (the dresser stays where it is, he is standing there).
func _barricade(mode: Variant) -> void:
	var d := door("parents")
	var on := mode is String or bool(mode)
	var dresser: Node3D = (w.get("house")["dresser"] as Kit).root
	if on:
		d.snap(false)
		d.locked = true
		d.locked_prompt = "Barricaded"
		d.set_meta("barred", true)
	else:
		d.locked = false
		if d.has_meta("barred"):
			d.remove_meta("barred")
	dresser.position.z = 1.55 if (on and not mode is String) else _dresser_z


func _lights(preset: String) -> void:
	var house: Dictionary = w.get("house")
	var farm: Dictionary = w.get("farm")
	match preset:
		"evening", "evening_yard":
			for id in house["lights"].keys():
				(house["lights"][id] as ElectricLight).set_on(id in EVENING)
			for id in farm["lights"].keys():
				(farm["lights"][id] as ElectricLight).set_on(id == "barn_yard" and preset == "evening_yard")
		"surge":
			Power.set_group("", true)


func _animals(what: Dictionary) -> void:
	var farm: Dictionary = w.get("farm")
	if what.has("hens"):
		var corner: Vector3 = (farm["points"]["coop_in"] as Vector3) + Vector3(1.9, 0, -2.6)
		var i := 0
		for h in hens:
			h.set_present(what["hens"] != "gone")
			if what["hens"] == "uneasy":
				h.huddle(corner + Vector3(-0.35 * (i % 3), 0, 0.3 * floorf(i / 3.0)), corner + Vector3(-3, 2.5, 6))
			i += 1
	if what.has("cows"):
		var barn := Vector3(Farm.BARN.x, 0, Farm.BARN.y)
		for c in cows:
			c.set_present(what["cows"] != "gone")
			if what["cows"] == "huddle":
				c.huddle(c.home, barn)


func _place_npc(who: String, spec: Variant) -> void:
	var f: FamilyMember = cast[who]
	if spec == null:
		f.leave()
		return
	var a: Array = spec
	var where: Variant = a[0]
	if where is Vector3 and Waypoints.structure_at(where) == "out":
		where = Vector3(where.x, Terrain.height(where.x, where.z), where.z)
	f.place(where, float(a[1]), String(a[2]) if a.size() > 2 else "stand")


## Put the named people where the current beat's stamp says they are.
func _cast_to_marks(names: Array) -> void:
	var s := _merged(current)
	for n in names:
		if (s.get("npc", {}) as Dictionary).has(n):
			_place_npc(n, s["npc"][n])


func _cast_leave(names: Array) -> void:
	for n in names:
		(cast[n] as FamilyMember).leave()


func _family_follow() -> void:
	if not walt.present:
		return
	walt.set_pose("stand")
	walt.follow(player, 3.0, WALT_PACE)
	ruth.follow(walt, 1.3)
	june.follow(ruth, 1.3)
	duke.follow(player, 2.6)


func _family_stop() -> void:
	for n in ["walt", "ruth", "june", "duke"]:
		(cast[n] as FamilyMember).stop()


## Stand the Mothman somewhere under story control, watching the player. It is never
## there to be walked up to: come within `shy` metres and it is gone.
func _stand(perch: String, shy := 24.0) -> void:
	dir.hold(true)
	var p: Vector3 = graph.perches[perch] if graph.perches.has(perch) else graph.pos[perch]
	moth.place(p, 0.0, 0.0)
	moth.face_player = true
	_shy = shy


## The flashlight dies for a moment when it is this close. It comes back by itself.
func _kill_flashlight(sec: float) -> void:
	if not player.flashlight.switched_on:
		return
	player.set_flashlight(false, true)
	await hold_for(sec)
	if not _failing and not player.is_hidden():
		player.set_flashlight(true, true)


# ============================================================================ state stamps

func _states() -> Dictionary:
	var road_x := Terrain.drive_x(Farm.GATE_Z - 8.0)
	return {
		"a1_dinner": {
			"act": 1, "clock": "7:40 PM", "signal": 1, "grid": true, "breaker": true,
			"lights": "evening", "mode": "off", "dawn": 0.0, "bar": false,
			"amb": {"crickets_scale": 1.0, "livestock": true, "hens": true, "far_dog": true},
			"animals": {"hens": "uneasy", "cows": "huddle"},
			"use": {"breaker": false, "feed_bin": false},
			"doors": {"bulkhead": "bolted"},
			"player": ["dinner_seat", 0.0],
			"npc": {
				"walt": [Vector3(1.78, F1, -0.9), 90.0, "sit"],
				"ruth": [Vector3(3.84, F1, -0.9), -90.0, "sit"],
				"june": [Vector3(3.1, F1, -1.6), 0.0, "sit"],
				"duke": ["duke_watch", 170.0, "stand"],
			},
		},
		"a1_chickens": {"player": ["kitchen", 180.0], "use": {"feed_bin": true}, "msgs": ["P_DANA_1", "P_ELI_1"]},
		"a1_wash": {
			"player": ["coop_gate", 90.0],
			"use": {"feed_bin": false, "pick:wash_1": true, "pick:wash_2": true, "pick:wash_3": true, "pick:wash_4": true},
		},
		"a1_barn_light": {
			"player": ["clothesline", 0.0], "taken": WASH,
			"npc": {
				"walt": ["barn_door_out", 180.0, "stand"],
				"ruth": [Vector3(2.6, F1, -3.3), 180.0, "stand"],
				"june": [Vector3(-3.0, F1, 1.2), 20.0, "stand"],
			},
		},
		"a1_june": {
			"player": ["barn_yard", 180.0], "lights": "evening_yard", "clock": "8:02 PM",
			"npc": {"walt": [Vector3(4.9, F1, -0.6), 200.0, "stand"], "june": [Vector3(2.4, F1, 2.9), 0.0, "stand"]},
		},
		"a2_power": {"player": ["june_window", 0.0], "clock": "8:11 PM", "npc": {"june": [Vector3(2.6, F2, -2.2), 0.0, "stand"]}},
		"a2_flashlight": {
			"grid": false, "clock": "8:34 PM", "signal": 0, "player": ["kitchen", -90.0],
			"amb": {"crickets_scale": 0.0, "livestock": false, "hens": false, "far_dog": false},
			"animals": {"hens": "gone", "cows": "gone"},
			"doors": {"stall_near": "open", "stall_mid": "open", "stall_far": "open"},
			"show": ["walt_lantern", "pick:walt_radio", "pick:walt_keys", "candle"],
			"msgs": ["P_ELI_2", "P_ELI_3"],
			"npc": {
				"walt": null, "duke": null,
				"ruth": [Vector3(4.4, F1, -2.9), -120.0, "stand"],
				"june": [Vector3(1.9, F1, -2.5), 60.0, "stand"],
			},
		},
		"a2_to_barn": {"player": ["kitchen", -90.0], "items": {"flashlight": 1}, "flash": true},
		"a2_barn": {"player": ["barn_door_in", 0.0]},
		"a2_loft": {"player": ["barn_stairs_top", 180.0], "items": {"radio": 1}},
		"a2_return": {
			"player": ["barn_door_out", 180.0], "mode": "ambient", "gap": 30.0,
			"npc": {"ruth": [Vector3(2.2, F1, 2.9), 0.0, "stand"], "june": [Vector3(4.6, F1, 2.4), -40.0, "stand"]},
		},
		"a3_surge": {
			"act": 3, "player": [Vector3(4.6, F1, -3.3), 180.0], "clock": "9:10 PM", "mode": "off",
			"doors": {"front": "bolted", "back": "bolted"}, "bar": true,
			"npc": {"ruth": [Vector3(-3.6, F2, 2.6), 90.0, "crouch"], "june": [Vector3(-4.3, F2, 1.9), 90.0, "crouch"]},
		},
		"a3_breaker": {
			"grid": true, "lights": "surge", "mode": "siege", "gap": 40.0, "clock": "9:14 PM",
			"use": {"breaker": true, "pick:shotgun": true}, "player": ["hall", 90.0],
		},
		"a3_dark": {"breaker": false, "player": ["mudroom", -90.0], "flash": false},
		"a3_walt": {"player": [Vector3(-3.0, F2, 1.6), -90.0], "bar": "in", "mode": "off"},
		"a3_exit": {
			"clock": "5:52 AM", "player": [Vector3(-3.0, F2, 1.6), -90.0], "bar": false, "mode": "siege",
			"hide": ["candle"],
			"doors": {"bulkhead": "unlocked"},
			"npc": {"ruth": [Vector3(-3.6, F2, 2.6), 90.0, "stand"], "june": [Vector3(-4.3, F2, 1.9), 90.0, "stand"]},
		},
		"a4_shed": {
			"act": 4, "mode": "off", "clock": "6:06 AM", "player": ["bulkhead_out", -90.0], "dawn": 0.12,
			"npc": {
				"ruth": [Vector3(12.0, 0, 0.6), 0.0, "stand"], "june": [Vector3(12.6, 0, -0.4), 0.0, "stand"],
				"walt": [pt("shed_walt") + WALT_SEAT, 90.0, "floor"], "duke": [pt("shed_walt") + Vector3(1.1, 0, 0.8), 70.0, "stand"],
			},
		},
		"a4_drive": {
			"clock": "6:20 AM", "player": ["shed_front", 180.0], "use": {"pickup": false},
			"npc": {
				"walt": [pt("shed_front") + Vector3(-2.0, 0, 0.5), 90.0, "stand"],
				"ruth": [pt("shed_front") + Vector3(-2.6, 0, 1.6), 90.0, "stand"],
				"june": [pt("shed_front") + Vector3(-1.6, 0, 2.0), 90.0, "stand"],
				"duke": [pt("shed_front") + Vector3(1.0, 0, 1.2), 90.0, "stand"],
			},
		},
		"a4_gate": {
			"clock": "6:44 AM", "player": [Vector3(road_x, 0, Farm.GATE_Z - 8.0), 180.0], "dawn": 0.5,
			"npc": {
				"walt": [Vector3(road_x - 1.2, 0, Farm.GATE_Z - 11.0), 0.0, "stand"],
				"ruth": [Vector3(road_x - 2.2, 0, Farm.GATE_Z - 11.6), 0.0, "stand"],
				"june": [Vector3(road_x + 0.4, 0, Farm.GATE_Z - 11.8), 0.0, "stand"],
				"duke": [Vector3(road_x + 1.4, 0, Farm.GATE_Z - 9.5), 0.0, "stand"],
			},
		},
		"a4_reveal": {
			"clock": "6:48 AM", "player": ["gate_out", 180.0], "dawn": 0.55, "fate_cast": true,
			"npc": {
				"walt": [pt("gate_out") + Vector3(-1.6, 0, 0.6), 0.0, "stand"],
				"ruth": [pt("gate_out") + Vector3(-2.4, 0, -0.2), 0.0, "stand"],
				"june": [pt("gate_out") + Vector3(1.2, 0, 0.4), 0.0, "stand"],
				"duke": [pt("gate_out") + Vector3(1.8, 0, 1.4), 0.0, "stand"],
			},
		},
		"ending": {"player": ["road", 0.0], "dawn": 1.0, "signal": 2},
	}


const MERGE_KEYS := ["npc", "use", "doors", "amb", "animals", "items"]
const APPEND_KEYS := ["msgs", "taken", "show", "hide"]


## The whole world state at the start of `beat`: every earlier stamp, in order.
func _merged(beat: String) -> Dictionary:
	var s: Dictionary = {}
	for b in BEATS:
		var d: Dictionary = STATE.get(b, {})
		for k in d.keys():
			if k in MERGE_KEYS and s.has(k):
				(s[k] as Dictionary).merge(d[k], true)
			elif k in APPEND_KEYS and s.has(k):
				(s[k] as Array).append_array(d[k])
			elif d[k] is Dictionary or d[k] is Array:
				s[k] = d[k].duplicate(true)
			else:
				s[k] = d[k]
		if b == beat:
			break
	return s


func _apply(s: Dictionary, cold: bool) -> void:
	if s.has("act"):
		act = int(s["act"])
	if s.has("clock"):
		Hud.set_clock(String(s["clock"]))
	if s.has("signal"):
		Hud.set_signal(int(s["signal"]))
	if s.has("grid"):
		Power.set_grid(bool(s["grid"]))
	if s.has("breaker"):
		_set_breaker(bool(s["breaker"]))
	if s.has("lights"):
		_lights(String(s["lights"]))
	if s.has("mode"):
		dir.set_mode({"off": Director.Mode.OFF, "ambient": Director.Mode.AMBIENT, "siege": Director.Mode.SIEGE}[s["mode"]],
			float(s.get("gap", -1.0)))
	if s.has("dawn"):
		_set_dawn(float(s["dawn"]))
	for k in (s.get("amb", {}) as Dictionary).keys():
		amb.set(k, s["amb"][k])
	if s.has("animals"):
		_animals(s["animals"])
	for k in (s.get("use", {}) as Dictionary).keys():
		_enable(k, bool(s["use"][k]))
	for id in (s.get("doors", {}) as Dictionary).keys():
		var d := door(id)
		match String(s["doors"][id]):
			"open":
				d.snap(true)
			"bolted":
				d.snap(false)
				d.locked = true
				d.locked_prompt = "Bolted"
			"unlocked":
				d.locked = false
	for id in s.get("show", []):
		if String(id).begins_with("pick:"):
			_enable(id, true)
		else:
			_thing(id).visible = true
	for id in s.get("hide", []):
		_thing(id).visible = false
	if s.has("bar"):
		_barricade(s["bar"])
	if not cold:
		return
	Hud.clear_messages()
	for id in s.get("msgs", []):
		_msg(id, true)
	for item in (s.get("items", {}) as Dictionary).keys():
		if Game.item_count(item) < int(s["items"][item]):
			Game.add_item(item, int(s["items"][item]) - Game.item_count(item))
	for id in s.get("taken", []):
		var p := _pickup(id)
		if p != null:
			p.queue_free()
	for pair in [["flashlight", "flashlight"], ["shotgun", "shotgun"], ["walt_radio", "radio"], ["walt_keys", "walt_keys"]]:
		if Game.has_item(pair[1]):
			var p2 := _pickup(pair[0])
			if p2 != null:
				p2.queue_free()
	for n in (s.get("npc", {}) as Dictionary).keys():
		_place_npc(n, s["npc"][n])
	if s.has("fate_cast"):
		_fate_cast()
	if s.has("player"):
		var pp: Variant = s["player"][0]
		var pos: Vector3 = pp if pp is Vector3 else pt(String(pp))
		if Waypoints.structure_at(pos) == "out" and pp is Vector3:
			pos.y = Terrain.height(pos.x, pos.z)
		player.set_seated(false)
		player.teleport(pos + Vector3(0, 0.05, 0), float(s["player"][1]))
	player.set_flashlight(bool(s.get("flash", false)), true)
	if Game.has_item("radio"):
		player.set_radio(true, true)


## Who is still on their feet at the gate, from the choices so far (cold loads of the
## last beats only: in a played run the lane decides it).
func _fate_cast() -> void:
	var fate := decide_ending(Game.flags)
	if fate == "worst":
		_cast_leave(["walt", "ruth", "june", "duke"])
	elif fate == "partial":
		_cast_leave(["walt", "ruth", "duke"])


# ============================================================================ flow

func _begin(beat: String) -> void:
	started_at = beat
	_apply(_merged(beat), true)
	if beat != BEATS[0]:
		Hud.set_black(true)
	_run(BEATS.find(beat), true)


func _run(i: int, cold: bool) -> void:
	while i < BEATS.size():
		current = BEATS[i]
		if not cold:
			_apply(STATE.get(current, {}), false)
		Game.save_checkpoint(current)
		beat_started.emit(current)
		if Game.is_tool():
			print("[story] ", current)
		if cold and i > 0 and current != "ending":
			player.control_locked = false
			Hud.fade_in(1.6)
		await call("_b_" + current, cold)
		cold = false
		i += 1


## The player was caught. Nothing is shown: black, the narrator loses his place, and the
## night picks up again from the last checkpoint.
func on_player_caught(reason: String) -> void:
	_failing = true
	_pass_active = false
	var id := "F_0%d" % (1 + int(Game.get_flag("deaths", 1)) % 4)
	if reason == "hide":
		id = "F_HIDE"
	elif player.flashlight.switched_on:
		id = "F_LIGHT"
	Hud.set_objective("")
	await wait(1.2)
	await say(id, 0.8)
	var deaths := int(Game.get_flag("deaths", 0))
	Game.restore_snapshot()
	Game.set_flag("deaths", deaths)
	Narration.stop()
	Game.goto_scene(Game.SCENE_WORLD)


## The three endings, from the choices the night kept track of.
static func decide_ending(f: Dictionary) -> String:
	var secs := float(f.get("breaker_secs", 60.0))
	var lights_ok := secs >= 0.0 and secs <= BREAKER_LIMIT and int(f.get("light_hunts", 0)) <= 1
	var fired := bool(f.get("fired_shotgun", false))
	if bool(f.get("abandoned_family", false)) or (fired and not lights_ok):
		return "worst"
	if bool(f.get("has_walt_keys", false)) and lights_ok and not fired and int(f.get("loud_events", 0)) <= LOUD_LIMIT:
		return "best"
	return "partial"


## Were they careless enough for it to stop "seeing them off"? (Everything but the keys.)
static func careless(f: Dictionary) -> bool:
	var g := f.duplicate()
	g["has_walt_keys"] = true
	return decide_ending(g) != "best"


# ============================================================================ Act 1

func _b_a1_dinner(_cold: bool) -> void:
	Hud.set_black(true)
	player.control_locked = true
	player.set_seated(true, 0.0)
	await card("CARD_INTRO_1", 4.5)
	await card("CARD_INTRO_2", 3.2, 30)
	Hud.fade_in(3.0)
	await wait(2.0)
	await say("N_A1_01")
	await say("N_A1_02", 0.8)
	Sfx.play_at("radio_squelch", (w.get("house")["radio_kit"] as Kit).root.global_position, -16.0, 10.0)
	await say("R_A1_NEWS", 0.6)
	await say("D_RUTH_CHORES")
	await say("D_WALT_LIGHT")
	await say("D_JUNE_DUKE")
	await say("D_WALT_COON")
	_msg("P_DANA_1")
	await say("D_RUTH_SCOOP")
	_msg("P_ELI_1")
	player.set_seated(false)
	player.teleport(Vector3(3.1, F1 + 0.05, 0.42), 0.0)
	player.control_locked = false


func _b_a1_chickens(_cold: bool) -> void:
	# Walt goes out ahead to look at the cattle
	walt.set_pose("stand")
	walt.go_to("barn_door_out")
	line("N_A1_03")
	obj("feed_scoop")
	await until(func() -> bool: return Game.has_item("feed"))
	obj("feed_hens")
	_enable("feed_hens", true)
	await until(ev("fed"))
	await say("N_A1_HENS")


func _b_a1_wash(cold: bool) -> void:
	obj("wash")
	if cold:
		walt.set_pose("stand")
		walt.go_to("barn_door_out")
	await until(func() -> bool: return Game.item_count("wash") >= 2)
	Sfx.play_at("dog_whine_01", duke.global_position + Vector3(0, 0.4, 0), 0.0, 60.0)
	line("N_A1_DUKE")
	await until(func() -> bool: return Game.item_count("wash") >= 3)
	_stand("corn_glint")
	await until(func() -> bool: return looking_at(moth.body.eye_position(), 0.95), 12.0)
	line("N_A1_GLINT")
	await until(func() -> bool: return Game.item_count("wash") >= 4)
	await wait(1.5)


func _b_a1_barn_light(cold: bool) -> void:
	obj("barn_light")
	_cast_to_marks(["ruth", "june"])
	if not cold and not walt.is_moving() and walt.global_position.distance_to(pt("barn_door_out")) > 2.0:
		walt.set_pose("stand")
		walt.go_to("barn_door_out")
	await until(func() -> bool: return near(pt("barn_yard"), 18.0))
	moth.vanish()
	line("N_A1_CATTLE")
	var yard: ElectricLight = w.call("light", "barn_yard")
	await until(func() -> bool: return yard.switched_on)
	await wait(0.8)
	# (if Eli ran the chores, give Walt a moment to get there)
	await until(func() -> bool: return not walt.is_moving(), 20.0)
	walt.watch(player)
	await say("D_WALT_SWITCH")
	await say("D_WALT_DEER")
	Power.flicker_all(1.8, 0.9)
	await wait(2.0)
	await say("D_WALT_COOP")
	walt.watch(null)
	walt.go_to(Vector3(4.9, F1, -0.6))


func _b_a1_june(_cold: bool) -> void:
	obj("go_in")
	_cast_to_marks(["june"])
	await until(func() -> bool: return in_house() and room() in ["hall", "kitchen", "living", "mudroom"])
	june.watch(player)
	await say("D_JUNE_MAN")
	await say("D_RUTH_FLOOR")
	await say("D_JUNE_FACE")
	obj("june_window")
	Hud.set_clock("8:05 PM")
	june.watch(null)
	june.follow(player, 2.0)
	await until(func() -> bool: return at("june_window", 1.5))
	_stand("window_watch", 9.0)
	await until(func() -> bool: return looking_at(moth.body.eye_position(), 0.95), 15.0)
	await wait(1.2)
	line("N_A1_WINDOW")
	await wait(7.6)
	Power.flicker_all(1.0, 1.0)
	await hold_for(0.3)
	moth.vanish()
	await wait(4.4)
	await say("D_WALT_CRANE")


# ============================================================================ Act 2

func _b_a2_power(_cold: bool) -> void:
	await wait(2.5)
	Power.set_grid(false)
	Sfx.play("power_down", -4.0)
	Hud.set_clock("8:12 PM")
	await wait(1.5)
	await say("N_A2_POWER")
	await say("D_WALT_LINE")
	obj("phone")
	_ev.erase("phone")
	await until(ev("phone"))
	await say("N_A2_PHONE")
	Hud.set_signal(0)
	_msg("P_ELI_2")
	walt.watch(player)
	await say("D_WALT_CATTLE")
	walt.watch(null)
	walt.go_to("back_door_out")
	line("N_A2_WAIT")
	await wait(7.5)
	player.control_locked = true
	Hud.fade_out(2.0)
	await wait(2.3)
	await card("CARD_20MIN", 2.4)


func _b_a2_flashlight(cold: bool) -> void:
	_cast_to_marks(["walt", "duke", "ruth", "june"])
	if not cold:
		_msg("P_ELI_3")
		Hud.fade_in(2.0)
	player.control_locked = false
	await wait(1.5)
	ruth.watch(player)
	june.watch(player)
	await say("D_RUTH_GO")
	obj("flashlight")
	await say("D_JUNE_SHINE")
	line("N_A2_JUNE")
	await until(func() -> bool: return Game.has_item("flashlight"))


func _b_a2_to_barn(_cold: bool) -> void:
	obj("find_walt")
	await until(func() -> bool: return not in_house())
	await wait(2.5)
	line("N_A2_QUIET")
	await until(func() -> bool: return ppos().x > 13.0 and ppos().z < 6.0 and not in_house())
	await _moon_cross()
	line("N_A2_MOON")
	await until(func() -> bool: return Waypoints.structure_at(ppos()) == "barn")


## It goes over, high, across the face of the moon.
func _moon_cross() -> void:
	dir.hold(true)
	var eye := player.cam.global_position
	var to_moon: Vector3 = (w.get("moon") as Node3D).global_basis.z.normalized()
	var c := eye + to_moon * 78.0
	var side := to_moon.cross(Vector3.UP).normalized()
	var a := c - side * 44.0
	var b := c + side * 44.0
	moth.place(a, 0.0, 1.0)
	moth.scripted_fly(b, 15.0)
	await until(func() -> bool: return moth.global_position.distance_to(b) < 2.5, 8.0)
	moth.vanish()


func _b_a2_barn(_cold: bool) -> void:
	obj("barn_search")
	line("N_A2_STALLS")
	await until(func() -> bool: return Game.has_item("radio"))
	player.set_radio(true, true)
	await say("N_A2_RADIO")
	obj("loft")
	await until(func() -> bool: return near(pt("barn_stairs_top"), 2.2))


func _b_a2_loft(_cold: bool) -> void:
	obj("loft")
	# it is already up here: folded, eyes shut, in the rafters over the north end
	dir.hold(true)
	moth.place(graph.perches["barn_perch"], 0.0, 0.0)
	moth.eyes = 0.0
	_enable("roost", true)
	await until(ev("roost"))
	await say("N_A2_ROOST1")
	await say("N_A2_ROOST2")
	await say("N_A2_ROOST3", 1.0)
	await _scare_rafters()
	obj("hide")
	await until(func() -> bool: return moth.state == Mothman.S.ABSENT)
	moth.sniff_chance = 0.65
	await wait(2.5)
	line("N_A2_HID")


## Jump scare 1 of 2. The thing in the rafters unfolds.
func _scare_rafters() -> void:
	Game.add_flag("jump_scares")
	_kill_flashlight(2.6)
	Sfx.play("sting_jump_01", -2.0)
	moth.eyes = 1.0
	moth.body.set_open(1.0)
	moth.face_player = true
	Sfx.play_at("claws_wood_01", moth.global_position, 2.0, 40.0)
	Hud.glitch(1.0 * Settings.flash_scale())
	player.look_at_point(moth.body.eye_position(), 0.22)
	await hold_for(1.5)
	moth.face_player = false
	moth.sniff_chance = 1.0
	moth.node_at = "barn_loft"
	moth.hunt(ppos(), 22.0)


func _b_a2_return(_cold: bool) -> void:
	obj("back_house")
	dir.hold(false)
	_cast_to_marks(["ruth", "june"])
	await until(func() -> bool: return in_house() and room() in ["hall", "kitchen", "living", "mudroom"])
	dir.hold(true)
	moth.vanish()
	_bolt("front")
	ruth.watch(player)
	june.watch(player)
	await say("D_RUTH_IN")
	await say("N_A2_TOLD")
	Sfx.play_at("roof_thump_01", Vector3(-1.0, House.RIDGE, 0.5), 2.0, 60.0)
	await wait(1.4)
	await say("D_JUNE_ROOF")
	await say("D_RUTH_UP")
	ruth.watch(null)
	june.watch(null)
	june.go_to(Vector3(-4.3, F2, 1.9))
	ruth.go_to(Vector3(-3.6, F2, 2.6))
	obj("lock_back")
	_enable("back_lock", true)
	await until(ev("back_locked"))
	_want_bar = true


# ============================================================================ Act 3

func _b_a3_surge(cold: bool) -> void:
	if cold:
		_cast_to_marks(["ruth", "june"])
	await wait(3.5)
	_lights("surge")
	Power.set_grid(true)
	Sfx.play("power_up_surge", -2.0)
	Hud.glitch(0.6 * Settings.flash_scale())
	Hud.set_clock("9:14 PM")
	dir.hold(true)
	line("N_A3_SURGE")
	await wait(6.0)
	for i in 3:
		Sfx.play_at("roof_thump_0%d" % (1 + i % 2), Vector3(-3.0 + i * 2.5, House.RIDGE, 1.0 - i), 3.0, 70.0)
		await hold_for(0.8)
	line("N_A3_ROOF")
	await wait(5.0)
	if Power.breaker_on:
		await say("D_RUTH_LIGHTS")
		if room() in ["hall", "living", "kitchen", "mudroom"]:
			await _flyby()


## Something very large goes past the front windows.
func _flyby() -> void:
	var a := Vector3(-14.0, 3.0, 8.0)
	var b := Vector3(13.0, 5.5, 10.0)
	moth.place(a, 90.0, 1.0)
	moth.scripted_fly(b, 16.0)
	await until(func() -> bool: return moth.global_position.distance_to(b) < 2.0, 4.0)
	moth.vanish()


func _b_a3_breaker(_cold: bool) -> void:
	obj("breaker")
	dir.hold(false)
	dir.quiet_left = 40.0
	await until(func() -> bool: return not Power.breaker_on)
	await wait(0.8)
	line("N_A3_BREAKER")
	# back up the cellar stairs and into the ground floor
	await until(func() -> bool: return ppos().y > F1 - 0.4 and room() in ["kitchen", "living", "hall"])
	await until(func() -> bool: return moth.state == Mothman.S.ABSENT)
	dir.hold(true)
	if room() == "kitchen":
		await _scare_window()
	await hold_for(1.6)
	Sfx.play_at("glass_break", Vector3(4.4, F2 + 1.5, -4.3), 4.0, 50.0)
	Sfx.play_at("glass_tinkle", Vector3(4.4, F2 + 0.4, -4.0), 0.0, 40.0)
	await hold_for(1.0)
	line("N_A3_GLASS")


## Jump scare 2 of 2. It hits the kitchen window.
func _scare_window() -> void:
	Game.add_flag("jump_scares")
	_kill_flashlight(2.2)
	var perch: Vector3 = graph.perches["kitchen_window"]
	moth.place(perch, -90.0, 1.0)
	moth.face_player = true
	Sfx.play_at("window_slam", Vector3(House.X1, F1 + 1.6, perch.z), 4.0, 50.0)
	Sfx.play("sting_jump_02", -2.0)
	Hud.glitch(1.0 * Settings.flash_scale())
	player.look_at_point(perch + Vector3(0, 2.0, 0), 0.2)
	await hold_for(1.3)
	moth.face_player = false
	moth.scripted_fly(perch + Vector3(1.0, 11.0, 3.0), 14.0)
	await hold_for(1.3)
	moth.vanish()


func _b_a3_dark(_cold: bool) -> void:
	obj("upstairs")
	# it is inside, upstairs, and it is looking
	dir.hold(true)
	moth.place(graph.pos["kids"], 180.0, 0.0)
	moth.node_at = "kids"
	dir.held = false
	dir.in_encounter = true
	moth.hunt(House.POINTS["up_hall"], 24.0)
	_enable("knock", true)
	await wait(4.0)
	line("N_A3_RADIO")
	await until(ev("knock"))
	await hold_for(1.0)
	Sfx.play_at("furniture_drag", Vector3(-1.5, F2 + 0.4, 1.6), -4.0, 20.0)
	await hold_for(1.3)
	_barricade(false)
	door("parents").set_open(true, ppos(), true)
	line("D_RUTH_DOOR")
	await until(func() -> bool: return room() == "parents" and ppos().x < -2.0)
	var d := door("parents")
	while d.is_open:
		d.set_open(false, Vector3.ZERO, true)
		await tick
	_barricade("in")


func _b_a3_walt(_cold: bool) -> void:
	player.control_locked = true
	Hud.fade_out(2.0)
	await wait(2.3)
	dir.hold(true)
	moth.vanish()
	Hud.set_objective("")
	await say("N_A3_NIGHT", 0.8)
	await card("CARD_DAWN", 2.4, 34)
	Hud.set_clock("5:52 AM")
	_cast_to_marks(["ruth", "june"])
	ruth.set_pose("crouch")
	june.set_pose("crouch")
	player.teleport(Vector3(-3.0, F2 + 0.05, 1.6), -90.0)
	Hud.fade_in(2.0)
	await wait(1.6)
	Sfx.play("radio_squelch", -6.0)
	await say("R_WALT_01")
	await say("R_WALT_02")
	await say("R_WALT_03")
	await say("D_RUTH_STAY")
	_start_attic()
	await wait(1.5)
	await say("D_JUNE_ATTIC")
	await say("N_A3_ATTIC")
	await say("D_RUTH_LEAD")
	player.control_locked = false


## It goes up into the attic and walks the joists: the window the family gets.
func _start_attic() -> void:
	dir.hold(true)
	moth.place(graph.pos["attic"], 0.0, 0.0)
	moth.node_at = "attic"
	_pacing = true
	moth.scripted_walk("attic_top", Mothman.STALK_SPEED)


func _b_a3_exit(cold: bool) -> void:
	obj("exit")
	if cold:
		_start_attic()
	ruth.set_pose("stand")
	june.set_pose("stand")
	ruth.follow(player, 2.0)
	june.follow(ruth, 1.3)
	var out := func() -> bool: return ppos().x > 9.4 and near(pt("bulkhead_out"), 3.0)
	var got_out: bool = await until(out, 85.0)
	if not got_out:
		# it has had enough of the attic
		_pacing = false
		dir.held = false
		dir.in_encounter = true
		moth.hunt(House.POINTS["up_hall"], 30.0)
		await until(out)
	_pacing = false


# ============================================================================ Act 4

func _b_a4_shed(cold: bool) -> void:
	obj("shed")
	_cast_to_marks(["walt", "duke"])
	if cold:
		ruth.follow(player, 2.0)
		june.follow(ruth, 1.3)
	# it comes out onto the roof and watches them go
	_stand("house_ridge", 12.0)
	await until(func() -> bool: return near(walt.global_position, 5.0))
	moth.vanish()
	walt.watch(player)
	await say("D_WALT_SHED")
	await say("D_WALT_DUKE")
	obj("walt_up")
	_enable("walt_help", true)
	_enable("pickup", true)
	await until(ev("walt_up"))
	walt.set_pose("stand")
	walt.limp = true
	await say("D_WALT_KEYS_YES" if Game.has_item("walt_keys") else "D_WALT_KEYS_NO")
	await say("D_WALT_RULE")


func _truck() -> void:
	var tp: Vector3 = _use("pickup").global_position
	Sfx.play_at("truck_starter_fail", tp, 2.0, 60.0)
	NoiseSys.emit_kind(tp, "truck")
	await wait(2.5)
	await say("N_A4_TRUCK")
	if walt.present:
		line("D_WALT_WALK")


func _b_a4_drive(_cold: bool) -> void:
	obj("lane")
	walt.limp = true
	_family_follow()
	await until(func() -> bool: return ppos().z > 32.0)
	line("N_A4_LANE")
	await until(func() -> bool: return ppos().z > 118.0)
	await _pass(1)
	await until(func() -> bool: return ppos().z > 236.0)
	await _pass(2)
	await until(func() -> bool: return ppos().z > Farm.GATE_Z - 9.0)


func _together() -> bool:
	return walt.present and not bool(Game.get_flag("abandoned_family", false)) and not bool(Game.get_flag("lane_lost", false))


## It keeps pace out in the field. Static rises. Light off, stand still, and it goes on by.
func _pass(n: int) -> void:
	var family := _together()
	dir.hold(true)
	_pace_side = -1.0 if n == 1 else 1.0
	_pace_off = 34.0
	moth.place(ppos() + Vector3(_pace_side * _pace_off, 0, 6.0), 0.0, 0.0)
	moth.face_player = true
	_pass_active = true
	await hold_for(1.5)
	if family:
		line("D_WALT_FREEZE", false)
		_family_stop()
	# it drifts in to listen: this is the window to get the light off and stop
	var t := 4.5
	while t > 0.0:
		var d: float = await tick
		t -= d
		_pace_off = move_toward(_pace_off, 17.0, d * 4.0)
	if n == 2 and family and careless(Game.flags):
		await _lane_loss()
		return
	var bad := 0.0
	t = 7.0
	while t > 0.0:
		var d2: float = await tick
		t -= d2
		var v := Vector2(player.velocity.x, player.velocity.z).length()
		if player.flashlight.switched_on or v > 1.3:
			bad += d2
	if bad > 1.5:
		# it heard, or it saw the light
		_pass_active = false
		moth.face_player = false
		moth.hunt(ppos(), 22.0)
		await until(func() -> bool: return moth.state == Mothman.S.ABSENT)
	else:
		t = 4.0
		while t > 0.0:
			var d3: float = await tick
			t -= d3
			_pace_off = move_toward(_pace_off, 60.0, d3 * 11.0)
		_pass_active = false
		moth.vanish()
		if n == 1:
			line("N_A4_EYES")
	if _together():
		if n == 2:
			line("D_WALT_GO")
		_family_follow()


## The careless night: at the second pole it stops keeping pace. Nothing is shown.
func _lane_loss() -> void:
	var fate := decide_ending(Game.flags)
	Sfx.play_at("screech_near", moth.global_position + Vector3(0, 2, 0), 4.0, 140.0)
	Hud.glitch(0.8 * Settings.flash_scale())
	line("D_WALT_RUN")
	await hold_for(2.2)
	Hud.set_black(true)
	player.control_locked = true
	Sfx.play("sting_low_boom", -6.0)
	_pass_active = false
	moth.vanish()
	Game.set_flag("lane_lost", true)
	await wait(1.5)
	await say("N_A4_LEARNED", 0.8)
	_cast_leave(["walt", "ruth", "duke"])
	player.teleport(pt("drive_360") + Vector3(0, 0.05, 0), 180.0)
	if fate == "worst":
		june.leave()
	else:
		june.place(pt("drive_360") + Vector3(1.0, 0, -1.2), 0.0)
		june.follow(player, 1.6, 2.8)
	Hud.fade_in(2.5)
	player.control_locked = false


func _b_a4_gate(_cold: bool) -> void:
	obj("gate")
	var keys := Game.has_item("walt_keys")
	if walt.present and not bool(Game.get_flag("lane_lost", false)) and walt.global_position.distance_to(ppos()) > FAR_DIST:
		_abandon()
	if not keys:
		if _together():
			await until(func() -> bool: return walt.global_position.distance_to(ppos()) < 9.0, 25.0)
			_family_stop()
			walt.watch(player)
			ruth.watch(player)
			await say("D_WALT_CLIMB")
			await say("D_RUTH_CLIMB")
			june.follow(player, 1.6, 2.8)
			Game.set_flag("stayed_at_gate", true)
		_enable("climb_gate", true)
	await until(func() -> bool: return ppos().z > Farm.GATE_Z + 1.2)


func _climb() -> void:
	player.control_locked = true
	var gp: Vector3 = _use("climb_gate").global_position
	Sfx.play_at("chain_rattle", gp, -2.0, 30.0)
	Hud.fade_out(0.5)
	await wait(0.7)
	player.teleport(pt("gate_out") + Vector3(0, 0.05, 0), 180.0)
	if june.present and not bool(Game.get_flag("abandoned_family", false)):
		june.place(pt("gate_out") + Vector3(1.1, 0, -0.4), 0.0)
		june.follow(player, 1.6, 2.8)
	Hud.fade_in(0.8)
	player.control_locked = false


func _b_a4_reveal(_cold: bool) -> void:
	obj("road")
	await until(func() -> bool: return ppos().z > Terrain.ROAD_Z - 4.5)
	Hud.set_objective("")
	Hud.set_signal(2)
	Hud.set_clock("6:48 AM")
	_msg("P_DANA_2")
	var t := 0.0
	var from := _dawn
	while t < 1.0:
		t += (await tick) / (0.3 if Game.fast else 7.0)
		_set_dawn(lerpf(from, 1.0, minf(t, 1.0)))
	# the only clear look anyone gets: far up the lane, on the last pole, for a few seconds
	dir.hold(true)
	var pole: Vector3 = graph.perches[_reveal_pole()]
	moth.place(pole, 0.0, 1.0)
	moth.face_player = true
	await until(func() -> bool: return looking_at(pole, 0.9), 9.0)
	player.control_locked = true
	player.look_locked = true
	player.look_at_point(pole + Vector3(0, 1.0, 0), 1.8)
	player.zoom_to(REVEAL_ZOOM, 3.2)
	Sfx.play("sting_reveal_swell", -4.0)
	Game.set_flag("revealed", true)
	# brief: six seconds with its wings out, two folded, and it goes while he is still talking
	var alone := not june.present
	line("N_A4_REVEAL_ALONE" if alone else "N_A4_REVEAL")
	await wait(6.0)
	moth.body.set_open(0.0)
	await wait(2.0)
	moth.face_player = false
	moth.scripted_fly(pole + Vector3(-70.0, 45.0, -140.0), 17.0)
	player.zoom_to(1.0, 3.0)
	await wait(4.6)
	player.look_locked = false
	player.control_locked = false
	line("N_A4_GONE")
	await wait(3.5)
	moth.vanish()


## The pole nearest 120 m back up the lane from the road.
func _reveal_pole() -> String:
	var best := ""
	var best_d := INF
	for n in graph.perches.keys():
		if not String(n).begins_with("pole_"):
			continue
		var d := absf((graph.perches[n] as Vector3).z - (Terrain.ROAD_Z - 122.0))
		if d < best_d:
			best_d = d
			best = n
	return best


func _b_ending(_cold: bool) -> void:
	ending = decide_ending(Game.flags)
	Game.set_flag("ending", ending)
	player.control_locked = true
	dir.hold(true)
	Hud.set_objective("")
	Hud.fade_out(3.5)
	await wait(4.2)
	for id in ending_lines(ending, Game.flags):
		await say(id, 1.0)
	await card("CARD_END_" + ending.to_upper(), 6.0)
	Game.mark_ending(ending)
	Sfx.play("end_tone", -8.0)
	Hud.card("HARLAN ROAD", 4.0, 46)
	await wait(6.5)
	Hud.clear_card()
	for id in ["CARD_CREDITS_1", "CARD_CREDITS_2", "CARD_CREDITS_3"]:
		await card(id, 3.6, 20)
	done = true
	finished.emit(ending)
	if not Game.is_tool():
		Game.clear_save()
		Game.reset_run()
		Game.goto_scene(Game.SCENE_TITLE)


static func ending_lines(which: String, f: Dictionary) -> Array:
	match which:
		"best":
			return ["E_BEST_01", "E_BEST_02", "E_BEST_03", "E_BEST_04"]
		"worst":
			var ran := bool(f.get("abandoned_family", false))
			return ["E_WORST_01", "E_WORST_02_RAN" if ran else "E_WORST_02_GUN", "E_WORST_03", "E_WORST_04"]
	var no_keys := not bool(f.get("has_walt_keys", false)) and not bool(f.get("lane_lost", false))
	return ["E_PART_01", "E_PART_02", "E_PART_03_KEYS" if no_keys else "E_PART_03_LOUD", "E_PART_04"]
