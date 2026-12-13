class_name Player
extends CharacterBody3D
## Inspector Edmund Vale, first person. No HUD: stamina is heard as breathing,
## held breath is felt as the edges of the picture closing in.
##
## Walk, sprint, crouch, lean, interact, hold breath, and the lantern.

signal focus_changed(interactable: Interactable)
signal stepped(surface: String, loudness: float)
signal gasped

const EYE_STAND := 1.68
const EYE_CROUCH := 0.98
const HEIGHT_STAND := 1.82
const HEIGHT_CROUCH := 1.10
const RADIUS := 0.30

const SPEED_WALK := 2.5
const SPEED_SPRINT := 4.7
const SPEED_CROUCH := 1.25
const ACCEL := 9.0

const SPRINT_SECONDS := 6.5
const STAMINA_REGEN := 0.085
const BREATH_SECONDS := 12.0
const LEAN_OFFSET := 0.42
const LEAN_ROLL := 0.17
const FOV := 70.0
const PITCH_LIMIT := 1.45

## Hidden. 1.0 is rested. Heard only as breathing.
var stamina := 1.0
## Hidden. 1.0 is a full chest.
var lungs := 1.0
var holding_breath := false
var crouching := false
var sprinting := false
var lean := 0.0
var pitch := 0.0
## Levels scale this: 0.6 while carrying Ruth, for example.
var speed_scale := 1.0
## False while hidden in a barrel or crate, or while the camera is locked.
var can_move := true
var can_look := true
## How loud Vale is right now, as a radius in metres, for the hearing model.
var noise_radius := 0.0
## Set by hiding spots: the longer a guard lingers, the louder the heartbeat.
var heart_strain := 0.0
## True while Vale is sat in a barrel, a crate or a cab: he can look and hold
## his breath, and cannot walk.
var seated := false
## A small rotation laid over the view: a cab on a rutted road.
var jolt := Vector3.ZERO

var head: Node3D
var camera: Camera3D
var lantern: Lantern
var focus: Interactable = null

var _lean_pivot: Node3D
var _shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _breath: AudioStreamPlayer
var _heart: AudioStreamPlayer
var _stride := 0.0
var _bob := 0.0
var _winded := false
var _gasp_lock := 0.0
var _regen_delay := 0.0
var _eye := EYE_STAND
var _step_index := 0
var _seat_eye := EYE_CROUCH
var _view_locked := false
var _view_tween: Tween


func _ready() -> void:
	collision_layer = Game.LAYER_PLAYER
	collision_mask = Game.LAYER_WORLD
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50.0)

	_capsule = CapsuleShape3D.new()
	_capsule.radius = RADIUS
	_capsule.height = HEIGHT_STAND
	_shape = CollisionShape3D.new()
	_shape.shape = _capsule
	_shape.position.y = HEIGHT_STAND * 0.5
	add_child(_shape)

	head = Node3D.new()
	head.position.y = EYE_STAND
	add_child(head)
	_lean_pivot = Node3D.new()
	head.add_child(_lean_pivot)
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.06
	camera.far = 60.0
	camera.current = true
	_lean_pivot.add_child(camera)

	lantern = Lantern.new()
	lantern.position = Vector3(0.34, -0.26, -0.60)
	camera.add_child(lantern)

	var listener := AudioListener3D.new()
	camera.add_child(listener)
	listener.make_current()

	_breath = AudioStreamPlayer.new()
	_breath.stream = Assets.sound("breath")
	_breath.volume_db = -80.0
	add_child(_breath)
	_breath.play()
	_heart = AudioStreamPlayer.new()
	_heart.stream = Assets.sound("heartbeat")
	_heart.volume_db = -80.0
	add_child(_heart)
	_heart.play()

	Game.player = self


func _exit_tree() -> void:
	if Game.player == self:
		Game.player = null


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative * float(Game.settings["mouse_sensitivity"]))


