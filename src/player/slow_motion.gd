class_name SlowMotion
extends RefCounted
## The slow-motion meter. It runs in real time and asks `Clock` for the scale.

const SOURCE: StringName = &"slow_motion"

## Too little to start with, so an empty meter does not flicker.
const MIN_START: float = 0.05

var meter: float = 1.0
var is_active: bool = false

var _values: MovementValues


func _init(values: MovementValues) -> void:
	_values = values


func tick(toggled: bool, real_delta: float) -> void:
	if toggled:
		set_active(not is_active and meter >= MIN_START)
	if is_active:
		meter -= real_delta / _values.slow_motion_duration_s
		if meter <= 0.0:
			set_active(false)
	else:
		meter += real_delta / _values.slow_motion_refill_s
	meter = clampf(meter, 0.0, 1.0)


## The reward for one kill.
func add_kill() -> void:
	meter = minf(meter + _values.slow_motion_kill_gain, 1.0)


func set_active(active: bool) -> void:
	is_active = active
	if active:
		Clock.set_scale(SOURCE, _values.slow_motion_scale)
	else:
		Clock.clear_scale(SOURCE)
