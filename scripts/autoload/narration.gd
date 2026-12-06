extends Node
## Narration, dialogue and radio lines. Text + timing live in narration/lines.json
## (source of truth); each line id may have a recording at narration/audio/<ID>.wav.
## The shipped .wav files are silent placeholders. Autoload: Narration.

signal line_started(id: String, speaker: String, text: String)
signal line_finished(id: String)

const LINES_PATH := "res://narration/lines.json"
const AUDIO_DIR := "res://narration/audio/"

var lines: Dictionary = {}
var _player: AudioStreamPlayer
var _token := 0
var history: Array = []
var _lengths: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.bus = "Voice"
	add_child(_player)
	reload()


func reload() -> void:
	lines = {}
	if FileAccess.file_exists(LINES_PATH):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(LINES_PATH))
		if d is Dictionary:
			lines = d


func has_line(id: String) -> bool:
	return lines.has(id)


func text_of(id: String) -> String:
	return String((lines.get(id, {}) as Dictionary).get("text", id))


func speaker_of(id: String) -> String:
	return String((lines.get(id, {}) as Dictionary).get("speaker", ""))


func duration_of(id: String) -> float:
	var e: Dictionary = lines.get(id, {})
	if e.has("dur"):
		return float(e["dur"])
	return clampf(2.0 + float(text_of(id).length()) * 0.055, 2.5, 12.0)


## How long `say(id)` will hold the line: the recording's length when there is one,
## otherwise the estimate from the text.
func play_time(id: String) -> float:
	if _lengths.has(id):
		return _lengths[id]
	var dur := duration_of(id)
	var ap := AUDIO_DIR + id + ".wav"
	if ResourceLoader.exists(ap):
		var st: AudioStream = load(ap)
		if st != null and st.get_length() > 0.5:
			dur = st.get_length()
	_lengths[id] = dur
	return dur


## Speak a line: subtitle + audio. Awaitable; resolves when the line is over.
## A newer line interrupts an older one.
func say(id: String, hold := 0.35) -> void:
	_token += 1
	var my := _token
	if not lines.has(id):
		push_warning("Narration: unknown line id '%s'" % id)
	var speaker := speaker_of(id)
	var txt := text_of(id)
	history.append(id)
	var dur := play_time(id)
	var ap := AUDIO_DIR + id + ".wav"
	_player.stop()
	if ResourceLoader.exists(ap) and not Game.fast:
		_player.stream = load(ap)
		_player.bus = "Radio" if speaker == "RADIO" else "Voice"
		_player.play()
	line_started.emit(id, speaker, txt)
	await Game.wait(dur)
	if my != _token:
		return
	line_finished.emit(id)
	await Game.wait(hold)


## Fire-and-forget version.
func say_async(id: String) -> void:
	say(id)


## Speak several lines in order.
func say_all(ids: Array, gap := 0.25) -> void:
	for id in ids:
		await say(String(id), gap)


func stop() -> void:
	_token += 1
	_player.stop()
	line_finished.emit("")
