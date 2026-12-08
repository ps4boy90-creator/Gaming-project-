extends Node
## Walkability audit.
##  1. Static map: for every cell of a zone, every surface the player's capsule fits on.
##  2. Reach: flood fill from a seed over neighbours no more than a step apart.
##  3. Sweep: the real controller walks every row and column of the reachable map, both
##     ways, and every place it stalls, is pushed aside or drops is recorded.
## Maps go to build/walk/<zone>_<level>.png (green = reachable, orange = fits but cannot be
## reached, dark red = floor the capsule does not fit on, magenta = the controller could
## not cross, cyan = pushed aside or dropped, yellow = a gap a thin person would get
## through but the player does not, light blue = passable but tighter than a doorway).
## The log lists the findings.
## `--zones=a,b` limits the run; `--static` skips the sweep.

const OUT := "res://build/walk/"
const STEP := 0.26
const MAXHITS := 16
const C_REACH := Color8(52, 128, 74)
const C_POCKET := Color8(235, 150, 40)
const C_TOP := Color8(96, 88, 60)
const C_BLOCK := Color8(84, 36, 36)
const C_STALL := Color8(255, 40, 255)
const C_DROP := Color8(60, 220, 255)
const C_GAP := Color8(250, 235, 60)
const C_PINCH := Color8(120, 200, 255)
## A passage whose free width for the body's centre is this or less is tighter than a door.
const PINCH := 0.2
## A person turned sideways: gaps this fits through but the player does not are worth a look.
const THIN_R := 0.17

var h: Node
var p: Player
var space: PhysicsDirectSpaceState3D
var cap: CapsuleShape3D
var thin_cap: CapsuleShape3D
var findings := 0


func zones() -> Array:
	var w: Node = Game.world
	var barn := Farm.BARN
	return [
		{"name": "house", "x0": -9.0, "z0": -8.0, "nx": 144, "nz": 144, "cell": 0.125, "rel": false, "top": 10.0, "bot": -3.0,
			"seed": w.call("point", "living"), "scale": 4, "sweep": true,
			"bands": [["cellar", -3.0, House.F1 - 0.4], ["ground", House.F1 - 0.4, House.F2 - 0.4],
				["upper", House.F2 - 0.4, House.F3 - 0.4], ["attic", House.F3 - 0.4, 20.0]]},
		{"name": "barn", "x0": barn.x - 9.0, "z0": barn.y - 12.0, "nx": 144, "nz": 192, "cell": 0.125, "rel": true, "top": 9.5, "bot": -1.0,
			"seed": w.call("point", "barn_door_in"), "scale": 4, "sweep": true,
			"bands": [["ground", -1.0, 2.0], ["loft", 2.0, 20.0]]},
		{"name": "shed", "x0": Farm.SHED.x - 9.0, "z0": Farm.SHED.y - 9.0, "nx": 144, "nz": 144, "cell": 0.125, "rel": true, "top": 3.0, "bot": -1.0,
			"seed": w.call("point", "shed_in"), "scale": 4, "sweep": true, "bands": [["ground", -1.0, 20.0]]},
		{"name": "coop", "x0": Farm.COOP.x - 6.0, "z0": Farm.COOP.y - 6.0, "nx": 96, "nz": 96, "cell": 0.125, "rel": true, "top": 3.0, "bot": -1.0,
			"seed": w.call("point", "coop_gate"), "scale": 4, "sweep": true, "bands": [["ground", -1.0, 20.0]]},
		{"name": "yard", "x0": -46.0, "z0": -56.0, "nx": 204, "nz": 184, "cell": 0.5, "rel": true, "top": 3.0, "bot": -1.0,
			"seed": w.call("point", "yard"), "scale": 4, "sweep": true, "speed": 2.0, "bands": [["ground", -1.0, 20.0]]},
		{"name": "farm", "x0": -78.0, "z0": -83.0, "nx": 156, "nz": 160, "cell": 1.0, "rel": true, "top": 3.0, "bot": -1.0,
			"seed": w.call("point", "yard"), "scale": 4, "sweep": false, "bands": [["ground", -1.0, 20.0]]},
		{"name": "lane", "x0": -16.0, "z0": 68.0, "nx": 80, "nz": 704, "cell": 0.5, "rel": true, "top": 3.0, "bot": -1.0,
			"seed": w.call("point", "drive_120"), "scale": 2, "sweep": false, "bands": [["ground", -1.0, 20.0]]},
	]


