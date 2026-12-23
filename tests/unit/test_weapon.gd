extends GutTest

var _pistol: Weapon
var _shotgun: Weapon


func before_each() -> void:
	_pistol = Weapon.new(Content.query("weapon.pistol")[0])
	_shotgun = Weapon.new(Content.query("weapon.shotgun")[0])


func after_each() -> void:
	Tuning.reload()


func test_firing_spends_a_round_and_waits() -> void:
	var full: int = _pistol.rounds
	_pistol.spend(false)
	assert_eq(_pistol.rounds, full - 1)
	assert_false(_pistol.can_fire(false))
	_pistol.tick(_pistol.stat("interval_s") + 0.001, true)
	assert_true(_pistol.can_fire(false))


func test_an_empty_magazine_reloads_itself() -> void:
	_pistol.rounds = 0
	assert_false(_pistol.can_fire(false))
	_run(_pistol, _pistol.stat("reload_s") + 0.05, true)
	assert_eq(_pistol.rounds, _pistol.magazine())


func test_a_timed_press_finishes_early_and_a_mistimed_one_costs_nothing() -> void:
	var usual: float = _time_reload(-1.0)
	var middle: float = (_pistol.window_start() + _pistol.window_end()) / 2.0
	assert_lt(_time_reload(middle), usual * 0.8)
	assert_almost_eq(_time_reload(0.1), usual, 0.011)


func test_only_the_first_press_counts() -> void:
	_pistol.rounds = 1
	assert_eq(_pistol.press_reload(), Weapon.ReloadPress.STARTED)
	assert_eq(_pistol.press_reload(), Weapon.ReloadPress.MISSED)
	_run(_pistol, _pistol.stat("reload_s") * 0.6, true)
	assert_eq(_pistol.press_reload(), Weapon.ReloadPress.IGNORED)
	assert_lt(_pistol.rounds, _pistol.magazine())


func test_a_holstered_weapon_reloads_at_half_speed() -> void:
	_shotgun.rounds = 1
	var time: float = _shotgun.stat("reload_s")
	_run(_shotgun, time * 1.8, false)
	assert_eq(_shotgun.rounds, 1)
	_run(_shotgun, time * 0.3, false)
	assert_eq(_shotgun.rounds, _shotgun.magazine())


func test_alternative_fire_costs_more_and_needs_the_rounds() -> void:
	_shotgun.rounds = 1
	assert_true(_shotgun.can_fire(false))
	assert_false(_shotgun.can_fire(true))
	_pistol.hold_charge(_pistol.stat("alt_charge_s") / 2.0)
	assert_almost_eq(_pistol.charge, 0.5, 0.001)


func test_damage_falls_with_distance() -> void:
	assert_eq(_shotgun.falloff(0.0), 1.0)
	assert_almost_eq(_shotgun.falloff(1000.0), _shotgun.stat("falloff_share"), 0.001)
	assert_lt(_shotgun.falloff(25.0), _shotgun.falloff(15.0))


func test_weapon_numbers_can_be_tuned_live() -> void:
	assert_true(Tuning.set_value("base:pistol.damage", 99.0))
	assert_eq(_pistol.stat("damage"), 99.0)


func test_every_weapon_has_its_own_slot_and_a_muzzle() -> void:
	var slots: Array[int] = []
	for entry: Dictionary in Content.of_type("weapon"):
		var weapon: Weapon = Weapon.new(entry)
		assert_between(weapon.slot, 1, 8)
		assert_does_not_have(slots, weapon.slot)
		slots.append(weapon.slot)
		var model: Node3D = autofree(Content.create_asset(weapon.asset))
		for part: String in ["Muzzle", "Eject"]:
			assert_not_null(model.find_child(part, true, false), "%s: %s" % [weapon.id, part])


## Returns how long a reload takes with a press at [param press_at], or none if negative.
func _time_reload(press_at: float) -> float:
	_pistol.refill()
	_pistol.rounds = 1
	_pistol.press_reload()
	var time: float = 0.0
	var has_pressed: bool = press_at < 0.0
	while _pistol.is_reloading() and time < 10.0:
		_pistol.tick(0.01, true)
		time += 0.01
		if not has_pressed and _pistol.reload_progress >= press_at:
			has_pressed = true
			_pistol.press_reload()
	return time


func _run(weapon: Weapon, seconds: float, is_held: bool) -> void:
	for i: int in ceili(seconds / 0.01):
		weapon.tick(0.01, is_held)
