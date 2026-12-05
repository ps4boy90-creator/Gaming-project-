extends Node
## Noise system. Every audible action reports here; the Mothman listens to this signal
## and to nothing else about what the player is doing. Autoload: NoiseSys.

signal emitted(pos: Vector3, radius: float, kind: String)

## Reference radii in metres (how far away the noise can be heard).
const R := {
	"step_crouch": 1.5, "step_walk": 4.0, "step_sprint": 9.0, "breath": 2.0,
	"gasp": 5.0, "door": 6.0, "door_slam": 10.0, "drawer": 4.0, "switch": 2.0,
	"prop": 8.0, "glass": 18.0, "gunshot": 80.0, "breaker": 9.0, "knock": 5.0,
	"furniture": 9.0, "radio": 3.0, "pickup": 1.5, "truck": 22.0, "gate": 10.0,
	"voice": 6.0,
}
const LOUD_RADIUS := 14.0

var last_pos := Vector3.ZERO
var last_radius := 0.0
var last_kind := ""
var last_time := -100.0
var recent: Array = []


func emit(pos: Vector3, radius: float, kind := "generic") -> void:
	last_pos = pos
	last_radius = radius
	last_kind = kind
	last_time = Time.get_ticks_msec() / 1000.0
	recent.append({"pos": pos, "radius": radius, "kind": kind, "t": last_time})
	if recent.size() > 24:
		recent.pop_front()
	if radius >= LOUD_RADIUS and bool(Game.get_flag("count_loud", false)):
		Game.add_flag("loud_events")
	emitted.emit(pos, radius, kind)


## Emit by reference name (see R).
func emit_kind(pos: Vector3, kind: String, scale := 1.0) -> void:
	emit(pos, float(R.get(kind, 4.0)) * scale, kind)


func age() -> float:
	return Time.get_ticks_msec() / 1000.0 - last_time
