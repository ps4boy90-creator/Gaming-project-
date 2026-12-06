class_name Player
extends CharacterBody3D
## First-person controller: walk / sprint / crouch, head bob and breathing sway, interaction,
## flashlight, radio, shotgun, hiding with peek + hold-breath. Keyboard/mouse and gamepad.

signal hid(spot: HideSpot)
signal unhid(spot: HideSpot)
signal fired
signal footstep(surface: String)
signal interacted(target: Node)

const WALK_SPEED := 3.0
const SPRINT_SPEED := 5.6
const CROUCH_SPEED := 1.5
const EYE_STAND := 1.6
const EYE_CROUCH := 0.95
const HEIGHT_STAND := 1.75
const HEIGHT_CROUCH := 1.1
const RADIUS := 0.3
const STAMINA_SECONDS := 6.0
const STAMINA_REGEN_SECONDS := 5.0
const STAMINA_REGEN_DELAY := 2.5
const REACH := 2.3
const BREATH_MAX := 10.0
const BATTERY_SECONDS := 300.0
const GRAVITY := 14.0

var head: Node3D
var cam: Camera3D
var flashlight: ElectricLight
var gun: Node3D
var _shape: CapsuleShape3D
var _col: CollisionShape3D

var yaw := 0.0
var pitch := 0.0
var crouching := false
var sprinting := false
var stamina := 1.0
var exhausted := false
var _regen_wait := 0.0
var control_locked := false
## Camcorder zoom: 1 = the field of view from Settings, 3 = three times closer.
var zoom := 1.0:
	set(v):
		zoom = maxf(v, 1.0)
		if cam != null:
			cam.fov = _fov()
var _zoom_tween: Tween
var look_locked := false
var seated := false
var _seat_yaw := 0.0
var hidden_in: HideSpot = null
var _peek := 0.0
var holding_breath := false
var breath_left := BREATH_MAX
var _breath_cool := 0.0
var _breath_noise_t := 0.0
var battery := 1.0
var radio_on := false
var shotgun_out := false
var _fire_cool := 0.0
var _bob_dist := 0.0
var _bob_phase := 0.0
var _eye := EYE_STAND
var _kick := 0.0
var _target: Node = null
var _last_safe := Vector3.ZERO
var _safe_t := 0.0
var _flicker_t := 0.0
var _sway_t := 0.0
var _look_tween: Tween
var speed_scale := 1.0
var noise_scale := 1.0
var surface := "wood"

var _breath_calm: AudioStreamPlayer
var _breath_hard: AudioStreamPlayer
var _heart: AudioStreamPlayer
var _static: AudioStreamPlayer
var _whine: AudioStreamPlayer


func _ready() -> void:
	name = "Player"
	collision_layer = 2
	collision_mask = 1 | 32
	floor_max_angle = deg_to_rad(47.0)
	floor_snap_length = 0.35
	safe_margin = 0.02
	_col = CollisionShape3D.new()
	_shape = CapsuleShape3D.new()
	_shape.radius = RADIUS
	_shape.height = HEIGHT_STAND
	_col.shape = _shape
	_col.position.y = HEIGHT_STAND * 0.5
	add_child(_col)
	head = Node3D.new()
	head.name = "Head"
	head.position.y = EYE_STAND
	add_child(head)
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.near = 0.05
	cam.far = 700.0
	cam.fov = _fov()
	cam.current = true
	head.add_child(cam)
	# flashlight
	flashlight = ElectricLight.make(cam, Vector3(0.18, -0.16, -0.1), Color(0.96, 0.93, 0.82), 10.0, 28.0,
		"flashlight", "handheld", true, true)
	flashlight.needs_mains = false
	flashlight.switched_on = false
	flashlight.attract = 1.3
	var sp := flashlight.light as SpotLight3D
	sp.rotation = Vector3.ZERO
	sp.spot_angle = 27.0
	sp.spot_angle_attenuation = 0.5
	sp.spot_attenuation = 0.8
	sp.light_projector = _flashlight_cookie()
	sp.light_volumetric_fog_energy = 2.5
	sp.shadow_bias = 0.04
	var spill := SpotLight3D.new()
	spill.spot_range = 9.0
	spill.spot_angle = 55.0
	spill.light_energy = 0.7
	spill.light_color = Color(0.9, 0.9, 0.85)
	spill.shadow_enabled = false
	flashlight.add_child(spill)
	flashlight.add_extra(spill)
	flashlight._refresh(1.0)
	_build_gun()
	_breath_calm = Sfx.loop("breath_calm_loop", -60.0, "SFX", self)
	_breath_hard = Sfx.loop("breath_hard_loop", -60.0, "SFX", self)
	_heart = Sfx.loop("amb_heartbeat_loop", -60.0, "SFX", self)
	_static = Sfx.loop("amb_radio_static_loop", -60.0, "Radio", self)
	_whine = Sfx.loop("amb_radio_whine_loop", -60.0, "Radio", self)
	Settings.changed.connect(_on_settings_changed)
	Game.player = self
	_last_safe = global_position


