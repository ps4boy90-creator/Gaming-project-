class_name Waypoints
extends RefCounted
## Hand-authored walk graph for the Mothman (and the family). Deterministic, no navmesh.
## Nodes are named world positions; edges may carry the id of a door that stands on them.
## Outdoor nodes are places it can land on or take off from; perches are places it sits.

var astar := AStar3D.new()
var ids: Dictionary = {}        # name -> astar id
var names: Array[String] = []   # astar id -> name
var pos: Dictionary = {}        # name -> Vector3
var area: Dictionary = {}       # name -> "house" | "cellar" | "upstairs" | "attic" | "barn" | "loft" | "shed" | "out"
var rooms: Dictionary = {}      # name -> true for nodes worth searching (room centres)
var perches: Dictionary = {}    # name -> Vector3 (not part of the walk graph)
var lurks: Array[String] = []   # outdoor names where it may stand and watch
var _doors: Dictionary = {}     # "a|b" -> door id


func add(n: String, p: Vector3, a: String, is_room := false) -> void:
	if ids.has(n):
		push_error("Waypoints: duplicate node " + n)
		return
	var id := names.size()
	ids[n] = id
	names.append(n)
	pos[n] = p
	area[n] = a
	if is_room:
		rooms[n] = true
	astar.add_point(id, p)


func link(a: String, b: String, door := "") -> void:
	if not ids.has(a) or not ids.has(b):
		push_error("Waypoints: link to unknown node %s - %s" % [a, b])
		return
	astar.connect_points(ids[a], ids[b], true)
	if door != "":
		_doors[a + "|" + b] = door
		_doors[b + "|" + a] = door


func has(n: String) -> bool:
	return ids.has(n)


func door_between(a: String, b: String) -> String:
	return String(_doors.get(a + "|" + b, ""))


func is_outdoor(n: String) -> bool:
	return String(area.get(n, "")) == "out"


## Nearest node to a world position. Height differences count triple so a point on the
## floor above is never "nearest". `only_area` restricts the search ("" = any).
func nearest(p: Vector3, only_area := "", outdoor_only := false) -> String:
	var best := ""
	var best_d := INF
	for n in names:
		if only_area != "" and area[n] != only_area:
			continue
		if outdoor_only and area[n] != "out":
			continue
		var q: Vector3 = pos[n]
		var d := Vector2(q.x - p.x, q.z - p.z).length() + absf(q.y - p.y) * 3.0
		if d < best_d:
			best_d = d
			best = n
	return best


## Node names from `a` to `b` inclusive ([] when unreachable).
func path(a: String, b: String) -> Array[String]:
	var out: Array[String] = []
	if not ids.has(a) or not ids.has(b):
		return out
	for id in astar.get_id_path(ids[a], ids[b]):
		out.append(names[id])
	return out


func path_length(p: Array[String]) -> float:
	var d := 0.0
	for i in range(1, p.size()):
		d += (pos[p[i]] as Vector3).distance_to(pos[p[i - 1]])
	return d


func neighbours(n: String) -> Array[String]:
	var out: Array[String] = []
	if ids.has(n):
		for id in astar.get_point_connections(ids[n]):
			out.append(names[id])
	return out


## Room nodes in the given areas, nearest first from `from`.
func rooms_in(areas: Array, from: Vector3) -> Array[String]:
	var out: Array[String] = []
	for n in rooms.keys():
		if areas.has(area[n]):
			out.append(n)
	out.sort_custom(func(a: String, b: String) -> bool:
		return (pos[a] as Vector3).distance_squared_to(from) < (pos[b] as Vector3).distance_squared_to(from))
	return out


