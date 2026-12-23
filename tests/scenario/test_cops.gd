extends CombatScenario
## What the law does, and how much it hurts.


func test_cops_ignore_a_peaceful_player() -> void:
	add_cop(Vector3(0.0, 0.0, -10.0))
	await play(1.5)
	assert_eq(shots.active_count(), 0)
	assert_eq(combat.health.current, combat.health.maximum)


func test_a_cop_takes_visible_aim_before_it_fires() -> void:
	var cop: Cop = add_cop(Vector3(0.0, 0.0, -12.0))
	law.raise_alert(player.global_position)
	var aim_time: Array[float] = [0.0]
	await play(
		5.0,
		func(_t: float, _frame: InputFrame) -> void:
			if combat.health.current == combat.health.maximum and cop.mode == Cop.Mode.AIM:
				aim_time[0] += DELTA,
	)
	assert_gte(aim_time[0], cop.stats.number("aim_s") - 0.05)
	assert_lt(combat.health.current, combat.health.maximum)


func test_only_a_few_fire_precisely_at_once() -> void:
	Tuning.set_value("base:law.calm_s", 60.0)
	for i: int in 9:
		add_cop(Vector3(i * 3.0 - 12.0, 0.0, -14.0))
	law.raise_alert(player.global_position)
	Cheats.god_mode = true
	var most: Array[int] = [0]
	await play(
		6.0,
		func(_t: float, _frame: InputFrame) -> void:
			var precise: int = 0
			for cop: Cop in law.cops():
				precise += int(cop is GunCop and (cop as GunCop).is_precise())
			most[0] = maxi(most[0], precise),
	)
	assert_eq(most[0], int(Tuning.get_value("base:law.precise_shooters")))


func test_launching_a_cop_breaks_its_aim() -> void:
	var cop: Cop = add_cop(Vector3(0.0, 0.0, -10.0))
	law.raise_alert(player.global_position)
	while cop.mode != Cop.Mode.AIM:
		await play(DELTA)
	cop.launch(player)
	assert_eq(cop.mode, Cop.Mode.MOVE)
	assert_true(law.take_precise_slot(cop), "the slot is free again")


func test_the_law_calms_down_and_killing_cops_brings_more() -> void:
	law.raise_alert(Vector3.ZERO)
	var before: int = law.wanted_cops()
	law.kills = 8
	assert_gt(law.wanted_cops(), before)
	law.kills = 1000
	assert_eq(law.wanted_cops(), int(Tuning.get_value("base:law.squad_max")))
	Tuning.set_value("base:law.calm_s", 0.2)
	law.raise_alert(Vector3.ZERO)
	await play(0.4)
	assert_false(law.is_alert)


func test_cops_can_shoot_each_other_and_nobody_gets_paid() -> void:
	var shooter: Cop = add_cop(Vector3(0.0, 0.0, -20.0))
	var victim: Cop = add_cop(Vector3(0.0, 0.0, -10.0))
	# On patrol it could stroll out of the way.
	victim.set_physics_process(false)
	watch_signals(Events)
	await play(0.05)
	var tags: Array[String] = ["damage.ballistic"]
	shots.fire(shooter.chest(), Vector3(0.0, 0.0, 45.0), 500.0, shooter, tags)
	await play(0.5)
	assert_signal_emit_count(Events, "killed", 1)
	assert_false((get_signal_parameters(Events, "killed")[1] as Damage).is_by_player())
	assert_true(not is_instance_valid(victim) or victim.is_queued_for_deletion())
	assert_false(law.is_alert)


func test_a_gun_cop_hides_behind_a_low_wall_and_shoots_over_it() -> void:
	box(Vector3(0.0, 0.5, -14.0), Vector3(5.0, 1.0, 0.9))
	law.cover = [Vector3(0.0, 0.0, -15.15)]
	var cop: Cop = add_cop(Vector3(3.0, 0.0, -20.0))
	law.raise_alert(player.global_position)
	var hid: Array[float] = [0.0]
	await play(
		6.0,
		func(_t: float, _frame: InputFrame) -> void:
			var is_there: bool = cop.global_position.distance_to(Vector3(0.0, 0.9, -15.15)) < 1.2
			hid[0] += DELTA * float(is_there and cop.mode == Cop.Mode.COVER),
	)
	assert_gt(hid[0], 0.2, "seconds in cover")
	assert_lt(combat.health.current, combat.health.maximum, "and it still hit the player")


func test_a_rusher_warns_and_then_hits() -> void:
	var cop: Cop = add_rusher(Vector3(0.0, 0.0, -14.0))
	law.raise_alert(player.global_position)
	var warned: Array[float] = [0.0]
	await play(
		4.0,
		func(_t: float, _frame: InputFrame) -> void:
			if combat.health.current == combat.health.maximum:
				warned[0] += DELTA * float(cop.mode == Cop.Mode.AIM),
	)
	assert_gte(warned[0], cop.stats.number("aim_s") - 0.05)
	assert_lt(combat.health.current, combat.health.maximum)


func test_only_two_rushers_attack_at_once() -> void:
	for i: int in 5:
		add_rusher(Vector3(i * 2.0 - 4.0, 0.0, -10.0))
	law.raise_alert(player.global_position)
	Cheats.god_mode = true
	var most: Array[int] = [0]
	await play(
		4.0,
		func(_t: float, _frame: InputFrame) -> void:
			var busy: int = 0
			for cop: Cop in law.cops():
				busy += int(cop.mode == Cop.Mode.AIM or cop.mode == Cop.Mode.ATTACK)
			most[0] = maxi(most[0], busy),
	)
	assert_eq(most[0], int(Tuning.get_value("base:law.melee_attackers")))


func test_a_cop_dodges_out_of_the_crosshair() -> void:
	var cop: Cop = add_cop(Vector3(0.0, 0.0, -12.0))
	law.raise_alert(player.global_position)
	Cheats.god_mode = true
	var dodged: Array[bool] = [false]
	await play(
		6.0,
		func(_t: float, _frame: InputFrame) -> void:
			look_at_point(cop.chest())
			dodged[0] = dodged[0] or cop.mode == Cop.Mode.DODGE,
	)
	assert_true(dodged[0])
