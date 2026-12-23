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


func _find(dir: String) -> Array[String]:
	var found: Array[String] = []
	for file: String in DirAccess.get_files_at(dir):
		if file.get_extension() in ["gd", "tscn"]:
			found.append(dir.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir):
		found.append_array(_find(dir.path_join(sub)))
	return found
