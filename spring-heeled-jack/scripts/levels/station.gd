extends Level
## Night 1 opens here: the station front room, about forty seconds at
## Sergeant Hobb's desk before the cab.
##
## Site plan (north is -Z): one room, seven metres by six. The charge desk
## stands across the north end with the notice board on the wall behind it.
## The street door is in the south wall. Hobb is already outside in the cab.
##
## On the desk: the desk book. On the board: the station sheet, and pinned
## behind it the letter from the Mansion House. Reading the sheet and the
## desk book is one Careful find. The letter is a second look, and another.
##
## One light: the lamp on the desk. One sound: the clock.

const W := 7.0
const D := 6.0
const H := 3.0

var _sheet: Interactable
var _book: Interactable
var _door: Interactable
var _busy := false
var _leaving := false


func build() -> void:
	card_id = "night1"
	indoors = true
	needs_light = false
	ambient_color = Color(0.40, 0.33, 0.26)
	ambient_energy = 0.11
	spawn = marker(Vector3(1.7, 0.0, 1.5), 25.0)

	add_child(Kit.room(Vector3(W, H, D)))

	# The charge desk, and the one lamp.
	place(Kit.desk(2.6, 0.8, 1.0), Vector3(-0.4, 0, -1.3))
	place(Kit.oil_lamp(2.1, 8.0), Vector3(-1.35, 1.0, -1.35))
	place(Kit.box(Vector3(0.4, 0.55, 0.4), "wood_dark", Vector3(0, 0.275, 0)), Vector3(0.75, 0, -1.95))
	# The desk book, open.
	place(Kit.box(Vector3(0.46, 0.05, 0.32), "leather", Vector3.ZERO, false), Vector3(0.25, 1.025, -1.25))
	add_child(Kit.paper(Vector2(0.42, 0.28), Vector3(0.25, 1.052, -1.25), true))
	place(Kit.box(Vector3(0.05, 0.09, 0.05), "iron", Vector3.ZERO, false), Vector3(0.62, 1.045, -1.5))

	# The notice board behind the desk.
	place(Kit.box(Vector3(1.7, 1.05, 0.05), "wood_dark", Vector3.ZERO, false), Vector3(-0.4, 1.75, -2.955))
	# The letter sits behind the sheet: an edge of older paper shows.
	add_child(Kit.paper(Vector2(0.30, 0.36), Vector3(-0.50, 1.76, -2.925), false, Color(0.78, 0.74, 0.66)))
	add_child(Kit.paper(Vector2(0.30, 0.40), Vector3(-0.56, 1.80, -2.920)))
	add_child(Kit.paper(Vector2(0.24, 0.30), Vector3(0.05, 1.86, -2.922), false, Color(0.85, 0.82, 0.76)))
	add_child(Kit.paper(Vector2(0.34, 0.22), Vector3(-0.02, 1.50, -2.922), false, Color(0.9, 0.86, 0.8)))
	add_child(Kit.paper(Vector2(0.22, 0.34), Vector3(-1.05, 1.72, -2.922), false, Color(0.82, 0.8, 0.74)))

	# A bench for whoever is brought in, and the clock.
	place(Kit.box(Vector3(0.42, 0.45, 2.3), "wood_dark", Vector3(0, 0.225, 0)), Vector3(-3.2, 0, 0.9))
	place(Kit.box(Vector3(0.14, 0.62, 0.34), "wood_dark", Vector3.ZERO, false), Vector3(3.42, 1.95, -0.6))
	var face := Kit.paper(Vector2(0.24, 0.24), Vector3(3.345, 2.05, -0.6))
	face.rotation.y = -PI * 0.5
	add_child(face)
	Assets.loop_at("clock", self, Vector3(3.3, 1.95, -0.6), -9.0, 14.0)

	# South wall: the street door between two black windows.
	var door := Kit.quad("door", Vector2(1.0, 2.05), Vector3(0.9, 1.025, 2.975))
	door.rotation.y = PI
	add_child(door)
	for x in [-1.6, 2.6]:
		var pane := Kit.window(Vector3(x, 1.75, 2.975), false, Vector2(0.8, 1.1))
		pane.rotation.y = PI
		add_child(pane)
	# East wall: the door to the cells, shut.
	var cells := Kit.quad("door", Vector2(0.95, 2.0), Vector3(3.475, 1.0, 1.6), Color(0.6, 0.6, 0.62))
	cells.rotation.y = -PI * 0.5
	add_child(cells)

	_sheet = touch("sheet", Vector3(0.6, 0.6, 0.16), Vector3(-0.53, 1.78, -2.9), 1.7)
	_sheet.interacted.connect(_on_sheet)
	_book = touch("desk_book", Vector3(0.5, 0.14, 0.36), Vector3(0.25, 1.07, -1.25), 1.9)
	_book.interacted.connect(_on_book)
	_door = touch("street_door", Vector3(1.0, 2.05, 0.3), Vector3(0.9, 1.025, 2.9), 2.0)
	_door.interacted.connect(_on_door)


func begin(p: Player) -> void:
	Game.night = 1
	# The lantern is in his hand and stays dark until Old Ford.
	p.lantern.lit = false
	p.lantern.burning = false
	if Game.has_flag("n1_read_sheet") and not Game.has_find("n1_peckham"):
		_sheet.label_id = "sheet_behind"
	Game.save_checkpoint("n1_station")
	main.hint("move")
	await wait(1.4)
	await main.think("n1_station")
	await wait(40.0)
	if not _leaving:
		Assets.play("step_cobble_1", -14.0, 0.7)
		main.caption_id("n1_horse")


func _on_sheet(_p: Node3D) -> void:
	if _busy:
		return
	_busy = true
	if _sheet.label_id == "sheet_behind":
		# The second look: lift the sheet.
		await main.read("n1_peckham")
		_sheet.label_id = "sheet"
		await find("n1_peckham")
	else:
		await main.read("n1_sheet")
		if not Game.has_flag("n1_read_sheet"):
			Game.set_flag("n1_read_sheet")
			if not Game.has_find("n1_peckham"):
				_sheet.label_id = "sheet_behind"
		await _check_copied()
	_busy = false


func _on_book(_p: Node3D) -> void:
	if _busy:
		return
	_busy = true
	await main.read("n1_desk_book")
	Game.set_flag("n1_read_book")
	await _check_copied()
	_busy = false


## The sheet and the desk book only mean something together.
func _check_copied() -> void:
	if Game.has_flag("n1_read_sheet") and Game.has_flag("n1_read_book"):
		await find("n1_sheet")


func _on_door(_p: Node3D) -> void:
	if _busy or _leaving:
		return
	_leaving = true
	Assets.play("door", -4.0)
	main.go("cab_ride")
