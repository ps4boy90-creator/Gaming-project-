extends Node
## Named, swappable assets.
##
## Every texture, sound, font and material is asked for by name. If a file with
## that name exists under res://assets/ it is used. Otherwise a placeholder is
## built in code. Nothing is downloaded.
##
##   textures: res://assets/textures/<name>.png
##   sounds:   res://assets/audio/<name>.ogg or .wav
##   fonts:    res://assets/fonts/serif.ttf, res://assets/fonts/hand.ttf

# Palette. Blue is reserved for spirit flame and the unexplained.
const SOOT := Color(0.17, 0.13, 0.10)
const SOOT_DARK := Color(0.07, 0.055, 0.045)
const OCHRE := Color(0.85, 0.62, 0.26)
const LAMP := Color(1.0, 0.70, 0.36)
const SLATE := Color(0.24, 0.28, 0.32)
const SPIRIT := Color(0.38, 0.78, 0.92)
const FOG := Color(0.030, 0.027, 0.026)
const PAPER := Color(0.80, 0.74, 0.62)

const SR := 22050
const TEX := 64

const SURFACE_SHADER := preload("res://shaders/retro_surface.gdshader")
const UNLIT_SHADER := preload("res://shaders/unlit.gdshader")

var _tex: Dictionary = {}
var _snd: Dictionary = {}
var _mat: Dictionary = {}
var _fonts: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


# ---------------------------------------------------------------- materials

## A lit surface material. `uv_scale` is tiles per metre for triplanar kit pieces.
func mat(tex_name: String, uv_scale := 1.0, tint := Color.WHITE, triplanar := true, flat := false) -> ShaderMaterial:
	var key := "%s|%.3f|%s|%s|%s" % [tex_name, uv_scale, tint.to_html(), triplanar, flat]
	if _mat.has(key):
		return _mat[key]
	var m := ShaderMaterial.new()
	m.shader = SURFACE_SHADER
	m.set_shader_parameter("albedo_tex", texture(tex_name))
	m.set_shader_parameter("uv_scale", uv_scale)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("triplanar", triplanar)
	m.set_shader_parameter("flat_shade", flat)
	_mat[key] = m
	return m


## An unlit material, never cached, so each owner can animate its own energy.
func unlit(tex_name: String, tint := Color.WHITE, energy := 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = UNLIT_SHADER
	m.set_shader_parameter("albedo_tex", texture(tex_name))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("energy", energy)
	return m


# ------------------------------------------------------------------- fonts

func serif() -> Font:
	return _font("serif", ["Georgia", "Times New Roman", "Liberation Serif", "DejaVu Serif", "FreeSerif", "serif"])


func serif_italic() -> Font:
	var f := _font("serif", ["Georgia", "Times New Roman", "Liberation Serif", "DejaVu Serif", "FreeSerif", "serif"])
	var v := FontVariation.new()
	v.base_font = f
	v.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.2, 1), Vector2.ZERO)
	return v


func _font(font_name: String, fallbacks: Array) -> Font:
	if _fonts.has(font_name):
		return _fonts[font_name]
	var f: Font = null
	for ext in ["ttf", "otf"]:
		var p := "res://assets/fonts/%s.%s" % [font_name, ext]
		if ResourceLoader.exists(p):
			f = load(p)
			break
	if f == null:
		var s := SystemFont.new()
		s.font_names = PackedStringArray(fallbacks)
		s.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		f = s
	_fonts[font_name] = f
	return f


# ------------------------------------------------------------------ sounds

func sound(sound_name: String) -> AudioStream:
	if _snd.has(sound_name):
		return _snd[sound_name]
	var s: AudioStream = null
	for ext in ["ogg", "wav", "mp3"]:
		var p := "res://assets/audio/%s.%s" % [sound_name, ext]
		if ResourceLoader.exists(p):
			s = load(p)
			break
	if s == null:
		s = _synth(sound_name)
	_snd[sound_name] = s
	return s


