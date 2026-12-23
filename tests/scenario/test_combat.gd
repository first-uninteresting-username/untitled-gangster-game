extends CombatScenario
## Weapons, melee, healing and what movement does to people.


func test_pistol_kills_a_cop_and_pays_souls_once() -> void:
	var cop: Cop = add_cop(Vector3(0.0, 0.0, -12.0))
	cop.set_physics_process(false)
	watch_signals(Events)
	await play(0.1)
	look_at_point(cop.chest())
	player.slow_motion.meter = 0.5
	var health: float = cop.health.current
	await play(
		1.0,
		func(t: float, frame: InputFrame) -> void:
			tap(frame, BUTTONS.FIRE, t),
	)
	assert_false(is_instance_valid(cop) and not cop.is_queued_for_deletion())
	assert_signal_emit_count(Events, "killed", 1)
	var needed: int = ceili(health / combat.weapon.stat("damage"))
	assert_signal_emit_count(Events, "damaged", needed)
	assert_true(law.is_alert, "shooting people is a crime")
	assert_gt(player.slow_motion.meter, 0.6, "a kill refills slow motion")


func test_headshots_hurt_more() -> void:
	# So that a headshot leaves someone to measure.
	Tuning.set_value("base:beat_cop.health", 1000.0)
	var losses: Array[float] = []
	for height: float in [0.2, 0.75]:
		var cop: Cop = add_cop(Vector3(0.0, 0.0, -8.0))
		cop.set_physics_process(false)
		await play(0.1)
		look_at_point(cop.global_position + Vector3.UP * height)
		await play(
			0.05,
			func(_t: float, frame: InputFrame) -> void:
				hold(frame, BUTTONS.FIRE),
		)
		losses.append(cop.health.maximum - cop.health.current)
		cop.free()
		await play(0.3)
	assert_almost_eq(losses[1], losses[0] * combat.weapon.stat("headshot"), 0.01)


func test_charged_shot_goes_through_a_line_of_people_but_not_walls() -> void:
	var cops: Array[Cop] = []
	for z: float in [-8.0, -11.0, -16.0]:
		cops.append(add_cop(Vector3(0.0, 0.0, z)))
		cops[-1].set_physics_process(false)
	box(Vector3(0.0, 2.0, -13.0), Vector3(6.0, 4.0, 0.5))
	await play(0.1)
	look_at_point(Vector3(0.0, player.eye().y, -8.0))
	await play(
		combat.weapon.stat("alt_charge_s") + 0.2,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.ALT_FIRE, t < combat.weapon.stat("alt_charge_s") + 0.05),
	)
	assert_lte(cops[0].health.current if is_instance_valid(cops[0]) else 0.0, 0.0)
	assert_lte(cops[1].health.current if is_instance_valid(cops[1]) else 0.0, 0.0)
	assert_eq(cops[2].health.current, cops[2].health.maximum)


func test_letting_go_early_does_not_fire() -> void:
	var rounds: int = combat.weapon.rounds
	await play(
		0.4,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.ALT_FIRE, t < 0.2),
	)
	assert_eq(combat.weapon.rounds, rounds)


func test_shotgun_blast_throws_the_player_off_the_ground_and_keeps_speed() -> void:
	combat.select(3)
	player.pitch = -PI / 2.0 + 0.1
	var highest: Array[float] = [0.0]
	await play(
		0.8,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.ALT_FIRE, t > 0.2 and t < 0.25)
			highest[0] = maxf(highest[0], player.global_position.y),
	)
	assert_between(highest[0], 3.0, 8.0)
	player.teleport(Vector3(0.0, 30.0, 0.0))
	player.velocity = Vector3(0.0, 0.0, -30.0)
	player.push(Vector3(5.0, 5.0, 0.0))
	assert_eq(player.velocity, Vector3(5.0, 5.0, -30.0))


func test_shotgun_close_up_kills_and_far_away_does_not() -> void:
	combat.select(3)
	for distance: float in [3.0, 30.0]:
		var cop: Cop = add_cop(Vector3(0.0, 0.0, -distance))
		cop.set_physics_process(false)
		await play(1.0)
		look_at_point(cop.chest())
		await play(
			0.05,
			func(_t: float, frame: InputFrame) -> void:
				hold(frame, BUTTONS.FIRE),
		)
		var is_dead: bool = not is_instance_valid(cop) or cop.health.is_dead()
		assert_eq(is_dead, distance < 10.0, "%d m" % distance)


