extends CombatScenario
## Taking aim, aim assist, automatic fire and the third-person view.


func test_only_automatic_weapons_keep_firing_while_held() -> void:
	var shots_fired: Dictionary[int, int] = { }
	for slot: int in [1, 2]:
		combat.select(slot)
		await play(0.3)
		var rounds: int = combat.weapon.rounds
		await play(
			1.0,
			func(_t: float, frame: InputFrame) -> void:
				hold(frame, BUTTONS.FIRE),
		)
		shots_fired[slot] = rounds - combat.weapon.rounds
	assert_eq(shots_fired[1], 1)
	assert_between(shots_fired[2], 11, 14)


func test_aiming_moves_the_view_in_and_back_out() -> void:
	player.third_person = true
	await play(0.1)
	var far: float = player.view_origin().distance_to(player.eye())
	await play(0.3, _aim)
	assert_eq(player.aim_share, 1.0)
	assert_lt(player.view_origin().distance_to(player.eye()), far * 0.7)
	await play(0.3)
	assert_eq(player.aim_share, 0.0)


func test_a_near_miss_bends_to_a_person_unless_the_option_is_off() -> void:
	var before: float = AimAssist.strength()
	var cop: Cop = _still_cop(Vector3(0.0, 0.0, -20.0))
	for strength: float in [0.0, 1.0]:
		Settings.set_value("aim_assist", strength)
		await play(0.3)
		# About 0.4 m next to the body.
		look_at_point(cop.chest() + Vector3.RIGHT * 0.8)
		await play(
			0.05,
			func(_t: float, frame: InputFrame) -> void:
				hold(frame, BUTTONS.FIRE),
		)
		assert_eq(cop.health.current < cop.health.maximum, strength > 0.0, "%.0f" % strength)
	Settings.set_value("aim_assist", before)


func test_assist_does_not_reach_through_walls_or_far_off() -> void:
	_still_cop(Vector3(0.0, 0.0, -20.0))
	box(Vector3(0.0, 2.0, -10.0), Vector3(6.0, 4.0, 0.5))
	await play(0.1)
	look_at_point(Vector3(0.0, 1.0, -20.0))
	await play(0.05)
	assert_null(combat.assist.target)
	_still_cop(Vector3(20.0, 0.0, -20.0))
	look_at_point(Vector3(12.0, 1.0, -20.0))
	await play(0.05)
	assert_false(combat.aim.is_assisted)


func test_taking_aim_pulls_the_view_to_the_closest_person() -> void:
	var cop: Cop = _still_cop(Vector3(0.0, 0.0, -20.0))
	await play(0.1)
	look_at_point(cop.chest() + Vector3.RIGHT * 2.5)
	await play(0.3)
	assert_null(combat.aim.target)
	await play(0.3, _aim)
	assert_eq(combat.aim.target, cop.health)
	assert_false(combat.aim.is_assisted, "the crosshair itself is on the body")


func test_a_kill_gives_back_slow_motion_even_while_it_runs() -> void:
	var cop: Cop = _still_cop(Vector3(0.0, 0.0, -10.0))
	await play(0.05)
	player.slow_motion.meter = 0.3
	player.slow_motion.set_active(true)
	Damage.deal(cop, Damage.create(player, 500.0, cop.chest(), Vector3.ZERO, []))
	assert_almost_eq(player.slow_motion.meter, 0.3 + player.values.slow_motion_kill_gain, 0.001)
	assert_true(player.slow_motion.is_active)


func test_in_third_person_the_weapon_is_in_the_hand_and_points_ahead() -> void:
	player.third_person = true
	var visual: PlayerVisual = player.get_node("Visual")
	for run: Vector2 in [Vector2.ZERO, Vector2(1.0, 0.0), Vector2(0.0, -1.0), Vector2(-1.0, 0.5)]:
		await play(
			0.7,
			func(_t: float, frame: InputFrame) -> void:
				frame.move = run
				hold(frame, BUTTONS.AIM),
		)
		await get_tree().process_frame
		var barrel: Vector3 = -visual.grip().basis.z
		var angle: float = rad_to_deg(barrel.angle_to(-player.view_basis().z))
		assert_lt(angle, 15.0, "running %s" % run)


func _still_cop(at: Vector3) -> Cop:
	var cop: Cop = add_cop(at)
	cop.set_physics_process(false)
	return cop


func _aim(_t: float, frame: InputFrame) -> void:
	hold(frame, BUTTONS.AIM)
