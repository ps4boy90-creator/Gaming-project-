class_name Director
extends Node
## Tension director. Decides *when* the Mothman comes and what it comes for; the Mothman
## decides everything else from what it can hear and see. Guarantees quiet gaps between
## encounters and steps aside completely while a scripted set piece runs.

signal failed(reason: String)
signal encounter_started(kind: String)
signal encounter_ended

enum Mode { OFF, AMBIENT, SIEGE }
const MODE_NAMES := ["OFF", "AMBIENT", "SIEGE"]
## Never less than this between the end of one encounter and the start of the next.
const QUIET_MIN := 45.0
const QUIET_MAX := 80.0

var mode: int = Mode.OFF
var held := false              # a set piece owns the Mothman
var tension := 0.0
var heat := 0.0                # 0..1 — how much light and noise the player has been making
var quiet_left := 20.0
var in_encounter := false
var encounters := 0
var last_kind := ""
var probes_since_entry := 0
var moth: Mothman
var rng := RandomNumberGenerator.new()
## Where the player is put back after being caught when no story is running.
var safe_point := Vector3.INF
var _noise_heat := 0.0
var _poll := 0.0
var _attract := Vector3.INF
var _busy_fail := false


func _ready() -> void:
	name = "Director"
	rng.seed = 661115
	Game.director = self
	NoiseSys.emitted.connect(_on_noise)


func _exit_tree() -> void:
	if Game.director == self:
		Game.director = null


func setup(m: Mothman) -> void:
	moth = m
	moth.caught.connect(_on_caught)


func mode_name() -> String:
	return MODE_NAMES[mode]


func set_mode(m: int, first_gap := -1.0) -> void:
	mode = m
	if m == Mode.OFF and moth != null and moth.state != Mothman.S.SCRIPTED:
		moth.vanish()
		in_encounter = false
	if first_gap >= 0.0:
		quiet_left = first_gap


## A set piece takes the Mothman (true) or hands it back (false). Handing it back always
## starts a full quiet gap.
func hold(on: bool) -> void:
	held = on
	if on:
		in_encounter = false
	else:
		if moth != null and moth.state == Mothman.S.SCRIPTED:
			moth.vanish()
		quiet_left = maxf(quiet_left, QUIET_MIN)


func gap() -> float:
	return lerpf(QUIET_MAX, QUIET_MIN, heat) + rng.randf_range(0.0, 8.0)


func _on_noise(_pos: Vector3, radius: float, _kind: String) -> void:
	if radius >= NoiseSys.LOUD_RADIUS:
		_noise_heat = minf(1.0, _noise_heat + 0.3)


## Electric light the player is responsible for, 0..1 (six lit lamps = 1).
func light_pressure() -> float:
	var total := 0.0
	for s in Power.lit_sources():
		total += float(s["strength"])
	return clampf(total / 6.0, 0.0, 1.0)


func _strongest_light() -> Dictionary:
	var best: Dictionary = {}
	for s in Power.lit_sources():
		if float(s["strength"]) <= 0.0:
			continue
		if best.is_empty() or float(s["strength"]) > float(best["strength"]):
			best = s
	return best


func _physics_process(delta: float) -> void:
	if moth == null:
		return
	# heat: lights and loud noise push it up quickly, darkness and quiet let it fall slowly
	_noise_heat = maxf(0.0, _noise_heat - delta * 0.012)
	var want := maxf(light_pressure(), _noise_heat) if mode == Mode.SIEGE else 0.0
	heat = move_toward(heat, want, delta * (0.06 if want > heat else 0.012))
	_update_tension(delta)
	if held or mode == Mode.OFF or _busy_fail:
		return
	if moth.state != Mothman.S.ABSENT:
		return
	if in_encounter:
		in_encounter = false
		quiet_left = gap()
		encounter_ended.emit()
	quiet_left -= delta
	# a gunshot voids the quiet: it comes, now
	var stim := moth.take_stimulus()
	if not stim.is_empty() and float(stim["strength"]) >= Mothman.FAR_EAR and mode == Mode.SIEGE:
		_attract = stim["pos"]
		quiet_left = minf(quiet_left, 2.0)
	if quiet_left > 0.0:
		return
	_start_encounter()


