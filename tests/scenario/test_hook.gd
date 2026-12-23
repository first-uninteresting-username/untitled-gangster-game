extends MovementScenario
## The hook: pulling, swinging, yanking, vehicles and targeting.


func test_hook_pulls_the_player_and_release_keeps_momentum() -> void:
	box(Vector3(0.0, 30.0, -60.0), Vector3(20.0, 60.0, 10.0))
	await settle()
	var before: Array[Vector3] = [Vector3.ZERO]
	var after: Array[Vector3] = [Vector3.ZERO]
	var run: Run = play_all(
		Vector3.ZERO,
		1.2,
		func(t: float, frame: InputFrame) -> void:
			if t < 0.1:
				look_at_point(frame, Vector3(0.0, 35.0, -55.0))
			hold(frame, BUTTONS.HOOK, t >= 0.1 and t < 1.0),
	)
	assert_has(run.states, PlayerBody.State.HOOK)
	assert_eq(run.states[-1], PlayerBody.State.AIR)
	assert_gt(run.velocity.length(), 24.0)
	assert_gt(run.highest, 6.0)
	play(
		Vector3.ZERO,
		0.6,
		func(t: float, frame: InputFrame) -> void:
			if t < 0.1:
				look_at_point(frame, Vector3(0.0, 35.0, -55.0))
			hold(frame, BUTTONS.HOOK, t >= 0.1),
	)
	before[0] = player.velocity
	player.simulate(InputFrame.new(), 1.0 / 120.0)
	after[0] = player.velocity
	assert_lt(before[0].distance_to(after[0]), 0.5)


func test_swinging_between_buildings_never_touches_the_ground() -> void:
	# Two rows of towers with a street between them.
	for i: int in 14:
		for side: float in [-18.0, 18.0]:
			box(Vector3(side, 30.0, -20.0 - i * 40.0), Vector3(16.0, 60.0, 30.0))
	await settle()
	var hook_since: Array[float] = [0.0]
	var side: Array[float] = [1.0]
	var lowest: Array[float] = [INF]
	var run: Run = play(
		Vector3(0.0, 25.0, 0.0),
		7.0,
		func(t: float, frame: InputFrame) -> void:
			frame.move = Vector2(0.0, 1.0)
			lowest[0] = minf(lowest[0], player.global_position.y)
			var at: Vector3 = player.global_position
			var phase: float = t - hook_since[0]
			if phase > 1.0:
				hook_since[0] = t
				side[0] = -side[0]
			if phase < 0.35:
				look_at_point(frame, Vector3(side[0] * 10.0, 55.0, at.z - 35.0))
			hold(frame, BUTTONS.HOOK, phase >= 0.35),
	)
	gut.p("swing: %.0f m in 7 s, lowest %.0f m" % [-run.end.z, lowest[0]])
	assert_gt(-run.end.z, 110.0)
	assert_gt(lowest[0], 5.0)


func test_taut_rope_turns_the_player_without_taking_speed() -> void:
	box(Vector3(0.0, 60.0, 0.0), Vector3(4.0, 4.0, 4.0))
	await settle()
	Tuning.set_value("base:player_movement.hook_pull", 0.0)
	Tuning.set_value("base:player_movement.hook_kick", 0.0)
	Tuning.set_value("base:player_movement.hook_min_reel", 0.0)
	Tuning.set_value("base:player_movement.hook_gravity", 0.0)
	Tuning.set_value("base:player_movement.air_drag", 0.0)
	var run: Run = play_all(
		Vector3(0.0, 30.0, 0.0),
		1.0,
		func(t: float, frame: InputFrame) -> void:
			if t < 0.05:
				look_at_point(frame, Vector3(0.0, 58.0, 0.0))
			hold(frame, BUTTONS.HOOK, t >= 0.05),
		Vector3(0.0, 0.0, -20.0),
	)
	assert_almost_eq(run.velocity.length(), 20.0, 0.4)
	assert_gt(run.end.y, 33.0, "followed the arc")