func _on_settings_changed() -> void:
	cam.fov = _fov()


## The player's own field of view, narrowed by the camcorder zoom.
func _fov() -> float:
	var half := deg_to_rad(float(Settings.get_v("fov"))) * 0.5
	return rad_to_deg(2.0 * atan(tan(half) / zoom))


## Ease the zoom to `target` (1 = none). The tween belongs to the player, so a checkpoint
## reload takes it with it.
func zoom_to(target: float, secs: float) -> void:
	if _zoom_tween != null:
		_zoom_tween.kill()
	_zoom_tween = create_tween()
	_zoom_tween.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_zoom_tween.tween_property(self, "zoom", target, secs)


func _exit_tree() -> void:
	if Game.player == self:
		Game.player = null


## Procedural beam pattern: hot centre, soft body, faint outer ring like a cheap reflector.
func _flashlight_cookie() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.42, 0.62, 0.70, 0.80, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1), Color(0.86, 0.86, 0.86), Color(0.5, 0.5, 0.5),
		Color(0.26, 0.26, 0.26), Color(0.34, 0.34, 0.34), Color(0.08, 0.08, 0.08), Color(0, 0, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 256
	t.height = 256
	return t


func _build_gun() -> void:
	gun = Node3D.new()
	gun.name = "Shotgun"
	gun.position = Vector3(0.24, -0.26, -0.45)
	gun.rotation_degrees = Vector3(2, 4, 0)
	gun.visible = false
	cam.add_child(gun)
	var steel := Build.flat(Color(0.07, 0.07, 0.08), 0.45, 0.7)
	var wood := Build.flat(Color(0.25, 0.14, 0.07), 0.6)
	for x in [-0.014, 0.014]:
		var b := MeshInstance3D.new()
		b.mesh = Build.cyl_mesh(0.012, 0.66, 8)
		b.material_override = steel
		b.rotation_degrees.x = 90.0
		b.position = Vector3(x, 0.02, -0.3)
		gun.add_child(b)
	Build.loose_box(gun, Vector3(0, 0.0, 0.05), Vector3(0.045, 0.06, 0.22), steel)
	Build.loose_box(gun, Vector3(0, -0.02, -0.2), Vector3(0.04, 0.035, 0.24), wood)
	Build.loose_box(gun, Vector3(0, -0.05, 0.28), Vector3(0.04, 0.11, 0.3), wood, Vector3(-12, 0, 0))
	for c in gun.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ---------------------------------------------------------------- public API

func eye_position() -> Vector3:
	return cam.global_position


func is_hidden() -> bool:
	return hidden_in != null


func is_moving() -> bool:
	return Vector2(velocity.x, velocity.z).length() > 0.4


func teleport(pos: Vector3, yaw_deg := INF) -> void:
	if hidden_in != null:
		exit_hide(true)
	global_position = pos
	velocity = Vector3.ZERO
	if yaw_deg != INF:
		yaw = deg_to_rad(yaw_deg)
		pitch = 0.0
	_apply_look()
	_last_safe = pos
	reset_physics_interpolation()


func set_seated(on: bool, yaw_deg := 0.0) -> void:
	seated = on
	if on:
		_seat_yaw = deg_to_rad(yaw_deg)
		yaw = _seat_yaw
		pitch = 0.0
		velocity = Vector3.ZERO
		_eye = 1.18
	_apply_look()


## Smoothly turn to look at a world point. Awaitable.
func look_at_point(target: Vector3, dur := 0.8) -> void:
	var d := target - cam.global_position
	var ty := atan2(-d.x, -d.z)
	var tp := atan2(d.y, Vector2(d.x, d.z).length())
	if _look_tween != null:
		_look_tween.kill()
	if Game.fast or dur <= 0.0:
		yaw = ty
		pitch = tp
		_apply_look()
		return
	var y0 := yaw
	var dy := wrapf(ty - y0, -PI, PI)
	var p0 := pitch
	_look_tween = create_tween()
	_look_tween.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_look_tween.tween_method(func(t: float) -> void:
		yaw = y0 + dy * t
		pitch = lerpf(p0, tp, t)
		_apply_look(), 0.0, 1.0, dur)
	await _look_tween.finished


func set_flashlight(on: bool, silent := false) -> void:
	if on and (not Game.has_item("flashlight") or battery <= 0.0):
		on = false
	if flashlight.switched_on == on:
		return
	flashlight.set_on(on)
	if not silent:
		Sfx.play("flashlight_click", -10.0)


func set_shotgun(out: bool) -> void:
	shotgun_out = out and Game.has_item("shotgun")
	gun.visible = shotgun_out


func set_radio(on: bool, silent := false) -> void:
	on = on and Game.has_item("radio")
	if radio_on == on:
		return
	radio_on = on
	if not silent:
		Sfx.play("radio_squelch" if on else "radio_click", -10.0)


# ---------------------------------------------------------------- input

func _can_act() -> bool:
	return not control_locked and not Hud.in_menu()


func _unhandled_input(event: InputEvent) -> void:
	if Hud.in_menu():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not look_locked:
		var m := event as InputEventMouseMotion
		var sens := float(Settings.get_v("mouse_sens")) * 0.008
		_look(-m.relative.x * sens, -m.relative.y * sens * (-1.0 if bool(Settings.get_v("invert_y")) else 1.0))
	if not _can_act():
		return
	if event.is_action_pressed("interact"):
		do_interact()
	elif event.is_action_pressed("flashlight"):
		if Game.has_item("flashlight"):
			if battery <= 0.0 and Game.take_item("battery"):
				battery = 1.0
				Sfx.play("pickup_generic", -8.0)
			set_flashlight(not flashlight.switched_on)
	elif event.is_action_pressed("radio"):
		set_radio(not radio_on)
	elif event.is_action_pressed("phone"):
		Hud.toggle_phone()
	elif event.is_action_pressed("shotgun"):
		if hidden_in == null:
			set_shotgun(not shotgun_out)
	elif event.is_action_pressed("fire"):
		fire()


func _look(dyaw: float, dpitch: float) -> void:
	yaw += dyaw
	pitch = clampf(pitch + dpitch, deg_to_rad(-80.0), deg_to_rad(80.0))
	if hidden_in != null:
		var base := hidden_in.cam_yaw_global()
		var r := deg_to_rad(hidden_in.yaw_range_deg)
		yaw = base + clampf(wrapf(yaw - base, -PI, PI), -r, r)
		var pr := deg_to_rad(hidden_in.pitch_range_deg)
		pitch = clampf(pitch, -pr, pr)
	elif seated:
		yaw = _seat_yaw + clampf(wrapf(yaw - _seat_yaw, -PI, PI), deg_to_rad(-95.0), deg_to_rad(95.0))
		pitch = clampf(pitch, deg_to_rad(-45.0), deg_to_rad(40.0))
	_apply_look()


func _apply_look() -> void:
	if hidden_in == null:
		rotation.y = yaw
		head.rotation.x = pitch
	else:
		head.global_rotation = Vector3(pitch, yaw, 0.0)


func do_interact() -> void:
	if hidden_in != null:
		exit_hide()
		return
	if _target != null and is_instance_valid(_target):
		_target.call("interact", self)
		interacted.emit(_target)


func fire() -> void:
	if not shotgun_out or _fire_cool > 0.0 or hidden_in != null:
		return
	_fire_cool = 1.3
	if not Game.take_item("shells"):
		Sfx.play("shotgun_dry_click", -6.0)
		NoiseSys.emit(global_position, 3.0, "click")
		return
	Sfx.play("shotgun_blast", 0.0)
	NoiseSys.emit_kind(global_position, "gunshot")
	Game.set_flag("fired_shotgun", true)
	Game.add_flag("shots_fired")
	_kick = 0.11 * Settings.shake_scale()
	Hud.glitch(0.7)
	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.8, 0.5)
	fl.light_energy = 9.0 * Settings.flash_scale()
	fl.omni_range = 14.0
	fl.position = Vector3(0.2, -0.1, -1.0)
	cam.add_child(fl)
	get_tree().create_timer(0.07).timeout.connect(fl.queue_free)
	get_tree().create_timer(0.55).timeout.connect(func() -> void: Sfx.play("shotgun_pump", -6.0))
	# The shot can hit it. It does nothing.
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * 60.0, 1 | 8)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and Game.mothman != null and (hit["collider"] as Node).is_in_group("mothman"):
		Game.mothman.call("on_shot")
	fired.emit()


