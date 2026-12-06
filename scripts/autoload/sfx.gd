extends Node
## Audio library + playback. Sound ids resolve through assets/audio/manifest.json, so any
## sound can be replaced by dropping a new file in and editing one manifest line.
## 3D emitters get raycast occlusion (volume + low-pass); rooms add reverb through Area3D
## reverb buses (see Sfx.reverb_area). Autoload: Sfx.

const DIR := "res://assets/audio/"
const DIR_EXT := "res://assets/audio_ext/"
const MANIFEST := "res://assets/audio/manifest.json"
const OCCLUDE_INTERVAL := 0.15

var manifest: Dictionary = {}
var _streams: Dictionary = {}
var _variants: Dictionary = {}
var missing: Dictionary = {}
var _tracked: Array = []      # [player3d, base_db, occlusion 0..1]
## Set by Game.quit(): no new one-shots start while the engine is shutting down.
var closing := false
var _occ_timer := 0.0
var _last_variant: Dictionary = {}
## ids that should come from assets/audio_ext (real CC0 recordings) when present.
var prefer_ext := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	_load_manifest()
	Settings.apply()


func _setup_buses() -> void:
	_bus("SFX", "Master")
	_bus("Ambience", "Master")
	_bus("Voice", "Master")
	_bus("Radio", "SFX")
	# Reverb returns. AudioStreamPlayer3D sends to these through Area3D reverb settings.
	_reverb_bus("ReverbRoom", 0.35, 0.25, 0.5)
	_reverb_bus("ReverbCellar", 0.55, 0.45, 0.35)
	_reverb_bus("ReverbBarn", 0.8, 0.5, 0.45)
	var radio := AudioServer.get_bus_index("Radio")
	if AudioServer.get_bus_effect_count(radio) == 0:
		var bp := AudioEffectBandPassFilter.new()
		bp.cutoff_hz = 1600.0
		bp.resonance = 0.6
		AudioServer.add_bus_effect(radio, bp)


func _bus(bus_name: String, send: String) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	if i >= 0:
		return i
	AudioServer.add_bus()
	i = AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, send)
	return i


func _reverb_bus(bus_name: String, room: float, wet: float, damp: float) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	var i := _bus(bus_name, "SFX")
	var rv := AudioEffectReverb.new()
	rv.room_size = room
	rv.wet = wet
	rv.dry = 0.0
	rv.damping = damp
	rv.spread = 0.8
	rv.hipass = 0.15
	AudioServer.add_bus_effect(i, rv)


func _load_manifest() -> void:
	manifest = {}
	_variants = {}
	if FileAccess.file_exists(MANIFEST):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
		if d is Dictionary:
			manifest = d
	# extra ids that exist only as external recordings
	if FileAccess.file_exists(DIR_EXT + "manifest.json"):
		var e: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR_EXT + "manifest.json"))
		if e is Dictionary:
			for id in (e as Dictionary).keys():
				if not manifest.has(id):
					manifest[id] = e[id]
	for id in manifest.keys():
		var base := _variant_base(id)
		if base != "":
			if not _variants.has(base):
				_variants[base] = []
			(_variants[base] as Array).append(id)
	for b in _variants.keys():
		(_variants[b] as Array).sort()


func _variant_base(id: String) -> String:
	var i := id.rfind("_")
	if i > 0 and id.substr(i + 1).is_valid_int():
		return id.substr(0, i)
	return ""


func has(id: String) -> bool:
	return manifest.has(id) or _variants.has(id)