## Play a one-shot that has no position (the player's own sounds, UI).
func play(sound_name: String, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	var p := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	p.stream = sound(sound_name)
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()
	return p


## Play a one-shot at a place in the world.
func play_at(sound_name: String, parent: Node, pos: Vector3, volume_db := 0.0, pitch := 1.0, max_distance := 30.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = sound(sound_name)
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.max_distance = max_distance
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	parent.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)
	return p


## A looping emitter that the caller owns.
func loop_at(sound_name: String, parent: Node, pos: Vector3, volume_db := 0.0, max_distance := 30.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = sound(sound_name)
	p.volume_db = volume_db
	p.max_distance = max_distance
	parent.add_child(p)
	p.position = pos
	p.autoplay = true
	return p


# ---------------------------------------------------------------- textures

func texture(tex_name: String) -> Texture2D:
	if _tex.has(tex_name):
		return _tex[tex_name]
	var t: Texture2D = null
	for ext in ["png", "jpg", "webp"]:
		var p := "res://assets/textures/%s.%s" % [tex_name, ext]
		if ResourceLoader.exists(p):
			t = load(p)
			break
	if t == null:
		t = ImageTexture.create_from_image(_paint(tex_name))
	_tex[tex_name] = t
	return t


func _hash(x: int, y: int, s: int) -> float:
	var n := (x * 374761393 + y * 668265263 + s * 1442695041) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff
	return float((n ^ (n >> 16)) & 0xffff) / 65535.0


## Tileable value noise. x and y are in lattice units, wrapped at `period`.
func _vn(x: float, y: float, period: int, s: int) -> float:
	var xi := int(floor(x))
	var yi := int(floor(y))
	var fx := x - xi
	var fy := y - yi
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var x0 := posmod(xi, period)
	var x1 := posmod(xi + 1, period)
	var y0 := posmod(yi, period)
	var y1 := posmod(yi + 1, period)
	var a := lerpf(_hash(x0, y0, s), _hash(x1, y0, s), fx)
	var b := lerpf(_hash(x0, y1, s), _hash(x1, y1, s), fx)
	return lerpf(a, b, fy)


func _fbm(u: float, v: float, period: int, s: int) -> float:
	var t := 0.0
	var amp := 0.5
	var p := period
	for o in 3:
		t += _vn(u * p, v * p, p, s + o * 17) * amp
		amp *= 0.5
		p *= 2
	return t / 0.875


func _shade(c: Color, k: float) -> Color:
	return Color(clampf(c.r * k, 0, 1), clampf(c.g * k, 0, 1), clampf(c.b * k, 0, 1), c.a)


func _new_image(w := TEX, h := TEX) -> Image:
	return Image.create(w, h, false, Image.FORMAT_RGBA8)


func _paint(tex_name: String) -> Image:
	var s := hash(tex_name) & 0xffff
	match tex_name:
		"white":
			var i := _new_image(4, 4)
			i.fill(Color.WHITE)
			return i
		"brick":
			return _paint_brick(s, Color(0.36, 0.20, 0.14), 1.0)
		"brick_soot":
			return _paint_brick(s, Color(0.24, 0.16, 0.12), 0.8)
		"brick_yellow":
			return _paint_brick(s, Color(0.44, 0.36, 0.22), 0.9)
		"cobble":
			return _paint_cobble(s)
		"gravel":
			return _paint_speckle(s, Color(0.27, 0.24, 0.20), 0.55, 0.10)
		"mud":
			return _paint_mud(s)
		"grass":
			return _paint_speckle(s, Color(0.10, 0.13, 0.08), 0.5, 0.04)
		"earth":
			return _paint_speckle(s, Color(0.13, 0.10, 0.07), 0.4, 0.03)
		"wood":
			return _paint_wood(s, Color(0.30, 0.21, 0.13))
		"wood_dark":
			return _paint_wood(s, Color(0.15, 0.11, 0.08))
		"plaster":
			return _paint_plaster(s, Color(0.46, 0.41, 0.33))
		"plaster_soot":
			return _paint_plaster(s, Color(0.27, 0.24, 0.20))
		"slate":
			return _paint_slate(s)
		"iron":
			return _paint_speckle(s, Color(0.075, 0.075, 0.08), 0.5, 0.02)
		"brass":
			return _paint_speckle(s, Color(0.55, 0.40, 0.16), 0.35, 0.05)
		"copper":
			return _paint_speckle(s, Color(0.50, 0.28, 0.16), 0.35, 0.05)
		"linen":
			return _paint_linen(s)
		"cloth_black":
			return _paint_cloth(s, Color(0.075, 0.07, 0.07), 0.25)
		"cloth_brown":
			return _paint_cloth(s, Color(0.20, 0.15, 0.11), 0.2)
		"cloth_grey":
			return _paint_cloth(s, Color(0.30, 0.30, 0.31), 0.2)
		"cloth_blue":
			return _paint_cloth(s, Color(0.07, 0.09, 0.17), 0.25)
		"cloth_red":
			return _paint_cloth(s, Color(0.35, 0.10, 0.08), 0.2)
		"cloth_cream":
			return _paint_cloth(s, Color(0.60, 0.56, 0.48), 0.15)
		"coat_police":
			return _paint_coat(s, Color(0.07, 0.09, 0.17), true)
		"coat_dark":
			return _paint_coat(s, Color(0.075, 0.07, 0.07), false)
		"skin":
			return _paint_speckle(s, Color(0.66, 0.52, 0.42), 0.12, 0.0)
		"leather":
			return _paint_speckle(s, Color(0.12, 0.085, 0.06), 0.4, 0.03)
		"window_lit":
			return _paint_window(s, true)
		"window_dark":
			return _paint_window(s, false)
		"door":
			return _paint_door(s)
		"flame":
			return _paint_flame()
		"lantern_pane":
			return _paint_lantern_pane()
		"soot":
			return _paint_speckle(s, Color(0.035, 0.03, 0.03), 0.6, 0.0)
		"glass":
			return _paint_speckle(s, Color(0.55, 0.50, 0.38), 0.2, 0.0)
		"hedge":
			return _paint_speckle(s, Color(0.035, 0.055, 0.035), 1.1, 0.03)
		"thatch":
			return _paint_wood(s, Color(0.26, 0.22, 0.14))
	push_warning("Assets: no painter for texture '%s'" % tex_name)
	var img := _new_image(8, 8)
	for y in 8:
		for x in 8:
			img.set_pixel(x, y, Color.MAGENTA if (x + y) % 2 == 0 else Color.BLACK)
	return img


func _paint_brick(s: int, base: Color, wear: float) -> Image:
	var img := _new_image()
	# Eight bricks across and sixteen courses to the tile: at 32 texels a
	# metre that is a nine-inch brick.
	var bh := 4
	var bw := 8
	for y in TEX:
		var row := y / bh
		var off := bw / 2 if row % 2 == 1 else 0
		for x in TEX:
			var bx := posmod(x + off, TEX) / bw
			var lx := posmod(x + off, bw)
			var ly := y % bh
			var c := _shade(base, 0.86 + _hash(bx, row, s) * 0.28)
			# A few bricks burnt darker, a few paler.
			var pick := _hash(bx, row, s + 9)
			if pick > 0.93:
				c = _shade(base, 0.68)
			elif pick < 0.05:
				c = c.lerp(Color(0.40, 0.33, 0.26), 0.4)
			c = _shade(c, 0.90 + _hash(x, y, s + 3) * 0.20)
			if lx == 0 or ly == 0:
				c = _shade(Color(0.17, 0.15, 0.13), 0.8 + _hash(x, y, s + 5) * 0.3)
			# Soot and damp, in broad stains.
			var stain := _fbm(float(x) / TEX, float(y) / TEX, 2, s + 21)
			c = c.lerp(SOOT_DARK, clampf((stain - 0.5) * 1.5, 0.0, 0.5) * wear)
			img.set_pixel(x, y, c)
	return img


func _paint_cobble(s: int) -> Image:
	var img := _new_image()
	var cells := 8
	var cs := TEX / cells
	for y in TEX:
		for x in TEX:
			var best := 99.0
			var best_id := Vector2i.ZERO
			var cx := x / cs
			var cy := y / cs
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					var gx := cx + ox
					var gy := cy + oy
					var wx := posmod(gx, cells)
					var wy := posmod(gy, cells)
					var px := (gx + 0.2 + _hash(wx, wy, s) * 0.6) * cs
					var py := (gy + 0.2 + _hash(wx, wy, s + 1) * 0.6) * cs
					var d := Vector2(x - px, (y - py) * 1.15).length()
					if d < best:
						best = d
						best_id = Vector2i(wx, wy)
			var k := 0.7 + _hash(best_id.x, best_id.y, s + 2) * 0.5
			var c := _shade(Color(0.20, 0.21, 0.22), k)
			c = _shade(c, clampf(1.25 - best / (cs * 0.62), 0.35, 1.15))
			# Wet highlight on the crown of each stone.
			if best < 1.6 and _hash(best_id.x, best_id.y, s + 4) > 0.45:
				c = c.lerp(Color(0.42, 0.44, 0.46), 0.5)
			c = _shade(c, 0.9 + _hash(x, y, s + 6) * 0.2)
			img.set_pixel(x, y, c)
	return img


func _paint_speckle(s: int, base: Color, contrast: float, bright_specks: float) -> Image:
	var img := _new_image()
	for y in TEX:
		for x in TEX:
			var n := _fbm(float(x) / TEX, float(y) / TEX, 4, s)
			var k := 1.0 + (n - 0.5) * contrast + (_hash(x, y, s + 1) - 0.5) * contrast * 0.9
			var c := _shade(base, k)
			if bright_specks > 0.0 and _hash(x, y, s + 2) < bright_specks:
				c = _shade(c, 1.7)
			img.set_pixel(x, y, c)
	return img


func _paint_mud(s: int) -> Image:
	var img := _new_image()
	for y in TEX:
		for x in TEX:
			var n := _fbm(float(x) / TEX, float(y) / TEX, 8, s)
			var c := _shade(Color(0.15, 0.12, 0.09), 0.86 + n * 0.28 + (_hash(x, y, s) - 0.5) * 0.22)
			# Standing water in the hollows.
			if n > 0.66:
				c = c.lerp(Color(0.17, 0.19, 0.22), 0.6)
			if _hash(x, y, s + 5) < 0.02:
				c = _shade(c, 1.6)
			img.set_pixel(x, y, c)
	return img


func _paint_lantern_pane() -> Image:
	var img := _new_image(16, 24)
	for y in 24:
		for x in 16:
			var u := (x - 7.5) / 8.0
			var v := (23.0 - y) / 24.0
			var c := Color(0.42, 0.24, 0.07).lerp(Color(0.20, 0.10, 0.03), absf(u))
			# The flame, seen through smoked glass.
			var w := 0.34 * (1.0 - absf(v - 0.38) * 2.6)
			if w > 0.0 and absf(u) < w:
				c = Color(1.0, 0.92, 0.66) if absf(u) < w * 0.5 else Color(0.95, 0.66, 0.26)
			if x == 0 or x == 15:
				c = Color(0.05, 0.04, 0.03)
			img.set_pixel(x, y, c)
	return img


func _paint_wood(s: int, base: Color) -> Image:
	var img := _new_image()
	var pw := 16
	for y in TEX:
		for x in TEX:
			var plank := x / pw
			var k := 0.8 + _hash(plank, 0, s) * 0.4
			var grain := _vn(float(x) * 0.9, float(y) * 0.12, 8, s + plank)
			var c := _shade(base, k * (0.8 + grain * 0.4))
			if x % pw == 0:
				c = _shade(base, 0.35)
			if _hash(plank, y / 20, s + 3) > 0.9 and y % 20 < 2 and x % pw > 4 and x % pw < 8:
				c = _shade(base, 0.4)
			img.set_pixel(x, y, c)
	return img


func _paint_plaster(s: int, base: Color) -> Image:
	var img := _new_image()
	for y in TEX:
		for x in TEX:
			var n := _fbm(float(x) / TEX, float(y) / TEX, 3, s)
			var c := _shade(base, 0.8 + n * 0.4 + (_hash(x, y, s) - 0.5) * 0.08)
			var damp := _fbm(float(x) / TEX, float(y) / TEX * 0.5, 4, s + 11)
			c = c.lerp(SOOT, clampf((damp - 0.5) * 1.8, 0.0, 0.6))
			img.set_pixel(x, y, c)
	return img


func _paint_slate(s: int) -> Image:
	var img := _new_image()
	var th := 8
	var tw := 16
	for y in TEX:
		var row := y / th
		var off := 8 if row % 2 == 1 else 0
		for x in TEX:
			var tx := posmod(x + off, TEX) / tw
			var lx := posmod(x + off, tw)
			var ly := y % th
			var c := _shade(SLATE, 0.6 + _hash(tx, row, s) * 0.45)
			c = _shade(c, 0.9 + float(ly) / th * 0.25 + (_hash(x, y, s + 1) - 0.5) * 0.12)
			if lx == 0 or ly == 0:
				c = _shade(SLATE, 0.3)
			img.set_pixel(x, y, c)
	return img


func _paint_cloth(s: int, base: Color, contrast: float) -> Image:
	var img := _new_image()
	for y in TEX:
		for x in TEX:
			var weave := 1.0 + (float((x + y) % 2) - 0.5) * contrast * 0.5
			var n := _fbm(float(x) / TEX, float(y) / TEX, 4, s)
			var c := _shade(base, weave * (0.85 + n * 0.3))
			img.set_pixel(x, y, c)
	return img


## Wet sheets: grey-white, hanging in folds.
func _paint_linen(s: int) -> Image:
	var img := _new_image()
	for y in TEX:
		for x in TEX:
			var fold := 0.5 + 0.5 * sin(float(x) / TEX * TAU * 2.0 + _vn(float(y) * 0.06, 0.0, 4, s) * 2.0)
			var c := _shade(Color(0.46, 0.45, 0.42), 0.80 + fold * 0.20)
			c = _shade(c, 0.94 + _hash(x, y, s) * 0.10)
			# Damp along the hem.
			if y > TEX - 10:
				c = _shade(c, 0.8)
			img.set_pixel(x, y, c)
	return img


## Coat body, wrapped round a cylinder: u = 0.5 is the chest.
func _paint_coat(s: int, base: Color, police: bool) -> Image:
	var img := _paint_cloth(s, base, 0.25)
	var mid := TEX / 2
	for y in TEX:
		# The front edge of the coat.
		img.set_pixel(mid, y, _shade(base, 0.45))
		if y % 8 == 3:
			var b := Color(0.62, 0.50, 0.24) if police else _shade(base, 1.8)
			img.set_pixel(mid - 2, y, b)
			if police:
				img.set_pixel(mid + 2, y, b)
	if police:
		# Belt with a brass plate.
		for x in TEX:
			for y in range(40, 44):
				img.set_pixel(x, y, Color(0.04, 0.035, 0.03))
		for x in range(mid - 2, mid + 3):
			for y in range(40, 44):
				img.set_pixel(x, y, Color(0.62, 0.50, 0.24))
	else:
		# Lapels: two darker diagonals at the chest.
		for i in 14:
			img.set_pixel(mid - 1 - i / 2, 2 + i, _shade(base, 0.5))
			img.set_pixel(mid + 1 + i / 2, 2 + i, _shade(base, 0.5))
	return img


func _paint_window(s: int, lit: bool) -> Image:
	var img := _new_image()
	var frame := Color(0.10, 0.085, 0.07)
	for y in TEX:
		for x in TEX:
			var c: Color
			if lit:
				var d := Vector2(x - TEX * 0.5, y - TEX * 0.55).length() / (TEX * 0.7)
				c = OCHRE.lerp(Color(0.35, 0.20, 0.08), clampf(d, 0.0, 1.0))
				c = _shade(c, 0.9 + _fbm(float(x) / TEX, float(y) / TEX, 4, s) * 0.3)
				# A drawn blind across the top third.
				if y < 22:
					c = _shade(c, 0.6)
			else:
				c = _shade(Color(0.045, 0.05, 0.06), 0.8 + _fbm(float(x) / TEX, float(y) / TEX, 4, s) * 0.6)
				if (x + y) % 31 < 2 and x > 10 and x < 40:
					c = _shade(c, 1.8)
			var mx := x % 21
			var my := y % 21
			if mx <= 1 or my <= 1 or x >= TEX - 2 or y >= TEX - 2:
				c = frame
			img.set_pixel(x, y, c)
	return img


func _paint_door(s: int) -> Image:
	var img := _paint_wood(s, Color(0.13, 0.10, 0.075))
	for y in TEX:
		for x in TEX:
			var edge := x < 3 or x > TEX - 4 or y < 3 or y > TEX - 4
			var panel := (x > 9 and x < 28 or x > 35 and x < 54) and (y > 8 and y < 28 or y > 34 and y < 58)
			if edge:
				img.set_pixel(x, y, Color(0.06, 0.05, 0.04))
			elif panel:
				img.set_pixel(x, y, _shade(img.get_pixel(x, y), 0.75))
	for y in range(30, 34):
		for x in range(52, 56):
			img.set_pixel(x, y, Color(0.5, 0.38, 0.16))
	return img


func _paint_flame() -> Image:
	var img := _new_image(16, 16)
	img.fill(Color(0, 0, 0, 0))
	for y in 16:
		for x in 16:
			var u := (x - 7.5) / 8.0
			var v := (15.0 - y) / 16.0
			var w := (1.0 - v) * 0.55 * (0.4 + v * 2.2 if v < 0.3 else 1.0)
			if absf(u) < w:
				var core := absf(u) < w * 0.45 and v < 0.6
				img.set_pixel(x, y, Color(1, 1, 1, 1) if core else Color(0.85, 0.6, 0.3, 1))
	return img


## Head texture, wrapped round a sphere: u = 0.5 is the face, u = 0 the back.
## `look` keys: skin, hair, age (0..1), whiskers, moustache, beard, brow, eye,
## scar_left, bald, hair_low, spectacles, soot.
func face(key: String, look: Dictionary, blink := false) -> Texture2D:
	var name_key := "face|%s|%s" % [key, blink]
	if _tex.has(name_key):
		return _tex[name_key]
	var w := 64
	var h := 32
	var s := hash(key) & 0xffff
	var img := _new_image(w, h)
	var skin: Color = look.get("skin", Color(0.66, 0.52, 0.42))
	var hair: Color = look.get("hair", Color(0.10, 0.08, 0.06))
	var age: float = look.get("age", 0.3)
	var bald: bool = look.get("bald", false)
	var hair_low: float = look.get("hair_low", 0.34)
	var mid := w / 2
	for y in h:
		for x in w:
			var c := _shade(skin, 0.93 + _hash(x, y, s) * 0.12)
			var du := absf(float(x) - mid) / w
			var v := float(y) / h
			# Hair: the top and back of the head, coming forward to a hairline.
			var line := hair_low - du * 0.25 if du < 0.2 else hair_low + (du - 0.2) * 1.4
			if bald:
				line = 0.12 if du < 0.24 else hair_low + (du - 0.24) * 1.4
			if v < line and v < 0.72:
				c = _shade(hair, 0.8 + _hash(x, y / 2, s + 2) * 0.5)
			# The jaw falls into shade.
			if v > 0.80:
				c = _shade(c, 0.78)
			# Cheek hollows with age.
			if du > 0.07 and du < 0.11 and v > 0.52 and v < 0.74:
				c = _shade(c, 1.0 - age * 0.22)
			img.set_pixel(x, y, c)
	var dark := Color(0.05, 0.04, 0.035)
	var brow: Color = look.get("brow", _shade(hair, 0.7))
	var ey := 14
	for side in [-1, 1]:
		var ex: int = mid + side * 5
		# Socket shadow, then the eye: bold enough to survive 270 lines.
		for dx in range(-2, 3):
			for dy in range(-1, 3):
				img.set_pixel(ex + dx, ey + dy, _shade(skin, 0.70 - age * 0.10))
		if blink:
			for dx in range(-2, 3):
				img.set_pixel(ex + dx, ey + 1, _shade(skin, 0.42))
		else:
			for dx in range(-1, 2):
				img.set_pixel(ex + dx, ey, Color(0.80, 0.78, 0.72))
				img.set_pixel(ex + dx, ey + 1, Color(0.80, 0.78, 0.72))
			var iris: Color = look.get("eye", dark)
			img.set_pixel(ex, ey, iris)
			img.set_pixel(ex, ey + 1, iris)
			img.set_pixel(ex - side, ey, iris)
			img.set_pixel(ex - side, ey + 1, iris)
			for dx in range(-2, 3):
				img.set_pixel(ex + dx, ey - 1, dark)
		for dx in range(-3, 3):
			img.set_pixel(ex + dx * side, ey - 3, brow)
			if dx < 1:
				img.set_pixel(ex + dx * side, ey - 4, brow)
		if look.get("spectacles", false):
			for dx in range(-3, 4):
				img.set_pixel(ex + dx, ey - 2, dark)
				img.set_pixel(ex + dx, ey + 3, dark)
			for dy in range(-2, 4):
				img.set_pixel(ex - 3, ey + dy, dark)
				img.set_pixel(ex + 3, ey + dy, dark)
	if look.get("scar_left", false):
		for i in 6:
			img.set_pixel(mid + 6, ey - 6 + i, _shade(skin, 1.3))
	# Nose: a shadow down one side, a dark base.
	for y in range(ey, ey + 7):
		img.set_pixel(mid + 1, y, _shade(skin, 0.70))
		img.set_pixel(mid, y, _shade(skin, 1.08))
	for dx in [-2, -1, 1, 2]:
		img.set_pixel(mid + dx, ey + 7, _shade(skin, 0.50))
	# Mouth: a hard line, and the shade under the lip.
	var my := ey + 10
	for dx in range(-3, 4):
		img.set_pixel(mid + dx, my, Color(0.22, 0.11, 0.09))
		img.set_pixel(mid + dx, my + 1, _shade(skin, 0.80))
	if age > 0.45:
		for i in 4:
			img.set_pixel(mid - 4 - i / 2, ey + 6 + i, _shade(skin, 0.66))
			img.set_pixel(mid + 4 + i / 2, ey + 6 + i, _shade(skin, 0.66))
		for dx in range(-5, 6):
			if dx % 2 == 0:
				img.set_pixel(mid + dx, ey - 6, _shade(skin, 0.8))
	if look.get("moustache", false):
		for dx in range(-4, 5):
			img.set_pixel(mid + dx, my - 1, hair)
			img.set_pixel(mid + dx, my - 2, _shade(hair, 0.85))
	if look.get("whiskers", false):
		for side in [-1, 1]:
			for y in range(ey + 1, my + 4):
				for dx in range(9, 14):
					img.set_pixel(mid + side * dx, y, _shade(hair, 0.8 + _hash(dx, y, s) * 0.5))
	if look.get("beard", false):
		for y in range(my + 1, h - 3):
			for dx in range(-7, 8):
				img.set_pixel(mid + dx, y, _shade(hair, 0.8 + _hash(dx, y, s) * 0.5))
	var soot_amount: float = look.get("soot", 0.0)
	if soot_amount > 0.0:
		for y in h:
			for x in w:
				if _fbm(float(x) / w, float(y) / h, 6, s + 40) < soot_amount:
					img.set_pixel(x, y, img.get_pixel(x, y).lerp(SOOT_DARK, 0.7))
	var t := ImageTexture.create_from_image(img)
	_tex[name_key] = t
	return t


# ------------------------------------------------------------------- synth

func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


## Crossfade the tail of a buffer into its head so it loops without a click.
func _seamless(buf: PackedFloat32Array, n: int, fade: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var v := buf[i]
		if i < fade:
			var k := float(i) / fade
			v = v * k + buf[n + i] * (1.0 - k)
		out[i] = v
	return out


func _synth(sound_name: String) -> AudioStream:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(sound_name)
	if sound_name.begins_with("step_"):
		var parts := sound_name.split("_")
		return _wav(_synth_step(parts[1], rng))
	match sound_name:
		"wind":
			return _wav(_synth_wind(rng, 9.0), true)
		"breath":
			return _wav(_synth_breath(rng), true)
		"heartbeat":
			return _wav(_synth_heartbeat(), true)
		"lamp_hiss":
			return _wav(_synth_hiss(rng, 2.0), true)
		"match":
			return _wav(_synth_match(rng))
		"snuff":
			return _wav(_synth_snuff(rng))
		"gasp":
			return _wav(_synth_gasp(rng))
		"creak":
			return _wav(_synth_creak(rng))
		"blip":
			return _wav(_synth_blip())
		"page":
			return _wav(_synth_page(rng))
		"drip":
			return _wav(_synth_drip(rng))
		"slosh":
			return _wav(_synth_slosh(rng))
	push_warning("Assets: no synth for sound '%s'" % sound_name)
	return _wav(PackedFloat32Array([0.0, 0.0]))


func _synth_step(surface: String, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := 0.2
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var grain_amp := 1.0
	for i in n:
		var t := float(i) / SR
		var white := rng.randf_range(-1.0, 1.0)
		var v := 0.0
		match surface:
			"gravel":
				if i % 70 == 0:
					grain_amp = rng.randf_range(0.2, 1.0)
				lp += 0.5 * (white - lp)
				v = (white - lp * 0.6) * grain_amp * exp(-t * 16.0) * minf(t * 300.0, 1.0) * 0.5
			"mud", "earth", "grass":
				lp += 0.07 * (white - lp)
				lp2 += 0.3 * (white - lp2)
				v = lp * exp(-t * 13.0) * minf(t * 60.0, 1.0) * 1.6
				v += lp2 * exp(-t * 40.0) * 0.12
			"wood":
				lp += 0.2 * (white - lp)
				var f := 150.0 - t * 300.0
				v = sin(TAU * f * t) * exp(-t * 26.0) * 0.6 + lp * exp(-t * 55.0) * 0.4
			_:
				# cobble, stone, slate: heel click and a low thump.
				lp += 0.6 * (white - lp)
				v = (white - lp) * exp(-t * 95.0) * 0.5
				v += sin(TAU * 105.0 * t) * exp(-t * 42.0) * 0.55
				v += lp * exp(-t * 30.0) * 0.1
		out[i] = v
	return out


func _synth_wind(rng: RandomNumberGenerator, dur: float) -> PackedFloat32Array:
	var n := int(SR * dur)
	var fade := SR / 2
	var buf := PackedFloat32Array()
	buf.resize(n + fade)
	var lp := 0.0
	var lp2 := 0.0
	var gust := 0.5
	var gust_target := 0.5
	for i in n + fade:
		var white := rng.randf_range(-1.0, 1.0)
		if i % (SR / 2) == 0:
			gust_target = rng.randf_range(0.25, 1.0)
		gust += (gust_target - gust) * 0.00008
		lp += (0.012 + gust * 0.02) * (white - lp)
		lp2 += 0.15 * (white - lp2)
		buf[i] = lp * 5.0 * gust + (lp2 - lp) * 0.03 * gust
	return _seamless(buf, n, fade)


func _synth_breath(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := 1.5
	var n := int(SR * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / SR
		var white := rng.randf_range(-1.0, 1.0)
		lp += 0.35 * (white - lp)
		lp2 += 0.12 * (white - lp2)
		var v := 0.0
		if t < 0.6:
			var e := sin(PI * t / 0.6)
			v = (lp - lp2) * e * e * 0.9
		elif t > 0.7 and t < 1.4:
			var e2 := sin(PI * (t - 0.7) / 0.7)
			v = lp2 * e2 * e2 * 1.4
		out[i] = v
	return out


func _synth_heartbeat() -> PackedFloat32Array:
	var n := int(SR * 0.9)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / SR
		var v := sin(TAU * 52.0 * t) * exp(-t * 22.0) * minf(t * 200.0, 1.0)
		if t > 0.26:
			var t2 := t - 0.26
			v += sin(TAU * 62.0 * t2) * exp(-t2 * 26.0) * minf(t2 * 200.0, 1.0) * 0.7
		out[i] = v * 0.9
	return out


func _synth_hiss(rng: RandomNumberGenerator, dur: float) -> PackedFloat32Array:
	var n := int(SR * dur)
	var fade := SR / 4
	var buf := PackedFloat32Array()
	buf.resize(n + fade)
	var lp := 0.0
	for i in n + fade:
		var white := rng.randf_range(-1.0, 1.0)
		lp += 0.4 * (white - lp)
		buf[i] = (white - lp) * 0.25
	return _seamless(buf, n, fade)


func _synth_match(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(SR * 0.7)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / SR
		var white := rng.randf_range(-1.0, 1.0)
		lp += 0.25 * (white - lp)
		var v := 0.0
		if t < 0.13:
			v = (white - lp) * (0.5 + 0.5 * signf(sin(TAU * 240.0 * t))) * 0.7
		else:
			var t2 := t - 0.13
			v = lp * exp(-t2 * 7.0) * minf(t2 * 40.0, 1.0) * 1.4 + (white - lp) * exp(-t2 * 20.0) * 0.4
		out[i] = v
	return out


func _synth_snuff(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(SR * 0.35)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / SR
		var white := rng.randf_range(-1.0, 1.0)
		lp += 0.3 * (white - lp)
		out[i] = (white - lp) * exp(-t * 14.0) * 0.5 + sin(TAU * 2300.0 * t) * exp(-t * 70.0) * 0.25
	return out


func _synth_gasp(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(SR * 0.7)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / SR
		var white := rng.randf_range(-1.0, 1.0)
		lp += 0.45 * (white - lp)
		lp2 += 0.1 * (white - lp2)
		var e := minf(t * 9.0, 1.0) * exp(-maxf(t - 0.25, 0.0) * 7.0)
		out[i] = (lp - lp2) * e * 1.3
	return out


func _synth_creak(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(SR * 1.3)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var lp := 0.0
	var f := 70.0
	for i in n:
		var t := float(i) / SR
		if i % 500 == 0:
			f = 60.0 + rng.randf() * 90.0 + t * 60.0
		phase += f / SR
		var saw := fmod(phase, 1.0) * 2.0 - 1.0
		var pulse := pow(absf(saw), 6.0) * signf(saw)
		lp += 0.35 * (pulse - lp)
		var e := sin(PI * t / 1.3)
		out[i] = (pulse - lp * 0.5) * e * 0.35
	return out


func _synth_blip() -> PackedFloat32Array:
	var n := int(SR * 0.03)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / SR
		out[i] = sin(TAU * 620.0 * t) * exp(-t * 160.0) * 0.25
	return out


func _synth_page(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(SR * 0.3)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / SR
		var white := rng.randf_range(-1.0, 1.0)
		lp += 0.5 * (white - lp)
		out[i] = (white - lp) * sin(PI * t / 0.3) * (0.4 + 0.6 * rng.randf()) * 0.35
	return out


func _synth_drip(_rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(SR * 0.18)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / SR
		var f := 900.0 + 1400.0 * exp(-t * 30.0)
		out[i] = sin(TAU * f * t) * exp(-t * 34.0) * 0.4
	return out


func _synth_slosh(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n := int(SR * 0.9)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / SR
		var white := rng.randf_range(-1.0, 1.0)
		lp += (0.05 + 0.1 * sin(PI * t / 0.9)) * (white - lp)
		out[i] = lp * sin(PI * t / 0.9) * 2.2
	return out
