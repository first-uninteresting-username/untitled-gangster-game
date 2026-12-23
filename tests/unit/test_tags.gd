extends GutTest


func test_query_matches_itself_and_descendants() -> void:
	assert_true(Tags.matches("weapon", "weapon"))
	assert_true(Tags.matches("weapon.shotgun", "weapon"))
	assert_true(Tags.matches("weapon.shotgun.pump", "weapon.shotgun"))


func test_query_does_not_match_parents_or_shared_prefixes() -> void:
	assert_false(Tags.matches("weapon", "weapon.shotgun"))
	assert_false(Tags.matches("weaponry", "weapon"))


func test_empty_query_matches_nothing() -> void:
	assert_false(Tags.matches("weapon", ""))
	assert_false(Tags.matches("", ""))


func test_any_match_checks_every_tag() -> void:
	var tags: Array[String] = ["damage.ballistic", "weapon.shotgun"]
	assert_true(Tags.any_match(tags, "weapon"))
	assert_false(Tags.any_match(tags, "vehicle"))
