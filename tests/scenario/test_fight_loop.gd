extends GameScenario
## The M2 gate: fight, die, respawn, recover, and all of it again after a restart of the game.


func test_death_drops_souls_and_touching_them_brings_them_back() -> void:
	_session.add_souls(300)
	var at: Vector3 = Vector3(30.0, 0.1, 30.0)
	await _stand_at(at)
	var died: int = Time.get_ticks_msec()
	await _die()
	assert_eq(Save.souls, 0)
	assert_eq(Save.drop_souls, 300)
	assert_lt(Save.drop_position.distance_to(at), 1.0)
	await _wait_for_respawn()
	assert_lt(Time.get_ticks_msec() - died, 3500, "back within about 3 s")
	assert_lt(_player.global_position.distance_to(Playground.SAFEHOUSES["plaza"]), 1.0)
	assert_eq(_player.combat.health.current, _player.combat.health.maximum)
	assert_false(_law.is_alert)
	assert_eq(Engine.time_scale, 1.0)
	await _stand_at(at)
	assert_eq(Save.souls, 300)
	assert_eq(Save.drop_souls, 0)
	assert_eq(_main.find_children("*", "SoulDrop", true, false).size(), 0)


func test_dying_again_first_destroys_the_old_drop() -> void:
	_session.add_souls(300)
	await _stand_at(Vector3(30.0, 0.1, 30.0))
	await _die()
	_session.respawn()
	_session.add_souls(50)
	await _stand_at(Vector3(-20.0, 0.1, 40.0))
	await _die()
	assert_eq(Save.drop_souls, 50)
	assert_eq(_session.destroyed_souls, 300)
	_session.respawn()
	await wait_physics_frames(3)
	await _die()
	assert_eq(Save.drop_souls, 0, "even with nothing to drop")


func test_dying_in_the_air_drops_souls_on_the_last_safe_ground() -> void:
	_session.add_souls(120)
	var at: Vector3 = Vector3(30.0, 0.1, 40.0)
	await _stand_at(at)
	var safe: Vector3 = _player.last_safe_position
	_player.global_position += Vector3(20.0, 60.0, 0.0)
	await wait_physics_frames(3)
	await _die()
	assert_eq(Save.drop_position, safe)


func test_the_whole_loop_survives_a_restart() -> void:
	await _stand_at(Playground.SAFEHOUSES["arena"] + Vector3.UP * 0.1)
	assert_eq(Save.checkpoint, "arena")
	_session.add_souls(500)
	var at: Vector3 = Vector3(-90.0, 0.1, 10.0)
	await _stand_at(at)
	await _die()
	# Quit while dead.
	await _quit_game()
	Save.load_file()
	await _start_game()
	assert_false(_player.combat.health.is_dead())
	var arena: Vector3 = Playground.SAFEHOUSES["arena"]
	assert_lt(_player.global_position.distance_to(arena), 1.0, "at the last checkpoint")
	assert_eq(Save.drop_souls, 500)
	await _stand_at(at)
	assert_eq(Save.souls, 500)
	await _quit_game()
	Save.load_file()
	assert_eq(Save.souls, 500)
	await _start_game()


func test_souls_earned_since_the_last_save_survive_quitting() -> void:
	_session.add_souls(70)
	await _quit_game()
	Save.load_file()
	assert_eq(Save.souls, 70)
	await _start_game()


func test_killing_pays_and_scores_but_the_score_pays_nothing() -> void:
	var cop: Cop = _law.cops()[0]
	var souls: int = cop.health.souls
	var tags: Array[String] = ["weapon.pistol"]
	for i: int in 3:
		_session.combo.add("warm up %d" % i, 100.0)
	Damage.deal(cop, Damage.create(_player, 500.0, cop.chest(), Vector3.ZERO, tags))
	assert_eq(Save.souls, souls)
	assert_true(_session.combo.is_running())
	assert_true(_law.is_alert)


func test_patrols_stand_and_reinforcements_come_unseen() -> void:
	assert_eq(_law.cops().size(), int(Tuning.get_value("base:law.patrol")))
	Tuning.set_value("base:law.reinforce_s", 0.1)
	_law.raise_alert(_player.global_position)
	_law.kills = 12
	Cheats.god_mode = true
	var known: Array[Cop] = _law.cops()
	var arrived: int = 0
	for i: int in 240:
		await wait_physics_frames(1)
		for cop: Cop in _law.cops():
			if cop in known:
				continue
			known.append(cop)
			arrived += 1
			assert_false(_law.is_visible_to(_player, cop.global_position + Vector3.DOWN * 0.9))
			assert_gt(cop.global_position.distance_to(_player.global_position), 25.0)
	assert_gt(arrived, 3)


func test_every_spawn_point_post_and_safehouse_is_free_and_reachable() -> void:
	var map: RID = _player.get_world_3d().navigation_map
	for i: int in 600:
		if (
			NavigationServer3D.map_get_iteration_id(map) > 0
			and not NavigationServer3D.map_get_path(map, Vector3(0.0, 0.0, -30.0), Vector3(
				-20.0,
				0.0,
				-30.0,
			), true).is_empty()
		):
			break
		await wait_physics_frames(1)
	var points: Array[Vector3] = Playground.spawn_points()
	points.append_array(Playground.PATROL_POSTS)
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state
	for point: Vector3 in points:
		var path: PackedVector3Array = NavigationServer3D.map_get_path(
			map,
			point,
			Vector3.ZERO,
			true,
		)
		assert_false(path.is_empty(), "no path from %s" % point)
		if not path.is_empty():
			assert_lt(
				path[-1].distance_to(Vector3.ZERO),
				1.5,
				"no way to the plaza from %s" % point,
			)
	points.append_array(Playground.SAFEHOUSES.values())
	for point: Vector3 in points:
		var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
		var sphere: SphereShape3D = SphereShape3D.new()
		sphere.radius = 0.6
		query.shape = sphere
		query.transform.origin = point + Vector3.UP * 0.9
		for hit: Dictionary in space.intersect_shape(query):
			assert_false(hit["collider"] is StaticBody3D, "something solid at %s" % point)
