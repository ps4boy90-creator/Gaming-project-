class_name Barn
extends RefCounted
## The red barn: 12 x 18 m, ridge north-south. Ground floor: centre aisle, three cattle
## stalls on the west, stairs + bales + tool bench on the east. Hayloft above with an open
## bay over the south end of the aisle. Main doors in the south gable (facing the yard),
## a man door on the west side and an aisle door north into the paddock.
## Local frame: origin at the centre of the floor, +Z towards the yard.

const W := 6.0
const L := 9.0
const EAVE := 5.0
const RIDGE := 8.6
const LOFT := 2.9
const T := 0.16
const FLOOR := 0.05

## Local feet positions used by the story, the AI and the tests.
const POINTS := {
	"barn_yard": Vector3(-0.85, 0.0, 13.0),
	"barn_door_out": Vector3(-0.85, 0.0, 10.4),
	"barn_door_in": Vector3(-0.85, FLOOR, 7.4),
	"barn_aisle": Vector3(0.0, FLOOR, 0.5),
	"barn_aisle_n": Vector3(0.0, FLOOR, -7.0),
	"barn_north_out": Vector3(0.0, 0.0, -10.6),
	"barn_side_in": Vector3(-4.6, FLOOR, 5.45),
	"barn_side_out": Vector3(-7.4, 0.0, 5.45),
	"barn_stall_far": Vector3(-4.2, FLOOR, -7.0),
	"barn_stall_mid": Vector3(-4.2, FLOOR, -3.0),
	"barn_stall_near": Vector3(-4.2, FLOOR, 1.0),
	"barn_bench": Vector3(4.3, FLOOR, 5.2),
	"barn_bales": Vector3(5.3, FLOOR, -7.3),
	"barn_stairs_foot": Vector3(5.35, FLOOR, 1.4),
	"barn_stairs_top": Vector3(5.35, LOFT, -4.8),
	"barn_loft": Vector3(0.0, LOFT, -5.2),
	"barn_loft_west": Vector3(-4.0, LOFT, 0.0),
	"barn_roost": Vector3(-3.4, LOFT, 7.2),
	"barn_perch": Vector3(0.0, EAVE + 0.02, -4.5),
	"barn_loft_door": Vector3(0.0, LOFT + 0.5, 9.4),
	"barn_lantern": Vector3(0.5, FLOOR, 2.2),
	"barn_radio": Vector3(-0.4, FLOOR, 1.5),
	"barn_keys": Vector3(-5.2, FLOOR, -7.9),
}


static func _op(at: float, w: float, y0: float, y1: float) -> Dictionary:
	return {"at": at, "w": w, "y0": y0, "y1": y1}


## One hay bale stack: nx x ny x nz bales starting at `corner` (min x, floor y, min z).
## `along_x`: the bales' long side runs along x.
static func bales(k: Kit, corner: Vector3, nx: int, ny: int, nz: int, along_x := true, seed_v := 1) -> void:
	var hay := Build.mat("hay", Color(1.25, 1.1, 0.72), 0.9)
	var twine := Build.flat(Color(0.42, 0.33, 0.16), 0.9)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var bl := 0.95
	var bw := 0.46
	var bh := 0.36
	var sx := bl if along_x else bw
	var sz := bw if along_x else bl
	for iy in ny:
		for ix in nx:
			for iz in nz:
				var c := corner + Vector3((ix + 0.5) * sx, (iy + 0.5) * bh, (iz + 0.5) * sz)
				var j := Vector3(rng.randf_range(-0.02, 0.02), 0, rng.randf_range(-0.02, 0.02))
				var ry := rng.randf_range(-2.5, 2.5)
				k.box(c + j, Vector3(sx - 0.02, bh - 0.015, sz - 0.02), hay, false, Vector3(0, ry, 0))
				for t in [-0.22, 0.22]:
					var tc := c + j + (Vector3(t, 0, 0) if along_x else Vector3(0, 0, t))
					k.box(tc, Vector3(0.012, bh, sz) if along_x else Vector3(sx, bh, 0.012), twine, false, Vector3(0, ry, 0))
	k.solid(corner + Vector3(nx * sx, ny * bh, nz * sz) * 0.5, Vector3(nx * sx, ny * bh, nz * sz))


