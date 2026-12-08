class_name House
extends RefCounted
## The Harlan farmhouse, built in code. House-local coordinates: origin at the centre of
## the footprint on the ground, +X east, +Z south (front door / porch face south).
## Levels: cellar, ground floor, upper floor, attic. See docs/design.md for the floor plan.

const F0 := -2.3      # cellar floor
const F1 := 0.5       # ground floor
const F2 := 3.5       # upper floor
const F3 := 6.3       # attic floor
const X0 := -6.0
const X1 := 6.0
const Z0 := -4.5
const Z1 := 4.5
const SLAB := 0.25
const EXT_T := 0.24
const WALL_TOP := 6.5
const RIDGE := 9.3
const PITCH := 0.638   # roof rise per metre of run

## Rectangles (x, z, w, d) the terrain must leave open: the cellar and the bulkhead steps.
const TERRAIN_HOLES := [Rect2(-6.15, -4.65, 12.3, 9.3), Rect2(6.15, -1.75, 3.7, 1.5)]

## Named standing points (house-local feet positions) used by story, tests and screenshots.
const POINTS := {
	"dinner_seat": Vector3(3.1, F1, -0.2),
	"kitchen": Vector3(1.4, F1, -1.0),
	"kitchen_window_view": Vector3(4.5, F1, -1.9),
	"hall": Vector3(2.6, F1, 3.3),
	"front_door_in": Vector3(1.0, F1, 3.6),
	"porch": Vector3(1.0, F1, 5.8),
	"living": Vector3(-3.7, F1, 1.6),
	"mudroom": Vector3(-0.7, F1, -2.0),
	"cellar_door": Vector3(-0.6, F1, -3.85),
	"cellar_foot": Vector3(-5.0, F0, -3.2),
	"cellar": Vector3(0.5, F0, 0.5),
	"breaker": Vector3(5.0, F0, 3.0),
	"bulkhead_in": Vector3(5.1, F0, -1.0),
	"bulkhead_out": Vector3(10.7, 0.0, -1.0),
	"stairs_foot": Vector3(5.4, F1, 1.6),
	"stairs_top": Vector3(0.3, F2, 1.6),
	"up_hall": Vector3(0.0, F2, 0.2),
	"parents": Vector3(-2.6, F2, 1.6),
	"parents_door_out": Vector3(-0.6, F2, 1.55),
	"kids": Vector3(2.6, F2, -1.4),
	"june_window": Vector3(3.6, F2, -3.0),
	"bath": Vector3(-2.4, F2, -2.0),
	"box": Vector3(2.6, F2, 3.3),
	"attic": Vector3(-1.5, F3, 0.0),
	"attic_foot": Vector3(0.69, F2, -3.95),
	"attic_top": Vector3(0.69, F3, 0.1),
	"back_door_out": Vector3(4.8, 0.0, -6.8),
	"front_yard": Vector3(1.0, 0.0, 9.5),
}

## Rooms as boxes [min, max] in house-local space (used for "which room is X in").
const ROOMS := {
	"cellar": [Vector3(-6, F0, -4.5), Vector3(6, 0.3, 4.5)],
	"kitchen": [Vector3(0, F1, -4.5), Vector3(6, F2, 1.0)],
	"hall": [Vector3(0, F1, 1.0), Vector3(6, F2, 4.5)],
	"living": [Vector3(-6, F1, -0.5), Vector3(0, F2, 4.5)],
	"mudroom": [Vector3(-6, F1, -4.5), Vector3(0, F2, -0.5)],
	"parents": [Vector3(-6, F2, -0.5), Vector3(-1.2, F3, 4.5)],
	"bath": [Vector3(-6, F2, -4.5), Vector3(-1.2, F3, -0.5)],
	"kids": [Vector3(1.2, F2, -4.5), Vector3(6, F3, 1.0)],
	"box": [Vector3(1.5, F2, 2.1), Vector3(6, F3, 4.5)],
	"up_hall": [Vector3(-1.2, F2, -4.5), Vector3(1.5, F3, 4.5)],
	"attic": [Vector3(-6, F3, -4.5), Vector3(6, RIDGE, 4.5)],
	"porch": [Vector3(-3, F1, 4.5), Vector3(5, F2, 7.0)],
}

const YAW_PZ := 0.0      # facing +Z (south)
const YAW_NZ := 180.0    # facing -Z (north)
const YAW_PX := 90.0     # facing +X (east)
const YAW_NX := -90.0    # facing -X (west)


static func room_at(local_pos: Vector3) -> String:
	for r in ROOMS.keys():
		var a: Vector3 = ROOMS[r][0]
		var b: Vector3 = ROOMS[r][1]
		if local_pos.x >= a.x and local_pos.x <= b.x and local_pos.z >= a.z and local_pos.z <= b.z \
				and local_pos.y >= a.y - 0.2 and local_pos.y < b.y - 0.2:
			return r
	return ""


static func _glass() -> StandardMaterial3D:
	var key := "house_glass"
	if Build._mats.has(key):
		return Build._mats[key]
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.55, 0.7, 0.75, 0.14)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.roughness = 0.05
	g.metallic_specular = 0.8
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	Build._mats[key] = g
	return g


static func _trim() -> Material:
	return Build.flat(Color(0.78, 0.77, 0.72), 0.7)


## Exterior wall a->b (interior on the left), split where the interior finish changes.
## inner_segs: [[end_distance, material], ...]; openings use distances from a.
static func _ext(k: Kit, a: Vector2, b: Vector2, y0: float, y1: float, outer: Material,
		inner_segs: Array, openings: Array) -> void:
	var dir := (b - a).normalized()
	var start := 0.0
	for seg in inner_segs:
		var end := float(seg[0])
		var ops: Array = []
		for o in openings:
			var at := float(o["at"])
			if at > start and at < end:
				ops.append({"at": at - start, "w": o["w"], "y0": o["y0"], "y1": o["y1"]})
		k.wall(a + dir * start, a + dir * end, y0, y1, EXT_T, seg[1], outer, ops)
		start = end


static func _op(at: float, w: float, y0: float, y1: float) -> Dictionary:
	return {"at": at, "w": w, "y0": y0, "y1": y1}


static func _win_op(at: float, w := 1.0, y0 := 0.9, y1 := 2.3) -> Dictionary:
	return {"at": at, "w": w, "y0": y0, "y1": y1}


static func _door_op(at: float, w := 0.92, h := 2.05) -> Dictionary:
	return {"at": at, "w": w, "y0": 0.0, "y1": h}


## Window set into an exterior wall. side: "S","N","E","W"; c = x (S/N) or z (E/W).
static func _window(k: Kit, R: Dictionary, id: String, side: String, c: float, y_mid: float,
		w := 1.0, h := 1.4, curtain := 0.3) -> void:
	var center := Vector3.ZERO
	var inward := Vector3.ZERO
	var yaw := 0.0
	match side:
		"S":
			center = Vector3(c, y_mid, Z1)
			inward = Vector3(0, 0, -1)
			yaw = YAW_NZ
		"N":
			center = Vector3(c, y_mid, Z0)
			inward = Vector3(0, 0, 1)
			yaw = YAW_PZ
		"E":
			center = Vector3(X1, y_mid, c)
			inward = Vector3(-1, 0, 0)
			yaw = YAW_NX
		_:
			center = Vector3(X0, y_mid, c)
			inward = Vector3(1, 0, 0)
			yaw = YAW_PX
	var pane := k.window(center, w, h, side == "S" or side == "N", _trim(), _glass(), 0.27, R["glass_body"])
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if curtain >= 0.0:
		Props.curtains(k.root, center + inward * 0.125, yaw, w, h, curtain)
	R["windows"][id] = {"pane": pane, "pos": center, "inward": inward, "w": w, "h": h}


## Painted casing around a door opening in a wall. `c` = centre of the opening at floor level.
static func _casing(k: Kit, c: Vector3, along_x: bool, w: float, h: float, wall_t: float) -> void:
	var t := wall_t + 0.03
	var m := _trim()
	for s in [-1.0, 1.0]:
		var off := Vector3(s * (w * 0.5 + 0.03), h * 0.5, 0) if along_x else Vector3(0, h * 0.5, s * (w * 0.5 + 0.03))
		k.box(c + off, Vector3(0.07, h, t) if along_x else Vector3(t, h, 0.07), m, false)
	k.box(c + Vector3(0, h + 0.035, 0), Vector3(w + 0.2, 0.08, t) if along_x else Vector3(t, 0.08, w + 0.2), m, false)


