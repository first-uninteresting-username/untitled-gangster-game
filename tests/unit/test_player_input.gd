extends GutTest

const JUMP: Controls.GameButton = Controls.GameButton.JUMP


func before_each() -> void:
	PlayerInput.enabled = true
	PlayerInput.stop_replay()


func after_each() -> void:
	for event: InputEvent in _events_to_release:
		_send(event, false)
	_events_to_release.clear()
	PlayerInput.enabled = true


var _events_to_release: Array[InputEvent] = []


func test_every_button_has_an_action() -> void:
	for button: Controls.GameButton in Controls.GameButton.values():
		assert_true(InputMap.has_action(Controls.action(button)), Controls.action(button))


func test_every_action_works_on_a_controller_and_keyboard_or_mouse() -> void:
	# Actions that one device reaches in another way: the tap-or-hold pairs, weapon slots (the
	# wheel), mouse look, and stepping back through weapons.
	var exempt: Array[StringName] = [&"reload", &"interact", &"weapon_next", &"weapon_previous"]
	exempt.append_array(
		[&"weapon_wheel", &"reload_or_interact", &"next_or_wheel"] as Array[StringName]
	)
	for name: StringName in InputMap.get_actions():
		if name in exempt or name.begins_with("ui_") or name.begins_with("spatial_editor"):
			continue
		if name.begins_with("look_") or name.begins_with("weapon_"):
			continue
		var on_pad: bool = false
		var on_desk: bool = false
		for event: InputEvent in InputMap.action_get_events(name):
			if event is InputEventJoypadButton or event is InputEventJoypadMotion:
				on_pad = true
			else:
				on_desk = true
		assert_true(on_pad and on_desk, name)


func test_press_is_reported_for_one_tick() -> void:
	_press(_key(KEY_SPACE))
	await _next_sample()
	assert_true(PlayerInput.current.is_just_pressed(JUMP))
	assert_true(PlayerInput.current.is_held(JUMP))
	await _next_sample()
	assert_false(PlayerInput.current.is_just_pressed(JUMP))
	assert_true(PlayerInput.current.is_held(JUMP))


func test_press_and_release_between_ticks_is_not_lost() -> void:
	_send(_key(KEY_SPACE), true)
	_send(_key(KEY_SPACE), false)
	await _next_sample()
	assert_true(PlayerInput.current.is_just_pressed(JUMP))
	await _next_sample()
	assert_false(PlayerInput.current.is_held(JUMP))


func test_forward_is_positive_y() -> void:
	_press(_key(KEY_W))
	await _next_sample()
	assert_eq(PlayerInput.current.move, Vector2(0.0, 1.0))


func test_disabled_input_is_neutral() -> void:
	PlayerInput.enabled = false
	_press(_key(KEY_SPACE))
	_press(_key(KEY_W))
	await _next_sample()
	assert_eq(PlayerInput.current.held, 0)
	assert_eq(PlayerInput.current.move, Vector2.ZERO)


func test_controller_tap_and_hold_are_separate_buttons() -> void:
	var cases: Dictionary[JoyButton, Array] = {
		JOY_BUTTON_X: [Controls.GameButton.RELOAD, Controls.GameButton.INTERACT],
		JOY_BUTTON_Y: [Controls.GameButton.WEAPON_NEXT, Controls.GameButton.WEAPON_WHEEL],
	}
	for button: JoyButton in cases:
		_send(_pad(button), true)
		await _next_sample()
		assert_eq(PlayerInput.current.held, 0, "undecided while down")
		_send(_pad(button), false)
		await _next_sample()
		assert_eq(PlayerInput.current.pressed, 1 << (cases[button][0] as int), "tap")

		_send(_pad(button), true)
		await wait_seconds(InputSampler.TAP_MAX_MS / 1000.0 + 0.1)
		assert_eq(PlayerInput.current.held, 1 << (cases[button][1] as int), "hold")
		_send(_pad(button), false)
		await _next_sample()
		assert_eq(PlayerInput.current.held, 0, "released")


func test_device_switch_is_announced_once() -> void:
	_send(_key(KEY_SPACE), false)
	watch_signals(Events)
	_send(_pad(JOY_BUTTON_A), true)
	_send(_pad(JOY_BUTTON_A), false)
	assert_signal_emit_count(Events, "input_device_changed", 1)
	assert_true(PlayerInput.is_gamepad)


func test_recording_survives_a_file_round_trip_exactly() -> void:
	var recording: InputRecording = InputRecording.new()
	recording.start_state = { "yaw": 0.1 }
	var frame: InputFrame = InputFrame.new()
	frame.held = 1 << Controls.GameButton.WEAPON_8
	frame.pressed = 5
	frame.move = Vector2(0.1, -0.7)
	frame.look = Vector2(1.0 / 3.0, 1e-7)
	recording.frames.append(frame)
	assert_eq(recording.save("user://recordings/test.json"), OK)
	var errors: Array[String] = []
	var loaded: InputRecording = InputRecording.load_file("user://recordings/test.json", errors)
	assert_eq(errors.size(), 0)
	assert_eq(loaded.start_state["yaw"], 0.1)
	assert_eq(loaded.frames[0].to_array(), frame.to_array())


## Waits for exactly one new frame. `wait_physics_frames(1)` spans one or two ticks, depending on
## when in the tick it is called.
func _next_sample() -> void:
	var before: InputFrame = PlayerInput.current
	while PlayerInput.current == before:
		await get_tree().physics_frame


func _press(event: InputEvent) -> void:
	_events_to_release.append(event)
	_send(event, true)


func _send(event: InputEvent, pressed: bool) -> void:
	var copy: InputEvent = event.duplicate()
	copy.set(&"pressed", pressed)
	Input.parse_input_event(copy)
	Input.flush_buffered_events()


func _key(keycode: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = keycode
	return event


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	return event