## Turn the view. `amount` is in radians: x is yaw, y is pitch.
func look(amount: Vector2) -> void:
	if not can_look or Game.input_locked:
		return
	rotate_y(-amount.x)
	var dy := -amount.y if not bool(Game.settings["invert_y"]) else amount.y
	pitch = clampf(pitch + dy, -PITCH_LIMIT, PITCH_LIMIT)


func _physics_process(delta: float) -> void:
	var active := can_move and not seated and not Game.input_locked
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if stick.length_squared() > 0.0:
		look(stick * delta * 2.4)

	# Crouch is a toggle, and standing up needs headroom.
	if active and Input.is_action_just_pressed("crouch"):
		if not crouching:
			crouching = true
		elif _headroom():
			crouching = false

	var input_dir := Vector2.ZERO
	if active:
		input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var moving := input_dir.length() > 0.1

	# Sprint drains a stamina the player never sees.
	var wants_sprint := active and Input.is_action_pressed("sprint") and moving and not crouching and input_dir.y < 0.1
	if _winded and stamina > 0.35:
		_winded = false
	sprinting = wants_sprint and not _winded and stamina > 0.0
	if sprinting:
		stamina = maxf(stamina - delta / SPRINT_SECONDS, 0.0)
		_regen_delay = 1.2
		if stamina <= 0.0:
			_winded = true
	else:
		_regen_delay = maxf(_regen_delay - delta, 0.0)
		if _regen_delay <= 0.0:
			stamina = minf(stamina + delta * STAMINA_REGEN * (1.6 if not moving else 1.0), 1.0)

	var speed := SPEED_WALK
	if crouching:
		speed = SPEED_CROUCH
	elif sprinting:
		speed = SPEED_SPRINT
	speed *= speed_scale
	if holding_breath:
		speed *= 0.6

	var wish := (global_transform.basis * Vector3(input_dir.x, 0.0, input_dir.y))
	wish.y = 0.0
	if wish.length() > 1.0:
		wish = wish.normalized()
	var target := wish * speed
	var k := clampf(delta * ACCEL, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, target.x, k)
	velocity.z = lerpf(velocity.z, target.z, k)
	if seated:
		velocity = Vector3.ZERO
	else:
		if not is_on_floor():
			velocity.y -= float(ProjectSettings.get_setting("physics/3d/default_gravity")) * delta
		else:
			velocity.y = -0.5
		move_and_slide()

	var flat_speed := Vector2(velocity.x, velocity.z).length()
	_update_steps(delta, flat_speed)
	_update_breath(delta, (active or seated) and not Game.input_locked and not _view_locked)
	_update_body(delta, flat_speed, active)
	_update_focus(active)

	if active and Input.is_action_just_pressed("interact") and focus != null:
		focus.interact(self)
	if (active or seated) and not Game.input_locked and not _view_locked and Input.is_action_just_pressed("lantern"):
		lantern.toggle()


func _update_steps(delta: float, flat_speed: float) -> void:
	if not is_on_floor() or flat_speed < 0.3:
		_stride = lerpf(_stride, 0.0, delta * 4.0) if flat_speed < 0.3 else _stride
		noise_radius = 0.0 if holding_breath else maxf(noise_radius - delta * 6.0, 0.6)
		return
	var stride_len := 0.74
	if crouching:
		stride_len = 0.52
	elif sprinting:
		stride_len = 1.05
	_stride += flat_speed * delta
	_bob += flat_speed * delta / stride_len * PI
	if _stride >= stride_len:
		_stride -= stride_len
		var surface := floor_surface()
		var loud := 1.0
		var radius := 6.0
		if crouching:
			loud = 0.35
			radius = 2.0
		elif sprinting:
			loud = 1.5
			radius = 13.0
		_step_index = (_step_index + 1 + randi() % 2) % 4
		Assets.play("step_%s_%d" % [surface, _step_index], linear_to_db(0.32 * loud), randf_range(0.9, 1.1))
		noise_radius = radius
		Game.make_noise(global_position, radius)
		stepped.emit(surface, loud)