## Resolve an id (or a variant base like "step_wood") to a stream. Null if missing.
func stream(id: String) -> AudioStream:
	var real := id
	if _variants.has(id):
		var list: Array = _variants[id]
		var pick: String = list[randi() % list.size()]
		if list.size() > 1 and pick == String(_last_variant.get(id, "")):
			pick = list[(list.find(pick) + 1) % list.size()]
		_last_variant[id] = pick
		real = pick
	if _streams.has(real):
		return _streams[real]
	if not manifest.has(real):
		missing[real] = true
		return null
	var entry: Dictionary = manifest[real]
	var file := String(entry.get("file", real + ".ogg"))
	var path := DIR + file
	if prefer_ext and ResourceLoader.exists(DIR_EXT + file) and bool(entry.get("use_ext", true)):
		path = DIR_EXT + file
	if not ResourceLoader.exists(path):
		missing[real] = true
		_streams[real] = null
		return null
	var s: AudioStream = load(path)
	if bool(entry.get("loop", false)):
		if s is AudioStreamOggVorbis:
			(s as AudioStreamOggVorbis).loop = true
		elif s is AudioStreamWAV:
			(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	_streams[real] = s
	return s


# ---------------------------------------------------------------- one-shots

## Non-positional one-shot (UI, player-internal sounds).
func play(id: String, volume_db := 0.0, pitch := 1.0, bus := "SFX") -> AudioStreamPlayer:
	var s := stream(id)
	if s == null or closing:
		return null
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.bus = bus
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p


## Positional one-shot with occlusion sampled at start.
func play_at(id: String, pos: Vector3, volume_db := 0.0, max_dist := 30.0, pitch_jitter := 0.06,
		bus := "SFX") -> AudioStreamPlayer3D:
	var s := stream(id)
	if s == null or closing:
		return null
	var p := _make3d(s, volume_db, max_dist, bus)
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	add_child(p)
	p.global_position = pos
	_apply_occlusion(p, volume_db, _occlusion(pos))
	p.finished.connect(p.queue_free)
	p.play()
	return p


# ---------------------------------------------------------------- loops

## Non-positional loop (ambience beds). Caller owns the returned player.
func loop(id: String, volume_db := 0.0, bus := "Ambience", parent: Node = null) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream(id)
	p.volume_db = volume_db
	p.bus = bus
	(parent if parent != null else self).add_child(p)
	if p.stream != null:
		p.play()
	return p


## Positional loop attached to `parent`, continuously occluded. Caller owns it.
func loop_at(id: String, parent: Node3D, volume_db := 0.0, max_dist := 25.0, local_pos := Vector3.ZERO,
		bus := "SFX") -> AudioStreamPlayer3D:
	var p := _make3d(stream(id), volume_db, max_dist, bus)
	p.position = local_pos
	parent.add_child(p)
	if p.stream != null:
		p.play()
	track(p, volume_db)
	return p


func track(p: AudioStreamPlayer3D, base_db: float) -> void:
	_tracked.append([p, base_db, 0.0])


func _make3d(s: AudioStream, volume_db: float, max_dist: float, bus: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = volume_db
	p.max_distance = max_dist
	p.unit_size = clampf(max_dist * 0.12, 1.0, 12.0)
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.attenuation_filter_cutoff_hz = 20500.0
	p.attenuation_filter_db = -24.0
	p.bus = bus
	p.area_mask = 1 << 6
	return p


# ---------------------------------------------------------------- occlusion

func _listener_pos() -> Variant:
	var vp := get_viewport()
	if vp == null:
		return null
	var cam := vp.get_camera_3d()
	if cam == null:
		return null
	return cam.global_position


## 0 = clear line, 1 = fully occluded (two or more walls).
func _occlusion(pos: Vector3) -> float:
	var lp: Variant = _listener_pos()
	if lp == null:
		return 0.0
	var world := get_viewport().find_world_3d()
	if world == null:
		return 0.0
	var space := world.direct_space_state
	if space == null:
		return 0.0
	var from: Vector3 = lp
	var q := PhysicsRayQueryParameters3D.create(from, pos, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return 0.0
	# second probe from just behind the first hit: thick/multiple walls occlude more
	var p2: Vector3 = (hit["position"] as Vector3) + (pos - from).normalized() * 0.5
	if p2.distance_to(pos) < 0.6:
		return 0.55
	var q2 := PhysicsRayQueryParameters3D.create(p2, pos, 1)
	return 0.55 if space.intersect_ray(q2).is_empty() else 1.0


func _apply_occlusion(p: AudioStreamPlayer3D, base_db: float, occ: float) -> void:
	p.attenuation_filter_cutoff_hz = lerpf(20500.0, 700.0, occ)
	p.volume_db = base_db - 11.0 * occ


func _physics_process(delta: float) -> void:
	_occ_timer -= delta
	if _occ_timer > 0.0:
		return
	_occ_timer = OCCLUDE_INTERVAL
	var i := _tracked.size() - 1
	while i >= 0:
		var t: Array = _tracked[i]
		var p: AudioStreamPlayer3D = t[0] if is_instance_valid(t[0]) else null
		if p == null:
			_tracked.remove_at(i)
		elif p.is_inside_tree() and p.playing:
			var target := _occlusion(p.global_position)
			t[2] = lerpf(float(t[2]), target, 0.35)
			_apply_occlusion(p, float(t[1]), float(t[2]))
		i -= 1


## Change the base volume of a tracked loop (occlusion is re-applied on top).
func set_base_db(p: AudioStreamPlayer3D, base_db: float) -> void:
	for t in _tracked:
		if t[0] == p:
			t[1] = base_db
			return
	if is_instance_valid(p):
		p.volume_db = base_db


# ---------------------------------------------------------------- reverb zones

## Create an Area3D that routes 3D sounds inside it to a reverb bus.
func reverb_area(parent: Node3D, center: Vector3, size: Vector3, bus := "ReverbRoom",
		amount := 0.5) -> Area3D:
	var a := Area3D.new()
	a.name = "Reverb_" + bus
	a.collision_layer = 0
	a.collision_mask = 0
	a.monitoring = false
	a.monitorable = true
	a.audio_bus_override = false
	a.reverb_bus_enabled = true
	a.reverb_bus_name = bus
	a.reverb_bus_amount = amount
	a.reverb_bus_uniformity = 0.6
	a.position = center
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	a.add_child(cs)
	parent.add_child(a)
	# Area3D audio reverb needs the area on a layer the listener's area-check sees.
	a.collision_layer = 1 << 6
	return a