## Which structure a world position belongs to: "house", "barn", "shed" or "out".
static func structure_at(p: Vector3) -> String:
	if absf(p.x) < 6.3 and absf(p.z) < 4.8 and p.y < House.RIDGE:
		return "house"
	var b := p - Vector3(Farm.BARN.x, 0, Farm.BARN.y)
	if absf(b.x) < Barn.W + 0.3 and absf(b.z) < Barn.L + 0.3:
		return "barn"
	var s := p - Vector3(Farm.SHED.x, 0, Farm.SHED.y)
	if absf(s.x) < 4.6 and absf(s.z) < 7.2:
		return "shed"
	return "out"


## Areas that make up a structure.
static func areas_of(structure: String) -> Array:
	match structure:
		"house":
			return ["house", "upstairs", "cellar", "attic"]
		"barn":
			return ["barn", "loft"]
		"shed":
			return ["shed"]
	return ["out"]


static func _g(x: float, z: float) -> Vector3:
	return Vector3(x, Terrain.height(x, z), z)


static func build(farm_points: Dictionary) -> Waypoints:
	var w := Waypoints.new()
	var H := House.POINTS
	var F0 := House.F0
	var F1 := House.F1
	var F2 := House.F2

	# ---- ground floor -------------------------------------------------------------
	w.add("porch", H["porch"], "house")
	w.add("front_door", Vector3(1.0, F1, 4.5), "house")
	w.add("entry", Vector3(1.0, F1, 3.4), "house")
	w.add("hall", Vector3(3.0, F1, 3.1), "house", true)
	w.add("hall_e", Vector3(5.4, F1, 2.7), "house")
	w.add("stairs_foot", H["stairs_foot"], "house")
	w.add("kh_door", Vector3(5.4, F1, 1.0), "house")
	w.add("kitchen_e", Vector3(4.9, F1, -0.3), "house")
	w.add("kitchen_ne", Vector3(4.6, F1, -2.6), "house", true)
	w.add("back_door", Vector3(4.8, F1, -4.5), "house")
	w.add("kitchen_n", Vector3(1.9, F1, -2.7), "house", true)
	w.add("km_door", Vector3(0.0, F1, -2.6), "house")
	w.add("mudroom", Vector3(-1.0, F1, -2.3), "house", true)
	w.add("mud_w", Vector3(-4.5, F1, -1.7), "house")
	w.add("lm_door", Vector3(-4.5, F1, -0.5), "house")
	w.add("living_w", Vector3(-4.5, F1, 0.5), "house")
	w.add("living", Vector3(-3.7, F1, 1.5), "house", true)
	w.add("living_n", Vector3(-0.8, F1, 0.75), "house")
	w.add("living_e", Vector3(-0.7, F1, 2.5), "house", true)
	w.add("arch", Vector3(0.0, F1, 3.1), "house")
	w.link("porch", "front_door", "front")
	w.link("front_door", "entry", "front")
	w.link("entry", "hall")
	w.link("entry", "arch")
	w.link("hall", "arch")
	w.link("hall", "hall_e")
	w.link("hall_e", "stairs_foot")
	w.link("stairs_foot", "kh_door", "kitchen_hall")
	w.link("kh_door", "kitchen_e", "kitchen_hall")
	w.link("kitchen_e", "kitchen_ne")
	w.link("kitchen_ne", "back_door", "back")
	w.link("kitchen_ne", "kitchen_n")
	w.link("kitchen_n", "km_door", "kitchen_mudroom")
	w.link("km_door", "mudroom", "kitchen_mudroom")
	w.link("mudroom", "mud_w")
	w.link("mud_w", "lm_door", "living_mudroom")
	w.link("lm_door", "living_w", "living_mudroom")
	w.link("living_w", "living")
	w.link("living_w", "living_n")
	w.link("living_n", "living_e")
	w.link("living_e", "arch")

	# ---- cellar ---------------------------------------------------------------------
	w.add("cellar_door", Vector3(-0.72, F1, -3.88), "house")
	w.add("cellar_stair_top", Vector3(-1.7, F1, -3.88), "cellar")
	w.add("cellar_stair_foot", Vector3(-4.9, F0, -3.88), "cellar")
	w.add("cellar_foot", H["cellar_foot"], "cellar")
	w.add("cellar", H["cellar"], "cellar", true)
	w.add("cellar_furnace", Vector3(-2.8, F0, 2.4), "cellar", true)
	w.add("breaker", Vector3(4.6, F0, 2.6), "cellar", true)
	w.add("cellar_e", Vector3(2.8, F0, -1.5), "cellar")     # round the brick pier
	w.add("bulkhead_in", H["bulkhead_in"], "cellar")
	w.add("bulkhead_door", Vector3(6.0, F0, -1.0), "cellar")
	w.add("bulkhead_steps", Vector3(9.4, -0.2, -1.0), "cellar")
	w.link("mudroom", "cellar_door", "cellar")
	w.link("cellar_door", "cellar_stair_top", "cellar")
	w.link("cellar_stair_top", "cellar_stair_foot")
	w.link("cellar_stair_foot", "cellar_foot")
	w.link("cellar_foot", "cellar")
	w.link("cellar_foot", "cellar_furnace")
	w.link("cellar", "cellar_furnace")
	w.link("cellar", "breaker")
	w.link("cellar", "cellar_e")
	w.link("cellar_e", "bulkhead_in")
	w.link("breaker", "bulkhead_in")
	w.link("bulkhead_in", "bulkhead_door", "bulkhead")
	w.link("bulkhead_door", "bulkhead_steps", "bulkhead")

	# ---- upper floor and attic --------------------------------------------------------
	w.add("stairs_top", H["stairs_top"], "upstairs")
	w.add("up_hall", H["up_hall"], "upstairs", true)
	w.add("up_hall_n", Vector3(0.0, F2, -1.5), "upstairs")
	w.add("up_hall_s", Vector3(0.2, F2, 3.3), "upstairs")
	w.add("parents_door", Vector3(-1.2, F2, 1.55), "upstairs")
	w.add("parents", H["parents"], "upstairs", true)
	w.add("bath_door", Vector3(-1.2, F2, -1.5), "upstairs")
	w.add("bath", H["bath"], "upstairs", true)
	w.add("kids_door", Vector3(1.2, F2, 0.1), "upstairs")
	w.add("kids", H["kids"], "upstairs", true)
	w.add("box_door", Vector3(1.5, F2, 3.3), "upstairs")
	w.add("box", H["box"], "upstairs", true)
	w.add("attic_turn", Vector3(-0.35, F2, -3.9), "upstairs")
	w.add("attic_foot", H["attic_foot"], "upstairs")
	w.add("attic_top", H["attic_top"], "attic")
	w.add("attic", H["attic"], "attic", true)
	w.link("stairs_foot", "stairs_top")
	w.link("stairs_top", "up_hall")
	w.link("stairs_top", "up_hall_s")
	w.link("up_hall", "up_hall_n")
	w.link("up_hall", "up_hall_s")
	w.link("up_hall", "parents_door", "parents")
	w.link("parents_door", "parents", "parents")
	w.link("up_hall_n", "bath_door", "bath")
	w.link("bath_door", "bath", "bath")
	w.link("up_hall", "kids_door", "kids")
	w.link("kids_door", "kids", "kids")
	w.link("up_hall_s", "box_door", "box")
	w.link("box_door", "box", "box")
	w.link("up_hall_n", "attic_turn")
	w.link("attic_turn", "attic_foot")
	w.link("attic_foot", "attic_top")
	w.link("attic_top", "attic")

	# ---- around the house (the ring it stalks along, past the windows) -----------------
	w.add("front_yard", H["front_yard"], "out")
	w.add("porch_steps", Vector3(1.0, 0.25, 7.6), "out")
	w.add("o_se", _g(9.0, 8.5), "out")
	w.add("o_east", _g(13.0, -1.0), "out")
	w.add("bulkhead_out", H["bulkhead_out"], "out")
	w.add("o_ne", _g(9.0, -9.0), "out")
	w.add("back_door_out", H["back_door_out"], "out")
	w.add("back_stoop", Vector3(4.8, 0.3, -5.5), "out")
	w.add("o_north", _g(-2.0, -9.0), "out")
	w.add("o_nw", _g(-9.5, -8.0), "out")
	w.add("o_west", _g(-10.0, 0.5), "out")
	w.add("o_sw", _g(-9.0, 8.5), "out")
	w.link("porch", "porch_steps")
	w.link("porch_steps", "front_yard")
	w.link("front_yard", "o_se")
	w.link("o_se", "o_east")
	w.link("o_east", "bulkhead_out")
	w.link("bulkhead_out", "bulkhead_steps")
	w.link("o_east", "o_ne")
	w.link("o_ne", "back_door_out")
	w.link("back_door_out", "back_stoop")
	w.link("back_stoop", "back_door", "back")
	w.link("back_door_out", "o_north")
	w.link("o_north", "o_nw")
	w.link("o_nw", "o_west")
	w.link("o_west", "o_sw")
	w.link("o_sw", "front_yard")

	# ---- farm -----------------------------------------------------------------------
	var P := farm_points
	for n in ["yard", "clothesline", "duke_watch", "well", "corn_edge", "pond_shore", "pasture",
			"drive_start", "drive_60", "drive_120", "drive_180", "drive_240", "drive_300", "drive_360",
			"gate_in", "gate_out", "road", "silo_base", "paddock", "paddock_gate", "shed_front",
			"coop_gate", "barn_yard", "barn_door_out", "barn_north_out", "barn_side_out"]:
		w.add(n, P[n], "out")
	for n in ["barn_door_in", "barn_side_in"]:
		w.add(n, P[n], "barn")
	for n in ["barn_aisle", "barn_aisle_n", "barn_bench", "barn_stall_far", "barn_stall_mid", "barn_stall_near"]:
		w.add(n, P[n], "barn", true)
	w.add("coop_east", _g(29.5, -4.0), "out")       # round the corner of the hen run
	w.add("barn_sw", _g(Farm.BARN.x - Barn.W - 1.2, Farm.BARN.y + Barn.L + 1.2), "out")
	w.add("barn_aisle_mid", (P["barn_aisle"] as Vector3) + Vector3(0, 0, -3.5), "barn")
	w.add("barn_stairs_foot", P["barn_stairs_foot"], "barn")
	w.add("barn_stairs_top", P["barn_stairs_top"], "loft")
	w.add("barn_loft", P["barn_loft"], "loft", true)
	w.add("barn_loft_west", P["barn_loft_west"], "loft", true)
	w.add("barn_roost", P["barn_roost"], "loft", true)
	w.add("shed_in", P["shed_in"], "shed", true)
	w.add("shed_walt", P["shed_walt"], "shed", true)
	w.link("front_yard", "drive_start")
	w.link("front_yard", "yard")
	w.link("o_se", "yard")
	w.link("yard", "clothesline")
	w.link("clothesline", "o_east")
	w.link("o_ne", "duke_watch")
	w.link("duke_watch", "coop_gate")
	w.link("duke_watch", "barn_yard")
	w.link("coop_gate", "coop_east")
	w.link("coop_east", "barn_yard")
	w.link("clothesline", "coop_gate")
	w.link("barn_yard", "barn_door_out")
	w.link("barn_door_out", "barn_door_in")
	w.link("barn_door_in", "barn_aisle")
	w.link("barn_door_in", "barn_bench")
	w.link("barn_door_in", "barn_side_in")
	w.link("barn_side_in", "barn_side_out", "barn_side")
	w.link("barn_side_out", "barn_sw")
	w.link("barn_sw", "barn_yard")
	w.link("barn_aisle", "barn_bench")
	w.link("barn_aisle", "barn_stairs_foot")
	w.link("barn_aisle", "barn_aisle_mid")
	w.link("barn_aisle_mid", "barn_aisle_n")
	w.link("barn_aisle", "barn_stall_near", "stall_near")
	w.link("barn_aisle_mid", "barn_stall_mid", "stall_mid")
	w.link("barn_aisle_n", "barn_stall_far", "stall_far")
	w.link("barn_aisle_n", "barn_north_out")
	w.link("barn_north_out", "paddock")
	w.link("paddock", "paddock_gate")
	w.link("paddock_gate", "duke_watch")
	w.link("paddock", "silo_base")
	w.link("barn_stairs_foot", "barn_stairs_top")
	w.link("barn_stairs_top", "barn_loft")
	w.link("barn_loft", "barn_loft_west")
	w.link("barn_loft_west", "barn_roost")
	w.link("o_north", "well")
	w.link("o_nw", "well")
	w.link("well", "corn_edge")
	w.link("o_west", "shed_front")
	w.link("o_sw", "shed_front")
	w.link("shed_front", "shed_in")
	w.link("shed_in", "shed_walt")
	w.link("o_sw", "pasture")
	w.link("o_se", "pond_shore")
	w.link("drive_start", "drive_60")
	w.link("drive_60", "drive_120")
	w.link("drive_120", "drive_180")
	w.link("drive_180", "drive_240")
	w.link("drive_240", "drive_300")
	w.link("drive_300", "drive_360")
	w.link("drive_360", "gate_in")
	w.link("gate_in", "gate_out", "stock_gate")
	w.link("gate_out", "road")

	# ---- perches (it flies to these; they are never walked to) -------------------------
	var barn_o := Vector3(Farm.BARN.x, Terrain.pad_height("barn"), Farm.BARN.y)
	w.perches["silo_top"] = P["silo_top"]
	w.perches["barn_ridge"] = barn_o + Vector3(0, Barn.RIDGE + 0.05, Barn.L - 1.2)
	w.perches["barn_ridge_n"] = barn_o + Vector3(0, Barn.RIDGE + 0.05, -Barn.L + 1.5)
	w.perches["barn_perch"] = P["barn_perch"]
	# the west end of the ridge, over the gable: from the middle of the roof the eaves and
	# the gable peaks hide it from most of the yard
	w.perches["house_ridge"] = Vector3(House.X0 + 0.7, House.RIDGE + 0.27, 0.0)
	w.perches["porch_roof"] = Vector3(-1.5, House.F1 + 2.85, 5.9)
	w.perches["shed_roof"] = Vector3(Farm.SHED.x, Terrain.pad_height("shed") + 3.9, Farm.SHED.y)
	w.perches["well_figure"] = P["well_figure"]
	# just inside the first rows at the field's south-east corner: eyes between the stalks
	w.perches["corn_glint"] = _g(Terrain.CORN_STANDING_X1 - 0.9, Terrain.CORN[3] - 1.1)
	# the back yard under June's window, and the kitchen's east window (story perches)
	w.perches["window_watch"] = _g(3.0, -17.0)
	w.perches["kitchen_window"] = _g(House.X1 + 0.85, -2.15)
	w.perches["tree_line_n"] = _g(6.0, Farm.BOUND_N + 3.0)
	w.perches["tree_line_w"] = _g(Farm.BOUND_W + 3.0, -6.0)
	w.perches["pasture_far"] = _g(-48.0, 44.0)
	w.perches["pond_far"] = _g(Terrain.POND.x + 9.5, Terrain.POND.y + 4.0)
	var poles: Array = P.get("poles", [])
	for i in poles.size():
		w.perches["pole_%d" % i] = (poles[i] as Vector3) + Vector3(0, 8.35, 0)
	w.lurks.assign(["well_figure", "corn_glint", "tree_line_n", "tree_line_w", "pasture_far", "pond_far",
		"barn_ridge", "silo_top", "shed_roof"])
	return w
