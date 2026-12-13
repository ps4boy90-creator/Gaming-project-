extends Node
## The frame the whole game hangs in.
##
## Render pipeline: the 3D world draws into a 480x270 SubViewport. That image
## is stretched over the window with nearest-neighbour filtering and one
## full-screen shader (dither, grain, tape wobble). Text is drawn on top.
## There is no HUD: only a word when Vale looks at something he can use, the
## text of whoever is speaking, and the notebook when he opens it.

const LEVELS := "res://scripts/levels/%s.gd"
const FIRST_LEVEL := "station"
## A waiting caption older than this is dropped unshown.
const CAPTION_STALE := 7.0
## The key that answers each key hint, so the hint can go once it is pressed.
const HINT_ACTIONS := {"notebook": "notebook", "lantern": "lantern", "crouch": "crouch", "run": "sprint", "breath": "hold_breath"}

var viewport: SubViewport
var screen: TextureRect
var post: ShaderMaterial
var ui: CanvasLayer
var title_card: TitleCard
var text_box: TextBox
var topic_menu: TopicMenu
var reader: Reader
var notebook: Notebook
var prompt: Label

var level: Level = null
var player: Player = null
## Set by an Inspect while Vale has the rule out or a thing in his hand.
var inspect: Inspect = null

var _prompt_alpha := 0.0
var _tunnel := 0.0
var _talking := false
var _locks := 0

var _caption: Label
var _captions: Array = []
var _caption_left := 0.0
var _caption_total := 0.0
var _caption_hint := ""
var _clock := 0.0

var _blinds: Array[ColorRect] = []
var _slit := 0.0
var _slit_want := 0.0
var _slit_speed := 2.0


func _ready() -> void:
	Game.main = self
	get_viewport().disable_3d = true
	_build_pipeline()
	_build_ui()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if OS.has_environment("SHJ_PLAN"):
		var harness := preload("res://scripts/dev_harness.gd").new()
		add_child(harness)
	_boot()


## Title card, then Continue or Begin again if there is a save, then the night.
func _boot() -> void:
	title_card.black()
	var quick := OS.has_environment("SHJ_SKIP_CARDS")
	if not quick:
		await get_tree().create_timer(0.6).timeout
		await title_card.show_card(Story.card("title"), 3.0)
	var start := FIRST_LEVEL
	var saved := {}
	if OS.has_environment("SHJ_LEVEL"):
		Game.reset()
		start = OS.get_environment("SHJ_LEVEL")
	elif Game.has_save() and (not quick or OS.has_environment("SHJ_CONTINUE")):
		var pick := 0
		if not quick:
			pick = await choose([Story.text("ui.continue"), Story.text("ui.new")], true)
		if pick == 0:
			saved = Game.load_save()
			if Game.level_id != "":
				start = Game.level_id
		else:
			Game.reset()
	else:
		Game.reset()
	await load_level(start, not quick and saved.is_empty(), saved)


func _build_pipeline() -> void:
	viewport = SubViewport.new()
	viewport.name = "World"
	viewport.size = Game.GAME_RES
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.own_world_3d = true
	viewport.audio_listener_enable_3d = true
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.positional_shadow_atlas_size = 1024
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(viewport)

	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	screen = TextureRect.new()
	screen.texture = viewport.get_texture()
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_SCALE
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post = ShaderMaterial.new()
	post.shader = preload("res://shaders/post.gdshader")
	post.set_shader_parameter("game_res", Vector2(Game.GAME_RES))
	screen.material = post
	layer.add_child(screen)
	TitleCard.pin(screen, 0.0, 0.0, 1.0, 1.0)


func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 10
	add_child(ui)

	# The staves of a barrel, or the slats of a crate: black on either side of a slit.
	for i in 2:
		var b := ColorRect.new()
		b.color = Color.BLACK
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.visible = false
		ui.add_child(b)
		_blinds.append(b)

	prompt = _line_label(22, Color(0.92, 0.90, 0.84))
	TitleCard.pin(prompt, 0.2, 0.87, 0.8, 0.93)
	_caption = _line_label(21, Color(0.70, 0.70, 0.68))
	TitleCard.pin(_caption, 0.12, 0.60, 0.88, 0.715)
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	text_box = TextBox.new()
	ui.add_child(text_box)
	notebook = Notebook.new()
	ui.add_child(notebook)
	reader = Reader.new()
	ui.add_child(reader)
	title_card = TitleCard.new()
	ui.add_child(title_card)
	topic_menu = TopicMenu.new()
	ui.add_child(topic_menu)