static func _door(k: Kit, R: Dictionary, id: String, hinge: Vector3, yaw: float, w := 0.9, h := 2.03,
		label := "door") -> Door:
	var d := Door.make(k.root, hinge, w, h, yaw, Build.mat("wood", Color(0.86, 0.84, 0.78), 1.0, false), id)
	d.label = label
	R["doors"][id] = d
	return d


static func _light(R: Dictionary, l: ElectricLight, on := true, fill := 0.0, fill_y := -1.0) -> ElectricLight:
	l.light.distance_fade_enabled = true
	l.light.distance_fade_begin = 55.0
	l.light.distance_fade_length = 15.0
	l.light.distance_fade_shadow = 30.0
	if fill > 0.0:
		# faint unshadowed bounce so rooms are never a single hard pool of light
		var f := Build.omni(l, Vector3(0, fill_y, 0), l.light.light_color, l.base_energy * fill, 4.2)
		f.light_specular = 0.0
		f.distance_fade_enabled = true
		f.distance_fade_begin = 30.0
		f.distance_fade_length = 8.0
		l.add_extra(f)
	l.switched_on = on
	l._refresh(1.0)
	R["lights"][l.light_id] = l
	return l


static func _switch(k: Kit, pos: Vector3, yaw: float, lights: Array) -> LightSwitch:
	return LightSwitch.make(k.root, pos, yaw, lights)


## Build the house under `parent`. Returns references used by the world and the story.
static func build(parent: Node3D, origin := Vector3.ZERO) -> Dictionary:
	var k := Kit.new(parent, "House", origin, 0.0, "wood")
	var R := {
		"kit": k, "root": k.root, "lights": {}, "doors": {}, "hides": {}, "use": {}, "windows": {},
		"pickups": {}, "drawers": {}, "glass_body": k.sub_body("glass"),
	}
	_shell(k, R)
	_stairs(k, R)
	_exterior(k, R)
	_cellar(k, R)
	_kitchen(k, R)
	_hall(k, R)
	_living(k, R)
	_mudroom(k, R)
	_upstairs(k, R)
	_attic(k, R)
	Sfx.reverb_area(k.root, Vector3(0, (F1 + F3) * 0.5, 0), Vector3(12, F3 - F1, 9), "ReverbRoom", 0.3)
	Sfx.reverb_area(k.root, Vector3(0, (F0 + F1) * 0.5 - 0.1, 0), Vector3(12, F1 - F0 - 0.2, 9), "ReverbCellar", 0.55)
	Sfx.reverb_area(k.root, Vector3(0, F3 + 1.3, 0), Vector3(12, 2.6, 7), "ReverbRoom", 0.45)
	return R


# ------------------------------------------------------------------ structure

