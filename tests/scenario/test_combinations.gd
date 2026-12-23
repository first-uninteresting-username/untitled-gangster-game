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


func test_dash_on_the_rope_keeps_the_rope_and_adds_speed() -> void:
	box(Vector3(0.0, 40.0, -85.0), Vector3(40.0, 80.0, 10.0))
	await settle()
	var states: Array[PlayerBody.State] = []
	var speeds: Array[float] = []
	for with_dash: bool in [false, true]:
		var run: Run = play_all(
			Vector3(0.0, 30.0, 0.0),
			0.8,
			func(t: float, frame: InputFrame) -> void:
				if t < 0.1:
					look_at_point(frame, Vector3(0.0, 50.0, -80.0))
				hold(frame, BUTTONS.HOOK, t >= 0.1)
				hold(frame, BUTTONS.DASH, with_dash and t >= 0.3),
		)
		states = run.states
		speeds.append(run.velocity.length())
		assert_eq(player.hook.attached, GrappleHook.Kind.PULL)
	var expected: Array[PlayerBody.State] = [
		PlayerBody.State.HOOK,
		PlayerBody.State.DASH,
		PlayerBody.State.HOOK,
	]
	assert_eq(states.slice(-3), expected)
	assert_gt(speeds[1], speeds[0] + 3.0)


func test_jump_off_a_slam_rises_with_the_fall() -> void:
	await settle()
	var heights: Array[float] = []
	for fall: float in [5.0, 15.0, 60.0]:
		var bounces: Array[float] = []
		var on_bounce: Callable = func(height: float) -> void:
			bounces.append(height)
		player.bounced.connect(on_bounce)
		var peak: Array[float] = [0.0]
		play(
			Vector3(0.0, fall, 0.0),
			3.0,
			func(t: float, frame: InputFrame) -> void:
				hold(frame, BUTTONS.CROUCH, t < 0.05)
				hold(frame, BUTTONS.JUMP, bounces.is_empty() and player.grounded)
				if not bounces.is_empty():
					peak[0] = maxf(peak[0], player.global_position.y),
		)
		player.bounced.disconnect(on_bounce)
		assert_eq(bounces.size(), 1)
		assert_almost_eq(peak[0], bounces[0], 0.1)
		assert_lt(peak[0], maxf(fall, 5.5), "never higher than the fall")
		heights.append(peak[0])
	assert_almost_eq(heights[0], 5.2, 0.4)
	assert_almost_eq(heights[1], 11.2, 0.4)
	assert_almost_eq(heights[2], 18.0, 0.2)


func test_a_late_jump_after_a_slam_is_ordinary() -> void:
	await settle()
	var grounded_at: Array[float] = [-1.0]
	var peak: Array[float] = [0.0]
	play(
		Vector3(0.0, 15.0, 0.0),
		2.0,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.CROUCH, t < 0.05)
			if player.grounded and grounded_at[0] < 0.0:
				grounded_at[0] = t
			var is_late: bool = grounded_at[0] >= 0.0 and t > grounded_at[0] + 0.3
			hold(frame, BUTTONS.JUMP, is_late)
			if is_late:
				peak[0] = maxf(peak[0], player.global_position.y),
	)
	assert_almost_eq(peak[0], 2.2, 0.1)


func test_quick_wall_jump_returns_all_the_speed() -> void:
	box(Vector3(0.0, 25.0, -8.0), Vector3(40.0, 50.0, 1.0))
	await settle()
	var run: Run = play_all(
		Vector3(0.0, 20.0, 0.0),
		0.6,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.JUMP, t >= 0.35),
		Vector3(0.0, 0.0, -25.0),
	)
	assert_almost_eq(run.velocity.z, 25.0, 0.8)
