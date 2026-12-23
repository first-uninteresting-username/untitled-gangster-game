extends GutTest
## The pause menu, the options that change input, and the camera.

const SLOW: Controls.GameButton = Controls.GameButton.SLOW_MOTION
const CROUCH: Controls.GameButton = Controls.GameButton.CROUCH

var _main: Node3D
var _menu: PauseMenu
var _player: PlayerBody


func before_each() -> void:
	_main = (load("res://src/core/main.tscn") as PackedScene).instantiate()
	add_child_autofree(_main)
	_menu = _main.get_node("PauseMenu")
	_player = _main.get_node("Player")
	await wait_physics_frames(5)


func after_each() -> void:
	get_tree().paused = false
	PlayerInput.enabled = true
	PlayerInput.stop_replay()
	Settings.reset()
	Settings.reset_bindings()


func test_pause_stops_the_game_and_resume_continues_it() -> void:
	_tap(KEY_ESCAPE)
	assert_true(_menu.is_open())
	assert_true(get_tree().paused)
	assert_false(PlayerInput.enabled)
	_tap(KEY_ESCAPE)
	assert_false(get_tree().paused)
	assert_true(PlayerInput.enabled)


func test_a_captured_key_is_bound_and_does_nothing_else() -> void:
	_menu.open()
	_menu.call("_start_capture", &"jump", false)
	_tap(KEY_K)
	assert_eq(Controls.prompt(Controls.GameButton.JUMP, false), "K")
	_menu.call("_start_capture", &"jump", false)
	_tap(KEY_ESCAPE)
	assert_true(_menu.is_open(), "Esc cancels the capture only")
	assert_eq(Controls.prompt(Controls.GameButton.JUMP, false), "K")


func test_toggle_crouch() -> void:
	Settings.set_value("toggle_crouch", true)
	for expected: bool in [true, false]:
		_tap(KEY_CTRL)
		await wait_physics_frames(3)
		assert_eq(PlayerInput.current.is_held(CROUCH), expected)


func test_hold_slow_motion() -> void:
	Settings.set_value("hold_slow_motion", true)
	_send(KEY_Q, true)
	await wait_physics_frames(4)
	assert_true(_player.slow_motion.is_active)
	_send(KEY_Q, false)
	await wait_physics_frames(4)
	assert_false(_player.slow_motion.is_active)


func test_camera_shows_the_simulated_aim_in_both_views() -> void:
	for third_person: bool in [false, true]:
		_player.third_person = third_person
		_player.yaw = 0.7
		_player.pitch = -0.2
		await wait_process_frames(30)
		var forward: Vector3 = -_player.camera.global_basis.z
		assert_almost_eq(forward, -_player.view_basis().z, Vector3.ONE * 0.001)
		var gap: float = _player.camera.global_position.distance_to(_player.view_origin())
		assert_lt(gap, 0.1)


func test_third_person_camera_stays_in_front_of_walls() -> void:
	_player.teleport(Vector3(20.0, 0.1, -39.0))
	_player.third_person = true
	# Back to the first tower.
	_player.yaw = PI
	await wait_physics_frames(5)
	assert_lt(_player.view_origin().distance_to(_player.eye()), 1.5)


func test_course_times_a_run_and_keeps_the_best() -> void:
	var course: TimedCourse = get_tree().get_first_node_in_group(TimedCourse.GROUP)
	course.set_physics_process(false)
	course.clear_best()
	for seconds: float in [12.0, 9.0, 15.0]:
		for i: int in TimedCourse.GATES.size():
			course.advance(TimedCourse.GATES[i], seconds / (TimedCourse.GATES.size() - 1))
	assert_almost_eq(course.last_time, 15.0, 0.01)
	assert_almost_eq(course.best_time, 9.0, 0.01)
	var reloaded: TimedCourse = TimedCourse.new()
	add_child_autofree(reloaded)
	assert_almost_eq(reloaded.best_time, 9.0, 0.01)
	course.clear_best()


func test_course_needs_every_gate_in_order_and_teleporting_cancels() -> void:
	var course: TimedCourse = get_tree().get_first_node_in_group(TimedCourse.GROUP)
	course.set_physics_process(false)
	course.advance(TimedCourse.GATES[0], 0.1)
	course.advance(TimedCourse.GATES[0] + Vector3.UP * 7.0, 0.1)
	assert_true(course.is_running())
	assert_eq(course.next_gate, 1)
	course.advance(TimedCourse.GATES[-1], 0.1)
	assert_false(course.is_running())
	assert_eq(course.last_time, 0.0)


func test_course_gates_are_free_of_walls() -> void:
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	for gate: Vector3 in TimedCourse.GATES:
		var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		var sphere: SphereShape3D = SphereShape3D.new()
		sphere.radius = 1.5
		query.shape = sphere
		query.transform.origin = gate
		query.exclude = [_player.get_rid()]
		assert_eq(space.intersect_shape(query).size(), 0, str(gate))


func test_restart_puts_everything_back() -> void:
	_player.teleport(Vector3(50.0, 80.0, 0.0))
	_menu.restart_requested.emit()
	await wait_physics_frames(3)
	assert_lt(_player.global_position.distance_to(Vector3(0.0, 0.1, 5.0)), 0.5)
	assert_eq(_main.find_children("*", "Playground", true, false).size(), 1)


func _tap(keycode: Key) -> void:
	_send(keycode, true)
	_send(keycode, false)


func _send(keycode: Key, pressed: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func test_speed_effects_follow_speed_and_their_option() -> void:
	_player.set_physics_process(false)
	_player.velocity = Vector3.ZERO
	assert_eq(SpeedLines.strength_for(_player), 0.0)
	_player.velocity = Vector3(0.0, 0.0, -50.0)
	assert_gt(SpeedLines.strength_for(_player), 0.5)
	Settings.set_value("speed_effects", 0.0)
	assert_eq(SpeedLines.strength_for(_player), 0.0)
