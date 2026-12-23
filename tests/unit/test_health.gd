extends GutTest

var _node: Node3D
var _health: Health


func before_each() -> void:
	_node = add_child_autofree(Node3D.new())
	_health = Health.create(50.0)
	_node.add_child(_health)


func test_a_hit_takes_health_and_death_happens_once() -> void:
	watch_signals(_health)
	assert_true(Damage.deal(_node, _hit(30.0)))
	assert_eq(_health.current, 20.0)
	var last: Damage = _hit(30.0)
	Damage.deal(_node, last)
	assert_eq(last.amount, 20.0, "only what was left")
	assert_false(Damage.deal(_node, _hit(30.0)))
	assert_signal_emit_count(_health, "died", 1)
	assert_signal_emit_count(_health, "damaged", 2)


func test_the_guard_can_ignore_a_hit() -> void:
	_health.ignores = func(hit: Damage) -> bool:
		return hit.has_tag("damage.melee")
	assert_false(Damage.deal(_node, _hit(10.0, ["damage.melee"])))
	assert_true(Damage.deal(_node, _hit(10.0, ["damage.ballistic"])))
	assert_eq(_health.current, 40.0)


func test_healing_stops_at_the_maximum_and_never_revives() -> void:
	_health.apply(_hit(10.0))
	assert_eq(_health.restore(100.0), 10.0)
	_health.apply(_hit(100.0))
	assert_eq(_health.restore(100.0), 0.0)
	assert_true(_health.is_dead())


func test_things_without_health_are_not_hurt() -> void:
	var plain: Node3D = add_child_autofree(Node3D.new())
	assert_null(Health.of(plain))
	assert_false(Damage.deal(plain, _hit(10.0)))


func test_a_source_that_is_gone_is_not_the_player() -> void:
	var source: Node3D = Node3D.new()
	var hit: Damage = Damage.create(source, 1.0, Vector3.ZERO, Vector3.ZERO, [])
	source.free()
	assert_false(hit.is_by_player())


func _hit(amount: float, tags: Array[String] = []) -> Damage:
	return Damage.create(null, amount, Vector3.ZERO, Vector3.ZERO, tags)
