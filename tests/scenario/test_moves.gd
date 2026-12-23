extends MovementScenario
## One scenario or more per move in SPEC.md section 3.


func test_run_reaches_full_speed_almost_at_once() -> void:
	await settle()
	var run: Run = play_all(Vector3.ZERO, 2.0, _forward)
	assert_almost_eq(run.horizontal_speed(), 11.0, 0.01)
	assert_gt(run.speed_at[0.125], 10.9)
	assert_between(-run.end.z, 21.0, 22.0)


func test_run_stops_without_input() -> void:
	await settle()
	var run: Run = play_all(Vector3.ZERO, 0.5, _nothing, Vector3(0.0, 0.0, -11.0))
	assert_eq(run.horizontal_speed(), 0.0)


func test_speed_above_running_decays_gradually() -> void:
	await settle()
	var run: Run = play_all(Vector3.ZERO, 1.0, _forward, Vector3(0.0, 0.0, -30.0))
	assert_between(run.speed_at[0.1], 27.0, 29.0)
	assert_between(run.horizontal_speed(), 14.0, 20.0)


func test_jump_height_and_variable_height() -> void:
	await settle()
	var full: Run = play_all(
		Vector3.ZERO,
		0.6,
		func(_t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.JUMP),
	)
	assert_almost_eq(full.highest, 2.2, 0.03)
	var tap: Run = play_all(
		Vector3.ZERO,
		0.6,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.JUMP, t < 0.05),
	)
	assert_between(tap.highest, 0.5, 1.2)


func test_coyote_time() -> void:
	box(Vector3(0.0, 9.5, 5.0), Vector3(4.0, 1.0, 10.0))
	await settle()
	# The body's edge leaves the platform after 0.4 m.
	for case: Array in [[0.08, true], [0.2, false]]:
		var left_at: Array[float] = [-1.0]
		var run: Run = play(
			Vector3(0.0, 10.0, 1.0),
			0.6,
			func(t: float, frame: InputFrame) -> void:
				_forward(t, frame)
				if left_at[0] < 0.0 and t > 0.05 and not player.grounded:
					left_at[0] = t
				hold(frame, BUTTONS.JUMP, left_at[0] >= 0.0 and t >= left_at[0] + case[0]),
		)
		assert_eq(run.highest > 10.5, case[1], "jump %.2f s after the edge" % case[0])


func test_jump_buffer() -> void:
	await settle()
	# Falling 1 m takes 0.277 s.
	for case: Array in [[0.18, true], [0.1, false]]:
		var run: Run = play(
			Vector3(0.0, 1.0, 0.0),
			0.6,
			func(t: float, frame: InputFrame) -> void:
				hold(frame, BUTTONS.JUMP, t >= case[0]),
		)
		assert_eq(run.velocity.y != 0.0, case[1], "jump pressed at %.2f s" % case[0])


func test_air_control_turns_without_losing_speed() -> void:
	await settle()
	var run: Run = play_all(
		Vector3(0.0, 100.0, 0.0),
		0.5,
		func(_t: float, frame: InputFrame) -> void:
			frame.move = Vector2(1.0, 0.0),
		Vector3(0.0, 0.0, -20.0),
	)
	assert_gt(run.velocity.x, 18.0, "turned to the right")
	assert_gt(run.horizontal_speed(), 19.5)


func test_no_fall_damage_or_speed_loss_on_landing() -> void:
	await settle()
	var run: Run = play(Vector3(0.0, 0.5, 0.0), 0.25, _forward, 120, Vector3(0.0, -60.0, -11.0))
	assert_almost_eq(run.horizontal_speed(), 11.0, 0.01)


func test_wall_jumps_run_out_and_landing_resets_them() -> void:
	box(Vector3(-1.2, 25.0, 0.0), Vector3(1.0, 50.0, 20.0))
	box(Vector3(1.2, 25.0, 0.0), Vector3(1.0, 50.0, 20.0))
	await settle()
	var count: Array[int] = [0]
	player.wall_jumped.connect(
		func() -> void:
			count[0] += 1,
	)
	# Tap jump all the time: every wall within reach is used.
	play(
		Vector3(0.0, 0.0, 0.0),
		2.0,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.JUMP, t < 0.3 or fmod(t, 0.1) < 0.05),
	)
	assert_between(count[0], 3, 6)
	assert_eq(int(Tuning.get_value("base:player_movement.wall_jumps")), 3)
	player.wall_jumps_left = 0
	play(Vector3(0.0, 0.5, 0.0), 0.5, _nothing)
	assert_eq(player.wall_jumps_left, 3)


