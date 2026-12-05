extends Node
## Electrical state of the farm + registry of every electric light. The Mothman is drawn
## to whatever `lit_sources()` returns. Autoload: Power.

signal power_changed(on: bool)
signal light_toggled(light: Node)

var grid_on := true
var breaker_on := true
var lights: Array = []


func has_power() -> bool:
	return grid_on and breaker_on


func set_grid(on: bool) -> void:
	var before := has_power()
	grid_on = on
	if before != has_power():
		power_changed.emit(has_power())


func set_breaker(on: bool) -> void:
	var before := has_power()
	breaker_on = on
	if before != has_power():
		power_changed.emit(has_power())


func register(l: Node) -> void:
	if not lights.has(l):
		lights.append(l)


func unregister(l: Node) -> void:
	lights.erase(l)


func reset() -> void:
	grid_on = true
	breaker_on = true
	lights = lights.filter(func(l: Variant) -> bool: return is_instance_valid(l))


## Every light that is currently shining: [{"pos": Vector3, "strength": float, "node": Node}]
func lit_sources() -> Array:
	var out: Array = []
	for l in lights:
		if is_instance_valid(l) and l.is_lit():
			out.append({"pos": l.global_position, "strength": l.attract, "node": l})
	return out


func lit_count(group := "") -> int:
	var n := 0
	for l in lights:
		if is_instance_valid(l) and l.is_lit() and (group == "" or l.group == group):
			n += 1
	return n


func by_group(group: String) -> Array:
	return lights.filter(func(l: Variant) -> bool: return is_instance_valid(l) and l.group == group)


func by_id(light_id: String) -> Node:
	for l in lights:
		if is_instance_valid(l) and l.light_id == light_id:
			return l
	return null


## Switch every mains light in a group ("" = all) on or off (story use).
func set_group(group: String, on: bool) -> void:
	for l in lights:
		if is_instance_valid(l) and l.needs_mains and (group == "" or l.group == group):
			l.set_on(on)


## Flicker all powered mains lights for `duration` seconds (storytelling).
func flicker_all(duration: float, depth := 0.8, group := "") -> void:
	for l in lights:
		if is_instance_valid(l) and l.needs_mains and (group == "" or l.group == group):
			l.flicker(duration, depth)