static func _rail(k: Kit, a: Vector3, b: Vector3, m: Material) -> void:
	var d := b - a
	var n := maxi(int(round(d.length() / 1.5)), 1)
	for i in n + 1:
		var p := a + d * (float(i) / float(n))
		k.box(p + Vector3(0, 0.5, 0), Vector3(0.08, 1.0, 0.08), m, false)
	var mid := (a + b) * 0.5
	var along_x := absf(d.x) > absf(d.z)
	for y in [0.5, 0.96]:
		k.box(mid + Vector3(0, y, 0), Vector3(d.length(), 0.09, 0.04) if along_x else Vector3(0.04, 0.09, d.length()), m, false)
	k.solid(mid + Vector3(0, 0.55, 0), Vector3(d.length(), 1.1, 0.1) if along_x else Vector3(0.1, 1.1, d.length()))


## A slatted wooden gate on a bare door. Leaf runs along the door's local +X.
static func _slat_gate(d: Door, w: float, h: float, m: Material) -> void:
	for i in 4:
		Build.loose_box(d, Vector3(w * 0.5, 0.08 + i * (h - 0.16) / 3.0, 0), Vector3(w, 0.12, 0.03), m)
	for x in [0.05, w - 0.05]:
		Build.loose_box(d, Vector3(x, h * 0.5, 0.025), Vector3(0.09, h, 0.03), m)
	var diag := sqrt(w * w + h * h) - 0.15
	Build.loose_box(d, Vector3(w * 0.5, h * 0.5, 0.025), Vector3(diag, 0.09, 0.03), m, Vector3(0, 0, rad_to_deg(atan2(h, w))))