func test_wall_jump_keeps_speed_along_the_wall() -> void:
	box(Vector3(1.5, 25.0, 0.0), Vector3(1.0, 50.0, 200.0))
	await settle()
	var run: Run = play_all(
		Vector3(0.0, 20.0, 0.0),
		0.4,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.JUMP, t >= 0.2),
		Vector3(6.0, 0.0, -18.0),
	)
	assert_almost_eq(run.velocity.z, -18.0, 0.5)
	assert_almost_eq(run.velocity.x, -9.0, 0.5)
	assert_gt(run.velocity.y, 3.0)


func test_dash_distance_charges_and_invulnerability() -> void:
	await settle()
	var run: Run = play_all(
		Vector3(0.0, 100.0, 0.0),
		0.2,
		func(_t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.DASH),
	)
	assert_almost_eq(-run.end.z, 6.0, 0.1)
	assert_almost_eq(run.end.y, 100.0, 0.05)
	var dashes: Array[int] = [0]
	player.dashed.connect(
		func() -> void:
			dashes[0] += 1,
	)
	play(
		Vector3.ZERO,
		0.9,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.DASH, fmod(t, 0.1) < 0.05)
			if player.state == PlayerBody.State.DASH:
				assert_true(player.is_invulnerable()),
	)
	assert_eq(dashes[0], 3)


func test_dash_speed_fades_instead_of_stopping() -> void:
	await settle()
	var run: Run = play_all(
		Vector3.ZERO,
		1.2,
		func(t: float, frame: InputFrame) -> void:
			_forward(t, frame)
			hold(frame, BUTTONS.DASH, t < 0.05),
	)
	assert_between(run.speed_at[0.25], 18.0, 28.0)
	assert_between(run.horizontal_speed(), 11.0, 12.5)


func test_slide_boosts_glides_and_falls_off_to_a_crouch() -> void:
	await settle()
	var run: Run = play_all(
		Vector3.ZERO,
		2.0,
		func(t: float, frame: InputFrame) -> void:
			_forward(t, frame)
			hold(frame, BUTTONS.CROUCH, t >= 0.5),
	)
	assert_gt(run.top_speed, 14.0)
	assert_gt(run.speed_at[1.0], 14.0, "still gliding")
	assert_almost_eq(run.horizontal_speed(), 5.0, 0.1)
	assert_has(run.states, PlayerBody.State.SLIDE)
	assert_eq(run.states[-1], PlayerBody.State.CROUCH)


func test_slide_starts_in_the_tick_of_the_press() -> void:
	await settle()
	play(Vector3.ZERO, 0.5, _forward)
	var frame: InputFrame = InputFrame.new()
	frame.move = Vector2(0.0, 1.0)
	hold(frame, BUTTONS.CROUCH)
	frame.pressed = frame.held
	player.simulate(frame, 1.0 / 120.0)
	assert_eq(player.state, PlayerBody.State.SLIDE)
	assert_gt(player.horizontal_speed(), 14.0)


func test_slide_steering_bends_it() -> void:
	await settle()
	var run: Run = play_all(
		Vector3.ZERO,
		0.5,
		func(_t: float, frame: InputFrame) -> void:
			frame.move = Vector2(1.0, 0.0)
			hold(frame, BUTTONS.CROUCH),
		Vector3(0.0, 0.0, -20.0),
	)
	assert_gt(run.velocity.x, 10.0)
	assert_gt(run.horizontal_speed(), 18.0)


func test_slide_hop_chain_beats_running_up_to_a_soft_ceiling() -> void:
	await settle()
	var run: Run = play_all(Vector3.ZERO, 12.0, _slide_hop)
	gut.p("slide-hop top speed %.1f m/s" % run.top_speed)
	assert_between(run.top_speed, 28.0, 40.0)


func test_mashing_crouch_is_weaker_than_slide_hopping() -> void:
	await settle()
	var hop: Run = play(Vector3.ZERO, 8.0, _slide_hop)
	for period: float in [0.1, 0.2, 0.4]:
		var mash: Run = play(
			Vector3.ZERO,
			8.0,
			func(t: float, frame: InputFrame) -> void:
				_forward(t, frame)
				hold(frame, BUTTONS.CROUCH, fmod(t, period) < period / 2.0),
		)
		gut.p("mash %.1f s: %.0f m, slide-hop: %.0f m" % [period, -mash.end.z, -hop.end.z])
		assert_lt(-mash.end.z, -hop.end.z * 0.8)


func test_downhill_slide_passes_the_ceiling_and_uphill_slows() -> void:
	slope(Vector3(0.0, 150.0, 0.0), 20.0)
	await settle()
	var down: Run = play_all(
		Vector3(0.0, 150.1, 0.0),
		4.0,
		func(t: float, frame: InputFrame) -> void:
			_forward(t, frame)
			hold(frame, BUTTONS.CROUCH, t >= 0.3),
	)
	assert_gt(down.horizontal_speed(), 32.0)
	assert_eq(down.states[-1], PlayerBody.State.SLIDE)
	assert_eq(down.states.count(PlayerBody.State.SLIDE), 1, "one slide, without losing the floor")
	var up: Run = play_all(
		Vector3(0.0, 150.1, 0.0),
		0.5,
		func(_t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.CROUCH),
		Vector3(0.0, 6.8, 18.8),
	)
	assert_lt(up.velocity.length(), 19.5, "slower than the 20 m/s it started with")


