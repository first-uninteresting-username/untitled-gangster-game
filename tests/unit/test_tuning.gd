extends GutTest

const PATH: String = "base:player_movement.run_speed"


func after_each() -> void:
	Tuning.reload()


func test_values_come_from_content() -> void:
	var entry: Dictionary = Content.get_entry("base:player_movement")
	assert_eq(Tuning.get_value(PATH), entry["values"]["run_speed"] as float)


func test_set_value_changes_and_announces() -> void:
	watch_signals(Events)
	assert_true(Tuning.set_value(PATH, 12.5))
	assert_eq(Tuning.get_value(PATH), 12.5)
	assert_signal_emitted_with_parameters(Events, "tuning_changed", [PATH, 12.5])


func test_bad_edits_are_refused() -> void:
	assert_false(Tuning.set_value("base:player_movement.nope", 1.0))
	assert_false(Tuning.set_value(PATH, NAN))


func test_export_is_a_valid_entry_with_live_values() -> void:
	Tuning.set_value(PATH, 12.5)
	var written: Array[String] = Tuning.export_json("user://test_tuning")
	var expected: int = 0
	for type: String in ["npc", "tuning", "weapon"]:
		expected += Content.of_type(type).size()
	assert_eq(written.size(), expected)
	var errors: Array[String] = []
	var entry: Dictionary = JsonFile.read("user://test_tuning/base/player_movement.json", errors)
	var schema: Dictionary = JsonFile.read("res://content/schemas/tuning.json", errors)
	assert_eq(errors.size(), 0)
	assert_eq(JsonSchema.validate(entry, schema), [] as Array[String])
	assert_eq(entry["values"]["run_speed"], 12.5)
