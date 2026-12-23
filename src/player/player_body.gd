class_name PlayerBody
extends CharacterBody3D
## The player's physical body. For M0 it only flies, so the debug tools have something to drive.
## M1 adds the movement controller here; noclip and the state functions stay.

const GROUP: StringName = &"player"
const MAX_PITCH: float = deg_to_rad(89.0)
const FLY_ACCELERATION: float = 12.0

var yaw: float = 0.0
var pitch: float = 0.0

@onready var camera: Camera3D = $Camera


func _enter_tree() -> void:
	add_to_group(GROUP)


func _physics_process(delta: float) -> void:
	var input: InputFrame = PlayerInput.current
	yaw = wrapf(yaw + input.look.x, -PI, PI)
	pitch = clampf(pitch + input.look.y, -MAX_PITCH, MAX_PITCH)
	_apply_view()
	_fly(input, delta)


## The name of the current movement state, for the debug overlay.
func state_name() -> String:
	return "noclip" if Cheats.noclip else "fly"


## Moves the body without interpolating from the old position, and stops it.
func teleport(target: Vector3) -> void:
	global_position = target
	velocity = Vector3.ZERO
	reset_physics_interpolation()


## Everything a replay needs to start from the same situation, as plain JSON data.
func get_state() -> Dictionary:
	var at: Vector3 = global_position
	return {
		"position": [at.x, at.y, at.z],
		"velocity": [velocity.x, velocity.y, velocity.z],
		"yaw": yaw,
		"pitch": pitch,
	}


func set_state(state: Dictionary) -> void:
	teleport(vector_from(state["position"]))
	velocity = vector_from(state["velocity"])
	yaw = state["yaw"]
	pitch = state["pitch"]
	_apply_view()


static func vector_from(data: Array) -> Vector3:
	return Vector3(data[0], data[1], data[2])


func _apply_view() -> void:
	camera.basis = Basis.from_euler(Vector3(pitch, yaw, 0.0))


func _fly(input: InputFrame, delta: float) -> void:
	var direction: Vector3 = camera.basis * Vector3(input.move.x, 0.0, -input.move.y)
	direction.y += float(input.is_held(Controls.GameButton.JUMP))
	direction.y -= float(input.is_held(Controls.GameButton.CROUCH))
	var speed: float = Tuning.get_value("base:player_movement.noclip_speed")
	var target: Vector3 = direction.limit_length() * speed
	velocity = velocity.lerp(target, 1.0 - exp(-FLY_ACCELERATION * delta))
	if Cheats.noclip:
		global_position += velocity * delta
	else:
		move_and_slide()
