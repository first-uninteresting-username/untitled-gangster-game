extends GutTest

const FILE: String = "user://test_settings.json"


func after_each() -> void:
	Settings.reset()
	Settings.reset_bindings()


func test_options_survive_a_file_round_trip() -> void:
	Settings.set_value("fov", 111.0)
	Settings.set_value("invert_look", true)
	assert_eq(Settings.save(FILE), OK)
	Settings.reset()
	Settings.load_file(FILE)
	assert_eq(Settings.number("fov"), 111.0)
	assert_true(Settings.flag("invert_look"))


func test_unusable_values_become_defaults_or_limits() -> void:
	var bad: Dictionary = { "fov": 999, "invert_look": 3, "screen_shake": "much" }
	JsonFile.write(
		FILE,
		{ "options": bad, "bindings": { "keyboard:jump": { "kind": "x" }, "a": 1 } },
	)
	Settings.load_file(FILE)
	Settings.apply_bindings()
	assert_eq(Settings.number("fov"), 130.0)
	assert_false(Settings.flag("invert_look"))
	assert_eq(Settings.number("screen_shake"), 1.0)
	assert_eq(_code("jump"), KEY_SPACE)


func test_rebinding_swaps_with_the_action_that_used_the_key_and_is_saved() -> void:
	Settings.rebind(&"jump", _key(KEY_E))
	assert_eq(_code("jump"), KEY_E)
	assert_eq(_code("hook"), KEY_SPACE)
	assert_not_null(Controls.binding(&"jump", true), "the controller binding is untouched")
	Settings.save(FILE)
	Settings.reset_bindings()
	assert_eq(_code("jump"), KEY_SPACE)
	Settings.load_file(FILE)
	Settings.apply_bindings()
	assert_eq(_code("jump"), KEY_E)
	assert_eq(_code("hook"), KEY_SPACE)


func test_a_key_taken_from_an_action_stays_taken_after_a_restart() -> void:
	# The weapon wheel has no key to give back.
	Settings.rebind(&"weapon_wheel", _key(KEY_R))
	Settings.save(FILE)
	Settings.reset_bindings()
	Settings.load_file(FILE)
	Settings.apply_bindings()
	assert_eq(_code("weapon_wheel"), KEY_R)
	assert_null(Controls.binding(&"reload", false))


func test_prompts_follow_the_device_and_the_binding() -> void:
	var jump: Controls.GameButton = Controls.GameButton.JUMP
	PlayerInput.is_gamepad = false
	assert_eq(Controls.prompt(jump, false), "Space")
	assert_eq(Controls.prompt(jump, true), "A")
	assert_eq(Controls.prompt(Controls.GameButton.INTERACT, true), "hold X")
	var hint: MoveSign = MoveSign.create("{jump}!", Vector3.ZERO)
	add_child_autofree(hint)
	Settings.rebind(&"jump", _key(KEY_J))
	assert_eq(hint.text, "J!")


func test_movement_values_match_the_tuning_entry() -> void:
	var fields: Array[String] = []
	for info: Dictionary in (
		load("res://src/player/movement_values.gd") as Script
	).get_script_property_list():
		if info["type"] == TYPE_FLOAT:
			fields.append(info["name"])
	var names: Array[String] = []
	names.assign((Content.get_entry(MovementValues.ENTRY)["values"] as Dictionary).keys())
	fields.sort()
	names.sort()
	assert_eq(fields, names)


func test_movement_values_follow_live_edits_and_reload() -> void:
	var values: MovementValues = MovementValues.new()
	Tuning.set_value("base:player_movement.run_speed", 20.0)
	assert_eq(values.run_speed, 20.0)
	Tuning.reload()
	assert_eq(values.run_speed, 11.0)


func _code(action: StringName) -> Key:
	return (Controls.binding(action, false) as InputEventKey).physical_keycode


func test_swapped_keys_follow_the_system() -> void:
	# What `caps:swapescape` sends for the key labeled Caps Lock, and for the one labeled Esc.
	var caps: InputEventKey = _swapped(KEY_ESCAPE, KEY_CAPSLOCK)
	var escape: InputEventKey = _swapped(KEY_CAPSLOCK, KEY_ESCAPE)
	assert_true(caps.is_action_pressed(&"pause"))
	assert_false(escape.is_action_pressed(&"pause"))
	Settings.rebind(&"crouch", Controls.event_from_json(Controls.event_to_json(escape)))
	assert_true(escape.is_action_pressed(&"crouch"))
	assert_false(caps.is_action_pressed(&"crouch"))


func test_letters_stay_at_their_position() -> void:
	# The key at Q's place on a French keyboard.
	assert_true(_swapped(KEY_A, KEY_Q).is_action_pressed(&"slow_motion"))


func _swapped(logical: Key, physical: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = logical
	event.physical_keycode = physical
	event.pressed = true
	return event


func _key(keycode: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = keycode
	return event
