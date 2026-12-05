extends RefCounted
## Fixed camera positions for screenshot review. set -> {scene, shots:[...]}.
## Shot keys: name, pos (player feet), look (world point), setup (optional String passed to
## world.debug_setup), frames (optional settle frames), crouch (bool).

const SETS := {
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