## What Vale is standing on. Ground pieces carry a "surface" meta.
func floor_surface() -> String:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.4, global_position + Vector3.DOWN * 0.6, Game.LAYER_WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return "cobble"
	var c: Object = hit["collider"]
	return str(c.get_meta("surface", "cobble"))


func _update_breath(delta: float, active: bool) -> void:
	_gasp_lock = maxf(_gasp_lock - delta, 0.0)
	var wants := active and Input.is_action_pressed("hold_breath") and _gasp_lock <= 0.0
	if wants and lungs > 0.0:
		holding_breath = true
		lungs = maxf(lungs - delta / BREATH_SECONDS, 0.0)
		if lungs <= 0.0:
			_gasp()
	else:
		if holding_breath and lungs < 0.35:
			_gasp()
		holding_breath = false
		lungs = minf(lungs + delta / 4.0, 1.0)

	# Breathing gets heavy as stamina goes, and stops while the breath is held.
	var effort := clampf((1.0 - stamina - 0.25) / 0.6, 0.0, 1.0)
	var breath_vol := -80.0
	if not holding_breath and effort > 0.0:
		breath_vol = lerpf(-30.0, -9.0, effort)
	_breath.volume_db = lerpf(_breath.volume_db, breath_vol, clampf(delta * 6.0, 0.0, 1.0))
	_breath.pitch_scale = 1.0 + effort * 0.35

	# The heart is heard only when the chest is nearly empty. Hiding spots add to it.
	var strain := clampf((0.6 - lungs) / 0.6, 0.0, 1.0) if holding_breath else 0.0
	strain = maxf(strain, heart_strain)
	_heart.volume_db = lerpf(_heart.volume_db, lerpf(-80.0, -6.0, strain) if strain > 0.0 else -80.0, clampf(delta * 5.0, 0.0, 1.0))
	_heart.pitch_scale = 1.0 + strain * 0.6


func _gasp() -> void:
	holding_breath = false
	_gasp_lock = 2.0
	Assets.play("gasp", -6.0)
	Game.make_noise(global_position, 5.0)
	gasped.emit()


func _update_body(delta: float, flat_speed: float, active: bool) -> void:
	# Crouch: lower the eye and the capsule together.
	var target_eye := EYE_CROUCH if crouching else EYE_STAND
	if seated:
		target_eye = _seat_eye
	_eye = lerpf(_eye, target_eye, clampf(delta * 8.0, 0.0, 1.0))
	var h := HEIGHT_CROUCH if crouching else HEIGHT_STAND
	if absf(_capsule.height - h) > 0.01:
		_capsule.height = lerpf(_capsule.height, h, clampf(delta * 10.0, 0.0, 1.0))
		_shape.position.y = _capsule.height * 0.5

	# Lean: a held key, stopped short by a wall.
	var want_lean := 0.0
	if active:
		want_lean = Input.get_axis("lean_left", "lean_right")
	if want_lean != 0.0:
		want_lean *= _lean_room(signf(want_lean))
	lean = lerpf(lean, want_lean, clampf(delta * 7.0, 0.0, 1.0))

	var moving_k := clampf(flat_speed / SPEED_WALK, 0.0, 1.6)
	var bob_y := sin(_bob * 2.0) * 0.028 * moving_k
	var bob_x := cos(_bob) * 0.018 * moving_k
	head.position.y = _eye + bob_y
	_lean_pivot.position.x = lean * LEAN_OFFSET + bob_x
	_lean_pivot.position.y = -absf(lean) * 0.06
	_lean_pivot.rotation.z = -lean * LEAN_ROLL
	head.rotation.x = pitch
	if not _view_locked:
		camera.rotation = jolt
	# Crouched, the lantern comes down with him: light held low reads the ground.
	lantern.held_low = crouching and not seated

	lantern.set_sway(Vector3(-bob_x * 1.6, -absf(bob_y) * 1.4 + sin(_bob) * 0.006, 0.0))