static func build(parent: Node3D, origin: Vector3, R: Dictionary) -> Kit:
	var k := Kit.new(parent, "Barn", origin, 0.0, "wood")
	var red := Build.mat("barn_wood", Color(0.8, 0.72, 0.7), 0.55)
	# bare interior wood: lighter than the stock set and with the polish taken off
	var planks := Build.mat("planks", Color(1.0, 0.94, 0.84), 0.6).duplicate() as StandardMaterial3D
	planks.metallic_specular = 0.12
	var beam := Build.mat("wood_dark", Color(1.15, 1.05, 0.92), 0.7).duplicate() as StandardMaterial3D
	beam.metallic_specular = 0.15
	var metal := Build.mat("metal_roof", Color(0.55, 0.58, 0.6), 0.5)
	var white := Build.flat(Color(0.7, 0.69, 0.64), 0.8)
	var dirt := Build.mat("dirt", Color(0.52, 0.47, 0.42), 0.5)
	var hay := Build.mat("hay", Color(1.25, 1.1, 0.72), 0.9)
	var dirt_body := k.sub_body("dirt")

	# --- floor -----------------------------------------------------------------
	k.slab(-W, W, -L, L, FLOOR, 0.35, dirt, null, Rect2(), dirt_body)

	# --- walls (interior on the left of a -> b) ---------------------------------
	# south: solid flanks, then the door bay with the hay door above the main doors
	k.wall(Vector2(-W, L), Vector2(-1.7, L), 0.0, EAVE, T, planks, red, [_op(1.6, 0.5, 3.35, 4.3)])
	k.wall(Vector2(1.7, L), Vector2(W, L), 0.0, EAVE, T, planks, red)
	k.wall(Vector2(-1.7, L), Vector2(1.7, L), 3.2, EAVE, T, planks, red, [_op(1.7, 1.6, 0.25, 1.65)])
	# east
	k.wall(Vector2(W, L), Vector2(W, -L), 0.0, EAVE, T, planks, red, [
		_op(4.0, 0.9, 1.3, 2.1), _op(6.6, 0.1, 0.5, 4.6), _op(10.5, 0.08, 3.2, 4.8),
		_op(15.5, 0.7, 1.5, 2.1), _op(17.0, 0.1, 3.1, 4.7)])
	# north: aisle door into the paddock
	k.wall(Vector2(W, -L), Vector2(-W, -L), 0.0, EAVE, T, planks, red, [
		_op(2.5, 0.1, 3.2, 4.7), _op(6.0, 2.4, 0.0, 2.5), _op(9.0, 0.9, 3.5, 4.4), _op(10.2, 0.7, 1.5, 2.1)])
	# west: man door, stall vents, the gap by the roost
	k.wall(Vector2(-W, -L), Vector2(-W, L), 0.0, EAVE, T, planks, red, [
		_op(2.0, 0.7, 1.5, 2.1), _op(6.0, 0.7, 1.5, 2.1), _op(10.0, 0.7, 1.5, 2.1),
		_op(14.45, 0.95, 0.0, 2.05), _op(15.9, 0.9, 3.45, 4.4)])
	for s in [-1.0, 1.0]:
		k.gable(Vector3(0, EAVE, s * (L + 0.04)), W + 0.08, RIDGE - EAVE + 0.05, 0.08, red, false)
		k.gable(Vector3(0, EAVE, s * (L - 0.04)), W - 0.08, RIDGE - EAVE - 0.05, 0.08, planks, false)
	# white corner boards and door trim
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			k.box(Vector3(sx * (W + 0.09), EAVE * 0.5, sz * (L + 0.09)), Vector3(0.16, EAVE, 0.16), white, false)
		k.box(Vector3(sx * 1.78, 1.6, L + 0.1), Vector3(0.16, 3.2, 0.05), white, false)
		k.box(Vector3(sx * 0.88, LOFT + 1.25, L + 0.1), Vector3(0.12, 1.6, 0.05), white, false)
	k.box(Vector3(0, 3.28, L + 0.1), Vector3(3.72, 0.16, 0.05), white, false)
	k.box(Vector3(0, LOFT + 2.1, L + 0.1), Vector3(1.88, 0.12, 0.05), white, false)

	# --- roof --------------------------------------------------------------------
	var pitch := (RIDGE - EAVE) / W
	var th := atan(pitch)
	var half := W + 0.6
	var slope := half / cos(th)
	for s in [-1.0, 1.0]:
		var mid := Vector3(s * half * 0.5, RIDGE - half * 0.5 * pitch, 0)
		var n := Vector3(s * sin(th), cos(th), 0)
		k.box(mid + n * 0.07, Vector3(slope, 0.08, 2.0 * L + 1.2), metal, true, Vector3(0, 0, -s * rad_to_deg(th)))
		# rafters and purlins
		var z := -8.4
		while z < 8.5:
			k.box(Vector3(s * 3.0, RIDGE - 3.0 * pitch - 0.1, z), Vector3(6.0 / cos(th), 0.16, 0.07), beam, false,
				Vector3(0, 0, -s * rad_to_deg(th)))
			z += 1.4
	k.box(Vector3(0, RIDGE + 0.13, 0), Vector3(0.5, 0.06, 2.0 * L + 1.25), metal, false)
	var cz := -8.4
	while cz < 8.5:
		k.box(Vector3(0, 7.1, cz), Vector3(5.0, 0.14, 0.07), beam, false)
		cz += 2.8

	# --- frame -------------------------------------------------------------------
	for pz in [-4.5, 0.0, 4.5]:
		for sx in [-1.0, 1.0]:
			k.box(Vector3(sx * 1.9, EAVE * 0.5, pz), Vector3(0.2, EAVE, 0.2), beam)
	for tz in [-8.8, -4.5, 0.0, 4.5, 8.8]:
		k.box(Vector3(0, EAVE - 0.1, tz), Vector3(2.0 * W, 0.24, 0.2), beam, false)
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * 1.9, EAVE - 0.34, 0), Vector3(0.18, 0.22, 2.0 * L), beam, false)

	# --- hayloft floor (open bay over the south aisle, stair hole on the east) ----
	for r in [[-W, W, -L, -4.0], [-W, -1.9, -4.0, L], [-1.9, 1.9, -4.0, 3.0], [1.9, 4.7, -4.0, L], [4.7, W, 0.2, L]]:
		k.slab(float(r[0]), float(r[1]), float(r[2]), float(r[3]), LOFT, 0.14, planks)
	var jz := -8.2
	while jz < 8.6:
		if jz < 3.0:
			k.box(Vector3(-0.65 if jz > -4.0 else 0.0, LOFT - 0.23, jz), Vector3(10.7 if jz > -4.0 else 12.0, 0.18, 0.08), beam, false)
		else:
			for sx in [-1.0, 1.0]:
				k.box(Vector3(sx * 3.95, LOFT - 0.23, jz), Vector3(4.1, 0.18, 0.08), beam, false)
		jz += 1.2
	_rail(k, Vector3(-1.9, LOFT, 3.0), Vector3(-1.9, LOFT, L - 0.1), beam)
	_rail(k, Vector3(1.9, LOFT, 3.0), Vector3(1.9, LOFT, L - 0.1), beam)
	_rail(k, Vector3(-1.9, LOFT, 3.0), Vector3(1.9, LOFT, 3.0), beam)
	_rail(k, Vector3(4.7, LOFT, -4.0), Vector3(4.7, LOFT, 0.2), beam)
	_rail(k, Vector3(4.7, LOFT, 0.2), Vector3(W - 0.1, LOFT, 0.2), beam)
	# stairs to the loft along the east wall
	k.stairs(Vector3(5.35, FLOOR, 0.7), Vector3(5.35, LOFT, -4.0), 1.1, planks, 14, true)
	k.box(Vector3(4.78, 1.9, -1.65), Vector3(0.05, 0.08, 5.6), beam, false, Vector3(-31.2, 0, 0))

	# --- sliding main doors (left one run right back, right one half shut) --------
	k.box(Vector3(0, 3.42, L + 0.17), Vector3(7.2, 0.08, 0.06), Build.flat(Color(0.1, 0.1, 0.1), 0.6, 0.6), false)
	for leaf in [[-2.62, "open"], [0.88, "half"]]:
		var lx := float(leaf[0])
		k.box(Vector3(lx, 1.66, L + 0.17), Vector3(1.75, 3.2, 0.06), red)
		for dy in [0.1, 1.6, 3.1]:
			k.box(Vector3(lx, 0.06 + dy, L + 0.21), Vector3(1.75, 0.14, 0.02), white, false)
		for dx in [-0.8, 0.8]:
			k.box(Vector3(lx + dx, 1.66, L + 0.21), Vector3(0.14, 3.2, 0.02), white, false)
		for rz in [41.0, -41.0]:
			k.box(Vector3(lx, 0.91, L + 0.21), Vector3(2.2, 0.12, 0.02), white, false, Vector3(0, 0, rz))
	# hay door hanging open beside its opening, and the hoist beam
	k.box(Vector3(1.62, LOFT + 1.2, L + 0.16), Vector3(1.5, 1.4, 0.05), red, false)
	k.box(Vector3(0, RIDGE - 0.35, L + 0.6), Vector3(0.16, 0.2, 1.4), beam, false)
	k.cyl(Vector3(0, RIDGE - 1.2, L + 1.15), 0.012, 1.5, Build.flat(Color(0.3, 0.26, 0.2), 0.9))

	# --- doors ---------------------------------------------------------------------
	# man door, west wall: leaf runs south from the hinge
	var md := Door.make(k.root, Vector3(-W, 0.02, 4.98), 0.92, 2.03, -90.0, Build.mat("planks", Color(0.75, 0.3, 0.26), 1.0, false), "barn_side")
	md.label = "barn door"
	R["doors"]["barn_side"] = md
	# north aisle doors stand open against the outside wall
	for sx in [-1.0, 1.0]:
		k.box(Vector3(sx * 1.85, 1.27, -L - 0.62), Vector3(0.06, 2.5, 1.2), red, true, Vector3(0, sx * 8.0, 0))

	# --- stalls ----------------------------------------------------------------------
	var stall_ids := ["stall_far", "stall_mid", "stall_near"]
	var i := 0
	for z0 in [-L + T * 0.5, -5.0, -1.0]:
		var z1 := -5.0 if i == 0 else float(z0) + 4.0
		var zc := (float(z0) + z1) * 0.5
		var slen := z1 - float(z0)
		k.wall(Vector2(-1.9, float(z0)), Vector2(-1.9, z1), FLOOR, 1.45, 0.07, planks, null, [_op(slen * 0.5, 1.3, 0.0, 1.5)])
		k.wall(Vector2(-W + T * 0.5, z1), Vector2(-1.9, z1), FLOOR, 1.45, 0.07, planks)
		k.box(Vector3(-1.9, LOFT * 0.5, z1), Vector3(0.14, LOFT - 0.2, 0.14), beam)
		var g := Door.make_bare(k.root, Vector3(-1.9, FLOOR + 0.1, zc - 0.65), 1.3, 1.2, -90.0, stall_ids[i], 0.07)
		_slat_gate(g, 1.3, 1.2, planks)
		g.fixed_swing = 1
		g.label = "stall gate"
		g.sfx_open = "gate_creak"
		g.sfx_close = "gate_creak"
		g.open_angle_deg = 110.0
		R["doors"][stall_ids[i]] = g
		# bedding, trough, bucket
		k.box(Vector3(-3.95, FLOOR + 0.03, zc), Vector3(3.9, 0.06, slen - 0.3), hay, false)
		k.box(Vector3(-5.55, 0.55, zc), Vector3(0.5, 0.3, 1.6), planks)
		k.cyl(Vector3(-2.4, FLOOR + 0.16, zc + 1.2), 0.16, 0.3, Build.flat(Color(0.22, 0.24, 0.26), 0.5, 0.6), true)
		i += 1

	# --- east side: bales under the loft (hide spot), bench, clutter ------------------
	bales(k, Vector3(2.2, FLOOR, -6.5), 3, 3, 1, true, 11)
	bales(k, Vector3(2.0, FLOOR, -8.85), 2, 4, 1, true, 12)
	bales(k, Vector3(2.4, FLOOR, -5.9), 2, 1, 1, true, 13)
	var hs := HideSpot.make(k.root, Vector3(3.9, FLOOR, -7.45), 90.0, Vector3(0.9, 1.2, 1.9), "barn_bales", "Hide behind the bales")
	hs.cam_local = Vector3(0, 1.22, 0)
	hs.cam_yaw_deg = -90.0
	hs.exit_local = Vector3(0, 0, 1.45)
	R["hides"]["barn_bales"] = hs
	Props.workbench(k.root, Vector3(5.55, FLOOR, 5.2), -90.0, 3.2)
	k.box(Vector3(5.88, 1.75, 5.2), Vector3(0.03, 1.1, 2.6), Build.flat(Color(0.3, 0.24, 0.16), 0.9), false)
	var steel := Build.flat(Color(0.3, 0.3, 0.32), 0.45, 0.8)
	var handle := Build.flat(Color(0.4, 0.28, 0.14), 0.8)
	for t in [[4.2, 0.5, 0.05], [4.7, 0.36, 0.04], [5.3, 0.62, 0.03], [5.9, 0.3, 0.06], [6.3, 0.45, 0.03]]:
		k.box(Vector3(5.85, 1.85, float(t[0])), Vector3(0.02, float(t[1]), float(t[2])), steel, false)
		k.box(Vector3(5.85, 1.85 - float(t[1]) * 0.5 - 0.08, float(t[0])), Vector3(0.03, 0.16, 0.035), handle, false)
	R["pickups"]["battery_barn"] = Pickup.make(k.root, Vector3(5.45, 1.0, 4.4), "battery", "Take batteries", Vector3(0.16, 0.12, 0.16))
	Build.loose_box(R["pickups"]["battery_barn"], Vector3.ZERO, Vector3(0.07, 0.05, 0.1), Build.flat(Color(0.75, 0.55, 0.1), 0.5))
	# feed sacks, barrel, tyre by the man door
	var sack := Build.mat("fabric", Color(0.8, 0.74, 0.6), 1.2)
	for sk in [[-5.3, 0.14, 7.6, 0.0], [-5.25, 0.4, 7.65, 8.0], [-5.2, 0.14, 8.3, -5.0], [-4.3, 0.14, 8.35, 80.0]]:
		k.box(Vector3(float(sk[0]), FLOOR + float(sk[1]), float(sk[2])), Vector3(0.75, 0.26, 0.48), sack, false, Vector3(0, float(sk[3]), 0))
	k.solid(Vector3(-5.2, 0.35, 7.95), Vector3(0.9, 0.6, 1.2))
	k.cyl(Vector3(-2.6, FLOOR + 0.45, 8.3), 0.3, 0.9, Build.mat("rust", Color(0.5, 0.5, 0.55), 1.0), true)
	k.cyl(Vector3(3.2, FLOOR + 0.12, 8.3), 0.42, 0.24, Build.flat(Color(0.03, 0.03, 0.03), 0.9), false, Vector3.ZERO, 14)
	# pitchfork and shovel leaning on the post
	for tl in [[2.12, 3.2, 12.0], [2.2, 3.5, 9.0]]:
		k.cyl(Vector3(float(tl[0]), 0.75, float(tl[1])), 0.016, 1.5, handle, false, Vector3(0, 0, float(tl[2])))

	# --- loft: stored hay, the roost ------------------------------------------------
	bales(k, Vector3(-5.6, LOFT, -8.85), 8, 3, 2, true, 21)
	bales(k, Vector3(-5.6, LOFT, -8.85 + 0.92), 5, 2, 1, true, 22)
	bales(k, Vector3(-5.7, LOFT, -6.0), 3, 3, 1, true, 23)
	bales(k, Vector3(2.4, LOFT, -8.85 + 0.92), 2, 2, 2, true, 24)
	bales(k, Vector3(-5.8, LOFT, -2.4), 1, 2, 3, false, 25)
	bales(k, Vector3(3.1, LOFT, 4.5), 2, 2, 1, false, 26)
	var hl := HideSpot.make(k.root, Vector3(-4.3, LOFT, -6.75), 90.0, Vector3(0.9, 1.2, 2.4), "loft_bales", "Hide behind the bales")
	hl.cam_local = Vector3(0, 1.22, 0)
	hl.cam_yaw_deg = -90.0
	hl.exit_local = Vector3(0, 0, 2.3)
	R["hides"]["loft_bales"] = hl
	for hp in [[3.4, -1.5, 0.9], [-3.2, 1.2, 0.7], [0.4, -6.2, 0.6], [3.3, 7.4, 0.8]]:
		k.sphere(Vector3(float(hp[0]), LOFT + 0.05, float(hp[1])), float(hp[2]), hay, Vector3(1.3, 0.28, 1.0))
	# a low wall of bales by the rail, beside the roost: the one place to get out of sight
	# at this end of the loft (the slot between the bales and the rail)
	bales(k, Vector3(-3.0, LOFT, 3.3), 1, 3, 2, false, 27)
	var hr := HideSpot.make(k.root, Vector3(-2.2, LOFT, 4.25), 0.0, Vector3(0.6, 1.2, 1.9), "loft_roost", "Get down behind the bales")
	hr.cam_local = Vector3(0, 1.14, 0)
	hr.cam_yaw_deg = 90.0
	hr.exit_local = Vector3(0, 0, 1.45)
	R["hides"]["loft_roost"] = hr
	_roost(k, R)
	_walt_things(k, R)

	# --- lights ---------------------------------------------------------------------
	var la := Props.ceiling_light(k.root, Vector3(0, LOFT - 0.16, -1.6), "barn_a", 2.6, 10.0, true, Build.TUNGSTEN_DIM, 0.25, "barn")
	var lc := Props.ceiling_light(k.root, Vector3(0, LOFT - 0.16, -6.6), "barn_c", 2.0, 9.0, false, Build.TUNGSTEN_DIM, 0.25, "barn")
	var lb := Props.ceiling_light(k.root, Vector3(0, EAVE - 0.22, 5.6), "barn_b", 4.0, 14.0, true, Build.TUNGSTEN_DIM, 1.3, "barn")
	var ll := Props.ceiling_light(k.root, Vector3(0, 7.03, -5.6), "barn_loft", 3.2, 13.0, true, Build.TUNGSTEN_DIM, 1.8, "barn")
	for l: ElectricLight in [la, lc, lb, ll]:
		# faint unshadowed bounce so the wood reads beyond the hard pool
		var f := Build.omni(l, Vector3(0, -0.6, 0), l.light.light_color, l.base_energy * 0.22, 9.0)
		f.light_specular = 0.0
		f.distance_fade_enabled = true
		f.distance_fade_begin = 40.0
		f.distance_fade_length = 10.0
		l.add_extra(f)
		l.switched_on = false
		l.light.distance_fade_enabled = true
		l.light.distance_fade_begin = 60.0
		l.light.distance_fade_length = 15.0
		l.light.distance_fade_shadow = 35.0
		l._refresh(1.0)
		R["lights"][l.light_id] = l
	# yard light on the south gable
	var arm := Build.flat(Color(0.12, 0.12, 0.12), 0.6, 0.5)
	k.box(Vector3(0, 6.4, L + 0.45), Vector3(0.05, 0.05, 0.8), arm, false)
	k.cyl(Vector3(0, 6.33, L + 0.85), 0.2, 0.1, arm, false, Vector3.ZERO, 12, 0.08)
	var yl := ElectricLight.make(k.root, Vector3(0, 6.25, L + 0.85), Color(0.78, 0.95, 0.86), 9.0, 22.0, "barn_yard", "barn", true, true)
	(yl.light as SpotLight3D).spot_angle = 62.0
	(yl.light as SpotLight3D).spot_attenuation = 0.9
	yl.light.light_volumetric_fog_energy = 2.0
	yl.add_bulb(0.07, Vector3(0, 0.03, 0), Color(0.8, 1.0, 0.9))
	yl.attract = 1.5
	R["lights"]["barn_yard"] = yl
	# switches inside the main door (interior, yard) and by the man door (interior)
	R["switches"]["barn_inside"] = LightSwitch.make(k.root, Vector3(2.15, 1.3, L - T * 0.5 - 0.005), 180.0, [la, lc, lb, ll])
	R["switches"]["barn_yard"] = LightSwitch.make(k.root, Vector3(2.4, 1.3, L - T * 0.5 - 0.005), 180.0, [yl])
	R["switches"]["barn_yard"].label = "Yard light"
	R["switches"]["barn_side"] = LightSwitch.make(k.root, Vector3(-W + T * 0.5 + 0.005, 1.3, 6.25), 90.0, [la, lc, lb, ll])

	Sfx.reverb_area(k.root, Vector3(0, RIDGE * 0.5, 0), Vector3(2.0 * W, RIDGE, 2.0 * L), "ReverbBarn", 0.5)
	return k


