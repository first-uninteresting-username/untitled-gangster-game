extends GutTest

var _main: Node3D
var _player: PlayerBody


func before_each() -> void:
	_main = (load("res://src/core/main.tscn") as PackedScene).instantiate()
	add_child_autofree(_main)
	_player = Debug.commands.player()
	await wait_physics_frames(2)


func after_each() -> void:
	Cheats.reset()
	Clock.clear_scale(&"debug")
	Tuning.reload()
	PlayerInput.stop_recording({ })
	PlayerInput.stop_replay()


func test_bad_commands_explain_themselves() -> void:
	assert_string_contains(_run("nonsense"), "unknown command")
	for line: String in ["tp 1 2", "tp a b c", "spawn", "heat 7", "heat x", "timescale 0"]:
		assert_string_contains(_run(line), "usage", line)
	assert_eq(_run("   "), "")


func test_teleport() -> void:
	_run("tp 10 50 -4.5")
	assert_eq(_player.global_position, Vector3(10.0, 50.0, -4.5))


func test_noclip_passes_through_the_floor_and_flying_does_not() -> void:
	for noclip: bool in [false, true]:
		Cheats.noclip = noclip
		_run("tp 0 3 5")
		_replay_held(Controls.GameButton.CROUCH, 60)
		await PlayerInput.replay_finished
		assert_eq(_player.global_position.y < 0.0, noclip, "noclip %s" % noclip)


func test_cheat_switches() -> void:
	_run("god")
	assert_true(Cheats.god_mode)
	_run("heat 6")
	assert_eq(Cheats.forced_heat, 6)
	_run("heat off")
	assert_eq(Cheats.forced_heat, -1)


func test_timescale_goes_through_the_clock() -> void:
	_run("timescale 0.5")
	assert_eq(Clock.get_scale(&"debug"), 0.5)
	assert_eq(Engine.time_scale, 0.5)


func test_every_prop_can_be_spawned() -> void:
	for entry: Dictionary in Content.of_type("prop"):
		_run("spawn %s 2" % entry["id"])
	var props: Array[Node] = _main.get_children().filter(
		func(node: Node) -> bool:
			return node is Prop,
	)
	assert_eq(props.size(), 2 * Content.of_type("prop").size())
	assert_string_contains(_run("spawn base:player_movement"), "cannot spawn")
	assert_string_contains(_run("spawn nothing"), "unknown ID")


func test_panels_fit_on_the_screen() -> void:
	# The headless window is tiny.
	var window: Window = get_tree().root
	var old_size: Vector2i = window.size
	window.size = Vector2i(1152, 648)
	Debug.execute("graph")
	for panel: Control in Debug.find_children("*", "Control", false, false):
		var was_visible: bool = panel.visible
		panel.show()
		await wait_process_frames(2)
		var screen: Rect2 = panel.get_viewport_rect()
		assert_true(screen.encloses(panel.get_global_rect()), str(panel.get_global_rect()))
		if panel is TuningPanel:
			assert_eq(panel.size, Vector2(TuningPanel.WIDTH, screen.size.y))
		panel.visible = was_visible
	Debug.execute("graph")
	window.size = old_size


func test_tune_accepts_a_short_name_and_refuses_ambiguity() -> void:
	_run("tune run_speed 14")
	assert_eq(Tuning.get_value("base:player_movement.run_speed"), 14.0)
	assert_string_contains(_run("tune dash 1"), "several values match")


func test_recording_name_cannot_leave_its_directory() -> void:
	_run("record")
	assert_string_contains(_run("record ../../evil"), "names may use")
	assert_true(PlayerInput.is_recording(), "a typo does not lose the recording")


func test_replay_reproduces_the_run_exactly() -> void:
	# Fly into a block while turning, so the run includes collisions.
	_run("record")
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = KEY_W
	event.pressed = true
	Input.parse_input_event(event)
	await wait_physics_frames(150)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await wait_physics_frames(20)
	_run("record test_run")
	var end: Dictionary = _player.get_state()
	assert_gt(_player.global_position.distance_to(Vector3(0.0, 2.0, 5.0)), 5.0)
	_run("tp 40 40 40")
	assert_string_contains(_run("replay test_run"), "replaying")
	await PlayerInput.replay_finished
	assert_eq(_player.get_state(), end)


func _run(line: String) -> String:
	return Debug.commands.run(line)


func _replay_held(button: Controls.GameButton, ticks: int) -> void:
	var recording: InputRecording = InputRecording.new()
	var frame: InputFrame = InputFrame.new()
	frame.held = 1 << button
	for i: int in ticks:
		recording.frames.append(frame)
	PlayerInput.start_replay(recording)