func _headroom() -> bool:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * (HEIGHT_CROUCH - 0.1)
	var q := PhysicsRayQueryParameters3D.create(from, global_position + Vector3.UP * (HEIGHT_STAND + 0.05), Game.LAYER_WORLD)
	return space.intersect_ray(q).is_empty()


## 0..1: how far Vale can lean to one side before his shoulder meets a wall.
func _lean_room(side: float) -> float:
	var space := get_world_3d().direct_space_state
	var from := head.global_position
	var to := from + global_transform.basis.x * side * (LEAN_OFFSET + 0.25)
	var q := PhysicsRayQueryParameters3D.create(from, to, Game.LAYER_WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return 1.0
	var d := from.distance_to(hit["position"])
	return clampf((d - 0.25) / LEAN_OFFSET, 0.0, 1.0)


func _update_focus(active: bool) -> void:
	var found: Interactable = null
	if active:
		var space := get_world_3d().direct_space_state
		var from := camera.global_position
		var to := from - camera.global_transform.basis.z * 3.0
		var q := PhysicsRayQueryParameters3D.create(from, to, Game.LAYER_WORLD | Game.LAYER_INTERACT)
		q.collide_with_areas = true
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and hit["collider"] is Interactable:
			var it: Interactable = hit["collider"]
			if it.enabled and from.distance_to(hit["position"]) <= it.reach:
				found = it
	if found != focus:
		focus = found
		focus_changed.emit(focus)


## Put Vale at a marker, facing the way it faces (-Z).
func place(at: Transform3D) -> void:
	global_position = at.origin
	rotation = Vector3(0.0, at.basis.get_euler().y, 0.0)
	pitch = 0.0
	velocity = Vector3.ZERO


# ------------------------------------------------------- seats and close looks

## Sit Vale somewhere he cannot walk from: a barrel, a crate, a cab bench.
func seat(at: Vector3, yaw: float, eye_height: float) -> void:
	seated = true
	crouching = false
	_seat_eye = eye_height
	collision_mask = 0
	global_position = at
	rotation.y = yaw
	pitch = 0.0
	velocity = Vector3.ZERO


func unseat(at: Vector3) -> void:
	seated = false
	collision_mask = Game.LAYER_WORLD
	global_position = at
	velocity = Vector3.ZERO


## Take the view off Vale's shoulders and put it somewhere: close on a mark,
## down at the gravel. He cannot move or look until unlock_view().
func lock_view(target: Transform3D, seconds := 0.6) -> void:
	_view_locked = true
	can_move = false
	can_look = false
	lantern.close_work = true
	var from := camera.global_transform
	camera.top_level = true
	camera.global_transform = from
	if _view_tween != null:
		_view_tween.kill()
	_view_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_view_tween.tween_property(camera, "global_transform", target, seconds)
	await _view_tween.finished


func unlock_view(seconds := 0.45) -> void:
	if not _view_locked:
		return
	if _view_tween != null:
		_view_tween.kill()
	_view_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_view_tween.tween_property(camera, "global_transform", _lean_pivot.global_transform, seconds)
	await _view_tween.finished
	camera.top_level = false
	camera.transform = Transform3D.IDENTITY
	lantern.close_work = false
	_view_locked = false
	can_move = true
	can_look = true


func save_state() -> Dictionary:
	return {
		"pos": [global_position.x, global_position.y, global_position.z],
		"yaw": rotation.y,
		"lantern": lantern.save_state(),
	}


func load_state(d: Dictionary) -> void:
	var p: Array = d.get("pos", [])
	if p.size() == 3:
		global_position = Vector3(p[0], p[1], p[2])
	rotation.y = float(d.get("yaw", 0.0))
	lantern.load_state(d.get("lantern", {}))