func test_melee_launches_people() -> void:
	var cop: Cop = add_cop(Vector3(0.0, 0.0, -2.0))
	await play(0.1)
	look_at_point(cop.chest())
	await play(
		0.15,
		func(_t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.MELEE),
	)
	assert_eq(cop.state, Npc.State.LAUNCHED)
	assert_gt(cop.linear_velocity.length(), 8.0)
	assert_lt(cop.health.current, cop.health.maximum)


func test_melee_sends_bullets_back() -> void:
	var cop: Cop = add_cop(Vector3(0.0, 0.0, -20.0))
	cop.set_physics_process(false)
	await play(0.1)
	look_at_point(cop.chest())
	var tags: Array[String] = ["damage.ballistic"]
	shots.fire(Vector3(0.0, 1.4, -5.0), Vector3(0.0, 0.0, 45.0), 10.0, cop, tags)
	await play(
		1.0,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.MELEE, t > 0.03),
	)
	assert_eq(combat.health.current, combat.health.maximum)
	assert_lt(cop.health.current, cop.health.maximum)


func test_a_dash_ignores_bullets() -> void:
	await play(0.1)
	await play(
		0.05,
		func(_t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.DASH),
	)
	assert_true(player.is_invulnerable())
	hurt_player(50.0)
	assert_eq(combat.health.current, combat.health.maximum)
	await play(0.5)
	hurt_player(50.0)
	assert_lt(combat.health.current, combat.health.maximum)


func test_healing_and_regeneration() -> void:
	hurt_player(80.0)
	await play(
		0.05,
		func(_t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.HEAL),
	)
	assert_almost_eq(combat.health.current, 20.0 + combat.number("heal_amount"), 0.01)
	assert_false(combat.heal(), "on cooldown")
	Tuning.set_value("base:player_combat.regen_delay_s", 0.3)
	await play(0.2)
	assert_almost_eq(combat.health.current, 70.0, 0.01)
	await play(0.6)
	assert_almost_eq(combat.health.current, 70.0 + 0.5 * combat.number("regen_per_s"), 1.0)


func test_slam_hurts_people_nearby() -> void:
	var near: Cop = add_cop(Vector3(2.5, 0.0, 0.0))
	var far: Cop = add_cop(Vector3(40.0, 0.0, 0.0))
	player.teleport(Vector3(0.0, 14.0, 0.0))
	await play(
		0.6,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.CROUCH, t > 0.05),
	)
	assert_true(not is_instance_valid(near) or near.health.current < near.health.maximum - 20.0)
	assert_eq(far.health.current, far.health.maximum)


func test_running_someone_over_at_speed_hurts_and_launches() -> void:
	var cop: Cop = add_cop(Vector3(0.0, 0.0, -4.0))
	await play(0.1)
	player.velocity = Vector3(0.0, 0.0, -30.0)
	await play(
		0.3,
		func(_t: float, frame: InputFrame) -> void:
			frame.move = Vector2(0.0, 1.0),
	)
	assert_eq(cop.state, Npc.State.LAUNCHED)
	assert_lt(cop.health.current, cop.health.maximum)


func test_being_thrown_against_a_wall_kills_and_the_player_gets_the_credit() -> void:
	box(Vector3(0.0, 5.0, -16.0), Vector3(20.0, 10.0, 1.0))
	var cop: Cop = add_cop(Vector3(0.0, 0.0, -10.0))
	await play(0.1)
	watch_signals(Events)
	cop.launch(player)
	cop.linear_velocity = Vector3(0.0, 4.0, -34.0)
	await play(0.6)
	assert_signal_emit_count(Events, "killed", 1)
	var hit: Damage = get_signal_parameters(Events, "killed")[1]
	assert_true(hit.is_by_player())
	assert_true(hit.has_tag("damage.impact"))


func test_a_yanked_cop_arrives_alive_and_gets_up_again() -> void:
	var cop: Cop = add_cop(Vector3(0.0, 0.0, -25.0))
	await play(0.1)
	look_at_point(cop.chest())
	var closest: Array[float] = [INF]
	await play(
		1.2,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.HOOK, t < 1.0)
			closest[0] = minf(closest[0], cop.global_position.distance_to(player.chest())),
	)
	assert_lt(closest[0], 4.5)
	assert_eq(cop.health.current, cop.health.maximum, "the hook itself does no damage")
	await play(3.0)
	assert_eq(cop.state, Npc.State.STANDING)