func run(harness: Node) -> void:
	h = harness
	print("[autoplay] --- walk ---")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	Game.reset_run()
	await h.load_scene(Game.SCENE_WORLD)
	p = Game.player
	space = p.get_world_3d().direct_space_state
	cap = CapsuleShape3D.new()
	cap.radius = Player.RADIUS - 0.015
	cap.height = Player.HEIGHT_STAND - 0.06
	thin_cap = CapsuleShape3D.new()
	thin_cap.radius = THIN_R
	thin_cap.height = Player.HEIGHT_STAND - 0.06
	var only := String(Game.args.get("zones", ""))
	if only == "" or "doors" in only.split(","):
		await _doors()
	# every door open: a closed door is a decision, an open one that blocks is a bug
	for d in Game.world.find_children("*", "Door", true, false):
		var door := d as Door
		door.locked = false
		door.snap(true, float(door.fixed_swing) if door.fixed_swing != 0 else float(Game.args.get("swing", "1")))
	p.teleport(Game.world.call("point", "yard") + Vector3(0, 0.1, 0), 0.0)
	await h.physics(10)
	if Game.args.has("probe"):
		var pr := String(Game.args["probe"]).split(",")
		var a := Vector3(float(pr[0]), 0, float(pr[1]))
		var b := Vector3(float(pr[2]), 0, float(pr[3]))
		for i in 41:
			var q := a.lerp(b, float(i) / 40.0)
			var line := ""
			for c in _column(q.x, q.z, 10.0, -3.0):
				line += "  %.2f%s%s" % [float(c[0]), "+" if bool(c[1]) else "-", "t" if bool(c[3]) else ""]
			print("[walk] probe (%.2f, %.2f):%s" % [q.x, q.z, line])
		return
	for z in zones():
		if only != "" and not (String(z["name"]) in only.split(",")):
			continue
		await _zone(z)
	h.check(true, "walk audit finished: %d findings (see build/walk/)" % findings)


# ---------------------------------------------------------------- doors

## A door that swings into the player, or shuts on them, must never leave them stuck.
func _doors() -> void:
	var n := 0
	var bad := 0
	for dn in Game.world.find_children("*", "Door", true, false):
		var d := dn as Door
		var was_locked := d.locked
		var was_open := d.is_open
		d.locked = false
		var yaw: float = d._base_yaw + d.get_parent_node_3d().global_rotation.y
		var axis := Vector3(1, 0, 0).rotated(Vector3.UP, yaw)
		var nrm := Vector3(0, 0, 1).rotated(Vector3.UP, yaw)
		var mid := d.global_position + axis * d.width * 0.5
		for side: float in [1.0, -1.0]:
			# opened from the far side while the player stands right in front of it
			d.snap(false)
			await h.physics(2)
			var stand := _floor_at(mid + nrm * side * 0.5, d.global_position.y)
			if stand.y > -90.0:
				p.teleport(stand + Vector3(0, 0.04, 0), 0.0)
				await h.physics(4)
				d.set_open(true, mid - nrm * side, false, true)
				await h.physics(90)
				n += 1
				if not await _can_leave():
					bad += 1
					findings += 1
					print("[walk] DOOR %s TRAPS the player when opened from the other side (stood at %s, now %s)" % [d.door_id, _v(stand), _v(p.global_position)])
			# shut while the player stands in the arc of the open leaf
			for swing: float in [1.0, -1.0]:
				if d.fixed_swing != 0 and float(d.fixed_swing) != swing:
					continue
				d.snap(true, swing)
				await h.physics(2)
				var ang := deg_to_rad(d.open_angle_deg) * swing * 0.5
				var arc := d.global_position + axis.rotated(Vector3.UP, ang) * d.width * 0.62
				var st2 := _floor_at(arc, d.global_position.y)
				if st2.y < -90.0:
					continue
				p.teleport(st2 + Vector3(0, 0.04, 0), 0.0)
				await h.physics(4)
				d.set_open(false, Vector3.ZERO, false, true)
				await h.physics(90)
				n += 1
				if not await _can_leave():
					bad += 1
					findings += 1
					print("[walk] DOOR %s TRAPS the player when shut on them (stood at %s, now %s)" % [d.door_id, _v(st2), _v(p.global_position)])
		d.snap(was_open)
		d.locked = was_locked
	print("[walk] doors: %d cases, %d trap the player" % [n, bad])


