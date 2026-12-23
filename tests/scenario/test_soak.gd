extends MovementScenario
## Random input all over the real playground: no errors, no tunneling, and exact replays.

const SECONDS: int = 60
const RATE: int = 120
const EDGE: float = Playground.GROUND_SIZE / 2.0 - 1.0

## Faster than any move. More means that something feeds energy into the player.
const SANE_SPEED: float = 90.0


func test_random_input_never_breaks_the_player() -> void:
	world.add_child(Playground.new())
	await settle()
	var visited: Dictionary[PlayerBody.State, bool] = { }
	var fastest: float = 0.0
	var started: int = Time.get_ticks_usec()
	for seed_value: int in [1, 2, 3]:
		_reset(Vector3(0.0, 0.0, 5.0), Vector3.ZERO)
		var problem: String = ""
		for frame: InputFrame in _random_frames(seed_value):
			player.simulate(frame, 1.0 / RATE)
			visited[player.state] = true
			fastest = maxf(fastest, player.velocity.length())
			problem = _problem()
			if not problem.is_empty():
				break
		assert_eq(problem, "", "seed %d" % seed_value)
	var cost: float = float(Time.get_ticks_usec() - started) / (3 * SECONDS * RATE)
	gut.p("soak: %.0f us per tick, top speed %.0f m/s" % [cost, fastest])
	player.slow_motion.set_active(false)
	assert_lt(fastest, SANE_SPEED)
	for state: PlayerBody.State in PlayerBody.State.values():
		if state != PlayerBody.State.VEHICLE:
			assert_true(visited.has(state), PlayerBody.State.find_key(state))


func test_a_run_repeats_exactly_from_its_saved_state() -> void:
	world.add_child(Playground.new())
	await settle()
	_reset(Vector3(0.0, 0.0, 5.0), Vector3.ZERO)
	var frames: Array[InputFrame] = _random_frames(7)
	# Start in the middle of the action, but not on a rope: ropes are not part of the state.
	var start: int = 0
	while start < 600 or player.hook.attached != GrappleHook.Kind.NONE:
		player.simulate(frames[start], 1.0 / RATE)
		start += 1
	var state: Dictionary = JSON.parse_string(JSON.stringify(player.get_state(), "", false, true))
	var ends: Array[Dictionary] = []
	for i: int in 2:
		player.set_state(state)
		for frame: InputFrame in frames.slice(start, start + 1200):
			player.simulate(frame, 1.0 / RATE)
		ends.append(player.get_state())
	player.slow_motion.set_active(false)
	assert_eq(ends[0], ends[1])


func _problem() -> String:
	var at: Vector3 = player.global_position
	if not at.is_finite() or not player.velocity.is_finite():
		return "not finite after %s" % player.state_name()
	if at.y < -0.1 and absf(at.x) < EDGE and absf(at.z) < EDGE:
		return "fell through the ground at %.1v" % at
	return ""


## Holds random buttons for random times and looks around.
func _random_frames(seed_value: int) -> Array[InputFrame]:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = seed_value
	var buttons: Array[Controls.GameButton] = [
		BUTTONS.JUMP,
		BUTTONS.DASH,
		BUTTONS.CROUCH,
		BUTTONS.HOOK,
		BUTTONS.SLOW_MOTION,
		BUTTONS.CAMERA_TOGGLE,
	]
	var chances: Array[float] = [2.0, 0.7, 1.2, 1.2, 0.1, 0.1]
	var left: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var frames: Array[InputFrame] = []
	var move: Vector2 = Vector2(0.0, 1.0)
	var turn: Vector2 = Vector2.ZERO
	var held: int = 0
	for tick: int in SECONDS * RATE:
		if random.randf() < 2.0 / RATE:
			move = Vector2(random.randf_range(-1.0, 1.0), random.randf_range(-0.4, 1.0))
			turn = Vector2(random.randf_range(-0.02, 0.02), random.randf_range(-0.006, 0.008))
		var frame: InputFrame = InputFrame.new()
		frame.move = move.limit_length()
		frame.look = turn
		for i: int in buttons.size():
			if left[i] <= 0.0 and random.randf() < chances[i] / RATE:
				left[i] = random.randf_range(0.02, 1.5)
			left[i] -= 1.0 / RATE
			hold(frame, buttons[i], left[i] > 0.0)
		frame.pressed = frame.held & ~held
		held = frame.held
		frames.append(frame)
	return frames
