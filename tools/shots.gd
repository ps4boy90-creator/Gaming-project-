extends RefCounted
## Fixed camera positions for screenshot review. set -> {scene, shots:[...]}.
## Shot keys: name, pos (player feet), look (world point), setup (optional String passed to
## world.debug_setup), frames (optional settle frames), crouch (bool).
## Outdoors: ground=true adds the terrain height to pos.y; at / look_at name a world point
## (World.point), with off / look_off added.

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
	"farm": {
		"scene": "res://scenes/world.tscn",
		"shots": [
			{"name": "yard_to_barn", "pos": Vector3(9.0, 0, 6.0), "ground": true, "look": Vector3(34, 5, -32), "setup": "evening"},
			{"name": "barn_front", "pos": Vector3(31.0, 0, -9.0), "ground": true, "look": Vector3(34, 4.5, -23)},
			{"name": "house_from_barn", "at": "barn_yard", "look": Vector3(0, 3, 0)},
			{"name": "clothesline", "pos": Vector3(15.5, 0, 9.0), "ground": true, "look": Vector3(13, 1.5, 0.5)},
			{"name": "coop", "pos": Vector3(25.5, 0, -1.0), "ground": true, "look": Vector3(23.5, 0.9, -8)},
			{"name": "well", "pos": Vector3(-9.5, 0, -9.0), "ground": true, "look": Vector3(-16, 1.2, -14)},
			{"name": "corn_edge", "pos": Vector3(-14.0, 0, -34.0), "ground": true, "look": Vector3(-30, 1.6, -46)},
			{"name": "shed", "pos": Vector3(-17.0, 0, 9.0), "ground": true, "look": Vector3(-30, 1.6, 5.5)},
			{"name": "silo", "pos": Vector3(55.0, 0, -27.0), "ground": true, "look": Vector3(44, 8, -44)},
			{"name": "pond", "at": "pond_shore", "off": Vector3(-3, 0, -2), "look": Vector3(54, -0.5, 23)},
			{"name": "creek", "pos": Vector3(59.0, 0, -6.0), "ground": true, "look": Vector3(67, -1, -22)},
			{"name": "house_from_pasture", "pos": Vector3(-40, 0, 36), "ground": true, "look": Vector3(0, 3, 0)},
			{"name": "lane", "at": "drive_120", "look_at": "drive_180"},
			{"name": "lane_back", "at": "drive_60", "look": Vector3(2, 4, 0)},
			{"name": "gate", "at": "gate_in", "off": Vector3(-0.6, 0, -5.0), "look_at": "gate_out", "look_off": Vector3(0, 1.0, 0)},
			{"name": "road", "at": "road", "look_at": "road_east", "look_off": Vector3(0, 1.4, 0)},
			{"name": "barn_inside", "at": "barn_door_in", "look_at": "barn_aisle_n", "look_off": Vector3(0, 2.2, 0), "setup": "barn_lit"},
			{"name": "barn_stalls", "at": "barn_aisle_n", "off": Vector3(0.8, 0, 1.5), "look_at": "barn_side_in", "look_off": Vector3(0, 1.0, 0)},
			{"name": "barn_east", "at": "barn_aisle", "off": Vector3(-1.0, 0, 2.5), "look_at": "barn_bales", "look_off": Vector3(0, 1.0, 0)},
			{"name": "barn_bench", "at": "barn_door_in", "off": Vector3(1.5, 0, -2.5), "look_at": "barn_bench", "look_off": Vector3(1.5, 1.3, 0)},
			{"name": "barn_loft", "at": "barn_stairs_top", "off": Vector3(-0.6, 0, -1.2), "look_at": "barn_roost", "look_off": Vector3(0, 1.0, 0)},
			{"name": "barn_roost", "at": "barn_loft_west", "off": Vector3(0.6, 0, 2.0), "look_at": "barn_roost", "look_off": Vector3(-1.2, 0.2, 2.0)},
			{"name": "barn_loft_north", "at": "barn_loft_west", "look_at": "barn_loft", "look_off": Vector3(0, 1.8, -3.0)},
			{"name": "shed_inside", "at": "shed_front", "off": Vector3(-2.5, 0, 0), "look_at": "shed_walt", "look_off": Vector3(0, 1.2, 3.0)},
			{"name": "barn_dark", "at": "barn_door_in", "look_at": "barn_perch", "look_off": Vector3(0, 0.5, 0), "setup": "dark"},
			{"name": "loft_dark", "at": "barn_loft", "look_at": "barn_roost", "look_off": Vector3(0, 0.6, 0)},
			{"name": "in_corn", "at": "corn_deep", "look": Vector3(-48, 1.6, -72)},
			{"name": "yard_blackout", "pos": Vector3(9.0, 0, 6.0), "ground": true, "look": Vector3(34, 5, -32), "setup": "blackout"},
			{"name": "lane_blackout", "at": "drive_240", "look_at": "drive_300"},
			{"name": "road_dawn", "at": "road", "off": Vector3(0, 0, 1.5), "look": Vector3(4, 6, 300), "setup": "dawn"},
			{"name": "day_overview", "pos": Vector3(-55, 42, 75), "look": Vector3(15, 0, -25), "setup": "night,day", "frames": 6},
			{"name": "day_ne", "pos": Vector3(75, 36, -85), "look": Vector3(20, 0, -20), "frames": 6},
			{"name": "day_barn", "pos": Vector3(20, 0, -12), "ground": true, "look": Vector3(34, 4, -32)},
			{"name": "day_barn_in", "at": "barn_door_in", "look_at": "barn_aisle_n", "look_off": Vector3(0, 2.6, 0)},
			{"name": "day_loft", "at": "barn_stairs_top", "off": Vector3(-0.6, 0, -1.2), "look_at": "barn_roost", "look_off": Vector3(0, 1.0, 0)},
			{"name": "day_shed", "pos": Vector3(-17.0, 0, 9.0), "ground": true, "look": Vector3(-30, 1.6, 5.5)},
			{"name": "day_coop", "pos": Vector3(25.5, 0, -1.0), "ground": true, "look": Vector3(23.5, 0.9, -8)},
			{"name": "day_gate", "at": "gate_in", "off": Vector3(-0.6, 0, -5.0), "look_at": "gate_out", "look_off": Vector3(0, 1.0, 0)},
			{"name": "day_lane", "pos": Vector3(4, 30, 60), "look": Vector3(4, 0, 200), "frames": 6},
		],
	},
	"plan": {
		# top-down cuts through each floor, flat-lit: compare with the maps from `autoplay.sh walk`
		"scene": "res://scenes/world.tscn",
		"shots": [
			{"name": "house_ground", "setup": "plan,all_on", "ortho": [Vector3(0, 0.5 + 2.25, 0.75), 15.0, 2.6], "frames": 6},
			{"name": "house_upper", "ortho": [Vector3(0, 3.5 + 2.2, 0.75), 15.0, 2.6], "frames": 6},
			{"name": "house_cellar", "ortho": [Vector3(0, -2.3 + 2.25, 0.75), 15.0, 2.6], "frames": 6},
			{"name": "house_attic", "ortho": [Vector3(0, 6.3 + 1.7, 0.75), 15.0, 2.2], "frames": 6},
			{"name": "barn_ground", "ortho": [Vector3(34.0, 2.9, -32.0), 24.0, 3.6], "frames": 6},
			{"name": "barn_loft", "ortho": [Vector3(34.0, 5.4, -32.0), 24.0, 3.2], "frames": 6},
			{"name": "shed", "ortho": [Vector3(-30.0, 2.6, 6.0), 18.0, 3.6], "frames": 6},
			{"name": "coop", "ortho": [Vector3(22.0, 2.4, -8.0), 12.0, 3.4], "frames": 6},
			{"name": "yard", "ortho": [Vector3(4.0, 30.0, -10.0), 92.0, 40.0], "frames": 6},
		],
	},
	"title": {
		"scene": "res://scenes/title.tscn",
		"shots": [
			{"name": "card"},
			{"name": "settings", "setup_hud": "settings"},
		],
	},
	"moth": {
		"scene": "res://scenes/world.tscn",
		"shots": [
			{"name": "day_folded", "pos": Vector3(10.0, 0, 10.5), "ground": true, "look": Vector3(10.0, 1.3, 5.0), "setup": "night,day,moth:yard", "frames": 30},
			{"name": "day_open", "pos": Vector3(10.0, 0, 10.5), "ground": true, "look": Vector3(10.0, 1.3, 5.0), "setup": "moth:yard:open", "frames": 60},
			{"name": "day_side", "pos": Vector3(13.6, 0, 7.6), "ground": true, "look": Vector3(10.0, 1.3, 5.0), "setup": "moth:yard:open", "frames": 60},
			{"name": "ridge", "pos": Vector3(22.0, 0, -4.0), "ground": true, "look_at": "barn_door_out", "look_off": Vector3(0.8, 8.6, -2.0), "setup": "night,blackout,moth:barn_ridge", "frames": 40},
			{"name": "ridge_open", "pos": Vector3(22.0, 0, -4.0), "ground": true, "look_at": "barn_door_out", "look_off": Vector3(0.8, 8.6, -2.0), "setup": "moth:barn_ridge:open", "frames": 60},
			{"name": "from_junes_window", "at": "june_window", "off": Vector3(0, 0, -0.9), "look": Vector3(3.0, 1.5, -17.0), "setup": "evening,moth:window_watch", "frames": 30},
			{"name": "well", "at": "duke_watch", "off": Vector3(-6.0, 0, 0), "look_at": "well_figure", "look_off": Vector3(0, 1.6, 0), "setup": "moth:well_figure", "frames": 30},
			{"name": "corn_glint", "at": "duke_watch", "look": Vector3(-24.9, 2.3, -43.1), "setup": "moth:corn_glint", "frames": 30},
			{"name": "silo", "at": "paddock_gate", "look_at": "silo_base", "look_off": Vector3(4.4, 16.0, -1.0), "setup": "blackout,moth:silo_top:open", "frames": 60},
			{"name": "rafters", "at": "barn_door_in", "look_at": "barn_perch", "look_off": Vector3(0, 1.2, 0), "setup": "dark,moth:barn_perch", "frames": 30},
			{"name": "aisle_torch", "at": "barn_door_in", "look_at": "barn_aisle_n", "look_off": Vector3(0, 1.5, 0), "setup": "moth:barn_aisle_n", "frames": 30},
			{"name": "hall_dark", "at": "living", "look_at": "front_door_in", "look_off": Vector3(0, 1.5, 0), "setup": "blackout,moth:entry", "frames": 30},
			{"name": "hall_torch", "at": "living", "look_at": "front_door_in", "look_off": Vector3(0, 1.5, 0), "setup": "dark,moth:entry", "frames": 30},
			{"name": "walking", "at": "living", "look_at": "front_door_in", "look_off": Vector3(0, 1.5, 0), "setup": "dark,doors_open,moth:porch,mothgo:living_e", "frames": 24},
			{"name": "window", "at": "kitchen_window_view", "off": Vector3(-1.6, 0, 0.3), "look": Vector3(6.0, 2.05, -1.8), "setup": "evening,moth:kitchen_window", "frames": 30},
			{"name": "window_dark", "at": "kitchen_window_view", "off": Vector3(-1.6, 0, 0.3), "look": Vector3(6.0, 2.05, -1.8), "setup": "blackout,moth:kitchen_window", "frames": 30},
			{"name": "pole_dawn", "at": "road", "off": Vector3(0, 0, 1.0), "look": Vector3(-8.0, 9.0, 291.0), "setup": "night,blackout,dawn,moth:pole_8:open", "frames": 60, "fov": 45.0},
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
	# ---- the story: each set loads one checkpoint cold (tools/screenshots.sh story_<x>) ----
	"story_dinner": {
		"scene": "res://scenes/world.tscn", "beat": "a1_dinner",
		"shots": [
			{"name": "seat", "look": Vector3(1.9, 1.6, -1.0), "wait": 16.0, "hud": true},
			{"name": "table", "pos": Vector3(0.7, 0.55, -2.9), "look": Vector3(3.2, 1.3, -0.9)},
			{"name": "table_south", "pos": Vector3(4.9, 0.55, 0.6), "look": Vector3(2.6, 1.2, -1.2)},
		],
	},
	"story_chores": {
		"scene": "res://scenes/world.tscn", "beat": "a1_wash",
		"shots": [
			{"name": "duke", "at": "yard", "off": Vector3(2.5, 0, -7.0), "look_at": "duke_watch", "look_off": Vector3(0, 0.5, 0), "hud": true},
			{"name": "hens", "at": "coop_gate", "look_at": "coop_in", "look_off": Vector3(1.0, 0.3, -2.0)},
			{"name": "cattle", "at": "paddock_gate", "look_at": "paddock", "look_off": Vector3(4.5, 1.0, -4.0)},
			{"name": "walt_walks", "at": "duke_watch", "off": Vector3(3, 0, 3), "look_at": "barn_yard", "look_off": Vector3(0, 1.2, 0), "wait": 14.0},
			{"name": "glint", "at": "clothesline", "look": Vector3(-24.9, 2.3, -43.1), "setup": "call:_stand:corn_glint", "frames": 30},
		],
	},
	"story_june": {
		"scene": "res://scenes/world.tscn", "beat": "a1_june",
		"shots": [
			{"name": "walt_kitchen", "pos": Vector3(1.4, 0.55, -1.6), "look": Vector3(4.9, 1.6, -0.6)},
			{"name": "june_hall", "pos": Vector3(4.9, 0.55, 3.6), "look": Vector3(2.4, 1.25, 2.9)},
			{"name": "ruth_sink", "pos": Vector3(1.0, 0.55, -1.2), "look": Vector3(2.6, 1.5, -3.3)},
		],
	},
	"story_blackout": {
		"scene": "res://scenes/world.tscn", "beat": "a2_flashlight",
		"shots": [
			{"name": "kitchen_candle", "pos": Vector3(0.6, 0.55, -0.4), "look": Vector3(3.6, 1.3, -2.4), "wait": 3.0, "hud": true},
			{"name": "from_hall", "pos": Vector3(5.3, 0.55, 2.4), "look": Vector3(2.6, 1.2, -1.6)},
			{"name": "phone", "pos": Vector3(2.6, 0.55, 0.3), "look": Vector3(2.6, 1.0, 0.3), "setup": "call:_show_phone", "wait": 1.0},
		],
	},
	"story_barn": {
		"scene": "res://scenes/world.tscn", "beat": "a2_barn",
		"shots": [
			{"name": "aisle", "at": "barn_door_in", "look_at": "barn_aisle", "look_off": Vector3(0, 0.6, 0), "wait": 2.0, "hud": true},
			{"name": "lantern", "at": "barn_aisle", "off": Vector3(-1.4, 0, 3.4), "look_at": "barn_lantern", "look_off": Vector3(-0.4, 0.2, -0.4)},
			{"name": "stalls", "at": "barn_aisle", "off": Vector3(0.8, 0, -1.5), "look_at": "barn_stall_mid", "look_off": Vector3(0, 0.9, 0)},
		],
	},
	"story_loft": {
		"scene": "res://scenes/world.tscn", "beat": "a2_loft",
		"shots": [
			{"name": "roost", "at": "barn_roost", "off": Vector3(0.6, 0, -1.6), "look_at": "barn_roost", "look_off": Vector3(-1.0, 0.2, 0.9), "wait": 2.0, "hud": true},
			{"name": "hide_spot", "at": "barn_roost", "off": Vector3(0.4, 0, -0.6), "look_at": "barn_roost", "look_off": Vector3(1.0, 0.5, -3.0)},
			{"name": "rafters_shut", "at": "barn_roost", "look_at": "barn_perch", "look_off": Vector3(0, 1.0, 0)},
			{"name": "rafters_open", "at": "barn_roost", "look_at": "barn_perch", "look_off": Vector3(0, 1.0, 0), "setup": "call:_scare_rafters", "frames": 3},
		],
	},
	"story_siege": {
		"scene": "res://scenes/world.tscn", "beat": "a3_breaker",
		"shots": [
			{"name": "surge_hall", "pos": Vector3(5.3, 0.55, 3.7), "look": Vector3(0.5, 1.5, 3.0), "wait": 2.0, "hud": true},
			{"name": "surge_outside", "pos": Vector3(3.0, 0.05, 17.0), "look": Vector3(0.0, 3.6, 4.5)},
			{"name": "barricade", "pos": Vector3(0.6, 3.55, 1.6), "look": Vector3(-1.2, 4.5, 1.55)},
			{"name": "window_scare", "at": "kitchen_window_view", "off": Vector3(-1.6, 0, 0.3), "look": Vector3(6.0, 2.05, -1.8), "setup": "call:_scare_window", "frames": 4},
		],
	},
	"story_dawn": {
		"scene": "res://scenes/world.tscn", "beat": "a3_exit",
		"shots": [
			{"name": "bedroom", "pos": Vector3(-1.9, 3.55, 0.3), "look": Vector3(-4.0, 4.4, 2.3), "wait": 2.0, "hud": true},
			{"name": "following", "pos": Vector3(0.3, 3.55, 1.6), "look": Vector3(-2.6, 4.6, 1.6), "wait": 5.0},
		],
	},
	"story_shed": {
		"scene": "res://scenes/world.tscn", "beat": "a4_shed",
		"shots": [
			{"name": "ridge", "pos": Vector3(-17.0, 0.05, 7.0), "ground": true, "look": Vector3(-5.3, 9.0, 0.0), "wait": 2.0, "hud": true},
			{"name": "walt", "at": "shed_in", "look_at": "shed_walt", "look_off": Vector3(0.3, 0.5, 0.3)},
			{"name": "walt_close", "at": "shed_walt", "off": Vector3(2.4, 0, 1.6), "look_at": "shed_walt", "look_off": Vector3(0, 0.5, 0)},
		],
	},
	"story_lane": {
		"scene": "res://scenes/world.tscn", "beat": "a4_drive",
		"shots": [
			{"name": "family", "at": "shed_front", "off": Vector3(3.0, 0, 3.5), "look_at": "shed_front", "look_off": Vector3(-1.8, 1.0, 1.2), "wait": 2.0, "hud": true},
			{"name": "pass", "at": "drive_120", "look_at": "drive_120", "look_off": Vector3(-17.0, 2.2, 6.0), "setup": "call:_pass:1", "wait": 6.5},
		],
	},
	"story_gate": {
		"scene": "res://scenes/world.tscn", "beat": "a4_gate",
		"shots": [
			{"name": "gate", "at": "gate_in", "off": Vector3(0.8, 0, -3.0), "look_at": "gate_out", "look_off": Vector3(0, 1.0, 0), "wait": 2.0, "hud": true},
			{"name": "family", "at": "gate_in", "off": Vector3(1.5, 0, -1.0), "look_at": "gate_in", "look_off": Vector3(-1.2, 1.1, -8.0)},
		],
	},
	"story_reveal": {
		"scene": "res://scenes/world.tscn", "beat": "a4_reveal", "flags": {"has_walt_keys": true, "breaker_secs": 30.0},
		"shots": [
			{"name": "wide", "at": "road", "off": Vector3(0, 0, -2.0), "look_at": "road", "look_off": Vector3(0, 4.0, -60.0), "wait": 9.0, "frames": 4, "hud": true},
			{"name": "family", "at": "road", "off": Vector3(0, 0, -2.0), "look_at": "gate_out", "look_off": Vector3(0, 1.2, 0), "frames": 4},
		],
	},
	"story_reveal_zoom": {
		"scene": "res://scenes/world.tscn", "beat": "a4_reveal", "flags": {"has_walt_keys": true, "breaker_secs": 30.0},
		"shots": [
			{"name": "open", "at": "road", "off": Vector3(0, 0, -2.0), "look_at": "road", "look_off": Vector3(0, 4.0, -60.0), "wait": 10.5, "frames": 3},
			{"name": "folded", "wait": 2.2, "frames": 2},
			{"name": "gone", "wait": 6.0, "frames": 2},
		],
	},
	"story_reveal_alone": {
		"scene": "res://scenes/world.tscn", "beat": "a4_reveal", "flags": {"abandoned_family": true, "breaker_secs": 30.0},
		"shots": [
			{"name": "wide", "at": "road", "off": Vector3(0, 0, -2.0), "look_at": "road", "look_off": Vector3(0, 4.0, -60.0), "wait": 9.0, "frames": 4, "hud": true},
			{"name": "behind", "at": "road", "off": Vector3(0, 0, -2.0), "look_at": "gate_out", "look_off": Vector3(0, 1.2, 0), "frames": 4},
		],
	},
	"story_ending": {
		"scene": "res://scenes/world.tscn", "beat": "ending", "flags": {"has_walt_keys": true, "breaker_secs": 30.0},
		"shots": [
			{"name": "narration", "wait": 13.0, "hud": true},
			{"name": "card", "wait": 26.0, "hud": true},
			{"name": "title", "wait": 6.0, "frames": 3, "hud": true},
			{"name": "credits_1", "wait": 5.5, "frames": 3, "hud": true},
			{"name": "credits_2", "wait": 5.0, "frames": 3, "hud": true},
			{"name": "credits_3", "wait": 5.0, "frames": 3, "hud": true},
		],
	},
	"story_ending_partial": {
		"scene": "res://scenes/world.tscn", "beat": "ending", "flags": {"breaker_secs": 30.0},
		"shots": [
			{"name": "narration", "wait": 13.0, "hud": true},
			{"name": "card", "wait": 20.0, "hud": true},
		],
	},
	"story_ending_worst": {
		"scene": "res://scenes/world.tscn", "beat": "ending", "flags": {"abandoned_family": true, "breaker_secs": 30.0},
		"shots": [
			{"name": "narration", "wait": 13.0, "hud": true},
			{"name": "card", "wait": 20.0, "hud": true},
		],
	},
}
