extends GutTest

var _combo: Combo


func before_each() -> void:
	_combo = Combo.new()


func test_variety_pays_more_than_repetition() -> void:
	var varied: Combo = Combo.new()
	for title: String in ["a", "b", "c", "d"]:
		_combo.add("same", 100.0)
		varied.add(title, 100.0)
	assert_gt(varied.score, _combo.score * 2)
	assert_eq(_combo.multiplier, 1.0)
	assert_gt(varied.multiplier, 1.0)


func test_repetition_shrinks_the_points() -> void:
	var first: int = _combo.add("same", 100.0)
	assert_lt(_combo.add("same", 100.0), first)


func test_time_ends_it_and_keeps_the_result() -> void:
	_combo.add("a", 100.0)
	var time: float = 0.0
	var is_best: bool = false
	while _combo.is_running() and time < 60.0:
		is_best = _combo.tick(0.1, 50)
		time += 0.1
	assert_almost_eq(time, _combo.number("drain_s"), 0.11)
	assert_true(is_best)
	assert_eq(_combo.final_score, 100)
	assert_eq(_combo.score, 0)


func test_a_lower_score_is_no_record() -> void:
	_combo.add("a", 100.0)
	assert_false(_combo.end(5000))
	assert_false(_combo.was_best)


func test_damage_shortens_it_but_does_not_end_it() -> void:
	_combo.add("a", 100.0)
	var before: float = _combo.time_left
	_combo.hurt()
	assert_almost_eq(_combo.time_left, before - _combo.number("hurt_s"), 0.001)
	for i: int in 20:
		_combo.hurt()
	assert_true(_combo.is_running())


func test_ranks_rise_with_the_score() -> void:
	assert_eq(Combo.rank_of(0), "")
	var seen: Array[String] = []
	for points: int in Combo.RANKS:
		assert_does_not_have(seen, Combo.rank_of(points))
		seen.append(Combo.rank_of(points))
