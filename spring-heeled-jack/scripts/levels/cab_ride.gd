extends Level
## The cab from the station to Old Ford: about thirty-five seconds of fog,
## with Hobb on the bench opposite and one line in Vale's notebook.
##
## Vale sits facing the horse and can only look. The cab stands still and the
## street slides past it: lamps, railings and house fronts on a belt.

const RIDE_SECONDS := 34.0
const SPEED := 2.7
const BELT := 44.0
const FLOOR := 0.55

var _belt: Node3D
var _t := 0.0
var _p: Player
var _hooves: AudioStreamPlayer
var _over := false


func build() -> void:
	fog_distance = 9.0
	fog_begin = 2.2
	needs_light = false
	ambient_color = Color(0.30, 0.32, 0.40)
	ambient_energy = 0.12
	spawn = marker(Vector3(0.0, FLOOR, 0.52), 0.0)

	_build_cab()
	_build_street()

	_hooves = AudioStreamPlayer.new()
	_hooves.stream = Assets.sound("hooves")
	_hooves.volume_db = -11.0
	add_child(_hooves)
	_hooves.play()


func _build_cab() -> void:
	var cab := Node3D.new()
	cab.position.y = FLOOR
	add_child(cab)
	var half_w := 0.66
	var half_l := 0.92
	var height := 1.55
	cab.add_child(Kit.box(Vector3(half_w * 2.0, 0.08, half_l * 2.0), "boards", Vector3(0, -0.04, 0), false))
	cab.add_child(Kit.box(Vector3(half_w * 2.0 + 0.1, 0.06, half_l * 2.0 + 0.1), "cloth_black", Vector3(0, height + 0.03, 0), false))
	for end in [-1.0, 1.0]:
		cab.add_child(Kit.box(Vector3(half_w * 2.0, height, 0.05), "leather", Vector3(0, height * 0.5, end * half_l), false))
		# Benches, face to face.
		cab.add_child(Kit.box(Vector3(half_w * 2.0 - 0.04, 0.42, 0.42), "leather", Vector3(0, 0.21, end * (half_l - 0.23)), false))
	for side in [-1.0, 1.0]:
		# A side wall round a window: sill, lintel and two pillars.
		cab.add_child(Kit.box(Vector3(0.05, 0.92, half_l * 2.0), "leather", Vector3(side * half_w, 0.46, 0), false))
		cab.add_child(Kit.box(Vector3(0.05, 0.16, half_l * 2.0), "leather", Vector3(side * half_w, height - 0.08, 0), false))
		for end in [-1.0, 1.0]:
			cab.add_child(Kit.box(Vector3(0.05, height, 0.42), "leather", Vector3(side * half_w, height * 0.5, end * (half_l - 0.21)), false))
	# What comes in from the cab's own lamps: almost nothing.
	var glow := OmniLight3D.new()
	glow.light_color = Assets.LAMP
	glow.light_energy = 0.55
	glow.omni_range = 2.4
	glow.omni_attenuation = 1.0
	glow.position = Vector3(0.0, 1.36, 0.0)
	cab.add_child(glow)
	var flick := LampFlicker.new()
	flick.light = glow
	flick.amount = 0.2
	glow.add_child(flick)

	var hobb := Figure.seated("hobb", 0.42)
	hobb.solid = false
	hobb.position = Vector3(0.0, 0.0, -half_l + 0.30)
	hobb.rotation.y = PI
	cab.add_child(hobb)


func _build_street() -> void:
	add_child(Kit.box(Vector3(16.0, 0.2, 80.0), "mud", Vector3(0, -0.1, 0), false))
	_belt = Node3D.new()
	add_child(_belt)
	var z := -BELT * 0.5
	var i := 0
	while z < BELT * 0.5:
		var side := -1.0 if i % 2 == 0 else 1.0
		var piece: Node3D
		match i % 5:
			0, 3:
				piece = Kit.street_lamp(true)
				piece.position = Vector3(side * 2.9, 0, z)
			1:
				piece = Kit.box(Vector3(0.5, 7.0, 7.0), "brick_soot", Vector3(side * 5.2, 3.5, z), false)
			2:
				piece = Kit.railings(5.0)
				piece.rotation.y = PI * 0.5
				piece.position = Vector3(side * 3.6, 0, z)
			_:
				piece = Kit.box(Vector3(0.5, 5.5, 5.0), "plaster_soot", Vector3(side * 5.0, 2.75, z), false)
		_belt.add_child(piece)
		z += 5.5
		i += 1


func begin(p: Player) -> void:
	_p = p
	p.lantern.lit = false
	p.lantern.burning = false
	p.seat(spawn.origin, 0.0, 1.14)
	await wait(6.0)
	await main.think("n1_cab_ride")
	while _t < RIDE_SECONDS or main.text_box.active or main.notebook.is_open:
		await get_tree().process_frame
	_over = true
	main.go("old_ford")


func _process(delta: float) -> void:
	if _over:
		return
	_t += delta
	for piece: Node3D in _belt.get_children():
		piece.position.z += SPEED * delta
		if piece.position.z > BELT * 0.5:
			piece.position.z -= BELT
	if _p != null:
		# A rutted road, felt through the bench.
		var rut := maxf(sin(_t * 1.9) * sin(_t * 0.7), 0.0)
		_p.jolt = Vector3(sin(_t * 7.3) * 0.004 + sin(_t * 23.0) * 0.003 * rut, 0.0, sin(_t * 4.9) * 0.007 + sin(_t * 17.0) * 0.004 * rut)
