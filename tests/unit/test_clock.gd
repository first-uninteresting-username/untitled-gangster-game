extends GutTest


func after_each() -> void:
	Clock.clear_scale(&"a")
	Clock.clear_scale(&"b")


func test_requests_multiply_and_clear_independently() -> void:
	Clock.set_scale(&"a", 0.5)
	Clock.set_scale(&"b", 0.5)
	assert_almost_eq(Engine.time_scale, 0.25, 0.0001)
	Clock.clear_scale(&"a")
	assert_almost_eq(Engine.time_scale, 0.5, 0.0001)
	Clock.clear_scale(&"b")
	assert_eq(Engine.time_scale, 1.0)


func test_scale_never_reaches_zero() -> void:
	Clock.set_scale(&"a", 0.0)
	assert_eq(Engine.time_scale, GameClock.MIN_SCALE)


func test_event_is_sent_only_on_change() -> void:
	watch_signals(Events)
	Clock.set_scale(&"a", 0.5)
	Clock.set_scale(&"a", 0.5)
	assert_signal_emit_count(Events, "time_scale_changed", 1)
