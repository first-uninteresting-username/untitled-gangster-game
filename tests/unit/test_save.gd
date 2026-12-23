extends GutTest

const PATH: String = "user://test_save/save.json"

var _save: SaveGame


func before_each() -> void:
	# Not in the tree, so it does not read the real path.
	_save = autofree(SaveGame.new())
	_save.load_file(PATH)
	_save.reset()


func after_each() -> void:
	_save.reset()
	if FileAccess.file_exists(PATH + ".broken"):
		DirAccess.remove_absolute(PATH + ".broken")


func test_everything_survives_a_restart() -> void:
	_save.checkpoint = "arena"
	_save.found = ["plaza", "arena"]
	_save.souls = 350
	_save.drop_souls = 1200
	_save.drop_position = Vector3(1.25, 24.0, -80.5)
	_save.best_combo = 4000
	assert_eq(_save.write(), OK)
	var loaded: SaveGame = _load()
	assert_eq(loaded.checkpoint, "arena")
	assert_eq(loaded.found, ["plaza", "arena"] as Array[String])
	assert_eq(loaded.souls, 350)
	assert_eq(loaded.drop_souls, 1200)
	assert_eq(loaded.drop_position, Vector3(1.25, 24.0, -80.5))
	assert_eq(loaded.best_combo, 4000)


func test_a_damaged_save_falls_back_to_the_backup() -> void:
	_save.souls = 10
	_save.write()
	_save.souls = 20
	_save.write()
	_write_text("{ cut off")
	assert_eq(_load().souls, 10)
	assert_file_exists(PATH + ".broken")


func test_a_crash_between_the_two_renames_loses_nothing_older() -> void:
	_save.souls = 10
	_save.write()
	DirAccess.rename_absolute(PATH, PATH + ".bak")
	assert_eq(_load().souls, 10)


func test_a_damaged_save_never_replaces_the_backup() -> void:
	_save.souls = 10
	_save.write()
	_save.write()
	_write_text("nonsense")
	_save.souls = 30
	_save.write()
	_write_text("nonsense")
	assert_eq(_load().souls, 10)


func test_a_save_from_a_newer_game_is_kept_but_not_loaded() -> void:
	_save.souls = 10
	_save.write()
	var text: String = FileAccess.get_file_as_string(PATH)
	_write_text(text.replace("\"version\": 1", "\"version\": 99"))
	assert_eq(_load().souls, 0)
	assert_file_exists(PATH + ".broken")


func test_wrong_values_are_refused() -> void:
	_save.write()
	var text: String = FileAccess.get_file_as_string(PATH)
	for change: Array in [["\"souls\": 0", "\"souls\": -5"], ["\"found\": []", "\"found\": 3"]]:
		_write_text(text.replace(change[0], change[1]))
		assert_eq(_load().souls, 0)
		assert_file_exists(PATH + ".broken")
		DirAccess.remove_absolute(PATH + ".broken")


func _load() -> SaveGame:
	var loaded: SaveGame = autofree(SaveGame.new())
	loaded.load_file(PATH)
	return loaded


func _write_text(text: String) -> void:
	var file: FileAccess = FileAccess.open(PATH, FileAccess.WRITE)
	file.store_string(text)
