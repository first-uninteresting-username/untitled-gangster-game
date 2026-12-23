class_name Vehicle
extends AnimatableBody3D
## What the player needs from anything they can ride. M3 adds real vehicles on top of this.

const GROUP: StringName = &"vehicle"

## Where the driver's feet are, relative to the vehicle.
var seat: Vector3 = Vector3.ZERO

var velocity: Vector3 = Vector3.ZERO


func _enter_tree() -> void:
	add_to_group(GROUP)
	sync_to_physics = false
	# Move before the player, who follows the seat.
	process_physics_priority = -10


func seat_position() -> Vector3:
	return global_transform * seat