func _start_encounter() -> void:
	in_encounter = true
	encounters += 1
	if mode == Mode.AMBIENT:
		last_kind = "lurk"
		var where := _pick_lurk()
		if where == "":
			in_encounter = false
			quiet_left = 10.0
			return
		moth.lurk(where, rng.randf_range(14.0, 24.0), 22.0, _in_view(moth.graph.perches[where], 0.9))
	else:
		if _attract != Vector3.INF:
			last_kind = "noise"
			moth.investigate(_attract, true, 6.0)
			_attract = Vector3.INF
			probes_since_entry = 0
		else:
			var light := _strongest_light()
			if not light.is_empty():
				var enter := heat > 0.3 or probes_since_entry >= 1
				last_kind = "light_enter" if enter else "light"
				moth.investigate(light["pos"], enter, 6.0)
				probes_since_entry = 0 if enter else probes_since_entry + 1
			elif probes_since_entry < 2:
				# dark and quiet: it walks the outside of the house, past the windows
				last_kind = "stalk"
				var ring := ["o_se", "o_east", "o_ne", "o_north", "o_nw", "o_west", "o_sw", "front_yard"]
				var n: String = ring[rng.randi_range(0, ring.size() - 1)]
				moth.investigate(moth.graph.pos[n], false, 7.0)
				probes_since_entry += 1
			else:
				# sooner or later it comes inside regardless
				last_kind = "enter"
				moth.hunt(House.POINTS["hall"], 22.0)
				probes_since_entry = 0
	encounter_started.emit(last_kind)


func _in_view(point: Vector3, cos_limit: float) -> bool:
	var p := Game.player
	if p == null:
		return false
	var cam: Camera3D = p.get("cam")
	if cam == null:
		return false
	var to := (point - cam.global_position).normalized()
	return (-cam.global_basis.z).dot(to) > cos_limit


func _pick_lurk() -> String:
	var p := Game.player
	if p == null or moth.graph == null:
		return ""
	var best := ""
	var best_score := -INF
	for n in moth.graph.lurks:
		var q: Vector3 = moth.graph.perches[n]
		var d := q.distance_to(p.global_position)
		if d < 32.0 or d > 120.0:
			continue
		# prefer somewhere the player is roughly facing, at a middling distance
		var score := rng.randf_range(0.0, 0.6) - absf(d - 60.0) / 80.0
		if _in_view(q, 0.5):
			score += 0.8
		if score > best_score:
			best_score = score
			best = n
	return best


func _update_tension(delta: float) -> void:
	var target := 0.06 + 0.1 * heat
	var p := Game.player
	if moth.state != Mothman.S.ABSENT and p != null:
		match moth.state:
			Mothman.S.LURK:
				target = 0.35
			Mothman.S.INVESTIGATE:
				target = 0.5 + 0.3 * moth.proximity(p.global_position, 40.0)
			Mothman.S.HUNT:
				target = 0.8 + 0.2 * moth.proximity(p.global_position, 20.0)
			Mothman.S.RETREAT:
				target = 0.3
			Mothman.S.SCRIPTED:
				target = maxf(tension, 0.3)
	if held:
		return     # the set piece drives the HUD itself
	tension = move_toward(tension, target, delta * (1.6 if target > tension else 0.12))
	Hud.set_tension(tension)


func _on_caught(reason: String) -> void:
	if _busy_fail:
		return
	_busy_fail = true
	Game.add_flag("deaths")
	# a hard cut to black. Nothing is shown.
	Hud.set_black(true)
	Sfx.play("sting_low_boom", -5.0)
	var p := Game.player
	if p != null:
		p.set("control_locked", true)
	moth.vanish()
	in_encounter = false
	quiet_left = QUIET_MIN
	tension = 0.0
	Hud.set_tension(0.0)
	failed.emit(reason)
	if Game.story != null and Game.story.has_method("on_player_caught"):
		await Game.story.call("on_player_caught", reason)
	else:
		await Game.wait(2.2)
		if p != null and is_instance_valid(p):
			if safe_point != Vector3.INF:
				p.call("teleport", safe_point, 0.0)
			p.set("control_locked", false)
		Hud.fade_in(1.2)
	_busy_fail = false
