extends Node
## The frame the whole game hangs in.
##
## Render pipeline: the 3D world draws into a 480x270 SubViewport. That image
## is stretched over the window with nearest-neighbour filtering and one
## full-screen shader (dither, grain, tape wobble). Text is drawn on top.
## There is no HUD: only a word when Vale looks at something he can use.

const LEVELS := "res://scripts/levels/%s.gd"

var viewport: SubViewport
var screen: TextureRect
var post: ShaderMaterial
var ui: CanvasLayer
var title_card: TitleCard
var text_box: TextBox
var prompt: Label

var level: Level = null
var player: Player = null

var _prompt_alpha := 0.0
var _tunnel := 0.0
var _talking := false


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


func _boot() -> void:
	title_card.black()
	var quick := OS.has_environment("SHJ_SKIP_CARDS")
	if not quick:
		await get_tree().create_timer(0.6).timeout
		await title_card.show_card(Story.card("title"), 3.0)
	await load_level(OS.get_environment("SHJ_LEVEL") if OS.has_environment("SHJ_LEVEL") else "old_ford", not quick)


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

	prompt = Label.new()
	prompt.add_theme_font_override("font", Assets.serif_italic())
	prompt.add_theme_font_size_override("font_size", 22)
	prompt.add_theme_color_override("font_color", Color(0.92, 0.90, 0.84))
	prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	prompt.add_theme_constant_override("outline_size", 6)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.modulate.a = 0.0
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(prompt)
	TitleCard.pin(prompt, 0.2, 0.87, 0.8, 0.93)

	text_box = TextBox.new()
	ui.add_child(text_box)
	title_card = TitleCard.new()
	ui.add_child(title_card)


func _input(event: InputEvent) -> void:
	# Nodes inside the SubViewport only hear input that is pushed to them.
	viewport.push_input(event, true)
	if event.is_action_pressed("pause"):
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


# ------------------------------------------------------------------ levels

func load_level(id: String, show_card := true) -> void:
	Game.input_locked = true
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
	player.place(level.spawn)
	player.camera.far = level.fog_distance + 3.0 if not level.indoors else 40.0
	if show_card and level.card_id != "":
		await title_card.show_card(Story.card(level.card_id))
	await title_card.clear(2.5)
	Game.input_locked = false
	level.begin(player)


# -------------------------------------------------------------------- text

## Play a talk from story.json: text boxes, one line at a time.
func say(talk_id: String) -> void:
	await say_lines(Story.talk(talk_id), talk_id)


## Show one line from "lines" in story.json. Vale's thoughts are NOTEBOOK lines.
func think(line_id: String) -> void:
	var l: Variant = Story.at("lines." + line_id, {})
	if typeof(l) == TYPE_DICTIONARY and l.has("text"):
		await say_lines([l], line_id)


func say_lines(lines: Array, id := "") -> void:
	if lines.is_empty() or _talking:
		return
	_talking = true
	Game.input_locked = true
	Game.log_talk(id, lines)
	await text_box.run(lines)
	# A beat, so the key that closed the box does not also open the next thing.
	await get_tree().create_timer(0.2).timeout
	Game.input_locked = false
	_talking = false


## Cut to black with no fade, for a catch or an ending.
func cut_to_black() -> void:
	title_card.black()