# ---------------------------------------------------------------- hiding

func enter_hide(spot: HideSpot) -> void:
	if hidden_in != null or control_locked:
		return
	hidden_in = spot
	spot.occupied = true
	velocity = Vector3.ZERO
	_col.disabled = true
	global_position = spot.global_position     # the body is in the hiding place, not beside it
	set_shotgun(false)
	_peek = 0.0
	yaw = spot.cam_yaw_global()
	pitch = 0.0
	head.top_level = true
	head.global_position = spot.cam_global()
	_apply_look()
	Sfx.play("cloth_rustle", -12.0)
	NoiseSys.emit(global_position, 2.5, "hide")
	if spot.door != null:
		spot.door.set_open(false, Vector3.ZERO, true)
	spot.entered.emit(self)
	hid.emit(spot)


func exit_hide(silent := false) -> void:
	if hidden_in == null:
		return
	var spot := hidden_in
	hidden_in = null
	spot.occupied = false
	head.top_level = false
	head.position = Vector3(0, _eye, 0)
	head.rotation = Vector3.ZERO
	global_position = spot.exit_global()
	rotation.y = yaw
	_col.disabled = false
	holding_breath = false
	_apply_look()
	if not silent:
		Sfx.play("cloth_rustle", -12.0)
		NoiseSys.emit(global_position, 3.0, "hide")
	if spot.door != null:
		spot.door.set_open(true, global_position, true, silent)
	spot.left.emit(self)
	unhid.emit(spot)


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_fire_cool = maxf(0.0, _fire_cool - delta)
	# gamepad look
	if not Hud.in_menu() and not look_locked:
		var lx := Input.get_action_strength("look_right") - Input.get_action_strength("look_left")
		var ly := Input.get_action_strength("look_down") - Input.get_action_strength("look_up")
		if absf(lx) > 0.01 or absf(ly) > 0.01:
			_look(-lx * 2.4 * delta, -ly * 1.7 * delta * (-1.0 if bool(Settings.get_v("invert_y")) else 1.0))
	Hud.show_watch(_can_act() and Input.is_action_pressed("watch"))
	_update_flashlight(delta)
	_update_breath(delta)
	_update_radio(delta)
	_update_camera(delta)
	_update_target()