func test_hook_range_and_refire_delay() -> void:
	box(Vector3(0.0, 30.0, -110.0), Vector3(20.0, 60.0, 10.0))
	await settle()
	play(Vector3.ZERO, 0.1, _look_forward)
	assert_eq(player.hook.target.kind, GrappleHook.Kind.NONE, "105 m is out of range")
	play(Vector3(0.0, 0.0, -30.0), 0.1, _look_forward)
	assert_eq(player.hook.target.kind, GrappleHook.Kind.PULL)
	var attached: Array[int] = [0]
	player.hook_attached.connect(
		func(_kind: GrappleHook.Kind) -> void:
			attached[0] += 1,
	)
	play(
		Vector3(0.0, 0.0, -30.0),
		0.2,
		func(t: float, frame: InputFrame) -> void:
			_look_forward(t, frame)
			hold(frame, BUTTONS.HOOK, t < 0.03 or (t > 0.06 and t < 0.09)),
	)
	assert_eq(attached[0], 1, "the second press came too early")


func test_rope_breaks_when_its_line_is_blocked() -> void:
	box(Vector3(0.0, 30.0, -60.0), Vector3(20.0, 60.0, 10.0))
	await settle()
	var press: Callable = func(t: float, frame: InputFrame) -> void:
		look_at_point(frame, Vector3(0.0, 20.0, -55.0))
		hold(frame, BUTTONS.HOOK, t > 0.02)
	play(Vector3.ZERO, 0.1, press)
	assert_eq(player.hook.attached, GrappleHook.Kind.PULL)
	box(Vector3(0.0, 10.0, -30.0), Vector3(40.0, 40.0, 1.0))
	await settle()
	var held: InputFrame = InputFrame.new()
	hold(held, BUTTONS.HOOK)
	var ticks: int = 0
	while player.hook.attached != GrappleHook.Kind.NONE and ticks < 240:
		player.simulate(held, 1.0 / 120.0)
		ticks += 1
	assert_between(ticks / 120.0, 0.29, 0.33)


func test_aim_assist_finds_an_edge_near_the_crosshair() -> void:
	# The crosshair passes 1.5 m beside the tower, 40 m away: about 2 degrees.
	box(Vector3(6.5, 30.0, -45.0), Vector3(10.0, 60.0, 10.0))
	await settle()
	play(Vector3.ZERO, 0.1, _look_forward)
	assert_eq(player.hook.target.kind, GrappleHook.Kind.PULL)
	Tuning.set_value("base:player_movement.hook_assist_deg", 0.5)
	play(Vector3.ZERO, 0.1, _look_forward)
	assert_eq(player.hook.target.kind, GrappleHook.Kind.NONE)


func test_blocked_muzzle_is_marked_and_hits_the_blocker() -> void:
	box(Vector3(0.0, 30.0, -60.0), Vector3(40.0, 60.0, 10.0))
	# Chest-high cover: the eye sees over it, the rope does not.
	var cover: StaticBody3D = box(Vector3(0.0, 0.7, -1.5), Vector3(4.0, 1.4, 0.3))
	await settle()
	play(
		Vector3.ZERO,
		0.1,
		func(_t: float, frame: InputFrame) -> void:
			look_at_point(frame, Vector3(0.0, 1.6, -55.0)),
	)
	assert_true(player.hook.target.is_blocked)
	assert_eq(player.hook.target.collider, cover)


func test_light_objects_and_people_are_yanked_to_the_player() -> void:
	for entry: Dictionary in Content.query("hook.yank"):
		if entry["type"] != "prop":
			# `test_combat.gd` yanks people.
			continue
		var prop: Prop = Prop.create(entry)
		prop.position = Vector3(0.0, 1.2, -25.0)
		world.add_child(prop)
		await settle()
		_reset(Vector3.ZERO, Vector3.ZERO)
		var closest: float = INF
		for tick: int in 180:
			var frame: InputFrame = InputFrame.new()
			if tick < 2:
				look_at_point(frame, prop.global_position)
			hold(frame, BUTTONS.HOOK, tick == 2)
			frame.pressed = frame.held
			player.simulate(frame, 1.0 / 120.0)
			if tick == 2:
				assert_eq(player.hook.attached, GrappleHook.Kind.YANK, entry["id"])
			await get_tree().physics_frame
			closest = minf(closest, prop.global_position.distance_to(player.global_position))
		assert_lt(closest, 4.0, entry["id"])
		assert_lt(player.global_position.length(), 0.1, "the player stayed")
		prop.free()