## The floor under a point (near height y) if the player fits there, else y = -99.
func _floor_at(pos: Vector3, y: float) -> Vector3:
	var rq := PhysicsRayQueryParameters3D.new()
	rq.collision_mask = 1
	rq.from = Vector3(pos.x, y + 1.0, pos.z)
	rq.to = Vector3(pos.x, y - 1.0, pos.z)
	var hit := space.intersect_ray(rq)
	if hit.is_empty():
		return Vector3(pos.x, -99.0, pos.z)
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = cap
	sq.collision_mask = 1
	var fy: float = (hit["position"] as Vector3).y
	sq.transform = Transform3D(Basis.IDENTITY, Vector3(pos.x, fy + 0.05 + cap.height * 0.5, pos.z))
	if not space.intersect_shape(sq, 1).is_empty():
		return Vector3(pos.x, -99.0, pos.z)
	return Vector3(pos.x, fy, pos.z)


## Can the player get half a metre away from where they are, in any direction?
func _can_leave() -> bool:
	var from := p.global_position
	p.control_locked = false
	Input.action_press("move_forward")
	var ok := false
	for i in 8:
		p.yaw = float(i) * PI * 0.25
		p.pitch = 0.0
		p._apply_look()
		for f in 45:
			await get_tree().physics_frame
			if Vector2(p.global_position.x - from.x, p.global_position.z - from.z).length() > 0.5:
				ok = true
				break
		if ok:
			break
	Input.action_release("move_forward")
	await h.physics(2)
	return ok


# ---------------------------------------------------------------- static map

func _col_x(z: Dictionary, ix: int) -> float:
	return float(z["x0"]) + (float(ix) + 0.5) * float(z["cell"])


func _col_z(z: Dictionary, iz: int) -> float:
	return float(z["z0"]) + (float(iz) + 0.5) * float(z["cell"])


## Every surface in the column: [y, fits, is_lowest, a thin person fits]
func _column(x: float, zz: float, top: float, bot: float) -> Array:
	var out: Array = []
	var y := top
	var rq := PhysicsRayQueryParameters3D.new()
	rq.collision_mask = 1
	for i in MAXHITS:
		rq.from = Vector3(x, y, zz)
		rq.to = Vector3(x, bot, zz)
		var hit := space.intersect_ray(rq)
		if hit.is_empty():
			break
		var hp: Vector3 = hit["position"]
		var n: Vector3 = hit["normal"]
		if n.y > 0.68:
			# at the foot of a ramp the body rides up a little: try a few heights
			var fits := false
			var thin_fits := false
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.collision_mask = 1
			for shp in [cap, thin_cap]:
				sq.shape = shp
				var base: float = hp.y + shp.radius * (1.0 / n.y - 1.0) + 0.035 + shp.height * 0.5
				for extra in [0.0, 0.07, 0.14, 0.21]:
					sq.transform = Transform3D(Basis.IDENTITY, Vector3(x, base + extra, zz))
					if space.intersect_shape(sq, 1).is_empty():
						if shp == cap:
							fits = true
						thin_fits = true
						break
				if fits:
					break
			out.append([hp.y, fits, false, thin_fits])
		y = hp.y - 0.04
		if y <= bot:
			break
	if not out.is_empty():
		out[out.size() - 1][2] = true
	return out