## The thing's roost in the south-west corner of the loft: a matted hollow of hay, gouged
## boards, shed down, and a neat row of small things taken from the farm.
## What Walt dropped (Act 2). Hidden until the story puts them out.
static func _walt_things(k: Kit, R: Dictionary) -> void:
	var lp: Vector3 = POINTS["barn_lantern"]
	var lantern := Node3D.new()
	lantern.name = "WaltLantern"
	lantern.position = lp + Vector3(0, 0.09, 0)
	lantern.rotation_degrees = Vector3(0, 35, 90)
	k.root.add_child(lantern)
	var red := Build.flat(Color(0.5, 0.1, 0.08), 0.5, 0.4)
	Build.loose_box(lantern, Vector3(0, -0.13, 0), Vector3(0.15, 0.05, 0.15), red)
	Build.loose_box(lantern, Vector3(0, 0.13, 0), Vector3(0.13, 0.04, 0.13), red)
	var globe := MeshInstance3D.new()
	globe.mesh = Build.cyl_mesh(0.055, 0.2, 10)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(1.0, 0.85, 0.6)
	gm.emission_enabled = true
	gm.emission = Color(1.0, 0.7, 0.35)
	gm.emission_energy_multiplier = 2.2
	globe.material_override = gm
	lantern.add_child(globe)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.72, 0.42)
	glow.light_energy = 0.7
	glow.omni_range = 5.5
	glow.omni_attenuation = 1.4
	glow.shadow_enabled = true
	glow.position = Vector3(0.1, 0, 0)
	lantern.add_child(glow)
	lantern.visible = false
	R["walt_lantern"] = lantern
	var radio := Pickup.make(k.root, (POINTS["barn_radio"] as Vector3) + Vector3(0, 0.05, 0), "radio", "Take Dad's radio", Vector3(0.3, 0.2, 0.3))
	radio.name = "Pickup_walt_radio"
	radio.sfx = "radio_squelch"
	var dark := Build.flat(Color(0.06, 0.06, 0.065), 0.5)
	Build.loose_box(radio, Vector3.ZERO, Vector3(0.065, 0.04, 0.15), dark, Vector3(0, 25, 0))
	Build.loose_box(radio, Vector3(0.05, 0.0, -0.11), Vector3(0.012, 0.012, 0.1), dark, Vector3(0, 25, 0))
	Build.loose_box(radio, Vector3(-0.012, 0.022, 0.03), Vector3(0.03, 0.004, 0.03), Build.flat(Color(0.25, 0.4, 0.3), 0.3), Vector3(0, 25, 0))
	radio.enabled = false
	radio.visible = false
	R["pickups"]["walt_radio"] = radio
	var keys := Pickup.make(k.root, (POINTS["barn_keys"] as Vector3) + Vector3(0, 0.03, 0), "walt_keys", "Take the keys", Vector3(0.3, 0.16, 0.3))
	keys.sfx = "pickup_keys"
	var brass := Build.flat(Color(0.62, 0.5, 0.24), 0.35, 0.8)
	Build.loose_box(keys, Vector3(0, 0, 0), Vector3(0.05, 0.006, 0.05), Build.flat(Color(0.5, 0.5, 0.52), 0.3, 0.9), Vector3(0, 20, 0))
	Build.loose_box(keys, Vector3(0.05, 0, 0.02), Vector3(0.06, 0.005, 0.02), brass, Vector3(0, 40, 0))
	Build.loose_box(keys, Vector3(0.03, 0, -0.045), Vector3(0.055, 0.005, 0.018), brass, Vector3(0, -30, 0))
	Build.loose_box(keys, Vector3(-0.04, 0.004, 0.035), Vector3(0.04, 0.012, 0.025), Build.flat(Color(0.45, 0.1, 0.08), 0.6), Vector3(0, 70, 0))
	keys.enabled = false
	keys.visible = false
	R["pickups"]["walt_keys"] = keys