static func _shell(k: Kit, R: Dictionary) -> void:
	var siding := Build.mat("siding", Color(0.9, 0.89, 0.84), 0.8)
	var paper := Build.mat("wallpaper", Color.WHITE, 0.8)
	var plaster := Build.mat("plaster", Color(0.93, 0.9, 0.82), 0.5)
	var plaster_k := Build.mat("plaster", Color(0.93, 0.87, 0.68), 0.5)
	var plaster_kid := Build.mat("plaster", Color(0.76, 0.85, 0.84), 0.5)
	var ceil_m := Build.flat(Color(0.74, 0.72, 0.66), 0.95)
	var floor_w := Build.mat("wood_floor", Color.WHITE, 0.5)
	var lino := Build.mat("linoleum", Color(0.8, 0.78, 0.7), 1.7)
	var tile := Build.mat("tiles", Color.WHITE, 2.0)
	var stone := Build.mat("stone", Color(0.75, 0.75, 0.75), 0.6)
	var conc := Build.mat("concrete", Color(0.85, 0.85, 0.85), 0.4)
	var planks := Build.mat("planks", Color(0.7, 0.66, 0.6), 0.8)
	var ti := 0.1    # thin interior partitions

	# --- foundation / cellar walls (stone, both faces) ---
	var cb := k.sub_body("concrete")
	k.slab(X0, X1, Z0, Z1, F0, 0.2, conc, null, Rect2(), cb)
	k.wall(Vector2(X0, Z1), Vector2(X1, Z1), F0, F1, 0.3, stone)
	k.wall(Vector2(X1, Z1), Vector2(X1, Z0), F0, F1, 0.3, stone, null, [_op(5.5, 1.04, 0.0, 2.02)])
	k.wall(Vector2(X1, Z0), Vector2(X0, Z0), F0, F1, 0.3, stone)
	k.wall(Vector2(X0, Z0), Vector2(X0, Z1), F0, F1, 0.3, stone)
	for cx in [X0, X1]:
		for cz in [Z0, Z1]:
			k.box(Vector3(cx, (F0 + F1) * 0.5, cz), Vector3(0.3, F1 - F0, 0.3), stone, false)
			k.box(Vector3(cx, (F1 + WALL_TOP) * 0.5, cz), Vector3(0.3, WALL_TOP - F1, 0.3), _trim(), false)

	# --- floor slabs ---
	k.slab(X0, 0, -0.5, Z1, F1, SLAB, floor_w, planks)                                   # living
	k.slab(0, X1, 1.0, Z1, F1, SLAB, floor_w, planks)                                    # hall
	k.slab(0, X1, Z0, 1.0, F1, SLAB, lino, planks)                                       # kitchen
	k.slab(X0, 0, Z0, -0.5, F1, SLAB, lino, planks, Rect2(-4.4, -4.38, 3.2, 1.0))        # mudroom + cellar stair hole
	k.slab(X0, -1.2, Z0, -0.5, F2, SLAB, tile, ceil_m)                                   # bathroom
	k.slab(X0, -1.2, -0.5, Z1, F2, SLAB, floor_w, ceil_m)                                # parents
	k.slab(-1.2, X1, Z0, Z1, F2, SLAB, floor_w, ceil_m, Rect2(0.9, 1.06, 3.4, 1.0))      # rest + stairwell
	k.slab(X0, X1, Z0, Z1, F3, SLAB, planks, ceil_m, Rect2(0.24, -3.2, 0.91, 2.7))       # attic floor
	# cellar ceiling joists
	var joist := Build.mat("planks", Color(0.55, 0.5, 0.45), 0.8)
	for i in 14:
		var jx := -5.6 + i * 0.86
		if jx > -4.5 and jx < -1.1:
			k.box(Vector3(jx, 0.16, 0.56), Vector3(0.06, 0.18, 7.8), joist, false)
		else:
			k.box(Vector3(jx, 0.16, 0.0), Vector3(0.06, 0.18, 8.9), joist, false)
	k.box(Vector3(0, 0.02, 0), Vector3(11.7, 0.16, 0.16), joist, false)
	for px in [-2.0, 2.2]:
		k.box(Vector3(px, (F0 - 0.06) * 0.5, 0), Vector3(0.14, -F0 - 0.06, 0.14), joist)

	# --- ground floor exterior walls ---
	_ext(k, Vector2(X0, Z1), Vector2(X1, Z1), F1, F2, siding, [[6.0, paper], [12.0, paper]],
		[_win_op(1.8), _win_op(4.2), _door_op(7.0), _win_op(9.6)])
	_ext(k, Vector2(X1, Z1), Vector2(X1, Z0), F1, F2, siding, [[3.5, paper], [9.0, plaster_k]],
		[_win_op(1.2), _win_op(6.3)])
	_ext(k, Vector2(X1, Z0), Vector2(X0, Z0), F1, F2, siding, [[6.0, plaster_k], [12.0, plaster]],
		[_door_op(1.2), _win_op(3.8, 1.0, 1.15, 2.3)])
	_ext(k, Vector2(X0, Z0), Vector2(X0, Z1), F1, F2, siding, [[4.0, plaster], [9.0, paper]],
		[_win_op(2.1), _win_op(7.9)])
	_window(k, R, "living_s1", "S", -4.2, F1 + 1.6)
	_window(k, R, "living_s2", "S", -1.8, F1 + 1.6)
	_window(k, R, "hall_s", "S", 3.6, F1 + 1.6)
	_window(k, R, "hall_e", "E", 3.3, F1 + 1.6)
	_window(k, R, "kitchen_e", "E", -1.8, F1 + 1.6, 1.0, 1.4, 0.12)
	_window(k, R, "kitchen_n", "N", 2.2, F1 + 1.725, 1.0, 1.15, 0.12)
	_window(k, R, "mudroom_w", "W", -2.4, F1 + 1.6)
	_window(k, R, "living_w", "W", 3.4, F1 + 1.6)

	# --- ground floor partitions (ceiling at F2 - SLAB) ---
	var c1 := F2 - SLAB
	# P1: x = 0, walking south: left = east side
	k.wall(Vector2(0, Z0), Vector2(0, -0.5), F1, c1, 0.12, plaster_k, plaster, [_door_op(1.9)])
	k.wall(Vector2(0, -0.5), Vector2(0, 1.0), F1, c1, 0.12, plaster_k, paper)
	k.wall(Vector2(0, 1.0), Vector2(0, Z1), F1, c1, 0.12, paper, paper, [_op(2.1, 1.6, 0.0, 2.2)])
	_casing(k, Vector3(0, F1, -2.6), false, 0.92, 2.05, 0.12)
	_casing(k, Vector3(0, F1, 3.1), false, 1.6, 2.2, 0.12)
	# P2: z = -0.5 (mudroom north / living south)
	k.wall(Vector2(X0, -0.5), Vector2(0, -0.5), F1, c1, 0.12, plaster, paper, [_door_op(1.5)])
	_casing(k, Vector3(-4.5, F1, -0.5), true, 0.92, 2.05, 0.12)
	# P3: z = 1.0 (kitchen north / hall + stairs south)
	k.wall(Vector2(0, 1.0), Vector2(X1, 1.0), F1, c1, 0.12, plaster_k, paper, [_door_op(5.4)])
	_casing(k, Vector3(5.4, F1, 1.0), true, 0.92, 2.05, 0.12)
	# enclosed staircase: wall on its south side, with the under-stair closet door
	k.wall(Vector2(0.9, 2.1), Vector2(4.9, 2.1), F1, c1, ti, plaster, paper, [_op(0.8, 0.82, 0.0, 1.95)])
	_casing(k, Vector3(1.7, F1, 2.1), true, 0.82, 1.95, ti)
	k.wall(Vector2(0.9, 1.06), Vector2(0.9, 2.1), F1, c1, ti, plaster)
	k.wall(Vector2(2.6, 1.06), Vector2(2.6, 2.05), F1, F1 + 1.78, ti, plaster)
	# cellar stairwell enclosure in the mudroom
	k.wall(Vector2(-4.45, -3.32), Vector2(-1.2, -3.32), F1, c1, ti, plaster)
	k.wall(Vector2(-4.45, Z0), Vector2(-4.45, -3.32), F1, c1, ti, plaster)
	k.wall(Vector2(-1.2, Z0), Vector2(-1.2, -3.32), F1, c1, ti, plaster, null, [_door_op(0.65)])
	_casing(k, Vector3(-1.2, F1, -3.85), false, 0.92, 2.05, ti)

	# --- upper floor exterior walls ---
	_ext(k, Vector2(X0, Z1), Vector2(X1, Z1), F2, WALL_TOP, siding, [[4.8, paper], [7.5, plaster], [12.0, plaster]],
		[_win_op(2.4, 1.0, 0.85, 2.15), _win_op(6.15, 0.9, 0.85, 2.15), _win_op(9.8, 1.0, 0.85, 2.15)])
	_ext(k, Vector2(X1, Z1), Vector2(X1, Z0), F2, WALL_TOP, siding, [[2.4, plaster], [3.5, plaster], [9.0, plaster_kid]],
		[_win_op(1.2, 1.0, 0.85, 2.15), _win_op(6.3, 1.0, 0.85, 2.15)])
	_ext(k, Vector2(X1, Z0), Vector2(X0, Z0), F2, WALL_TOP, siding, [[4.8, plaster_kid], [7.2, plaster], [12.0, plaster]],
		[_win_op(2.4, 1.0, 0.85, 2.15), _win_op(6.4, 0.8, 0.85, 2.15), _win_op(9.6, 0.7, 1.25, 2.05)])
	_ext(k, Vector2(X0, Z0), Vector2(X0, Z1), F2, WALL_TOP, siding, [[4.0, plaster], [9.0, paper]],
		[_win_op(2.0, 0.7, 1.25, 2.05), _win_op(5.1, 1.0, 0.85, 2.15)])
	_window(k, R, "parents_s", "S", -3.6, F2 + 1.5, 1.0, 1.3)
	_window(k, R, "up_hall_s", "S", 0.15, F2 + 1.5, 0.9, 1.3)
	_window(k, R, "box_s", "S", 3.8, F2 + 1.5, 1.0, 1.3, -1.0)
	_window(k, R, "box_e", "E", 3.3, F2 + 1.5, 1.0, 1.3, -1.0)
	_window(k, R, "kids_e", "E", -1.8, F2 + 1.5, 1.0, 1.3)
	_window(k, R, "june", "N", 3.6, F2 + 1.5, 1.0, 1.3, 0.14)
	_window(k, R, "up_hall_n", "N", -0.4, F2 + 1.5, 0.8, 1.3, -1.0)
	_window(k, R, "bath_n", "N", -3.6, F2 + 1.65, 0.7, 0.8, -1.0)
	_window(k, R, "bath_w", "W", -2.5, F2 + 1.65, 0.7, 0.8, -1.0)
	_window(k, R, "parents_w", "W", 0.6, F2 + 1.5, 1.0, 1.3)

	# --- upper floor partitions (ceiling at F3 - SLAB) ---
	var c2 := F3 - SLAB
	k.wall(Vector2(-1.2, Z0), Vector2(-1.2, -0.5), F2, c2, 0.12, plaster, plaster, [_door_op(3.0)])
	k.wall(Vector2(-1.2, -0.5), Vector2(-1.2, Z1), F2, c2, 0.12, plaster, paper, [_door_op(2.05)])
	_casing(k, Vector3(-1.2, F2, -1.5), false, 0.92, 2.05, 0.12)
	_casing(k, Vector3(-1.2, F2, 1.55), false, 0.92, 2.05, 0.12)
	k.wall(Vector2(X0, -0.5), Vector2(-1.2, -0.5), F2, c2, 0.12, plaster, paper)
	k.wall(Vector2(1.2, Z0), Vector2(1.2, 1.0), F2, c2, 0.12, plaster_kid, plaster, [_door_op(4.6)])
	_casing(k, Vector3(1.2, F2, 0.1), false, 0.92, 2.05, 0.12)
	k.wall(Vector2(0.9, 1.0), Vector2(1.2, 1.0), F2, c2, 0.12, plaster)
	k.wall(Vector2(1.2, 1.0), Vector2(X1, 1.0), F2, c2, 0.12, plaster_kid, plaster)
	k.wall(Vector2(1.5, 2.12), Vector2(X1, 2.12), F2, c2, ti, plaster)
	k.wall(Vector2(1.5, 2.12), Vector2(1.5, Z1), F2, c2, ti, plaster, plaster, [_door_op(1.18)])
	_casing(k, Vector3(1.5, F2, 3.3), false, 0.92, 2.05, ti)
	k.wall(Vector2(4.3, 1.06), Vector2(4.3, 2.08), F2, c2, ti, plaster)
	# railing at the stair head
	k.box(Vector3(1.2, F2 + 0.48, 2.1), Vector3(0.6, 0.96, 0.08), Build.mat("wood_dark", Color(0.8, 0.75, 0.7), 0.9))

	# --- roof ---
	var shingle := Build.mat("shingles", Color(0.62, 0.62, 0.62), 0.6)
	var ang := rad_to_deg(atan(PITCH))
	var cs := cos(deg_to_rad(ang))
	var sn := sin(deg_to_rad(ang))
	var slope := 5.0 / cs
	for s in [-1.0, 1.0]:
		var mid := Vector3(0, RIDGE - 2.5 * PITCH, s * 2.5)
		var n := Vector3(0, cs, s * sn)
		k.box(mid + n * 0.09, Vector3(12.8, 0.18, slope + 0.02), shingle, true, Vector3(s * ang, 0, 0))
		var mid_in := Vector3(0, RIDGE - 2.25 * PITCH, s * 2.25)
		k.box(mid_in - n * 0.02, Vector3(11.7, 0.04, 4.5 / cs), planks, false, Vector3(s * ang, 0, 0))
		# fascia board at the eave
		k.box(Vector3(0, RIDGE - 5.0 * PITCH + 0.04, s * 5.0), Vector3(12.8, 0.2, 0.04), _trim(), false)
	k.box(Vector3(0, RIDGE + 0.2, 0), Vector3(12.9, 0.1, 0.3), shingle, false)
	var gy := RIDGE - 4.62 * PITCH
	for s in [-1.0, 1.0]:
		k.gable(Vector3(s * 6.06, gy, 0), 4.62, RIDGE - gy, 0.12, siding)
		k.gable(Vector3(s * 5.94, gy, 0), 4.62, RIDGE - gy, 0.12, planks)
	# rafters visible in the attic
	for i in 9:
		var rx := -5.2 + i * 1.3
		for s in [-1.0, 1.0]:
			var mid2 := Vector3(rx, RIDGE - 2.2 * PITCH - 0.12, s * 2.2)
			k.box(mid2, Vector3(0.06, 0.14, 4.4 / cs), joist, false, Vector3(s * ang, 0, 0))
	# attic window on the east gable (boarded from inside)
	k.window(Vector3(6.06, F3 + 1.3, 0), 0.7, 0.9, false, _trim(), Build.flat(Color(0.02, 0.03, 0.04), 0.1), 0.2, R["glass_body"])
	k.box(Vector3(5.86, F3 + 1.3, 0), Vector3(0.03, 1.0, 0.85), planks, false)


