extends GameScenario
## Random fighting in the real playground, in real time.


## A bot that fights badly, dies and comes back, over and over.
func test_soak_fighting_and_dying_never_breaks() -> void:
	Tuning.set_value("base:player_combat.respawn_s", 0.3)
	Tuning.set_value("base:law.reinforce_s", 0.3)
	Tuning.set_value("base:law.spawn_min", 15.0)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 5
	var deaths: Array[int] = [0]
	var kills: Array[int] = [0]
	var count: Callable = func(victim: Health, hit: Damage) -> void:
		if victim == _player.combat.health:
			deaths[0] += 1
		elif hit.is_by_player():
			kills[0] += 1
	Events.killed.connect(count)
	var most_bullets: int = 0
	var slowest: float = 0.0
	for burst: int in 100:
		_law.raise_alert(_player.global_position)
		if burst % 20 == 19 and not _player.combat.health.is_dead():
			# It moves too wildly to be sure of a death otherwise.
			var fatal: Damage = Damage.create(null, 1000.0, _player.chest(), Vector3.ZERO, [])
			Damage.deal(_player, fatal)
		var recording: InputRecording = InputRecording.new()
		var held: int = random.randi() & 0x7FFFFF
		# Not the camera, interact or pause-like buttons, and mostly shooting.
		held &= ~(1 << Controls.GameButton.INTERACT)
		held |= 1 << Controls.GameButton.FIRE
		if burst % 2 == 0:
			# Stand there and take it.
			held = 1 << Controls.GameButton.FIRE
		var target: Vector3 = _nearest_cop()
		var to: Vector3 = target - _player.eye()
		for tick: int in 24:
			var frame: InputFrame = InputFrame.new()
			frame.held = held if tick % 12 < 8 else 0
			frame.pressed = held if tick % 12 == 0 else 0
			frame.move = Vector2(random.randf_range(-1.0, 1.0), random.randf_range(-0.5, 1.0))
			frame.move = frame.move.limit_length()
			if tick == 0:
				frame.look.x = wrapf(atan2(-to.x, -to.z) - _player.yaw, -PI, PI)
				frame.look.y = atan2(to.y, Vector2(to.x, to.z).length()) - _player.pitch
			recording.frames.append(frame)
		PlayerInput.start_replay(recording)
		for tick: int in 24:
			await get_tree().physics_frame
			slowest = maxf(slowest, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS))
		most_bullets = maxi(most_bullets, Projectiles.of(get_tree()).active_count())
		var at: Vector3 = _player.global_position
		assert_true(at.is_finite() and at.y > -45.0)
		assert_lte(_law.cops().size(), int(Tuning.get_value("base:law.squad_max")) + 4)
	Events.killed.disconnect(count)
	gut.p(
		"fight soak: %d deaths, %d kills, up to %d bullets, slowest physics tick %.1f ms"
		% [deaths[0], kills[0], most_bullets, slowest * 1000.0],
	)
	assert_gt(deaths[0], 2)
	assert_gt(kills[0], 0)


func _nearest_cop() -> Vector3:
	var best: Vector3 = _player.global_position + Vector3.FORWARD * 10.0
	var distance: float = INF
	for cop: Cop in _law.cops():
		if cop.global_position.distance_to(_player.global_position) < distance:
			distance = cop.global_position.distance_to(_player.global_position)
			best = cop.chest()
	return best
