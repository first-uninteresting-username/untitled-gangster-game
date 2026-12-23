extends MovementScenario
## Every combination in SPEC.md section 3, except those with the wingsuit (M4).


func test_dash_into_slide_keeps_the_dash_speed() -> void:
	await settle()
	var run: Run = play_all(
		Vector3.ZERO,
		0.5,
		func(t: float, frame: InputFrame) -> void:
			frame.move = Vector2(0.0, 1.0)
			hold(frame, BUTTONS.DASH, t < 0.05)
			hold(frame, BUTTONS.CROUCH, t >= 0.1),
	)
	assert_eq(run.states[-1], PlayerBody.State.SLIDE)
	assert_gt(run.horizontal_speed(), 28.0)


func test_slide_jump_slide_gains_speed() -> void:
	await settle()
	var run: Run = play_all(
		Vector3.ZERO,
		1.8,
		func(t: float, frame: InputFrame) -> void:
			frame.move = Vector2(0.0, 1.0)
			hold(frame, BUTTONS.CROUCH, t >= 0.3)
			hold(frame, BUTTONS.JUMP, t >= 0.6 and t < 1.0),
	)
	var expected: Array[PlayerBody.State] = [
		PlayerBody.State.SLIDE,
		PlayerBody.State.AIR,
		PlayerBody.State.SLIDE,
	]
	assert_eq(run.states.slice(-3), expected)
	assert_gt(run.speed_at[1.5], run.speed_at[1.0] + 1.5, "the second slide adds a boost")


func test_dash_jump_keeps_the_dash_speed() -> void:
	await settle()
	var run: Run = play_all(
		Vector3.ZERO,
		0.6,
		func(t: float, frame: InputFrame) -> void:
			frame.move = Vector2(0.0, 1.0)
			hold(frame, BUTTONS.DASH, t < 0.05)
			hold(frame, BUTTONS.JUMP, t >= 0.1),
	)
	assert_gt(run.horizontal_speed(), 29.0)
	assert_almost_eq(run.highest, 2.2, 0.05)


func test_slam_into_slide_rewards_the_fall() -> void:
	await settle()
	var slam: Callable = func(_t: float, frame: InputFrame) -> void:
		frame.move = Vector2(0.0, 1.0)
		hold(frame, BUTTONS.CROUCH)
	var low: Run = play_all(Vector3(0.0, 5.0, 0.0), 0.7, slam)
	var high: Run = play_all(Vector3(0.0, 25.0, 0.0), 0.9, slam)
	assert_has(high.states, PlayerBody.State.SLAM)
	assert_eq(high.states[-1], PlayerBody.State.SLIDE)
	assert_gt(low.top_speed, 14.0)
	assert_gt(high.top_speed, low.top_speed + 2.0)


func test_hook_out_of_a_vehicle_keeps_its_velocity() -> void:
	var ride: TestCraft = craft(Vector3(0.0, 40.0, 0.0), 40.0, 25.0)
	box(Vector3(0.0, 60.0, 90.0), Vector3(80.0, 120.0, 10.0))
	await settle()
	_reset(ride.seat_position() + Vector3.UP, Vector3.ZERO)
	var frame: InputFrame = InputFrame.new()
	hold(frame, BUTTONS.INTERACT)
	frame.pressed = frame.held
	player.simulate(frame, 1.0 / 120.0)
	assert_eq(player.vehicle, ride)
	frame = InputFrame.new()
	look_at_point(frame, Vector3(30.0, 70.0, 85.0))
	player.simulate(frame, 1.0 / 120.0)
	var carried: Vector3 = ride.velocity
	frame = InputFrame.new()
	hold(frame, BUTTONS.HOOK)
	frame.pressed = frame.held
	player.simulate(frame, 1.0 / 120.0)
	assert_null(player.vehicle)
	assert_eq(player.state, PlayerBody.State.HOOK)
	assert_gt(player.velocity.dot(carried.normalized()), 24.0)
	frame = InputFrame.new()
	hold(frame, BUTTONS.HOOK)
	for i: int in 60:
		player.simulate(frame, 1.0 / 120.0)
	assert_eq(player.state, PlayerBody.State.HOOK)
	assert_gt(player.velocity.length(), 25.0)


func test_jumping_out_of_a_vehicle_into_a_slide() -> void:
	var ride: TestCraft = craft(Vector3(0.0, 1.0, 0.0), 200.0, 25.0)
	await settle()
	_reset(ride.seat_position(), Vector3.ZERO)
	var frame: InputFrame = InputFrame.new()
	hold(frame, BUTTONS.INTERACT)
	frame.pressed = frame.held
	player.simulate(frame, 1.0 / 120.0)
	frame = InputFrame.new()
	hold(frame, BUTTONS.JUMP)
	hold(frame, BUTTONS.CROUCH)
	frame.pressed = 1 << BUTTONS.JUMP
	player.simulate(frame, 1.0 / 120.0)
	frame.pressed = 0
	for i: int in 150:
		player.simulate(frame, 1.0 / 120.0)
	assert_eq(player.state, PlayerBody.State.SLIDE)
	assert_gt(player.horizontal_speed(), 23.0)


func test_wall_jump_out_of_a_hook() -> void:
	box(Vector3(0.0, 30.0, -20.0), Vector3(20.0, 60.0, 10.0))
	await settle()
	var run: Run = play(
		Vector3.ZERO,
		2.0,
		func(t: float, frame: InputFrame) -> void:
			if t < 0.1:
				look_at_point(frame, Vector3(0.0, 20.0, -15.0))
			hold(frame, BUTTONS.HOOK, t >= 0.1)
			hold(frame, BUTTONS.JUMP, t >= 1.9),
	)
	assert_eq(run.states[-1], PlayerBody.State.AIR)
	assert_gt(run.velocity.z, 8.0, "kicked away from the wall")