static func _stairs(k: Kit, R: Dictionary) -> void:
	var tread := Build.mat("wood_floor", Color(0.8, 0.75, 0.7), 0.5)
	var planks := Build.mat("planks", Color(0.7, 0.66, 0.6), 0.8)
	# main stairs: foot at the east end of the hall, climbing west
	k.stairs(Vector3(4.9, F1, 1.56), Vector3(0.9, F2, 1.56), 0.96, tread, 15, true)
	# cellar stairs: from the mudroom door down west along the north wall
	k.stairs(Vector3(-4.4, F0, -3.88), Vector3(-1.2, F1, -3.88), 0.9, planks, 14, false)
	k.box(Vector3(-2.8, (F0 + F1) * 0.5 + 0.55, -3.4), Vector3(3.3, 0.06, 0.05), planks, false, Vector3(0, 0, 41.2))
	# attic stairs: steep, in the upstairs hall against the kids' room wall
	k.stairs(Vector3(0.69, F2, -3.5), Vector3(0.69, F3, -0.5), 0.9, planks, 13, false)
	# under-stair closet (hide spot)
	var cd := _door(k, R, "closet", Vector3(1.3, F1, 2.1), 0.0, 0.8, 1.93, "closet")
	cd.fixed_swing = -1
	cd.quiet = true
	var hs := HideSpot.make(k.root, Vector3(1.7, F1, 1.55), 0.0, Vector3(0.7, 1.9, 0.7), "closet", "Hide in the closet")
	hs.cam_local = Vector3(0.0, 1.4, 0.0)
	hs.yaw_range_deg = 40.0
	hs.peek_dist = 0.18
	hs.exit_local = Vector3(0.4, 0.0, 1.6)
	hs.door = cd
	R["hides"]["closet"] = hs
	# what lives under the stairs
	var c := Kit.new(k.root, "ClosetStuff", Vector3(1.75, F1, 1.56), 0.0)
	c.clutter_range = 10.0
	c.cyl(Vector3(-0.7, 0.75, -0.3), 0.012, 1.5, Build.flat(Color(0.5, 0.4, 0.25)))            # broom
	c.box(Vector3(-0.7, 0.04, -0.3), Vector3(0.3, 0.08, 0.05), Build.flat(Color(0.6, 0.5, 0.25)), false)
	c.box(Vector3(0.6, 0.15, -0.2), Vector3(0.4, 0.3, 0.4), Build.flat(Color(0.47, 0.38, 0.26), 0.95), false)
	c.cyl(Vector3(0.0, 1.9, -0.42), 0.01, 1.5, Build.flat(Color(0.3, 0.3, 0.3)), false, Vector3(0, 0, 90))
	for i in 3:
		c.box(Vector3(-0.4 + i * 0.16, 1.45, -0.42), Vector3(0.05, 0.8, 0.3),
			Build.mat("fabric", [Color(0.2, 0.22, 0.2), Color(0.35, 0.25, 0.15), Color(0.16, 0.18, 0.26)][i], 2.0), false)


static func _exterior(k: Kit, R: Dictionary) -> void:
	var planks := Build.mat("planks", Color(0.72, 0.7, 0.66), 0.8)
	var brick := Build.mat("brick", Color(0.85, 0.8, 0.78), 1.4)
	var stone := Build.mat("stone", Color(0.75, 0.75, 0.75), 0.6)
	var metal := Build.mat("metal_roof", Color(0.6, 0.62, 0.62), 0.5)
	var trim := _trim()
	# chimney up the west wall
	k.box(Vector3(-6.42, 5.2, 1.8), Vector3(0.6, 10.4, 1.0), brick)
	k.box(Vector3(-6.42, 10.45, 1.8), Vector3(0.72, 0.12, 1.12), stone, false)
	# --- front porch ---
	var p := Kit.new(k.root, "Porch", Vector3.ZERO, 0.0, "wood")
	p.box(Vector3(1.0, F1 - 0.06, 5.76), Vector3(8.0, 0.12, 2.28), planks)
	p.box(Vector3(1.0, 0.2, 6.88), Vector3(8.0, 0.44, 0.04), trim, false)
	for sx in [-3.0, 5.0]:
		p.box(Vector3(sx, 0.2, 5.76), Vector3(0.04, 0.44, 2.28), trim, false)
	for px in [-2.9, 0.15, 1.85, 4.9]:
		p.box(Vector3(px, F1 + 1.3, 6.8), Vector3(0.12, 2.6, 0.12), trim)
	# rails (not across the steps)
	for seg in [[-2.9, 0.15], [1.85, 4.9]]:
		var x0 := float(seg[0])
		var x1 := float(seg[1])
		p.box(Vector3((x0 + x1) * 0.5, F1 + 0.9, 6.8), Vector3(x1 - x0, 0.06, 0.08), trim, false)
		p.box(Vector3((x0 + x1) * 0.5, F1 + 0.15, 6.8), Vector3(x1 - x0, 0.05, 0.05), trim, false)
		p.solid(Vector3((x0 + x1) * 0.5, F1 + 0.5, 6.8), Vector3(x1 - x0, 1.0, 0.08))
		var n := int((x1 - x0) / 0.16)
		for i in range(1, n):
			p.box(Vector3(x0 + i * (x1 - x0) / n, F1 + 0.52, 6.8), Vector3(0.03, 0.72, 0.03), trim, false)
	for sx in [-2.9, 4.9]:
		p.box(Vector3(sx, F1 + 0.9, 5.7), Vector3(0.08, 0.06, 2.1), trim, false)
		p.solid(Vector3(sx, F1 + 0.5, 5.7), Vector3(0.08, 1.0, 2.1))
	# porch roof
	p.box(Vector3(1.0, F1 + 2.72, 5.85), Vector3(8.5, 0.08, 2.75), metal, true, Vector3(7.5, 0, 0))
	p.box(Vector3(1.0, F1 + 2.52, 6.8), Vector3(8.0, 0.16, 0.1), trim, false)
	p.stairs(Vector3(1.0, 0.0, 7.8), Vector3(1.0, F1, 6.9), 1.5, planks, 3, false)
	# porch light by the door
	var pl := ElectricLight.make(k.root, Vector3(1.85, F1 + 2.15, 4.72), Build.TUNGSTEN, 1.5, 9.0, "porch", "porch", true)
	pl.add_bulb(0.05)
	k.box(Vector3(1.85, F1 + 2.2, 4.66), Vector3(0.1, 0.16, 0.06), Build.flat(Color(0.08, 0.08, 0.08), 0.5), false)
	_light(R, pl, true)
	# porch dressing: feed bin with scoop (chore), bench, boots, welcome mat
	p.box(Vector3(-2.2, F1 + 0.3, 5.0), Vector3(0.6, 0.6, 0.5), Build.mat("painted_metal", Color(0.3, 0.36, 0.3), 1.0))
	p.box(Vector3(-2.2, F1 + 0.62, 5.0), Vector3(0.64, 0.04, 0.54), Build.mat("painted_metal", Color(0.26, 0.32, 0.27), 1.0), false)
	p.quad(Vector3(-2.2, F1 + 0.32, 5.26), Vector2(0.34, 0.4), Build.image_mat(Props.GEN + "feed_bag.jpg"))
	var feed := Interactable.make(k.root, Vector3(-2.2, F1 + 0.5, 5.05), Vector3(0.7, 0.8, 0.6), "Fill the feed scoop", "FeedBin")
	R["use"]["feed_bin"] = feed
	Props.table(k.root, Vector3(3.6, F1, 4.95), 0.0, Vector3(1.4, 0.45, 0.4))
	Props.boots(k.root, Vector3(0.1, F1, 4.85), 10.0)
	Props.boots(k.root, Vector3(-0.3, F1, 4.9), -20.0, Color(0.3, 0.12, 0.1))
	p.box(Vector3(1.0, F1 + 0.008, 5.0), Vector3(0.75, 0.016, 0.45), Build.mat("carpet", Color(0.5, 0.42, 0.34), 2.0), false)
	_door(k, R, "front", Vector3(0.55, F1, Z1), 0.0, 0.9, 2.03, "front door")
	# --- back stoop (kitchen door, north side) ---
	var s := Kit.new(k.root, "Stoop", Vector3.ZERO, 0.0, "wood")
	s.box(Vector3(4.8, F1 - 0.25, -5.1), Vector3(1.4, 0.5, 0.96), planks)
	s.stairs(Vector3(4.8, 0.0, -6.2), Vector3(4.8, F1, -5.58), 1.2, planks, 3, false)
	_door(k, R, "back", Vector3(5.25, F1, Z0), 180.0, 0.9, 2.03, "back door")
	# --- cellar bulkhead: door in the east foundation wall + steps up to the yard ---
	var b := Kit.new(k.root, "Bulkhead", Vector3.ZERO, 0.0, "concrete")
	b.box(Vector3(6.43, F0 - 0.1, -1.0), Vector3(0.86, 0.2, 1.1), stone)
	b.stairs(Vector3(6.85, F0, -1.0), Vector3(9.8, 0.02, -1.0), 1.1, stone, 11, false)
	for sz in [-1.65, -0.35]:
		b.box(Vector3(8.0, (F0 + 0.3) * 0.5, sz), Vector3(3.7, 0.3 - F0, 0.2), stone)
	var bd := _door(k, R, "bulkhead", Vector3(6.0, F0, -0.5), 90.0, 1.0, 1.98, "bulkhead door")
	bd.fixed_swing = -1
	bd.locked = true
	bd.locked_prompt = "Barred"