func test_heavy_objects_pull_the_player() -> void:
	var heavy: Array[Dictionary] = Content.of_type("prop").filter(
		func(entry: Dictionary) -> bool:
			return not Tags.any_match(ContentRegistry.tags_of(entry), "hook.yank"),
	)
	assert_gt(heavy.size(), 0)
	var prop: Prop = Prop.create(heavy[0])
	prop.position = Vector3(0.0, 1.2, -25.0)
	world.add_child(prop)
	await settle()
	play(Vector3.ZERO, 0.1, _look_forward)
	assert_eq(player.hook.target.kind, GrappleHook.Kind.PULL)


func test_hook_to_a_vehicle_then_take_it_over() -> void:
	var target: TestCraft = craft(Vector3(0.0, 30.0, -30.0), 20.0, 12.0)
	await settle()
	var run: Run = play(
		Vector3(0.0, 5.0, 0.0),
		4.0,
		func(t: float, frame: InputFrame) -> void:
			if player.vehicle == null:
				look_at_point(frame, target.global_position)
				hold(frame, BUTTONS.HOOK, t > 0.05)
				hold(frame, BUTTONS.INTERACT, player.vehicle_in_reach() != null),
	)
	assert_eq(player.vehicle, target)
	assert_eq(run.states[-1], PlayerBody.State.VEHICLE)
	assert_almost_eq(run.velocity.length(), 12.0, 0.1)


func _look_forward(_t: float, frame: InputFrame) -> void:
	look_at_point(frame, player.eye() + Vector3.FORWARD * 10.0)


func test_hook_works_in_slow_motion_even_right_after_a_release() -> void:
	box(Vector3(0.0, 30.0, -60.0), Vector3(20.0, 60.0, 10.0))
	await settle()
	var attached: Array[float] = []
	var now: Array[float] = [0.0]
	player.hook_attached.connect(
		func(_kind: GrappleHook.Kind) -> void:
			attached.append(now[0]),
	)
	play(
		Vector3.ZERO,
		1.0,
		func(t: float, frame: InputFrame) -> void:
			now[0] = t
			look_at_point(frame, Vector3(0.0, 30.0, -55.0))
			hold(frame, BUTTONS.SLOW_MOTION, t < 0.05)
			# Released at 0.4 s and pressed again at once.
			hold(frame, BUTTONS.HOOK, (t >= 0.2 and t < 0.4) or t >= 0.45),
	)
	assert_eq(attached.size(), 2)
	assert_almost_eq(attached[0], 0.2, 0.02)
	assert_almost_eq(attached[-1], 0.65, 0.03, "after 0.25 real seconds")


func test_surfaces_out_of_range_are_marked_as_too_far() -> void:
	box(Vector3(0.0, 30.0, -125.0), Vector3(20.0, 60.0, 10.0))
	await settle()
	play(Vector3.ZERO, 0.1, _look_forward)
	assert_eq(player.hook.target.kind, GrappleHook.Kind.NONE)
	assert_true(player.hook.target.is_too_far)
	play(Vector3(0.0, 0.0, -60.0), 0.1, _look_forward)
	assert_false(player.hook.target.is_too_far)
	play(
		Vector3.ZERO,
		0.1,
		func(_t: float, frame: InputFrame) -> void:
			look_at_point(frame, Vector3(0.0, 80.0, 50.0)),
	)
	assert_false(player.hook.target.is_too_far, "the sky is not a surface")