func _update_flashlight(delta: float) -> void:
	if not flashlight.switched_on:
		return
	battery = maxf(0.0, battery - delta / BATTERY_SECONDS)
	if battery <= 0.0:
		if Game.take_item("battery"):
			battery = 1.0
		else:
			set_flashlight(false)
			return
	var base := 10.0 * (0.35 + 0.65 * smoothstep(0.0, 0.18, battery))
	# it interferes with anything electric when it is close, and right on top of you the
	# beam all but dies: it is never properly lit
	var prox := 0.0
	if Game.mothman != null and Game.mothman.has_method("proximity"):
		prox = float(Game.mothman.call("proximity", global_position, 25.0))
		base *= lerpf(1.0, 0.2, smoothstep(0.0, 0.7, float(Game.mothman.call("proximity", global_position, 9.0))))
	flashlight.base_energy = base
	_flicker_t -= delta
	if _flicker_t <= 0.0:
		if prox > 0.05 or battery < 0.08:
			flashlight.flicker(randf_range(0.15, 0.5), 0.5 + 0.45 * prox)
			_flicker_t = lerpf(3.5, 0.5, prox) * randf_range(0.6, 1.4)
		else:
			flashlight._refresh(1.0)
			_flicker_t = 0.5


func _update_breath(delta: float) -> void:
	_breath_cool = maxf(0.0, _breath_cool - delta)
	var want := _can_act() and Input.is_action_pressed("hold_breath") and _breath_cool <= 0.0 and breath_left > 0.0
	if want and not holding_breath:
		holding_breath = true
	elif not want and holding_breath:
		holding_breath = false
		if breath_left < BREATH_MAX - 2.0:
			Sfx.play("breath_held_release", -14.0)
			NoiseSys.emit(global_position, 1.5, "breath")
		if breath_left <= 0.0:
			_breath_cool = 4.0
			Sfx.play("breath_held_release", -4.0)
			NoiseSys.emit_kind(global_position, "gasp")
	if holding_breath:
		breath_left = maxf(0.0, breath_left - delta)
	else:
		breath_left = minf(BREATH_MAX, breath_left + delta * 1.5)
	# audible breathing
	var winded := clampf(1.0 - stamina, 0.0, 1.0)
	var scared := Hud.tension
	var calm_db := -60.0
	var hard_db := -60.0
	if not holding_breath:
		hard_db = lerpf(-50.0, -9.0, winded) if winded > 0.25 else -60.0
		if hidden_in != null or scared > 0.5:
			calm_db = lerpf(-30.0, -17.0, scared)
	_breath_calm.volume_db = lerpf(_breath_calm.volume_db, calm_db, delta * 4.0)
	_breath_hard.volume_db = lerpf(_breath_hard.volume_db, hard_db, delta * 4.0)
	var heart_db := lerpf(-60.0, -12.0, clampf((BREATH_MAX - breath_left) / BREATH_MAX, 0.0, 1.0)) if holding_breath else lerpf(-60.0, -20.0, maxf(0.0, scared - 0.6) * 2.5)
	_heart.volume_db = lerpf(_heart.volume_db, heart_db, delta * 3.0)
	# breathing is a noise source while hiding
	_breath_noise_t -= delta
	if _breath_noise_t <= 0.0:
		_breath_noise_t = 1.2
		if hidden_in != null and not holding_breath:
			NoiseSys.emit(hidden_in.global_position, NoiseSys.R["breath"] * (2.2 if winded > 0.5 else 1.0), "breath")
		elif winded > 0.6 and not holding_breath:
			NoiseSys.emit(global_position, 5.0, "breath")