# ------------------------------------------------------------------ rooms

static func _cellar(k: Kit, R: Dictionary) -> void:
	var a := _light(R, Props.ceiling_light(k.root, Vector3(-1.4, 0.25, 0.9), "cellar_a", 1.2, 7.0, true, Build.TUNGSTEN_DIM, 0.35), false, 0.18)
	var b := _light(R, Props.ceiling_light(k.root, Vector3(3.4, 0.25, -0.7), "cellar_b", 1.2, 7.0, true, Build.TUNGSTEN_DIM, 0.35), false, 0.18)
	_switch(k, Vector3(-1.7, F1 + 1.25, -4.375), YAW_PZ, [a, b])
	Props.furnace(k.root, Vector3(-4.2, F0, 3.0), YAW_PX)
	Props.water_heater(k.root, Vector3(-5.3, F0, -1.4))
	Props.shelves(k.root, Vector3(-1.6, F0, 4.15), YAW_NZ, 1.8, 1.8, "jars")
	Props.shelves(k.root, Vector3(0.5, F0, 4.15), YAW_NZ, 1.8, 1.8, "jars")
	Props.shelves(k.root, Vector3(-5.65, F0, 0.6), YAW_PX, 1.6, 1.8, "boxes")
	Props.workbench(k.root, Vector3(2.4, F0, -4.0), YAW_PZ, 2.0)
	Props.crate_stack(k.root, Vector3(4.9, F0, 0.9), 15.0, 3)
	Props.crate_stack(k.root, Vector3(4.3, F0, 1.5), -20.0, 2)
	Props.crate_stack(k.root, Vector3(-0.4, F0, -2.4), 30.0, 2)
	Props.crate_stack(k.root, Vector3(5.1, F0, -3.6), 5.0, 3)
	var bp := Props.breaker_panel(k.root, Vector3(5.85, F0 + 1.5, 3.0), YAW_NX)
	R["breaker"] = bp
	R["use"]["breaker"] = bp["use"]
	# behind the furnace
	var hs := HideSpot.make(k.root, Vector3(-5.2, F0, 3.75), 180.0, Vector3(0.9, 1.2, 0.8), "furnace", "Hide behind the furnace")
	hs.cam_local = Vector3(0.0, 0.85, 0.0)
	hs.cam_yaw_deg = -30.0
	hs.yaw_range_deg = 45.0
	hs.peek_dist = 0.4
	hs.exit_local = Vector3(0.0, 0.0, 2.0)
	R["hides"]["furnace"] = hs
	# old paint cans, a bucket, coal scuttle
	var c := Kit.new(k.root, "CellarClutter", Vector3(0, F0, 0), 0.0)
	c.clutter_range = 18.0
	for i in 4:
		c.cyl(Vector3(1.2 + i * 0.22, 0.1, 3.9 - (i % 2) * 0.2), 0.085, 0.2, Build.flat([Color(0.7, 0.7, 0.66), Color(0.3, 0.4, 0.35), Color(0.6, 0.2, 0.15), Color(0.75, 0.72, 0.6)][i], 0.5), false, Vector3.ZERO, 10)
	c.cyl(Vector3(-3.0, 0.16, 1.2), 0.16, 0.32, Build.mat("rust", Color(0.7, 0.7, 0.7), 2.0), false, Vector3.ZERO, 12, 0.19)


