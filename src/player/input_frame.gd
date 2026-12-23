class_name InputFrame
extends RefCounted
## Everything the simulation may know about player input in one physics tick.
##
## The simulation reads only this, never `Input`, so a recording can stand in for a person.

## Strafe (x, right is positive) and forward (y, forward is positive). Length is at most 1.
var move: Vector2 = Vector2.ZERO

## Change in view direction this tick in radians: yaw (x) and pitch (y). Already in real time, so
## slow motion does not slow aiming.
var look: Vector2 = Vector2.ZERO

## Buttons that are down, as bits indexed by [enum Controls.GameButton].
var held: int = 0

## Buttons that went down this tick.
var pressed: int = 0


func is_held(button: Controls.GameButton) -> bool:
	return held & (1 << button) != 0


func is_just_pressed(button: Controls.GameButton) -> bool:
	return pressed & (1 << button) != 0


func to_array() -> Array[float]:
	return [held, pressed, move.x, move.y, look.x, look.y]


static func from_array(data: Array) -> InputFrame:
	var frame: InputFrame = InputFrame.new()
	frame.held = int(data[0] as float)
	frame.pressed = int(data[1] as float)
	frame.move = Vector2(data[2], data[3])
	frame.look = Vector2(data[4], data[5])
	return frame
