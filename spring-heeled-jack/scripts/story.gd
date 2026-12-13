extends Node
## All story text lives in res://data/story.json. Nothing in code holds a line
## of dialogue, a clue, a label or a title card. Edit the JSON, not the scripts.

const PATH := "res://data/story.json"

var data: Dictionary = {}


func _ready() -> void:
	reload()


func reload() -> void:
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		push_error("Story: cannot open %s" % PATH)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Story: %s is not valid JSON" % PATH)
		return
	data = parsed


## Look up a value by dotted path, for example Story.at("cards.night1.title").
func at(path: String, fallback: Variant = null) -> Variant:
	var node: Variant = data
	for key in path.split("."):
		if typeof(node) == TYPE_DICTIONARY and node.has(key):
			node = node[key]
		else:
			if fallback == null:
				push_warning("Story: missing '%s'" % path)
				return path
			return fallback
	return node


func text(path: String) -> String:
	return str(at(path))


## Text that may not be there: "" when it is missing, and no warning.
func opt(path: String) -> String:
	return str(at(path, ""))


func label(id: String) -> String:
	return str(at("labels." + id, id))


## A talk is a list of {speaker, text} lines with a night and a trigger.
func talk(id: String) -> Array:
	var t: Variant = at("talks." + id, {})
	if typeof(t) == TYPE_DICTIONARY and t.has("lines"):
		return t["lines"]
	push_warning("Story: no talk '%s'" % id)
	return []


func card(id: String) -> Dictionary:
	var c: Variant = at("cards." + id, {})
	return c if typeof(c) == TYPE_DICTIONARY else {}