static func _kitchen(k: Kit, R: Dictionary) -> void:
	var top := F1 + 0.76
	var l := _light(R, Props.ceiling_light(k.root, Vector3(2.8, F2 - SLAB, -1.0), "kitchen", 2.0, 8.0), true, 0.18)
	_switch(k, Vector3(4.7, F1 + 1.25, 0.935), YAW_NZ, [l])
	Props.fridge(k.root, Vector3(0.5, F1, -4.0), YAW_PZ)
	Props.counter(k.root, Vector3(2.5, F1, -4.08), YAW_PZ, 3.2, -0.3)
	Props.wall_cabinet(k.root, Vector3(1.275, F1 + 1.45, -4.21), YAW_PZ, 0.75)
	Props.wall_cabinet(k.root, Vector3(3.425, F1 + 1.45, -4.21), YAW_PZ, 1.35)
	Props.stove(k.root, Vector3(5.56, F1, -3.0), YAW_NX)
	Props.table(k.root, Vector3(2.8, F1, -0.9))
	Props.chair(k.root, Vector3(3.1, F1, -0.22), YAW_NZ)          # Eli (dinner seat)
	Props.chair(k.root, Vector3(3.1, F1, -1.6), YAW_PZ)           # June
	Props.chair(k.root, Vector3(1.78, F1, -0.9), YAW_PX)          # Walt
	Props.chair(k.root, Vector3(3.84, F1, -0.9), YAW_NX)          # Ruth
	Props.place_setting(k.root, Vector3(3.1, top, -0.62), 0.0)
	Props.place_setting(k.root, Vector3(3.1, top, -1.18), 180.0)
	Props.place_setting(k.root, Vector3(2.22, top, -0.9), -90.0)
	Props.place_setting(k.root, Vector3(3.42, top, -0.9), 90.0, false)
	var t := Kit.new(k.root, "TableStuff", Vector3(2.8, top, -0.9), 0.0)
	t.clutter_range = 16.0
	t.cyl(Vector3(-0.2, 0.05, 0.0), 0.15, 0.1, Build.flat(Color(0.75, 0.75, 0.7), 0.3), false, Vector3.ZERO, 14)   # serving bowl
	t.cyl(Vector3(0.12, 0.11, 0.05), 0.05, 0.22, Build.flat(Color(0.75, 0.8, 0.82), 0.1), false, Vector3.ZERO, 10)   # pitcher
	t.box(Vector3(-0.5, 0.035, 0.22), Vector3(0.1, 0.07, 0.06), Build.flat(Color(0.8, 0.78, 0.7), 0.5), false)    # salt/pepper
	# the candle Ruth lights when the power goes (the story shows it)
	var candle := Candle.make(k.root, Vector3(2.45, F1 + 0.762, -1.05))
	candle.visible = false
	R["candle"] = candle
	var seat := Interactable.make(k.root, Vector3(3.1, F1 + 0.5, -0.25), Vector3(0.5, 0.6, 0.5), "Sit down", "DinnerSeat")
	seat.enabled = false
	R["use"]["dinner_seat"] = seat
	R["use"]["landline"] = Props.wall_phone(k.root, Vector3(3.7, F1 + 1.45, 0.935), YAW_NZ)
	Props.picture(k.root, Vector3(2.7, F1 + 1.55, 0.935), YAW_NZ, "calendar.jpg", Vector2(0.4, 0.58), false)
	Props.wall_clock(k.root, Vector3(1.3, F1 + 2.1, 0.935), YAW_NZ)
	Props.picture(k.root, Vector3(0.065, F1 + 1.5, -1.1), YAW_PX, "drawing_family.jpg", Vector2(0.32, 0.25), false, 3.0)
	R["radio_kit"] = Props.radio(k.root, Vector3(1.25, F1 + 0.9, -4.1), 8.0)
	Props.mug(k.root, Vector3(3.3, F1 + 0.9, -4.0))
	Props.mug(k.root, Vector3(3.48, F1 + 0.9, -4.12), Color(0.2, 0.3, 0.45))
	# dish rack + stacked plates by the sink
	var c := Kit.new(k.root, "CounterStuff", Vector3(2.5, F1 + 0.9, -4.08), 0.0)
	c.clutter_range = 16.0
	c.box(Vector3(0.45, 0.04, 0.0), Vector3(0.4, 0.08, 0.3), Build.flat(Color(0.7, 0.72, 0.74), 0.4, 0.5), false)
	for i in 4:
		c.cyl(Vector3(0.33 + i * 0.07, 0.14, 0.0), 0.11, 0.012, Build.flat(Color(0.86, 0.85, 0.8), 0.3), false, Vector3(0, 0, 78), 14)
	c.cyl(Vector3(-1.0, 0.12, -0.1), 0.07, 0.24, Build.flat(Color(0.8, 0.78, 0.7), 0.4), false, Vector3.ZERO, 10)   # canister
	c.cyl(Vector3(-0.82, 0.09, -0.12), 0.06, 0.18, Build.flat(Color(0.8, 0.78, 0.7), 0.4), false, Vector3.ZERO, 10)
	c.box(Vector3(1.3, 0.11, -0.1), Vector3(0.26, 0.22, 0.2), Build.flat(Color(0.75, 0.74, 0.7), 0.35, 0.3), false)  # toaster
	# the junk drawer with the flashlight
	var dr := Drawer.make(k.root, Vector3(3.6, F1 + 0.72, -3.778), Vector3(0.5, 0.14, 0.44), 0.0, Build.mat("wood", Color(0.78, 0.8, 0.72), 0.9, false))
	R["drawers"]["flashlight"] = dr
	var fl := Pickup.make(dr, dr.inside(0.0, 0.45), "flashlight", "Take flashlight", Vector3(0.26, 0.1, 0.14))
	var flm := MeshInstance3D.new()
	flm.mesh = Build.cyl_mesh(0.022, 0.2, 10)
	flm.rotation_degrees.z = 90
	flm.material_override = Build.flat(Color(0.1, 0.1, 0.1), 0.4, 0.6)
	fl.add_child(flm)
	R["pickups"]["flashlight"] = fl
	# trash can, mat, back-door boots
	var g := Kit.new(k.root, "KitchenFloor", Vector3(0, F1, 0), 0.0)
	g.cyl(Vector3(5.5, 0.3, -1.0), 0.17, 0.6, Build.mat("painted_metal", Color(0.4, 0.42, 0.4), 1.0), true, Vector3.ZERO, 12, 0.2)
	g.box(Vector3(4.8, 0.008, -3.9), Vector3(0.8, 0.016, 0.5), Build.mat("carpet", Color(0.45, 0.3, 0.25), 2.0), false)
	Props.boots(k.root, Vector3(5.6, F1, -4.1), 5.0)


static func _hall(k: Kit, R: Dictionary) -> void:
	var l := _light(R, Props.ceiling_light(k.root, Vector3(2.9, F2 - SLAB, 3.3), "hall", 1.5, 7.0), true, 0.18)
	_switch(k, Vector3(1.75, F1 + 1.25, 4.375), YAW_NZ, [l])
	_switch(k, Vector3(1.95, F1 + 1.25, 4.375), YAW_NZ, [R["lights"]["porch"]])
	Props.coat_hooks(k.root, Vector3(3.4, F1 + 1.65, 2.155), YAW_PZ)
	Props.boots(k.root, Vector3(3.2, F1, 2.4), 0.0)
	Props.boots(k.root, Vector3(3.7, F1, 2.38), 14.0, Color(0.18, 0.2, 0.3))
	Props.table(k.root, Vector3(3.6, F1, 4.14), 0.0, Vector3(1.0, 0.78, 0.36))
	Props.paper(k.root, Vector3(3.4, F1 + 0.78, 4.14), 12.0, "mail_1.jpg", Vector2(0.24, 0.12))
	Props.paper(k.root, Vector3(3.62, F1 + 0.782, 4.1), -20.0, "mail_2.jpg", Vector2(0.24, 0.12))
	Props.paper(k.root, Vector3(3.85, F1 + 0.78, 4.16), 4.0, "mail_3.jpg", Vector2(0.22, 0.3))
	Props.rug(k.root, Vector3(2.4, F1, 3.3), 0.0, Vector2(2.6, 1.0))
	Props.picture(k.root, Vector3(2.35, F1 + 1.6, 4.375), YAW_NZ, "photo_1.jpg", Vector2(0.4, 0.3))
	Props.picture(k.root, Vector3(5.875, F1 + 1.55, 2.2), YAW_NX, "photo_2.jpg", Vector2(0.3, 0.4), true, -1.5)
	Props.picture(k.root, Vector3(0.845, F1 + 1.55, 1.58), YAW_NX, "photo_3.jpg", Vector2(0.36, 0.28), true, 1.0)
	Props.boots(k.root, Vector3(0.45, F1, 1.5), 80.0, Color(0.25, 0.2, 0.12))


