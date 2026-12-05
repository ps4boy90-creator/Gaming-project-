extends Node3D
## Gray-box test room for the core systems (M1): movement, stairs, doors, drawers,
## switches, pickups, hiding, loose props, noise, flashlight.

var player: Player


func _ready() -> void:
	Game.world = self
	Power.reset()
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.01, 0.012, 0.015)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.35, 0.4, 0.45)
	e.ambient_light_energy = 0.12
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.6
	e.glow_bloom = 0.15
	env.environment = e
	add_child(env)

	var k := Kit.new(self, "Room", Vector3.ZERO, 0.0, "wood")
	var wall := Build.mat("plaster")
	var floor_m := Build.mat("wood_floor")
	var conc := Build.mat("concrete")
	var wood := Build.mat("wood", Color.WHITE, 1.0, false)
	# floor 14 x 10, split: wood (x<3), concrete (x>3)
	k.box(Vector3(-2, -0.1, 0), Vector3(10, 0.2, 10), floor_m)
	var cb := k.sub_body("concrete")
	k.box(Vector3(5, -0.1, 0), Vector3(4, 0.2, 10), conc, true, Vector3.ZERO, cb)
	var gb := k.sub_body("gravel")
	k.box(Vector3(-5.5, 0.01, 3.5), Vector3(3, 0.04, 3), Build.mat("gravel"), true, Vector3.ZERO, gb)
	k.box(Vector3(0, 3.1, 0), Vector3(14, 0.2, 10), wall)
	# outer walls
	k.wall(Vector2(-7, -5), Vector2(7, -5), 0, 3, 0.2, wall)
	k.wall(Vector2(-7, 5), Vector2(7, 5), 0, 3, 0.2, wall)
	k.wall(Vector2(-7, -5), Vector2(-7, 5), 0, 3, 0.2, wall)
	k.wall(Vector2(7, -5), Vector2(7, 5), 0, 3, 0.2, wall)
	# partition at x = 3 with a doorway (0.9 x 2.03) centred at z = 0
	k.wall(Vector2(3, -5), Vector2(3, 5), 0, 3, 0.12, wall, null,
		[{"at": 5.0, "w": 0.92, "y0": 0.0, "y1": 2.05}])
	Door.make(k.root, Vector3(3, 0, -0.45), 0.9, 2.03, -90.0, wood, "test")
	# stairs up to a platform in the NW corner
	k.box(Vector3(-5.5, 0.9, -4), Vector3(3, 0.2, 2), floor_m)
	k.stairs(Vector3(-1.5, 0, -4), Vector3(-4.0, 1.0, -4), 1.2, wood, 6, true)
	# lamp + switch
	var lamp := ElectricLight.make(k.root, Vector3(-2, 2.75, 0), Build.TUNGSTEN, 2.2, 9.0, "test_lamp", "house", true)
	lamp.add_bulb(0.06)
	var lamp2 := ElectricLight.make(k.root, Vector3(5, 2.75, 0), Build.FLUORESCENT, 1.2, 7.0, "test_lamp2", "house")
	lamp2.add_bulb(0.05)
	LightSwitch.make(k.root, Vector3(2.93, 1.25, 1.0), -90.0, [lamp])
	LightSwitch.make(k.root, Vector3(3.07, 1.25, 1.0), 90.0, [lamp2])
	# table with flashlight
	k.box(Vector3(-2, 0.74, -2.5), Vector3(1.4, 0.05, 0.8), wood)
	for lx in [-0.6, 0.6]:
		for lz in [-0.3, 0.3]:
			k.box(Vector3(-2 + lx, 0.36, -2.5 + lz), Vector3(0.06, 0.72, 0.06), wood, false)
	var fl := Pickup.make(k.root, Vector3(-2.2, 0.80, -2.5), "flashlight", "Take flashlight", Vector3(0.25, 0.1, 0.12))
	var flm := MeshInstance3D.new()
	flm.mesh = Build.cyl_mesh(0.022, 0.2, 10)
	flm.rotation_degrees.z = 90
	flm.material_override = Build.flat(Color(0.1, 0.1, 0.1), 0.4, 0.6)
	fl.add_child(flm)
	# cabinet with a drawer holding a battery
	k.box(Vector3(-6.6, 0.45, 0), Vector3(0.6, 0.9, 1.0), wood)
	var dr := Drawer.make(k.root, Vector3(-6.29, 0.7, 0), Vector3(0.8, 0.16, 0.5), 90.0, wood)
	var bat := Pickup.make(dr, dr.inside(0.0, 0.4), "battery", "Take batteries", Vector3(0.14, 0.08, 0.1))
	Build.loose_box(bat, Vector3.ZERO, Vector3(0.06, 0.03, 0.05), Build.flat(Color(0.7, 0.55, 0.1), 0.5, 0.4))
	# closet hide spot (SE corner of the wood room)
	k.wall(Vector2(1.6, 3.6), Vector2(2.94, 3.6), 0, 3, 0.08, wall, null, [{"at": 0.67, "w": 0.8, "y0": 0.0, "y1": 2.0}])
	k.wall(Vector2(1.6, 3.6), Vector2(1.6, 4.9), 0, 3, 0.08, wall)
	var cd := Door.make(k.root, Vector3(1.87, 0, 3.6), 0.8, 2.0, 0.0, wood, "closet")
	cd.fixed_swing = -1
	cd.label = "closet"
	var hs := HideSpot.make(k.root, Vector3(2.27, 0, 4.3), 180.0, Vector3(1.0, 2.0, 1.0), "test_closet", "Hide in closet")
	hs.cam_local = Vector3(0, 1.45, 0.1)
	hs.exit_local = Vector3(0, 0, 1.4)
	hs.door = cd
	# loose props on a shelf
	k.box(Vector3(0, 1.0, -4.75), Vector3(1.6, 0.04, 0.3), wood)
	for i in 4:
		PhysProp.make(k.root, Vector3(-0.6 + i * 0.4, 1.09, -4.72), "cyl", Vector3(0.04, 0.12, 0), Build.flat(Color(0.6, 0.6, 0.62), 0.35, 0.8))
	Sfx.reverb_area(k.root, Vector3(0, 1.5, 0), Vector3(14, 3, 10), "ReverbRoom", 0.35)

	player = Player.new()
	add_child(player)
	player.teleport(Vector3(-2, 0.05, 2.5), 0.0)
	Hud.set_gameplay(true)
	Hud.set_objective("Test room — try everything.")
	Hud.debug_provider = _debug_text


func _debug_text() -> String:
	return "noise: %s r=%.1f age=%.1f\nstamina %.2f battery %.2f breath %.1f\nsurface %s  lit sources %d" % [
		NoiseSys.last_kind, NoiseSys.last_radius, NoiseSys.age(), player.stamina, player.battery,
		player.breath_left, player.surface, Power.lit_sources().size()]


func debug_setup(what: String) -> void:
	match what:
		"flashlight":
			Game.add_item("flashlight")
			Power.set_group("", false)
			player.set_flashlight(true, true)
		"lights_on":
			Power.set_group("", true)
			player.set_flashlight(false, true)