func _zone(z: Dictionary) -> void:
	var nx := int(z["nx"])
	var nz := int(z["nz"])
	var cell := float(z["cell"])
	var zname := String(z["name"])
	var t0 := Time.get_ticks_msec()
	# nodes: key (ix, iz, slot) -> y ; cols: per column the list of surfaces
	var cols: Array = []
	cols.resize(nx * nz)
	var nodes := {}
	for iz in nz:
		for ix in nx:
			var x := _col_x(z, ix)
			var zz := _col_z(z, iz)
			var ty := Terrain.height(x, zz) if bool(z["rel"]) else 0.0
			var c := _column(x, zz, ty + float(z["top"]), ty + float(z["bot"]))
			cols[ix + iz * nx] = c
			for s in c.size():
				if bool(c[s][1]):
					nodes[Vector3i(ix, iz, s)] = float(c[s][0])
	# reach
	var seed_pos: Vector3 = z["seed"]
	var start := _nearest(z, nodes, seed_pos)
	var reach := {}
	if start.z >= 0:
		reach[start] = true
		var queue: Array = [start]
		while not queue.is_empty():
			var cur: Vector3i = queue.pop_back()
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				for nb in _links(nodes, cols, nx, nz, cur, d):
					if not reach.has(nb):
						reach[nb] = true
						queue.append(nb)
	print("[walk] %s: %d columns, %d standable, %d reachable from %s (%d ms)" % [zname, nx * nz, nodes.size(), reach.size(), seed_pos, Time.get_ticks_msec() - t0])
	_pockets(z, nodes, cols, reach)
	# leaving a hiding place must put the player on floor that leads somewhere
	for hn in Game.world.find_children("*", "HideSpot", true, false):
		var hs := hn as HideSpot
		var e := hs.exit_global()
		var ix := int(floor((e.x - float(z["x0"])) / cell))
		var iz := int(floor((e.z - float(z["z0"])) / cell))
		if ix < 0 or iz < 0 or ix >= nx or iz >= nz or cell > 0.2:
			continue
		var ok := false
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				for si in 8:
					var key := Vector3i(ix + dx, iz + dz, si)
					if reach.has(key) and absf(float(nodes[key]) - e.y) < 0.5:
						ok = true
		if not ok:
			findings += 1
			print("[walk] %s HIDE EXIT %s at %s is not on reachable floor" % [zname, hs.spot_id, _v(e)])
	var gaps := _gaps(z, nodes, cols, reach, start)
	var pinch := _pinches(z, nodes, cols, reach)
	var marks: Array = []
	if bool(z["sweep"]) and not Game.args.has("static"):
		marks = await _sweep(z, nodes, cols, reach)
	_draw(z, nodes, cols, reach, marks, gaps, pinch)


func _nearest(z: Dictionary, nodes: Dictionary, pos: Vector3) -> Vector3i:
	var best := Vector3i(0, 0, -1)
	var bd := INF
	for k in nodes.keys():
		var key: Vector3i = k
		var d := Vector3(_col_x(z, key.x), float(nodes[key]), _col_z(z, key.y)).distance_to(pos)
		if d < bd:
			bd = d
			best = key
	return best if bd < 2.0 else Vector3i(0, 0, -1)


## The node in the next column (direction d) within a step of this one. Where there are
## two (the foot of a ramp and the floor under it) the higher one: the body rides up.
func _link(nodes: Dictionary, cols: Array, nx: int, nz: int, cur: Vector3i, d: Vector2i) -> Vector3i:
	var all := _links(nodes, cols, nx, nz, cur, d)
	return all[0] if not all.is_empty() else Vector3i(0, 0, -1)


## Every node in the next column within a step of this one, highest first.
func _links(nodes: Dictionary, cols: Array, nx: int, nz: int, cur: Vector3i, d: Vector2i) -> Array:
	var out: Array = []
	var ix := cur.x + d.x
	var iz := cur.y + d.y
	if ix < 0 or iz < 0 or ix >= nx or iz >= nz:
		return out
	var y: float = nodes[cur]
	var c: Array = cols[ix + iz * nx]
	for s in c.size():
		if bool(c[s][1]) and absf(float(c[s][0]) - y) <= STEP:
			out.append(Vector3i(ix, iz, s))
	return out


