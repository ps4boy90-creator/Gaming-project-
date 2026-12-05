extends RefCounted
## Fixed camera positions for screenshot review. set -> {scene, shots:[...]}.
## Shot keys: name, pos (player feet), look (world point), setup (optional String passed to
## world.debug_setup), frames (optional settle frames), crouch (bool).

const SETS := {
	"house": {
		"scene": "res://scenes/world.tscn",
		"shots": [
			{"name": "kitchen_table", "pos": Vector3(0.7, 0.55, -2.9), "look": Vector3(3.6, 1.3, -0.6), "setup": "evening"},
			{"name": "kitchen_sink", "pos": Vector3(4.6, 0.55, 0.3), "look": Vector3(1.6, 1.5, -4.4)},
			{"name": "dinner_seat", "pos": Vector3(3.1, 0.55, -0.1), "look": Vector3(5.9, 1.9, -2.6)},
			{"name": "hall", "pos": Vector3(5.3, 0.55, 3.7), "look": Vector3(0.5, 1.5, 3.0)},
			{"name": "stairs_foot", "pos": Vector3(5.45, 0.55, 2.2), "look": Vector3(3.0, 2.0, 1.56)},
			{"name": "living", "pos": Vector3(-0.5, 0.55, 3.8), "look": Vector3(-4.6, 1.3, 0.9)},
			{"name": "living_tv", "pos": Vector3(-4.9, 0.55, 3.9), "look": Vector3(-1.8, 1.1, -0.3)},
			{"name": "mudroom", "pos": Vector3(-0.7, 0.55, -1.2), "look": Vector3(-4.5, 1.3, -2.8), "setup": "all_on"},
			{"name": "cellar", "pos": Vector3(-5.0, -2.25, -2.6), "look": Vector3(3.0, -1.4, 2.0)},
			{"name": "cellar_dark", "pos": Vector3(1.5, -2.25, 1.0), "look": Vector3(5.85, -0.8, 3.0), "setup": "dark"},
			{"name": "living_dark", "pos": Vector3(-0.5, 0.55, 3.8), "look": Vector3(-4.6, 1.3, 0.9)},
			{"name": "living_blackout", "pos": Vector3(-0.5, 0.55, 3.8), "look": Vector3(-4.6, 1.3, 0.9), "setup": "blackout"},
			{"name": "up_hall", "pos": Vector3(0.0, 3.55, 4.0), "look": Vector3(0.0, 4.7, -4.0), "setup": "all_on"},
			{"name": "parents", "pos": Vector3(-1.9, 3.55, 0.1), "look": Vector3(-4.8, 4.2, 3.2)},
			{"name": "kids", "pos": Vector3(1.8, 3.55, 0.5), "look": Vector3(4.6, 4.3, -3.6)},
			{"name": "kids_desk", "pos": Vector3(3.2, 3.55, -2.2), "look": Vector3(1.26, 4.9, -2.6)},
			{"name": "bath", "pos": Vector3(-1.8, 3.55, -1.3), "look": Vector3(-4.6, 4.3, -3.6)},
			{"name": "box", "pos": Vector3(2.0, 3.55, 3.9), "look": Vector3(5.0, 4.3, 2.8)},
			{"name": "attic", "pos": Vector3(-3.0, 6.35, 0.2), "look": Vector3(3.0, 7.0, 0.0)},
			{"name": "front", "pos": Vector3(3.0, 0.05, 17.0), "look": Vector3(0.0, 3.6, 4.5), "setup": "evening"},
			{"name": "back_ne", "pos": Vector3(15.0, 0.05, -13.0), "look": Vector3(0.0, 3.2, 0.0)},
			{"name": "porch", "pos": Vector3(-1.5, 0.55, 6.2), "look": Vector3(2.5, 1.6, 4.6)},
			{"name": "day_sw", "pos": Vector3(-14.0, 0.05, 15.0), "look": Vector3(0.0, 3.6, 0.0), "setup": "day"},
			{"name": "day_ne", "pos": Vector3(15.0, 0.05, -12.0), "look": Vector3(0.0, 3.6, 0.0)},
			{"name": "day_bulkhead", "pos": Vector3(11.5, 0.05, -1.0), "look": Vector3(6.0, -1.2, -1.0)},
			{"name": "day_attic", "pos": Vector3(-3.0, 6.35, 0.2), "look": Vector3(3.0, 7.0, 0.0)},
			{"name": "day_stairs_top", "pos": Vector3(0.4, 3.55, 1.56), "look": Vector3(4.9, 0.8, 1.56)},
			{"name": "day_cellar_stairs", "pos": Vector3(-0.6, 0.55, -3.85), "look": Vector3(-4.4, -1.6, -3.88)},
		],
	},
	"title": {
		"scene": "res://scenes/title.tscn",
		"shots": [
			{"name": "card"},
			{"name": "settings", "setup_hud": "settings"},
		],
	},
	"testroom": {
		"scene": "res://scenes/test_room.tscn",
		"shots": [
			{"name": "overview", "pos": Vector3(-6, 0.05, 4), "look": Vector3(0, 1.2, -2), "setup": "lights_on"},
			{"name": "door_and_switch", "pos": Vector3(0.5, 0.05, 1.5), "look": Vector3(3, 1.2, 0)},
			{"name": "stairs", "pos": Vector3(1, 0.05, -2), "look": Vector3(-3, 1.0, -4)},
			{"name": "flashlight", "pos": Vector3(-2, 0.05, 2.5), "look": Vector3(-2, 1.0, -3), "setup": "flashlight"},
		],
	},
}
