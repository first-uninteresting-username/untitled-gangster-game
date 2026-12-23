extends CombatScenario
## How much a squad hurts a player who stands, runs or flies past.


func test_speed_is_armor() -> void:
	Tuning.set_value("base:player_combat.max_health", 100000.0)
	Tuning.set_value("base:player_combat.regen_per_s", 0.0)
	Tuning.set_value("base:law.calm_s", 60.0)
	combat.health.maximum = 100000.0
	var losses: Array[float] = []
	for speed: float in [0.0, 11.0, 25.0]:
		law.reset()
		combat.health.refill()
		for i: int in 4:
			add_cop(Vector3(i * 4.0 - 6.0, 0.0, -14.0))
		law.raise_alert(player.global_position)
		combat.health.current = 100000.0
		await play(
			6.0,
			func(t: float, _frame: InputFrame) -> void:
				# Around the squad in a circle.
				var angle: float = speed * t / 18.0
				player.teleport(Vector3(sin(angle) * 18.0, 0.0, cos(angle) * 18.0 - 14.0))
				player.velocity = Vector3(cos(angle), 0.0, -sin(angle)) * speed,
		)
		losses.append(100000.0 - combat.health.current)
	gut.p("damage in 6 s from 4 cops: standing %.0f, at 11 m/s %.0f, at 25 m/s %.0f" % losses)
	assert_gt(losses[0], 100.0, "standing still is deadly")
	assert_lt(losses[1], losses[0] * 0.8)
	assert_lt(losses[2], losses[0] * 0.4)