## Like _link, but over surfaces a thin person fits on.
func _thin_link(cols: Array, nx: int, nz: int, cur: Vector3i, d: Vector2i) -> Vector3i:
	var ix := cur.x + d.x
	var iz := cur.y + d.y
	if ix < 0 or iz < 0 or ix >= nx or iz >= nz:
		return Vector3i(0, 0, -1)
	var y := float(cols[cur.x + cur.y * nx][cur.z][0])
	var c: Array = cols[ix + iz * nx]
	var best := -1
	var bd := STEP
	for s in c.size():
		if not bool(c[s][3]):
			continue
		var dy := absf(float(c[s][0]) - y)
		if dy <= bd:
			bd = dy
			best = s
	return Vector3i(ix, iz, best)


## Gaps: surfaces a thin person reaches from the seed where the player does not fit, more
## than one cell away from anywhere the player can stand (so not just the rim of a wall).
func _gaps(z: Dictionary, nodes: Dictionary, cols: Array, reach: Dictionary, start: Vector3i) -> Dictionary:
	var nx := int(z["nx"])
	var nz := int(z["nz"])
	var cell := float(z["cell"])
	var out := {}
	if start.z < 0:
		return out
	var four := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var thin := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var cur: Vector3i = queue.pop_back()
		for d in four:
			var nb := _thin_link(cols, nx, nz, cur, d)
			if nb.z >= 0 and not thin.has(nb):
				thin[nb] = true
				queue.append(nb)
	var rim := int(ceil((Player.RADIUS - THIN_R) / cell)) + 1
	for k in thin.keys():
		var key: Vector3i = k
		if nodes.has(key):
			continue
		var y := float(cols[key.x + key.y * nx][key.z][0])
		var near := false
		for dz in range(-rim, rim + 1):
			for dx in range(-rim, rim + 1):
				var ix := key.x + dx
				var iz := key.y + dz
				if ix < 0 or iz < 0 or ix >= nx or iz >= nz:
					continue
				var c: Array = cols[ix + iz * nx]
				for si in c.size():
					if bool(c[si][1]) and absf(float(c[si][0]) - y) <= STEP * 2.0:
						near = true
				if near:
					break
			if near:
				break
		if not near:
			out[key] = true
	# cluster and report
	var seen := {}
	for k in out.keys():
		if seen.has(k):
			continue
		var comp: Array = [k]
		seen[k] = true
		var i := 0
		var sum := Vector3.ZERO
		var lo := Vector2(INF, INF)
		var hi := -lo
		while i < comp.size():
			var cur: Vector3i = comp[i]
			i += 1
			var pos := Vector3(_col_x(z, cur.x), float(cols[cur.x + cur.y * nx][cur.z][0]), _col_z(z, cur.y))
			sum += pos
			lo = lo.min(Vector2(pos.x, pos.z))
			hi = hi.max(Vector2(pos.x, pos.z))
			for dz in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					for si in 4:
						var nb := Vector3i(cur.x + dx, cur.y + dz, si)
						if out.has(nb) and not seen.has(nb):
							seen[nb] = true
							comp.append(nb)
		if comp.size() >= 3:
			findings += 1
			var c := sum / float(comp.size())
			print("[walk] %s GAP x %.2f..%.2f z %.2f..%.2f y %.2f (%d cells): a thin person fits, the player does not" % [
				z["name"], lo.x, hi.x, lo.y, hi.y, c.y, comp.size()])
	return out