func _line_label(font_size: int, colour: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", Assets.serif_italic())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.modulate.a = 0.0
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(l)
	return l


func _input(event: InputEvent) -> void:
	# Nodes inside the SubViewport only hear input that is pushed to them.
	viewport.push_input(event, true)
	_hint_answered(event)
	if event.is_action_pressed("notebook"):
		toggle_notebook()
	elif event.is_action_pressed("pause"):
		if notebook.is_open:
			toggle_notebook()
		elif not (reader.active or inspect != null):
			# Until the pause menu exists, Escape frees the mouse and a click takes it back.
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	var want := 0.0
	if player != null and player.focus != null and not Game.input_locked:
		var txt := player.focus.label()
		if txt != "":
			prompt.text = txt
			want = 1.0
	_prompt_alpha = move_toward(_prompt_alpha, want, delta * 5.0)
	prompt.modulate.a = _prompt_alpha

	# Held breath closes the edges of the picture in.
	var t := 0.0
	if player != null and player.holding_breath:
		t = 0.35 + (1.0 - player.lungs) * 0.6
	_tunnel = lerpf(_tunnel, t, clampf(delta * 4.0, 0.0, 1.0))
	post.set_shader_parameter("tunnel", _tunnel)
	post.set_shader_parameter("grain", 0.07 * float(Game.settings["grain"]))

	_update_captions(delta)
	_update_slit(delta)


# ------------------------------------------------------------------- locks

## Take the controls off the player. Calls nest: every lock() needs an unlock().
func lock() -> void:
	_locks += 1
	Game.input_locked = true


func unlock() -> void:
	_locks = maxi(_locks - 1, 0)
	if _locks == 0:
		Game.input_locked = false


# ------------------------------------------------------------------ levels

func load_level(id: String, show_card := true, saved: Dictionary = {}) -> void:
	lock()
	title_card.black()
	if level != null:
		level.queue_free()
		level = null
		await get_tree().process_frame
	var script: GDScript = load(LEVELS % id)
	if script == null:
		push_error("Main: no level '%s'" % id)
		return
	level = script.new()
	level.name = id
	level.main = self
	viewport.add_child(level)
	if player == null:
		player = Player.new()
		player.name = "Vale"
		viewport.add_child(player)
		player.lantern.oil_empty.connect(func() -> void: think("lantern_dry"))
	player.jolt = Vector3.ZERO
	player.heart_strain = 0.0
	player.unseat(level.spawn.origin)
	player.place(level.spawn)
	if saved.has("player"):
		player.load_state(saved["player"])
	player.camera.far = level.fog_distance + 3.0 if not level.indoors else 40.0
	Game.level_id = id
	if show_card and level.card_id != "":
		await title_card.show_card(Story.card(level.card_id))
	await title_card.clear(2.5)
	unlock()
	level.begin(player)


## Leave for another place: down to black, then the next level.
func go(id: String) -> void:
	lock()
	await title_card.fade_black(0.9)
	await load_level(id, false)
	unlock()


## The night is over: black, one card, and back to the title.
func end_night(card_id: String) -> void:
	lock()
	await title_card.fade_black(1.6)
	if player != null:
		player.seated = true
	if level != null:
		level.queue_free()
		level = null
	await title_card.show_card(Story.card(card_id), 4.0)
	unlock()
	_boot()


# -------------------------------------------------------------------- text

## Play a talk from story.json: text boxes, one line at a time.
func say(talk_id: String) -> void:
	await say_lines(Story.talk(talk_id), talk_id)


## Show one line from "lines" in story.json. Vale's thoughts are NOTEBOOK lines.
func think(line_id: String) -> void:
	var l: Variant = Story.at("lines." + line_id, {})
	if typeof(l) == TYPE_DICTIONARY and l.has("text"):
		await say_lines([l])


func say_lines(lines: Array, id := "") -> void:
	if lines.is_empty():
		return
	while _talking:
		await get_tree().process_frame
	_talking = true
	lock()
	Game.log_talk(id, lines)
	await text_box.run(lines)
	# A beat, so the key that closed the box does not also open the next thing.
	await get_tree().create_timer(0.2).timeout
	unlock()
	_talking = false


## Hold a document from "docs" in story.json up to read.
func read(doc_id: String) -> void:
	lock()
	await reader.show_doc(Story.at("docs." + doc_id, {}))
	await get_tree().create_timer(0.2).timeout
	unlock()


## Offer a short list and wait for the choice.
func choose(options: Array, middle := false) -> int:
	lock()
	var pick: int = await topic_menu.ask(options, middle)
	unlock()
	return pick


## The topics Vale has not yet put to a witness.
func topics_left(witness: String) -> Array:
	var left: Array = []
	for t: Dictionary in Story.at("interviews.%s.topics" % witness, []):
		if not Game.was_asked(witness, str(t["id"])):
			left.append(t)
	return left


## True once there is nothing more to ask a witness.
func interview_done(witness: String) -> bool:
	var opening := Story.opt("interviews.%s.opening" % witness)
	return (opening == "" or Game.was_asked(witness, "_opening")) and topics_left(witness).is_empty()


## Question a witness: the opening talk the first time, then a topic menu.
## Each topic can be asked once.
func interview(witness: String) -> void:
	lock()
	var iv: Dictionary = Story.at("interviews." + witness, {})
	var opening := str(iv.get("opening", ""))
	if opening != "" and not Game.was_asked(witness, "_opening"):
		Game.ask(witness, "_opening")
		await say(opening)
	while true:
		var left := topics_left(witness)
		if left.is_empty():
			break
		var options: Array = []
		for t: Dictionary in left:
			options.append(t["ask"])
		options.append(Story.text("ui.leave"))
		var pick: int = await choose(options)
		if pick >= left.size():
			break
		var topic: Dictionary = left[pick]
		Game.ask(witness, str(topic["id"]))
		if topic.has("flag"):
			Game.set_flag(str(topic["flag"]))
		await say(str(topic["talk"]))
		var after: Dictionary = iv.get("after", {})
		if not after.is_empty() and not Game.was_asked(witness, "_after"):
			var all := true
			for need: String in after.get("needs", []):
				all = all and Game.was_asked(witness, need)
			if all:
				Game.ask(witness, "_after")
				await say(str(after["talk"]))
	unlock()


# ---------------------------------------------------------------- captions

## A small grey line that does not stop the game: what the town says, a sound
## that needs a word, a key the player has not been told yet.
func caption(text: String, seconds := 4.5) -> void:
	if text != "":
		_captions.append([text, seconds, _clock, ""])


## A caption from "captions" in story.json.
func caption_id(id: String) -> void:
	var c: Dictionary = Story.at("captions." + id, {})
	var who := str(c.get("speaker", ""))
	caption(("%s: %s" % [who, c.get("text", "")]) if who != "" else str(c.get("text", "")), 5.5)


## A key hint from "ui" in story.json, shown once in a game. A hint is about
## this moment, so it goes ahead of anything waiting and cuts the line showing.
func hint(id: String) -> void:
	if Game.has_flag("hint_" + id):
		return
	Game.set_flag("hint_" + id)
	_captions.push_front([Story.text("ui.hint_" + id), 6.0, _clock, id])
	_caption_left = minf(_caption_left, 0.5)


func _update_captions(delta: float) -> void:
	_clock += delta
	if _caption_left <= 0.0:
		_caption_hint = ""
		# A line that has waited too long is about somewhere the player has left.
		while not _captions.is_empty() and _clock - float(_captions[0][2]) > CAPTION_STALE:
			_captions.pop_front()
		if _captions.is_empty():
			_caption.modulate.a = 0.0
			return
		var next: Array = _captions.pop_front()
		_caption.text = str(next[0])
		_caption_total = float(next[1])
		_caption_left = _caption_total
		_caption_hint = str(next[3])
	_caption_left -= delta
	var age := _caption_total - _caption_left
	_caption.modulate.a = clampf(minf(age / 0.4, _caption_left / 0.6), 0.0, 1.0)


## The key a hint names has been pressed: the hint has done its work.
func _hint_answered(event: InputEvent) -> void:
	var action := str(HINT_ACTIONS.get(_caption_hint, ""))
	if action != "" and event.is_action_pressed(action):
		_caption_left = minf(_caption_left, 0.9)


# ---------------------------------------------------------------- notebook

func toggle_notebook() -> void:
	if notebook.is_open:
		notebook.close()
		unlock()
		return
	if player == null or level == null or Game.input_locked or inspect != null:
		return
	if not level.notebook_ok or not (player.can_move or player.seated):
		return
	notebook.open(level.needs_light and not player.lantern.gives_light())
	lock()


# -------------------------------------------------------------- hiding slit

## Close the picture down to a slit between two staves (1.0), or open it (0.0).
func set_slit(amount: float, seconds := 0.5) -> void:
	_slit_want = amount
	_slit_speed = 1.0 / maxf(seconds, 0.01)


func _update_slit(delta: float) -> void:
	_slit = move_toward(_slit, _slit_want, delta * _slit_speed)
	var on := _slit > 0.001
	for b in _blinds:
		b.visible = on
	if not on:
		return
	var side := 0.42 * _slit
	TitleCard.pin(_blinds[0], 0.0, 0.0, side, 1.0)
	TitleCard.pin(_blinds[1], 1.0 - side, 0.0, 1.0, 1.0)


## Cut to black with no fade, for a catch or an ending.
func cut_to_black() -> void:
	title_card.black()
