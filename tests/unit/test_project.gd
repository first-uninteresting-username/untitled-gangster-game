extends GutTest
## Guards for the project as a whole: decided settings, and no script or scene that fails to load.


func test_decided_engine_settings() -> void:
	assert_eq(ProjectSettings.get_setting("physics/3d/physics_engine"), "Jolt Physics")
	assert_eq(ProjectSettings.get_setting("physics/common/physics_interpolation"), true)
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"), "forward_plus")


func test_every_script_and_scene_loads() -> void:
	var paths: Array[String] = _find("res://src")
	paths.append_array(_find("res://tests"))
	assert_gt(paths.size(), 0)
	for path: String in paths:
		var resource: Resource = load(path)
		assert_not_null(resource, path)
		if resource is GDScript:
			assert_true((resource as GDScript).can_instantiate(), "%s has errors" % path)


func test_main_scene_starts() -> void:
	var path: String = ProjectSettings.get_setting("application/run/main_scene")
	var main: Node = (load(path) as PackedScene).instantiate()
	add_child_autofree(main)
	assert_true(main.is_node_ready())


func test_event_parameters_are_typed() -> void:
	for info: Dictionary in (load("res://src/core/events.gd") as Script).get_script_signal_list():
		for parameter: Dictionary in info["args"]:
			assert_ne(parameter["type"], TYPE_NIL, "%s.%s" % [info["name"], parameter["name"]])


func test_only_the_clock_changes_the_time_scale() -> void:
	var assignment: RegEx = RegEx.create_from_string("Engine\\.time_scale\\s*[-+*/]?=[^=]")
	for path: String in _find("res://src"):
		if path.get_extension() == "gd" and path != "res://src/core/clock.gd":
			assert_null(assignment.search(FileAccess.get_file_as_string(path)), path)


func _find(dir: String) -> Array[String]:
	var found: Array[String] = []
	for file: String in DirAccess.get_files_at(dir):
		if file.get_extension() in ["gd", "tscn"]:
			found.append(dir.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir):
		found.append_array(_find(dir.path_join(sub)))
	return found