## Reachable cells in a passage narrower than a doorway: blocked on both sides, across x or
## across z, with no more than PINCH of room for the body's centre between.
func _pinches(z: Dictionary, nodes: Dictionary, cols: Array, reach: Dictionary) -> Dictionary:
	var nx := int(z["nx"])
	var nz := int(z["nz"])
	var cell := float(z["cell"])
	var out := {}
	if cell > 0.2:
		return out
	var most := int(floor(PINCH / cell + 0.001))
	for k in reach.keys():
		var key: Vector3i = k
		for axis in [Vector2i(1, 0), Vector2i(0, 1)]:
			var width := 1
			var closed := true
			for sgn in [1, -1]:
				var cur := key
				var open_end := true
				for i in most + 1:
					var nb := _link(nodes, cols, nx, nz, cur, axis * sgn)
					if nb.z < 0 or not reach.has(nb):
						open_end = false
						break
					cur = nb
					width += 1
				if open_end:
					closed = false
			if closed and width <= most:
				out[key] = true
	# report clusters
	var seen := {}
	for k in out.keys():
		if seen.has(k):
			continue
		var comp: Array = [k]
		seen[k] = true
		var i := 0
		var lo := Vector3(INF, INF, INF)
		var hi := -lo
		while i < comp.size():
			var cur: Vector3i = comp[i]
			i += 1
			var pos := Vector3(_col_x(z, cur.x), float(nodes[cur]), _col_z(z, cur.y))
			lo = lo.min(pos)
			hi = hi.max(pos)
			for dz in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					for si in 6:
						var nb := Vector3i(cur.x + dx, cur.y + dz, si)
						if out.has(nb) and not seen.has(nb) and absf(float(nodes[nb]) - float(nodes[cur])) <= STEP:
							seen[nb] = true
							comp.append(nb)
		if comp.size() >= 3:
			findings += 1
			print("[walk] %s PINCH x %.2f..%.2f z %.2f..%.2f y %.2f (%d cells): tighter than a doorway" % [
				z["name"], lo.x, hi.x, lo.z, hi.z, lo.y, comp.size()])
	return out


## Places the capsule fits, at floor level, that cannot be reached.
func _pockets(z: Dictionary, nodes: Dictionary, cols: Array, reach: Dictionary) -> void:
	var nx := int(z["nx"])
	var nz := int(z["nz"])
	var cell := float(z["cell"])
	var seen := {}
	for k in nodes.keys():
		var key: Vector3i = k
		if reach.has(key) or seen.has(key):
			continue
		var comp: Array = [key]
		seen[key] = true
		var i := 0
		var floorish := 0
		var sum := Vector3.ZERO
		while i < comp.size():
			var cur: Vector3i = comp[i]
			i += 1
			var c: Array = cols[cur.x + cur.y * nx]
			if bool(c[cur.z][2]) or (cur.z + 1 < c.size() and float(c[cur.z][0]) - float(c[cur.z + 1][0]) > 1.6):
				floorish += 1
			sum += Vector3(_col_x(z, cur.x), float(nodes[cur]), _col_z(z, cur.y))
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				for nb in _links(nodes, cols, nx, nz, cur, d):
					if not seen.has(nb) and not reach.has(nb):
						seen[nb] = true
						comp.append(nb)
		var area := float(comp.size()) * cell * cell
		if floorish * 2 >= comp.size() and area >= 0.25:
			findings += 1
			print("[walk] %s POCKET %.2f m2 at %s (floor level, fits, not reachable)" % [z["name"], area, _v(sum / float(comp.size()))])


func _v(v: Vector3) -> String:
	return "(%.2f, %.2f, %.2f)" % [v.x, v.y, v.z]


# ---------------------------------------------------------------- sweep