func _update_radio(delta: float) -> void:
	var prox := 0.0
	if Game.mothman != null and Game.mothman.has_method("proximity"):
		prox = float(Game.mothman.call("proximity", global_position, 40.0))
	var sdb := -60.0
	var wdb := -60.0
	if radio_on:
		sdb = lerpf(-34.0, -6.0, pow(prox, 0.7))
		wdb = lerpf(-60.0, -10.0, smoothstep(0.55, 1.0, prox))
	_static.volume_db = lerpf(_static.volume_db, sdb, delta * 5.0)
	_whine.volume_db = lerpf(_whine.volume_db, wdb, delta * 5.0)


func _update_camera(delta: float) -> void:
	_sway_t += delta
	var shake := Settings.shake_scale()
	var target_eye := EYE_CROUCH if crouching else EYE_STAND
	if seated:
		target_eye = 1.18
	_eye = lerpf(_eye, target_eye, delta * 9.0)
	_kick = lerpf(_kick, 0.0, delta * 7.0)
	var bob := Vector3.ZERO
	var speed := Vector2(velocity.x, velocity.z).length()
	if hidden_in == null and is_on_floor() and speed > 0.3:
		var amp := (0.055 if sprinting else 0.032) * shake
		bob.y = sin(_bob_phase * TAU) * amp
		bob.x = cos(_bob_phase * PI) * amp * 0.6
	# breathing sway
	var winded := clampf(1.0 - stamina, 0.0, 1.0)
	var rate := lerpf(1.3, 3.6, winded)
	var sway := sin(_sway_t * rate) * lerpf(0.004, 0.016, winded) * shake
	if hidden_in != null:
		var want := 0.0
		if _can_act():
			want = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
		_peek = lerpf(_peek, want, delta * 6.0)
		var right := Vector3(cos(hidden_in.cam_yaw_global()), 0, -sin(hidden_in.cam_yaw_global()))
		head.global_position = hidden_in.cam_global() + right * (_peek * hidden_in.peek_dist) + Vector3(0, sway, 0)
		cam.rotation = Vector3(_kick, 0, -_peek * 0.12)
	else:
		head.position = Vector3(0, _eye, 0)
		cam.position = bob + Vector3(0, sway, 0)
		cam.rotation = Vector3(_kick + sway * 0.6, 0, bob.x * 0.25)