func test_slam_speed_and_minimum_height() -> void:
	await settle()
	var falls: Array[float] = []
	player.slammed.connect(
		func(_at: Vector3, fall: float) -> void:
			falls.append(fall),
	)
	var slam: Callable = func(_t: float, frame: InputFrame) -> void:
		hold(frame, BUTTONS.CROUCH)
	play(Vector3(0.0, 20.0, 0.0), 0.5, slam)
	assert_eq(falls.size(), 1)
	assert_almost_eq(falls[0], 20.0, 0.6)
	play(Vector3(0.0, 2.0, 0.0), 0.5, slam)
	assert_eq(falls.size(), 1, "too low to slam")


func test_slam_shockwave_grows_with_the_fall() -> void:
	# Only the push matters here, and a broken prop has none.
	Tuning.set_value("base:player_combat.slam_damage", 0.0)
	var speeds: Array[float] = []
	for height: float in [4.0, 40.0]:
		var prop: Prop = Prop.create(Content.query("prop.dummy")[0])
		prop.position = Vector3(2.0, 0.6, 0.0)
		world.add_child(prop)
		await settle()
		play(
			Vector3(0.0, height, 0.0),
			1.0,
			func(_t: float, frame: InputFrame) -> void:
				hold(frame, BUTTONS.CROUCH),
		)
		await wait_physics_frames(2)
		speeds.append(prop.linear_velocity.length())
		prop.free()
	assert_gt(speeds[0], 5.0)
	assert_gt(speeds[1], speeds[0] * 1.3)


func test_mantle_heights_and_speed() -> void:
	# Each height in its own lane.
	var heights: Array[float] = [0.3, 0.8, 1.35, 1.8]
	for i: int in heights.size():
		box(Vector3(i * 20.0, heights[i] / 2.0, -15.0), Vector3(8.0, heights[i], 20.0))
	await settle()
	for i: int in heights.size():
		var from: Vector3 = Vector3(i * 20.0, 0.0, 0.0)
		if heights[i] <= 1.4:
			var run: Run = play_all(from, 1.2, _forward)
			assert_almost_eq(run.end.y, heights[i], 0.05, "climbed %.2f m" % heights[i])
			assert_almost_eq(run.horizontal_speed(), 11.0, 0.05)
		else:
			assert_almost_eq(play(from, 1.2, _forward).end.y, 0.0, 0.05, "too high to climb")


func test_stairs_do_not_slow_the_player_in_either_direction() -> void:
	for i: int in 20:
		box(Vector3(0.0, (i + 1) * 0.15, -5.0 - i), Vector3(8.0, (i + 1) * 0.3, 1.0))
	box(Vector3(0.0, 3.0, -35.0), Vector3(8.0, 6.0, 20.0))
	await settle()
	var up: Run = play_all(Vector3.ZERO, 2.5, _forward)
	assert_almost_eq(up.end.y, 6.0, 0.05)
	assert_gt(-up.end.z, 26.0)
	var down: Run = play_all(
		Vector3(0.0, 6.0, -30.0),
		2.5,
		func(_t: float, frame: InputFrame) -> void:
			frame.move = Vector2(0.0, -1.0),
	)
	assert_almost_eq(down.end.y, 0.0, 0.05)
	assert_gt(down.end.z, -4.0)


func test_low_tunnel_keeps_the_player_down() -> void:
	box(Vector3(0.0, 2.2, -20.0), Vector3(20.0, 2.0, 20.0))
	await settle()
	var run: Run = play(
		Vector3.ZERO,
		1.2,
		func(t: float, frame: InputFrame) -> void:
			_forward(t, frame)
			hold(frame, BUTTONS.CROUCH, t >= 0.5 and t < 1.0),
	)
	assert_lt(run.end.z, -11.0, "inside the tunnel")
	assert_lt(player.eye_height(), 1.0, "did not stand up into the ceiling")