func _sweep(z: Dictionary, nodes: Dictionary, cols: Array, reach: Dictionary) -> Array:
	var nx := int(z["nx"])
	var nz := int(z["nz"])
	var cell := float(z["cell"])
	var marks: Array = []
	var t0 := Time.get_ticks_msec()
	var frames := 0
	p.control_locked = false
	p.speed_scale = float(z.get("speed", 1.0))
	var speed := Player.WALK_SPEED * p.speed_scale
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var dir := Vector3(d.x, 0, d.y)
		var yaw_deg := rad_to_deg(atan2(-dir.x, -dir.z))
		for k in reach.keys():
			var first: Vector3i = k
			var back := _link(nodes, cols, nx, nz, first, -d)
			if back.z >= 0 and reach.has(back):
				continue
			# the run of linked nodes from here
			var chain: Array = [first]
			while true:
				var nb := _link(nodes, cols, nx, nz, chain[chain.size() - 1], d)
				if nb.z < 0 or not reach.has(nb):
					break
				chain.append(nb)
			if chain.size() < 2:
				continue
			var i := 0
			while i < chain.size() - 1:
				# walk from node i as far as it goes
				var a: Vector3i = chain[i]
				var pa := Vector3(_col_x(z, a.x), float(nodes[a]), _col_z(z, a.y))
				p.velocity = Vector3.ZERO
				p.teleport(pa + Vector3(0, 0.04, 0), yaw_deg)
				await h.physics(3)
				frames += 3
				Input.action_press("move_forward")
				var stuck := 0
				var best_along := 0.0
				var result := ""
				var at := i
				while true:
					var rel := p.global_position - pa
					var along := rel.dot(dir)
					at = i + int(floor(along / cell + 0.5))
					if at >= chain.size() - 1:
						at = chain.size() - 1
						break
					at = maxi(at, i)
					var here: Vector3i = chain[at]
					var side := absf(rel.x * dir.z) + absf(rel.z * dir.x)
					var want_y: float = nodes[here]
					var nxt: Vector3i = chain[at + 1]
					var lo := minf(want_y, float(nodes[nxt])) - 0.3
					var hi := maxf(want_y, float(nodes[nxt])) + 0.3
					if side > 0.2:
						result = "aside"
						break
					if p.global_position.y < lo or p.global_position.y > hi:
						result = "drop"
						break
					if along > best_along + 0.004:
						best_along = along
						stuck = 0
					else:
						stuck += 1
						if stuck > int(26.0 / p.speed_scale):
							result = "stall"
							break
					# steer at the centre line a little ahead
					var aim := pa + dir * (along + 0.6)
					var dv := aim - p.global_position
					p.yaw = atan2(-dv.x, -dv.z)
					p.pitch = 0.0
					p._apply_look()
					await get_tree().physics_frame
					frames += 1
				Input.action_release("move_forward")
				if result == "":
					break
				var b: Vector3i = chain[at]
				var c: Vector3i = chain[at + 1]
				var pb := Vector3(_col_x(z, b.x), float(nodes[b]), _col_z(z, b.y))
				var dy := float(nodes[c]) - float(nodes[b])
				marks.append({"pos": pb, "dir": d, "kind": result, "dy": dy, "at": p.global_position})
				i = at + 1
	Input.action_release("move_forward")
	p.speed_scale = 1.0
	print("[walk] %s sweep: %d frames, %d ms, %d marks" % [z["name"], frames, Time.get_ticks_msec() - t0, marks.size()])
	_report(z, marks)
	return marks


## Cluster the marks into places and print them, biggest first.
func _report(z: Dictionary, marks: Array) -> void:
	var cell := float(z["cell"])
	var left := marks.duplicate()
	var groups: Array = []
	while not left.is_empty():
		var g: Array = [left.pop_back()]
		var i := 0
		while i < g.size():
			var j := left.size() - 1
			while j >= 0:
				if (left[j]["pos"] as Vector3).distance_to(g[i]["pos"]) <= cell * 1.5:
					g.append(left[j])
					left.remove_at(j)
				j -= 1
			i += 1
		groups.append(g)
	groups.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
	for g in groups:
		var lo := Vector3(INF, INF, INF)
		var hi := -lo
		var kinds := {}
		var dys: Array = []
		var dirs := {}
		for m in g:
			var mp: Vector3 = m["pos"]
			lo = lo.min(mp)
			hi = hi.max(mp)
			kinds[m["kind"]] = int(kinds.get(m["kind"], 0)) + 1
			dirs[m["dir"]] = true
			dys.append(float(m["dy"]))
		dys.sort()
		findings += 1
		print("[walk] %s BLOCK x %.2f..%.2f z %.2f..%.2f y %.2f  n=%d %s step %.2f..%.2f dirs %s" % [
			z["name"], lo.x, hi.x, lo.z, hi.z, lo.y, g.size(), kinds, dys[0], dys[dys.size() - 1], dirs.keys()])


# ---------------------------------------------------------------- maps