static func _roost(k: Kit, R: Dictionary) -> void:
	var dark_hay := Build.mat("hay", Color(0.7, 0.6, 0.42), 0.9)
	k.sphere(Vector3(-4.4, LOFT + 0.02, 7.0), 1.15, dark_hay, Vector3(1.0, 0.16, 0.9))
	k.sphere(Vector3(-4.4, LOFT + 0.1, 7.0), 0.6, Build.mat("hay", Color(0.4, 0.34, 0.26), 0.9), Vector3(1.0, 0.12, 0.9))
	var claws := Build.image_mat(Props.GEN + "claws.png", 0.0, true)
	k.quad(Vector3(-W + T * 0.5 + 0.012, LOFT + 1.5, 5.4), Vector2(0.7, 0.7), claws, Vector3(0, 90, 12))
	k.quad(Vector3(-W + T * 0.5 + 0.012, LOFT + 0.9, 7.9), Vector2(0.6, 0.6), claws, Vector3(0, 90, -30))
	k.quad(Vector3(-3.3, LOFT + 0.004, 5.3), Vector2(0.8, 0.8), claws, Vector3(-90, 40, 0))
	k.quad(Vector3(-2.012, LOFT + 1.2, 4.5), Vector2(0.5, 0.5), claws, Vector3(0, -90, 80))
	var down := Build.image_mat(Props.GEN + "down.png", 0.0, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 14:
		var p := Vector3(rng.randf_range(-5.6, -2.4), LOFT + 0.006 + i * 0.0004, rng.randf_range(4.2, 8.6))
		k.quad(p, Vector2(0.16, 0.16) * rng.randf_range(0.7, 1.5), down, Vector3(-90, rng.randf_range(0, 360), 0))
	# the row: small ordinary things, evenly spaced, on the boards under the gap
	var items := [
		[Color(0.75, 0.2, 0.2), Vector3(0.05, 0.02, 0.2)],     # hair ribbon
		[Color(0.7, 0.62, 0.4), Vector3(0.09, 0.03, 0.02)],    # clothes-peg
		[Color(0.62, 0.62, 0.64), Vector3(0.03, 0.01, 0.17)],  # spoon
		[Color(0.3, 0.2, 0.12), Vector3(0.04, 0.03, 0.34)],    # dog collar
		[Color(0.85, 0.8, 0.3), Vector3(0.07, 0.05, 0.11)],    # toy truck
		[Color(0.7, 0.62, 0.4), Vector3(0.09, 0.03, 0.02)],    # clothes-peg
		[Color(0.8, 0.8, 0.78), Vector3(0.09, 0.004, 0.12)],   # photograph
		[Color(0.2, 0.3, 0.5), Vector3(0.06, 0.06, 0.06)],     # glass marble jar lid
	]
	var x := -5.5
	for it in items:
		var sz: Vector3 = it[1]
		k.box(Vector3(x, LOFT + sz.y * 0.5 + 0.002, 8.35), sz, Build.flat(it[0], 0.7), false)
		x += 0.3
	var look := Interactable.make(k.root, Vector3(-4.4, LOFT + 0.25, 8.2), Vector3(2.6, 0.5, 0.7), "Look", "Use_roost")
	look.enabled = false
	R["use"]["roost"] = look