func _update_target() -> void:
	var prev := _target
	_target = null
	if hidden_in != null:
		Hud.set_prompt("%s  Leave    %s / %s  Peek    %s  Hold breath" % [Settings.binding_text("interact"),
			Settings.binding_text("move_left"), Settings.binding_text("move_right"), Settings.binding_text("hold_breath")])
		return
	if control_locked or Hud.in_menu():
		Hud.set_prompt("")
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * REACH, 1 | 4 | 32)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var n: Node = hit["collider"]
		for i in 4:
			if n == null:
				break
			if n.has_method("get_prompt") and n.has_method("interact"):
				var p := String(n.call("get_prompt"))
				if p != "":
					_target = n
					Hud.set_prompt("%s  %s" % [Settings.binding_text("interact"), p])
				break
			n = n.get_parent()
	if _target == null and (prev != null or Hud.prompt_label.visible):
		Hud.set_prompt("")


func _physics_process(delta: float) -> void:
	if hidden_in != null:
		velocity = Vector3.ZERO
		# getting your breath back is the point of hiding
		sprinting = false
		_regen_wait = maxf(0.0, _regen_wait - delta)
		if _regen_wait <= 0.0:
			stamina = minf(1.0, stamina + delta / STAMINA_REGEN_SECONDS)
		if exhausted and stamina > 0.35:
			exhausted = false
		return
	var input := Vector2.ZERO
	if _can_act() and not seated:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# crouch
	var want_crouch := _can_act() and Input.is_action_pressed("crouch") and not seated
	if want_crouch != crouching:
		if want_crouch or _can_stand():
			crouching = want_crouch
			_shape.height = HEIGHT_CROUCH if crouching else HEIGHT_STAND
			_col.position.y = _shape.height * 0.5
	# sprint + stamina
	var moving_fwd := input.y < -0.3
	sprinting = _can_act() and Input.is_action_pressed("sprint") and moving_fwd and not crouching and not exhausted and stamina > 0.0
	if sprinting:
		stamina = maxf(0.0, stamina - delta / STAMINA_SECONDS)
		_regen_wait = STAMINA_REGEN_DELAY
		if stamina <= 0.0:
			exhausted = true
	else:
		_regen_wait = maxf(0.0, _regen_wait - delta)
		if _regen_wait <= 0.0:
			stamina = minf(1.0, stamina + delta / STAMINA_REGEN_SECONDS)
		if exhausted and stamina > 0.35:
			exhausted = false
	var speed := (SPRINT_SPEED if sprinting else (CROUCH_SPEED if crouching else WALK_SPEED)) * speed_scale
	var dir := (global_basis * Vector3(input.x, 0, input.y))
	dir.y = 0.0
	if dir.length() > 1.0:
		dir = dir.normalized()
	var accel := 11.0 if is_on_floor() else 2.5
	velocity.x = lerpf(velocity.x, dir.x * speed, clampf(accel * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, dir.z * speed, clampf(accel * delta, 0.0, 1.0))
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = maxf(velocity.y, -0.5)
	if seated:
		velocity = Vector3.ZERO
	var before := global_position
	move_and_slide()
	# nudge loose props
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var rb := c.get_collider() as RigidBody3D
		if rb != null:
			rb.apply_central_impulse(-c.get_normal() * 0.6 * rb.mass + Vector3(0, 0.05, 0))
	# footsteps
	var travelled := Vector2(global_position.x - before.x, global_position.z - before.z).length()
	if is_on_floor() and travelled > 0.0005:
		var stride := 1.15 if sprinting else (0.55 if crouching else 0.78)
		_bob_dist += travelled
		_bob_phase = fmod(_bob_phase + travelled / stride, 1.0)
		if _bob_dist >= stride:
			_bob_dist = 0.0
			_step()
	# safety net
	_safe_t -= delta
	if is_on_floor() and _safe_t <= 0.0:
		_safe_t = 1.0
		_last_safe = global_position
	if global_position.y < -30.0:
		global_position = _last_safe + Vector3(0, 0.3, 0)
		velocity = Vector3.ZERO


func _can_stand() -> bool:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, HEIGHT_CROUCH - 0.1, 0)
	var q := PhysicsRayQueryParameters3D.create(from, global_position + Vector3(0, HEIGHT_STAND + 0.05, 0), 1)
	q.exclude = [get_rid()]
	return space.intersect_ray(q).is_empty()


func _step() -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.3, 0), global_position - Vector3(0, 0.6, 0), 1)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	surface = "dirt"
	if not hit.is_empty():
		var col: Object = hit["collider"]
		if col.has_meta("surface"):
			surface = String(col.get_meta("surface"))
		if surface == "terrain" and Game.world != null and Game.world.has_method("surface_at"):
			surface = String(Game.world.call("surface_at", global_position))
	var vol := -9.0 if sprinting else (-24.0 if crouching else -15.0)
	Sfx.play_at("step_" + surface, global_position + Vector3(0, 0.05, 0), vol, 14.0, 0.08)
	var kind := "step_sprint" if sprinting else ("step_crouch" if crouching else "step_walk")
	var mul := 1.25 if surface in ["gravel", "wood"] else (0.8 if surface in ["grass", "dirt"] else 1.0)
	NoiseSys.emit(global_position, float(NoiseSys.R[kind]) * mul * noise_scale, kind)
	footstep.emit(surface)