func _draw(z: Dictionary, nodes: Dictionary, cols: Array, reach: Dictionary, marks: Array, gaps: Dictionary, pinch: Dictionary) -> void:
	var nx := int(z["nx"])
	var nz := int(z["nz"])
	var cell := float(z["cell"])
	var s := int(z["scale"])
	for band in z["bands"]:
		var img := Image.create(nx * s, nz * s, false, Image.FORMAT_RGB8)
		img.fill(Color.BLACK)
		var any := false
		for iz in nz:
			for ix in nx:
				var c: Array = cols[ix + iz * nx]
				var ty := Terrain.height(_col_x(z, ix), _col_z(z, iz)) if bool(z["rel"]) else 0.0
				var col := Color.BLACK
				# lowest surface in the band decides, unless something reachable is in it
				for si in range(c.size() - 1, -1, -1):
					var y := float(c[si][0]) - ty
					if y < float(band[1]) or y >= float(band[2]):
						continue
					var key := Vector3i(ix, iz, si)
					if reach.has(key):
						col = C_PINCH if pinch.has(key) else C_REACH
						break
					if gaps.has(key):
						col = C_GAP
						break
					if col == Color.BLACK:
						if not bool(c[si][1]):
							col = C_BLOCK
						elif bool(c[si][2]) or (si + 1 < c.size() and float(c[si][0]) - float(c[si + 1][0]) > 1.6):
							col = C_POCKET
						else:
							col = C_TOP
				if col != Color.BLACK:
					any = true
					img.fill_rect(Rect2i(ix * s, iz * s, s, s), col)
		if not any:
			continue
		# metre grid
		var per := int(round(1.0 / cell)) if cell < 1.0 else 10
		for ix in nx:
			if ix % per == 0:
				for py in nz * s:
					var px := ix * s
					img.set_pixel(px, py, img.get_pixel(px, py).darkened(0.25))
		for iz in nz:
			if iz % per == 0:
				for px in nx * s:
					var py := iz * s
					img.set_pixel(px, py, img.get_pixel(px, py).darkened(0.25))
		for m in marks:
			var mp: Vector3 = m["pos"]
			var ty := Terrain.height(mp.x, mp.z) if bool(z["rel"]) else 0.0
			if mp.y - ty < float(band[1]) or mp.y - ty >= float(band[2]):
				continue
			var d: Vector2i = m["dir"]
			var cx := int((mp.x - float(z["x0"])) / cell * float(s))
			var cy := int((mp.z - float(z["z0"])) / cell * float(s))
			var colr := C_STALL if String(m["kind"]) == "stall" else C_DROP
			# a bar on the edge that was not crossed
			var half := maxi(s / 2, 1)
			if d.x != 0:
				img.fill_rect(Rect2i(cx + d.x * half - (0 if d.x > 0 else 1), cy - half, maxi(s / 3, 1), s), colr)
			else:
				img.fill_rect(Rect2i(cx - half, cy + d.y * half - (0 if d.y > 0 else 1), s, maxi(s / 3, 1)), colr)
		# what is actually solid between ankle and head height over each floor cell
		var solid := Image.create(nx, nz, false, Image.FORMAT_RGB8)
		solid.fill(Color.BLACK)
		var bq := PhysicsShapeQueryParameters3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(cell * 0.9, 1.5, cell * 0.9)
		bq.shape = bs
		bq.collision_mask = 1
		for iz in nz:
			for ix in nx:
				var c: Array = cols[ix + iz * nx]
				var ty := Terrain.height(_col_x(z, ix), _col_z(z, iz)) if bool(z["rel"]) else 0.0
				for si in range(c.size() - 1, -1, -1):
					var y := float(c[si][0]) - ty
					if y < float(band[1]) or y >= float(band[2]):
						continue
					bq.transform = Transform3D(Basis.IDENTITY, Vector3(_col_x(z, ix), float(c[si][0]) + 0.12 + 0.75, _col_z(z, iz)))
					solid.set_pixel(ix, iz, Color.WHITE if not space.intersect_shape(bq, 1).is_empty() else Color(0.3, 0.3, 0.3))
					break
		solid.save_png(OUT + "%s_%s_solid.png" % [z["name"], band[0]])
		var path := OUT + "%s_%s.png" % [z["name"], band[0]]
		img.save_png(path)
		print("[walk] map ", path, "  x0=%.1f z0=%.1f  %.0f px per m" % [float(z["x0"]), float(z["z0"]), float(s) / cell])