func test_switching_skips_the_recovery_of_the_other_weapon() -> void:
	combat.select(3)
	await play(0.3)
	var pistol: Weapon = combat.weapons[0]
	await play(
		0.35,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.FIRE, t < 0.02 or t > 0.2)
			hold(frame, BUTTONS.WEAPON_1, t > 0.05),
	)
	assert_eq(combat.weapon, pistol)
	assert_lt(pistol.rounds, pistol.magazine(), "fired before the shotgun was ready again")


func test_third_person_shows_what_blocks_the_muzzle() -> void:
	player.third_person = true
	# A post in front of the player, but not in front of the camera at the shoulder.
	box(Vector3(-0.35, 1.5, -1.5), Vector3(0.9, 3.0, 0.3))
	box(Vector3(0.0, 5.0, -30.0), Vector3(40.0, 10.0, 1.0))
	await play(0.2)
	assert_true(combat.aim.is_blocked)
	assert_lt(combat.aim.stop.distance_to(player.eye()), 3.0)
	player.third_person = false
	await play(0.1)
	assert_false(combat.aim.is_blocked, "in first person the crosshair is the truth")


func test_god_mode() -> void:
	Cheats.god_mode = true
	hurt_player(500.0)
	assert_eq(combat.health.current, combat.health.maximum)


func test_props_break() -> void:
	var prop: Prop = Prop.create(Content.query("prop.dummy")[0])
	prop.position = Vector3(0.0, 0.9, -6.0)
	world.add_child(prop)
	watch_signals(Events)
	await play(0.1)
	look_at_point(prop.global_position)
	await play(
		0.8,
		func(t: float, frame: InputFrame) -> void:
			tap(frame, BUTTONS.FIRE, t),
	)
	assert_signal_emit_count(Events, "killed", 1)
	assert_false(law.is_alert, "props are not people")


func test_a_charged_shot_bursts_and_hurts_people_next_to_it() -> void:
	box(Vector3(0.0, 2.0, -14.0), Vector3(10.0, 4.0, 0.5))
	var cop: Cop = add_cop(Vector3(2.5, 0.0, -12.5))
	await play(0.1)
	look_at_point(Vector3(0.0, 1.0, -13.75))
	await play(
		0.8,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.ALT_FIRE, t < 0.55),
	)
	assert_true(not is_instance_valid(cop) or cop.health.current < cop.health.maximum)


func test_barrels_chain_and_a_wall_protects() -> void:
	watch_signals(Events)
	var barrels: Array[Prop] = []
	for x: float in [0.0, 4.0]:
		barrels.append(_add_barrel(Vector3(x, 0.45, -20.0)))
	box(Vector3(0.0, 2.0, -22.0), Vector3(20.0, 4.0, 0.5))
	var safe: Cop = add_cop(Vector3(0.0, 0.0, -24.0))
	var near: Cop = add_cop(Vector3(-3.0, 0.0, -20.0))
	await play(0.1)
	look_at_point(barrels[0].global_position)
	await play(
		0.8,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.FIRE, t < 0.05),
	)
	assert_signal_emit_count(Events, "exploded", 2)
	assert_false(is_instance_valid(near) and not near.is_queued_for_deletion())
	assert_eq(safe.health.current, safe.health.maximum)


func test_a_kicked_barrel_explodes_where_it_lands() -> void:
	var barrel: Prop = _add_barrel(Vector3(0.0, 0.45, -2.0))
	var at: Array[Vector3] = [Vector3.INF]
	Events.exploded.connect(
		func(place: Vector3, _radius: float) -> void:
			at[0] = place,
		CONNECT_ONE_SHOT,
	)
	await play(0.2)
	look_at_point(barrel.global_position + Vector3.UP * 0.8)
	await play(
		2.0,
		func(t: float, frame: InputFrame) -> void:
			hold(frame, BUTTONS.MELEE, t < 0.05),
	)
	assert_true(at[0].is_finite(), "it exploded")
	assert_lt(at[0].z, -6.0, "away from the player")


func test_a_flying_cop_knocks_over_another() -> void:
	var first: Cop = add_cop(Vector3(0.0, 0.0, -6.0))
	var second: Cop = add_cop(Vector3(0.0, 0.0, -9.0))
	await play(0.1)
	first.launch(player)
	first.linear_velocity = Vector3(0.0, 2.0, -16.0)
	await play(0.4)
	var is_down: bool = not is_instance_valid(second) or second.state == Npc.State.LAUNCHED
	assert_true(is_down)


func _add_barrel(at: Vector3) -> Prop:
	var barrel: Prop = Prop.create(Content.get_entry("base:barrel"))
	barrel.position = at
	world.add_child(barrel)
	return barrel