static func _living(k: Kit, R: Dictionary) -> void:
	var brick := Build.mat("brick", Color(0.85, 0.8, 0.78), 1.4)
	var dark := Build.mat("wood_dark", Color(0.8, 0.75, 0.7), 0.9)
	# fireplace on the west wall
	k.box(Vector3(-5.69, (F1 + F2 - SLAB) * 0.5, 1.8), Vector3(0.38, F2 - SLAB - F1, 1.7), brick)
	k.box(Vector3(-5.5, F1 + 0.45, 1.8), Vector3(0.03, 0.8, 0.9), Build.flat(Color(0.015, 0.012, 0.01), 0.95), false)
	k.box(Vector3(-5.25, F1 + 0.03, 1.8), Vector3(0.5, 0.06, 1.9), Build.mat("stone", Color(0.6, 0.6, 0.6), 0.6), false)
	k.box(Vector3(-5.42, F1 + 1.32, 1.8), Vector3(0.3, 0.06, 1.95), dark, false)
	Props.wall_clock(k.root, Vector3(-5.49, F1 + 2.3, 1.8), YAW_PX)
	# shotgun on its rack over the mantel
	for sz in [1.35, 2.25]:
		k.box(Vector3(-5.46, F1 + 1.72, sz), Vector3(0.08, 0.05, 0.03), dark, false)
	var sg := Pickup.make(k.root, Vector3(-5.44, F1 + 1.78, 1.8), "shotgun", "Take the shotgun", Vector3(0.14, 0.2, 1.2))
	Build.loose_box(sg, Vector3(0, 0, 0.08), Vector3(0.035, 0.035, 0.8), Build.flat(Color(0.07, 0.07, 0.08), 0.35, 0.8))
	Build.loose_box(sg, Vector3(0, -0.03, -0.42), Vector3(0.04, 0.11, 0.34), Build.mat("wood_dark", Color(0.7, 0.55, 0.45), 2.0, false), Vector3(8, 0, 0))
	sg.enabled = false
	R["pickups"]["shotgun"] = sg
	var m := Kit.new(k.root, "Mantel", Vector3(-5.42, F1 + 1.35, 1.8), 0.0)
	m.clutter_range = 16.0
	m.box(Vector3(0.02, 0.1, -0.75), Vector3(0.03, 0.2, 0.15), Build.image_mat(Props.GEN + "photo_2.jpg"), false)
	m.cyl(Vector3(0.0, 0.09, 0.7), 0.04, 0.18, Build.flat(Color(0.3, 0.35, 0.3), 0.3), false, Vector3.ZERO, 10)
	m.box(Vector3(0.0, 0.03, 0.4), Vector3(0.09, 0.06, 0.13), Build.flat(Color(0.6, 0.15, 0.1), 0.6), false)          # shell box
	# seating
	var tv := Props.tv(k.root, Vector3(-2.2, F1, -0.17), YAW_PZ)
	R["tv"] = tv
	_light(R, tv["light"], true)
	var tv_use := Interactable.make(k.root, Vector3(-2.2, F1 + 0.8, 0.1), Vector3(0.8, 0.7, 0.2), "Switch the TV off", "TvUse")
	R["use"]["tv"] = tv_use
	Props.couch(k.root, Vector3(-2.2, F1, 2.65), YAW_NZ)
	Props.armchair(k.root, Vector3(-4.5, F1, 3.3), 145.0)
	Props.table(k.root, Vector3(-2.2, F1, 1.45), 0.0, Vector3(1.1, 0.42, 0.55))
	Props.paper(k.root, Vector3(-2.4, F1 + 0.42, 1.45), 14.0, "newspaper.jpg", Vector2(0.4, 0.56))
	Props.mug(k.root, Vector3(-1.85, F1 + 0.42, 1.55), Color(0.75, 0.72, 0.62))
	Props.rug(k.root, Vector3(-2.3, F1, 1.6), 0.0, Vector2(3.2, 2.3))
	Props.bookshelf(k.root, Vector3(-0.22, F1, 0.6), YAW_NX, 1.0, 1.9)
	Props.dresser(k.root, Vector3(-5.6, F1, 0.1), YAW_PX, 1.0)
	Props.picture(k.root, Vector3(-3.0, F1 + 1.65, 4.375), YAW_NZ, "photo_3.jpg", Vector2(0.5, 0.38))
	Props.picture(k.root, Vector3(-0.4, F1 + 1.3, -0.435), YAW_PZ, "drawing_bird.jpg", Vector2(0.3, 0.23), false, -4.0)
	var lamp := _light(R, Props.lamp(k.root, Vector3(-5.35, F1, 4.0), true, "living_lamp", 1.6, 7.0), true, 0.15, 0.5)
	_switch(k, Vector3(-0.065, F1 + 1.25, 2.1), YAW_NX, [lamp])
	# behind the couch
	var hs := HideSpot.make(k.root, Vector3(-2.2, F1, 3.6), 180.0, Vector3(1.6, 0.9, 0.7), "couch", "Hide behind the couch")
	hs.cam_local = Vector3(0.0, 0.72, 0.0)
	hs.yaw_range_deg = 70.0
	hs.pitch_range_deg = 20.0
	hs.peek_dist = 0.9
	hs.exit_local = Vector3(-1.5, 0.0, 0.0)
	R["hides"]["couch"] = hs


static func _mudroom(k: Kit, R: Dictionary) -> void:
	var l := _light(R, Props.ceiling_light(k.root, Vector3(-2.6, F2 - SLAB, -1.9), "mudroom", 1.3, 6.5), false, 0.18)
	_switch(k, Vector3(-0.065, F1 + 1.25, -1.9), YAW_NX, [l])
	_door(k, R, "kitchen_mudroom", Vector3(0, F1, -2.15), 90.0)
	_door(k, R, "living_mudroom", Vector3(-4.95, F1, -0.5), 0.0)
	_door(k, R, "kitchen_hall", Vector3(5.85, F1, 1.0), 180.0)
	_door(k, R, "cellar", Vector3(-1.2, F1, -3.4), 90.0, 0.9, 2.03, "cellar door")
	Props.washer(k.root, Vector3(-5.2, F1, -3.95), YAW_PZ)
	Props.laundry_basket(k.root, Vector3(-5.3, F1, -3.0))
	Props.shelves(k.root, Vector3(-2.4, F1, -0.76), YAW_NZ, 1.8, 1.9, "pantry")
	Props.coat_hooks(k.root, Vector3(-2.9, F1 + 1.65, -3.265), YAW_PZ)
	Props.boots(k.root, Vector3(-3.2, F1, -3.05), 0.0)
	Props.boots(k.root, Vector3(-2.6, F1, -3.08), -10.0, Color(0.15, 0.2, 0.15))
	k.box(Vector3(-0.6, F1 + 0.008, -3.85), Vector3(0.9, 0.016, 0.6), Build.mat("carpet", Color(0.4, 0.36, 0.3), 2.0), false)
	var bat := Pickup.make(k.root, Vector3(-2.0, F1 + 0.74, -0.78), "battery", "Take batteries", Vector3(0.16, 0.1, 0.12))
	Build.loose_box(bat, Vector3.ZERO, Vector3(0.09, 0.04, 0.06), Build.flat(Color(0.75, 0.55, 0.1), 0.5, 0.3))
	R["pickups"]["battery_mudroom"] = bat
	# feed sacks and a broom by the back wall
	var c := Kit.new(k.root, "MudroomClutter", Vector3(0, F1, 0), 0.0)
	c.clutter_range = 16.0
	c.box(Vector3(-5.45, 0.3, -1.3), Vector3(0.5, 0.6, 0.75), Build.image_mat(Props.GEN + "feed_bag.jpg"), false, Vector3(0, 0, 8))
	c.box(Vector3(-5.25, 0.12, -0.95), Vector3(0.75, 0.24, 0.5), Build.image_mat(Props.GEN + "feed_bag.jpg"), false, Vector3(0, 20, 0))
	c.solid(Vector3(-5.4, 0.3, -1.2), Vector3(0.7, 0.6, 0.9))


