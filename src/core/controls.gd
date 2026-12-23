class_name Controls
## The default input map (SPEC.md section 4). Installed at startup by `PlayerInput`.
##
## It lives in code, not in project.godot, because the serialized form is unreadable in a diff.
## Keys are physical positions, so the layout also works on non-QWERTY keyboards.

## Gameplay buttons that reach the simulation through an [InputFrame]. The value is the bit index,
## and recordings store it: append new buttons at the end.
enum GameButton {
	JUMP,
	DASH,
	CROUCH,
	FIRE,
	ALT_FIRE,
	HOOK,
	SLOW_MOTION,
	HEAL,
	RELOAD,
	INTERACT,
	MELEE,
	CAMERA_TOGGLE,
	WEAPON_NEXT,
	WEAPON_PREVIOUS,
	WEAPON_WHEEL,
	WEAPON_1,
	WEAPON_2,
	WEAPON_3,
	WEAPON_4,
	WEAPON_5,
	WEAPON_6,
	WEAPON_7,
	WEAPON_8,
}

const STICK_DEADZONE: float = 0.15
const TRIGGER_DEADZONE: float = 0.3

## Controller buttons with one meaning for a tap and another for a hold.
const TAP_HOLDS: Array[Dictionary] = [
	{ "action": &"reload_or_interact", "tap": GameButton.RELOAD, "hold": GameButton.INTERACT },
	{ "action": &"next_or_wheel", "tap": GameButton.WEAPON_NEXT, "hold": GameButton.WEAPON_WHEEL },
]


## Returns the InputMap action for a gameplay button.
static func action(button: GameButton) -> StringName:
	return StringName((GameButton.find_key(button) as String).to_lower())


## Replaces the project's actions with the defaults. Built-in `ui_*` actions are kept.
static func install() -> void:
	var map: Dictionary[StringName, Array] = _defaults()
	for name: StringName in map:
		var is_stick: bool = name.begins_with("move_") or name.begins_with("look_")
		if InputMap.has_action(name):
			InputMap.erase_action(name)
		InputMap.add_action(name, STICK_DEADZONE if is_stick else TRIGGER_DEADZONE)
		for event: InputEvent in map[name]:
			event.device = -1
			InputMap.action_add_event(name, event)


static func _defaults() -> Dictionary[StringName, Array]:
	var map: Dictionary[StringName, Array] = {
		&"move_left": [_key(KEY_A), _axis(JOY_AXIS_LEFT_X, -1.0)],
		&"move_right": [_key(KEY_D), _axis(JOY_AXIS_LEFT_X, 1.0)],
		&"move_forward": [_key(KEY_W), _axis(JOY_AXIS_LEFT_Y, -1.0)],
		&"move_back": [_key(KEY_S), _axis(JOY_AXIS_LEFT_Y, 1.0)],
		&"look_left": [_axis(JOY_AXIS_RIGHT_X, -1.0)],
		&"look_right": [_axis(JOY_AXIS_RIGHT_X, 1.0)],
		&"look_up": [_axis(JOY_AXIS_RIGHT_Y, -1.0)],
		&"look_down": [_axis(JOY_AXIS_RIGHT_Y, 1.0)],
		&"jump": [_key(KEY_SPACE), _pad(JOY_BUTTON_A)],
		&"dash": [_key(KEY_SHIFT), _pad(JOY_BUTTON_B)],
		&"crouch": [_key(KEY_CTRL), _pad(JOY_BUTTON_RIGHT_SHOULDER)],
		&"fire": [_mouse(MOUSE_BUTTON_LEFT), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)],
		&"alt_fire": [_mouse(MOUSE_BUTTON_RIGHT), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)],
		&"hook": [_key(KEY_E), _pad(JOY_BUTTON_LEFT_SHOULDER)],
		&"slow_motion": [_key(KEY_Q), _pad(JOY_BUTTON_LEFT_STICK)],
		&"heal": [_key(KEY_F), _pad(JOY_BUTTON_DPAD_UP)],
		&"reload": [_key(KEY_R)],
		&"interact": [_key(KEY_G)],
		&"reload_or_interact": [_pad(JOY_BUTTON_X)],
		&"melee": [_key(KEY_V), _pad(JOY_BUTTON_RIGHT_STICK)],
		&"camera_toggle": [_key(KEY_C), _pad(JOY_BUTTON_DPAD_DOWN)],
		&"weapon_next": [_mouse(MOUSE_BUTTON_WHEEL_DOWN)],
		&"weapon_previous": [_mouse(MOUSE_BUTTON_WHEEL_UP)],
		&"weapon_wheel": [],
		&"next_or_wheel": [_pad(JOY_BUTTON_Y)],
		&"map": [_key(KEY_M), _pad(JOY_BUTTON_BACK)],
		&"pause": [_key(KEY_ESCAPE), _pad(JOY_BUTTON_START)],
	}
	for slot: int in 8:
		map[action(GameButton.WEAPON_1 + slot as GameButton)] = [_key(KEY_1 + slot as Key)]
	return map


static func _key(keycode: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = keycode
	return event


static func _mouse(button: MouseButton) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	return event


static func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	return event


static func _axis(axis: JoyAxis, direction: float) -> InputEventJoypadMotion:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = direction
	return event
