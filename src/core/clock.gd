class_name GameClock
extends Node
## Autoload `Clock`: the only owner of `Engine.time_scale` (SPEC.md section 13).
##
## Each system requests a scale under its own name, and the requests multiply. Slow motion and a
## debug speed therefore combine, and neither can cancel the other by accident.
##
## Godot keeps the physics tick rate constant in real time and scales `delta` instead.

const MIN_SCALE: float = 0.01
const MAX_SCALE: float = 10.0

var _requests: Dictionary[StringName, float] = { }


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func set_scale(source: StringName, scale: float) -> void:
	_requests[source] = scale
	_apply()


func clear_scale(source: StringName) -> void:
	_requests.erase(source)
	_apply()


## Returns the scale that [param source] requested, or 1 if it requested none.
func get_scale(source: StringName) -> float:
	return _requests.get(source, 1.0)


func _apply() -> void:
	var product: float = 1.0
	for scale: float in _requests.values():
		product *= scale
	product = clampf(product, MIN_SCALE, MAX_SCALE)
	if product == Engine.time_scale:
		return
	Engine.time_scale = product
	Events.time_scale_changed.emit(product)
