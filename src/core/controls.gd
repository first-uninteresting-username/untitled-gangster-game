class_name Controls
## The default input map (SPEC.md section 4). Installed at startup by `PlayerInput`.
##
## It lives in code, not in project.godot, because the serialized form is unreadable in a diff.
## Letters and digits are physical positions, so the layout also works on non-QWERTY keyboards.
## Named keys such as Esc, Ctrl and Caps Lock follow the system, so swapped keys stay swapped.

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
	AIM,
}

const STICK_DEADZONE: float = 0.15
const TRIGGER_DEADZONE: float = 0.3

## Controller buttons with one meaning for a tap and another for a hold.
const TAP_HOLDS: Array[Dictionary] = [
	{ "action": &"reload_or_interact", "tap": GameButton.RELOAD, "hold": GameButton.INTERACT },
	{ "action": &"next_or_wheel", "tap": GameButton.WEAPON_NEXT, "hold": GameButton.WEAPON_WHEEL },
]

const MOUSE_NAMES: Dictionary[MouseButton, String] = {
	MOUSE_BUTTON_LEFT: "LMB",
	MOUSE_BUTTON_RIGHT: "RMB",
	MOUSE_BUTTON_MIDDLE: "MMB",
	MOUSE_BUTTON_WHEEL_UP: "Wheel up",
	MOUSE_BUTTON_WHEEL_DOWN: "Wheel down",
}
const PAD_NAMES: Dictionary[JoyButton, String] = {
	JOY_BUTTON_A: "A",
	JOY_BUTTON_B: "B",
	JOY_BUTTON_X: "X",
	JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "View",
	JOY_BUTTON_START: "Menu",
	JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-pad up",
	JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left",
	JOY_BUTTON_DPAD_RIGHT: "D-pad right",
}
const AXIS_NAMES: Dictionary[JoyAxis, String] = {
	JOY_AXIS_LEFT_X: "Left stick X",
	JOY_AXIS_LEFT_Y: "Left stick Y",
	JOY_AXIS_RIGHT_X: "Right stick X",
	JOY_AXIS_RIGHT_Y: "Right stick Y",
	JOY_AXIS_TRIGGER_LEFT: "LT",
	JOY_AXIS_TRIGGER_RIGHT: "RT",
}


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


static func is_from_controller(event: InputEvent) -> bool:
	return event is InputEventJoypadButton or event is InputEventJoypadMotion


## Returns the binding of an action on one kind of device, or null.
static func binding(name: StringName, controller: bool) -> InputEvent:
	for event: InputEvent in InputMap.action_get_events(name):
		if is_from_controller(event) == controller:
			return event
	return null


## Replaces the binding of an action on the event's kind of device. If another action used the
## event, that action takes the old one, so nothing becomes unreachable.
static func rebind(name: StringName, event: InputEvent) -> void:
	var controller: bool = is_from_controller(event)
	var old: InputEvent = binding(name, controller)
	event.device = -1
	for other: StringName in _defaults():
		var used: InputEvent = binding(other, controller)
		if other == name or used == null or not used.is_match(event):
			continue
		InputMap.action_erase_event(other, used)
		if old != null:
			InputMap.action_add_event(other, old)
	if old != null:
		InputMap.action_erase_event(name, old)
	InputMap.action_add_event(name, event)


## A short name for a prompt, such as "Space" or "RB".
static func describe(event: InputEvent) -> String:
	if event is InputEventKey:
		var physical: Key = key_of(event as InputEventKey)
		if physical & KEY_SPECIAL:
			return OS.get_keycode_string(physical)
		if DisplayServer.get_name() == "headless":
			return OS.get_keycode_string(physical)
		return OS.get_keycode_string(DisplayServer.keyboard_get_label_from_physical(physical))
	if event is InputEventMouseButton:
		var button: MouseButton = (event as InputEventMouseButton).button_index
		return MOUSE_NAMES.get(button, "Mouse %d" % button)
	if event is InputEventJoypadButton:
		var button: JoyButton = (event as InputEventJoypadButton).button_index
		return PAD_NAMES.get(button, "Button %d" % button)
	if event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event
		var axis: String = AXIS_NAMES.get(motion.axis, "Axis %d" % motion.axis)
		if motion.axis >= JOY_AXIS_TRIGGER_LEFT:
			return axis
		return axis + (" +" if motion.axis_value > 0.0 else " -")
	return "-"


## Which key the player means: what the system calls it for named keys, otherwise its position.
static func key_of(event: InputEventKey) -> Key:
	if event.keycode & KEY_SPECIAL or event.physical_keycode == KEY_NONE:
		return event.keycode
	return event.physical_keycode


## The prompt for a gameplay button on the device used last.
static func prompt(button: GameButton, controller: bool) -> String:
	var event: InputEvent = binding(action(button), controller)
	if event == null and controller:
		for pair: Dictionary in TAP_HOLDS:
			if pair["hold"] == button:
				return "hold " + describe(binding(pair["action"], true))
			if pair["tap"] == button:
				return describe(binding(pair["action"], true))
	return describe(event)


static func event_to_json(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		return { "kind": "key", "code": key_of(event as InputEventKey) }
	if event is InputEventMouseButton:
		return { "kind": "mouse", "code": (event as InputEventMouseButton).button_index }
	if event is InputEventJoypadButton:
		return { "kind": "pad", "code": (event as InputEventJoypadButton).button_index }
	var motion: InputEventJoypadMotion = event
	return { "kind": "axis", "code": motion.axis, "sign": signf(motion.axis_value) }


## Returns null if the data is not a binding.
static func event_from_json(data: Dictionary) -> InputEvent:
	var code: Variant = data.get("code")
	if code is not float and code is not int:
		return null
	match data.get("kind"):
		"key":
			return _key(int(code as float) as Key)
		"mouse":
			return _mouse(int(code as float) as MouseButton)
		"pad":
			return _pad(int(code as float) as JoyButton)
		"axis":
			var direction: float = -1.0 if data.get("sign") == -1.0 else 1.0
			return _axis(int(code as float) as JoyAxis, direction)
	return null


## The actions a player can rebind, in menu order.
static func rebindable() -> Array[StringName]:
	return _defaults().keys()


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
		&"aim": [_mouse(MOUSE_BUTTON_RIGHT), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)],
		&"alt_fire": [_mouse(MOUSE_BUTTON_MIDDLE), _pad(JOY_BUTTON_DPAD_RIGHT)],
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
	if keycode & KEY_SPECIAL:
		event.keycode = keycode
	else:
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