static func _upstairs(k: Kit, R: Dictionary) -> void:
	var c2 := F3 - SLAB
	# --- hall ---
	var hl := _light(R, Props.ceiling_light(k.root, Vector3(0.0, c2, 0.4), "up_hall", 1.3, 6.5), true, 0.18)
	_switch(k, Vector3(-1.135, F2 + 1.25, 0.55), YAW_PX, [hl])
	Props.rug(k.root, Vector3(-0.2, F2, 2.8), 90.0, Vector2(2.6, 0.9))
	Props.picture(k.root, Vector3(-1.135, F2 + 1.55, -0.2), YAW_PX, "photo_1.jpg", Vector2(0.4, 0.3), true, 1.2)
	Props.table(k.root, Vector3(-0.2, F2, 4.15), 0.0, Vector3(0.8, 0.74, 0.34))
	Props.laundry_basket(k.root, Vector3(-0.8, F2, -3.9))
	# --- parents' bedroom (the barricade room) ---
	_door(k, R, "parents", Vector3(-1.2, F2, 2.0), 90.0, 0.9, 2.03, "bedroom door")
	var bed := Props.bed(k.root, Vector3(-4.85, F2, 3.6), YAW_PX, 1.5, 2.0, "bed_parents")
	R["hides"]["bed_parents"] = bed["hide"]
	Props.nightstand(k.root, Vector3(-5.62, F2, 1.95), YAW_PX)
	var pl := _light(R, Props.lamp(k.root, Vector3(-5.62, F2 + 0.56, 1.95), false, "parents_lamp", 1.3, 6.5), false, 0.15, 0.8)
	_switch(k, Vector3(-1.265, F2 + 1.25, 2.3), YAW_NX, [pl])
	var wr := Props.wardrobe(k.root, Vector3(-4.4, F2, -0.13), YAW_PZ, "wardrobe")
	R["hides"]["wardrobe"] = wr["hide"]
	R["doors"]["wardrobe"] = wr["door"]
	R["dresser"] = Props.dresser(k.root, Vector3(-1.52, F2, 3.5), YAW_NX, 1.2)
	Props.rug(k.root, Vector3(-3.2, F2, 1.6), 90.0, Vector2(2.0, 1.4))
	Props.picture(k.root, Vector3(-3.0, F2 + 1.6, -0.435), YAW_PZ, "photo_2.jpg", Vector2(0.3, 0.4))
	# --- bathroom ---
	_door(k, R, "bath", Vector3(-1.2, F2, -1.05), 90.0, 0.9, 2.03, "bathroom door")
	var tub := Props.bathtub(k.root, Vector3(-4.6, F2, -3.98), YAW_PZ, "tub")
	R["hides"]["tub"] = tub["hide"]
	Props.toilet(k.root, Vector3(-5.55, F2, -1.5), YAW_PX)
	Props.vanity(k.root, Vector3(-3.2, F2, -0.82), YAW_NZ)
	var bl := ElectricLight.make(k.root, Vector3(-3.2, F2 + 2.15, -0.72), Build.FLUORESCENT, 1.2, 6.0, "bath", "house", true)
	bl.add_bulb(0.04, Vector3.ZERO, Build.FLUORESCENT)
	_light(R, bl, false, 0.18, -0.6)
	_switch(k, Vector3(-1.265, F2 + 1.25, -0.85), YAW_NX, [bl])
	k.box(Vector3(-3.6, F2 + 0.008, -2.6), Vector3(0.8, 0.016, 0.5), Build.mat("carpet", Color(0.5, 0.56, 0.58), 2.0), false)
	# --- kids' room (June and Eli) ---
	_door(k, R, "kids", Vector3(1.2, F2, 0.55), 90.0, 0.9, 2.03, "bedroom door")
	var jb := Props.bed(k.root, Vector3(4.88, F2, -3.82), YAW_NX, 1.0, 1.9, "bed_june")
	R["hides"]["bed_june"] = jb["hide"]
	var eb := Props.bed(k.root, Vector3(5.32, F2, -0.08), YAW_NZ, 1.0, 1.9, "bed_eli")
	R["hides"]["bed_eli"] = eb["hide"]
	var kl := _light(R, Props.ceiling_light(k.root, Vector3(3.5, c2, -1.8), "kids", 1.5, 7.0), true, 0.18)
	_switch(k, Vector3(1.265, F2 + 1.25, 0.75), YAW_PX, [kl])
	var nl := ElectricLight.make(k.root, Vector3(3.3, F2 + 0.3, -4.3), Color(1.0, 0.55, 0.25), 0.22, 3.0, "nightlight", "house", false)
	nl.attract = 0.3
	nl.add_bulb(0.03, Vector3.ZERO, Color(1.0, 0.6, 0.3))
	_light(R, nl, true)
	Props.desk(k.root, Vector3(1.56, F2, -2.6), YAW_PX)
	Props.chair(k.root, Vector3(2.15, F2, -2.6), YAW_NX)
	Props.picture(k.root, Vector3(1.265, F2 + 1.45, -2.9), YAW_PX, "drawing_family.jpg", Vector2(0.32, 0.25), false, -3.0)
	Props.picture(k.root, Vector3(1.265, F2 + 1.5, -2.45), YAW_PX, "drawing_tall_man.jpg", Vector2(0.3, 0.38), false, 2.0)
	Props.picture(k.root, Vector3(1.265, F2 + 1.15, -2.2), YAW_PX, "drawing_barn.jpg", Vector2(0.3, 0.23), false, 5.0)
	Props.picture(k.root, Vector3(2.9, F2 + 1.4, -4.375), YAW_PZ, "drawing_bird.jpg", Vector2(0.3, 0.23), false, -2.0)
	Props.toys(k.root, Vector3(2.9, F2, -1.6))
	Props.rug(k.root, Vector3(3.2, F2, -1.8), 90.0, Vector2(2.2, 1.6))
	Props.dresser(k.root, Vector3(2.6, F2, 0.68), YAW_NZ, 1.0)
	Props.bookshelf(k.root, Vector3(1.42, F2, -3.9), YAW_PX, 0.8, 1.2)
	Props.paper(k.root, Vector3(1.6, F2 + 0.74, -2.55), 20.0, "drawing_tall_man.jpg", Vector2(0.3, 0.38))
	# --- box room ---
	_door(k, R, "box", Vector3(1.5, F2, 2.85), -90.0, 0.9, 2.03, "door")
	var xl := _light(R, Props.ceiling_light(k.root, Vector3(3.7, c2, 3.3), "box", 1.1, 6.0, true, Build.TUNGSTEN_DIM, 0.3), false, 0.18)
	_switch(k, Vector3(1.555, F2 + 1.25, 2.55), YAW_PX, [xl])
	Props.crate_stack(k.root, Vector3(5.2, F2, 2.7), 10.0, 3)
	Props.crate_stack(k.root, Vector3(4.5, F2, 2.65), -15.0, 2)
	Props.crate_stack(k.root, Vector3(5.3, F2, 3.5), 25.0, 2)
	Props.shelves(k.root, Vector3(3.2, F2, 2.4), YAW_PZ, 1.6, 1.8, "boxes")
	Props.table(k.root, Vector3(3.0, F2, 4.05), 0.0, Vector3(1.2, 0.74, 0.5))
	Props.chair(k.root, Vector3(3.0, F2, 3.72), YAW_PZ)
	var bh := HideSpot.make(k.root, Vector3(5.35, F2, 4.1), -90.0, Vector3(0.8, 1.0, 0.6), "boxes", "Hide behind the boxes")
	bh.cam_local = Vector3(0.0, 0.8, 0.0)
	bh.yaw_range_deg = 50.0
	bh.peek_dist = 0.4
	bh.exit_local = Vector3(0.0, 0.0, 1.2)
	R["hides"]["boxes"] = bh


static func _attic(k: Kit, R: Dictionary) -> void:
	var planks := Build.mat("planks", Color(0.6, 0.56, 0.5), 0.8)
	k.box(Vector3(1.5, F3 + 1.1, -0.2), Vector3(0.12, 2.2, 0.12), planks)
	var l := _light(R, Props.ceiling_light(k.root, Vector3(-1.0, RIDGE - 0.35, 0.0), "attic", 1.0, 8.0, true, Build.TUNGSTEN_DIM, 0.7), false, 0.12, -0.5)
	_switch(k, Vector3(1.5, F3 + 1.3, -0.135), YAW_PZ, [l])
	# guard rail round the stair opening
	k.box(Vector3(0.2, F3 + 0.45, -1.85), Vector3(0.05, 0.9, 2.8), planks)
	k.box(Vector3(1.2, F3 + 0.45, -1.85), Vector3(0.05, 0.9, 2.8), planks)
	k.box(Vector3(0.7, F3 + 0.45, -3.25), Vector3(1.05, 0.9, 0.05), planks)
	Props.crate_stack(k.root, Vector3(-3.5, F3, 0.6), 12.0, 2)
	Props.crate_stack(k.root, Vector3(-4.3, F3, -0.5), -20.0, 3)
	Props.crate_stack(k.root, Vector3(3.6, F3, 0.8), 30.0, 2)
	Props.crate_stack(k.root, Vector3(4.4, F3, -0.4), 5.0, 2)
	Props.crate_stack(k.root, Vector3(-2.2, F3, -1.4), 40.0, 1)
	# trunk, an old crib under a sheet, a dress form
	var c := Kit.new(k.root, "AtticClutter", Vector3(0, F3, 0), 0.0)
	c.box(Vector3(2.6, 0.25, 1.4), Vector3(0.9, 0.5, 0.5), Build.mat("leather", Color(0.4, 0.3, 0.25), 1.5))
	c.box(Vector3(-1.6, 0.5, 1.6), Vector3(1.2, 1.0, 0.65), Build.mat("fabric", Color(0.8, 0.78, 0.72), 1.5))
	c.cyl(Vector3(-4.9, 0.55, 1.5), 0.03, 1.1, planks)
	c.cyl(Vector3(-4.9, 1.25, 1.5), 0.17, 0.55, Build.mat("fabric", Color(0.6, 0.55, 0.5), 2.0), false, Vector3.ZERO, 10, 0.2)
	var hs := HideSpot.make(k.root, Vector3(-4.6, F3, 0.4), 90.0, Vector3(0.9, 1.0, 0.8), "attic", "Hide behind the boxes")
	hs.cam_local = Vector3(0.0, 0.8, 0.0)
	hs.yaw_range_deg = 50.0
	hs.peek_dist = 0.4
	hs.exit_local = Vector3(0.0, 0.0, 2.2)
	R["hides"]["attic"] = hs