func test_slow_motion_slows_the_world_and_runs_out() -> void:
	await settle()
	var scales: Array[float] = []
	var run: Run = play(
		Vector3.ZERO,
		2.0,
		func(t: float, frame: InputFrame) -> void:
			_forward(t, frame)
			hold(frame, BUTTONS.SLOW_MOTION, t >= 1.0)
			scales.append(Engine.time_scale),
	)
	assert_eq(scales[-1], 0.3)
	assert_between(-run.end.z, 13.5, 14.8)
	assert_almost_eq(player.slow_motion.meter, 1.0 - 1.0 / 6.0, 0.01)
	player.slow_motion.set_active(true)
	player.slow_motion.meter = 1.0
	for i: int in 7 * 120:
		player.slow_motion.tick(false, 1.0 / 120.0)
	assert_false(player.slow_motion.is_active)
	assert_eq(Engine.time_scale, 1.0)
	player.slow_motion.meter = 0.0
	player.slow_motion.add_kill()
	assert_almost_eq(player.slow_motion.meter, player.values.slow_motion_kill_gain, 0.001)


func test_views_have_identical_movement() -> void:
	await settle()
	var first: Run = play(Vector3.ZERO, 4.0, _slide_hop)
	var third: Run = play(
		Vector3.ZERO,
		4.0,
		func(t: float, frame: InputFrame) -> void:
			_slide_hop(t, frame)
			hold(frame, BUTTONS.CAMERA_TOGGLE, t < 0.1),
	)
	assert_true(player.third_person)
	assert_eq(third.end, first.end)


func test_falling_out_of_the_world_returns_to_safe_ground() -> void:
	await settle()
	play(Vector3(3.0, 0.1, 3.0), 0.5, _nothing)
	player.global_position = Vector3(900.0, -20.0, 0.0)
	for i: int in 240:
		player.simulate(InputFrame.new(), 1.0 / 120.0)
	assert_almost_eq(player.global_position, Vector3(3.0, 0.0, 3.0), Vector3.ONE * 0.1)


func _nothing(_t: float, _frame: InputFrame) -> void:
	pass


func _forward(_t: float, frame: InputFrame) -> void:
	frame.move = Vector2(0.0, 1.0)


## Crouch held, and a fresh jump press shortly before every landing.
func _slide_hop(t: float, frame: InputFrame) -> void:
	frame.move = Vector2(0.0, 1.0)
	hold(frame, BUTTONS.CROUCH, t >= 0.3)
	hold(frame, BUTTONS.JUMP, t >= 0.5 and (player.velocity.y > 0.0 or player.grounded))


func test_dash_follows_the_camera() -> void:
	await settle()
	for pitch: float in [0.9, -0.9]:
		var run: Run = play_all(
			Vector3(0.0, 100.0, 0.0),
			0.15,
			func(_t: float, frame: InputFrame) -> void:
				frame.look.y = pitch - player.pitch
				hold(frame, BUTTONS.DASH),
		)
		var path: Vector3 = run.end - Vector3(0.0, 100.0, 0.0)
		assert_almost_eq(
			path.normalized(),
			Vector3(0.0, sin(pitch), -cos(pitch)),
			Vector3.ONE * 0.01,
		)


func test_ground_dash_ignores_small_tilts_and_climbs_when_looking_up() -> void:
	await settle()
	for case: Array in [[-0.5, false], [0.1, false], [0.8, true]]:
		var run: Run = play(
			Vector3.ZERO,
			0.15,
			func(_t: float, frame: InputFrame) -> void:
				frame.look.y = case[0] - player.pitch
				hold(frame, BUTTONS.DASH),
		)
		assert_eq(run.highest > 1.0, case[1], "pitch %.1f" % case[0])


func test_dash_still_adds_speed_when_already_fast() -> void:
	await settle()
	var run: Run = play(
		Vector3(0.0, 100.0, 0.0),
		0.1,
		func(_t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.DASH),
		120,
		Vector3(0.0, 0.0, -35.0),
	)
	assert_gt(run.horizontal_speed(), 40.0)


## In real ticks: the engine moves a craft's collider only when physics steps.
func test_a_moving_floor_carries_the_player_and_its_speed() -> void:
	var ride: TestCraft = craft(Vector3(0.0, 20.0, 0.0), 60.0, 20.0)
	await settle()
	PlayerInput.start_replay(InputRecording.new())
	ride.set_physics_process(true)
	await wait_physics_frames(3)
	_reset(ride.seat_position() + Vector3.UP * 0.05, ride.velocity)
	player.set_physics_process(true)
	await wait_physics_frames(240)
	assert_true(player.grounded)
	assert_lt(player.global_position.distance_to(ride.seat_position()), 0.6, "stayed on top")
	var recording: InputRecording = InputRecording.new()
	var frame: InputFrame = InputFrame.new()
	hold(frame, BUTTONS.JUMP)
	frame.pressed = frame.held
	recording.frames.append(frame)
	PlayerInput.start_replay(recording)
	await wait_physics_frames(15)
	assert_false(player.grounded)
	assert_almost_eq(player.horizontal_speed(), 20.0, 0.5)
	PlayerInput.stop_replay()
