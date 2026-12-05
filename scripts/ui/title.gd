extends Control
## Title card (placeholder until M5 dresses it).


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var l := Label.new()
	l.text = "HARLAN ROAD"
	l.set_anchors_preset(Control.PRESET_CENTER)
	add_child(l)
