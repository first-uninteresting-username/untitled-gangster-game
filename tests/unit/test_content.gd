extends GutTest

const DIR: String = "user://test_pack"

var _registry: ContentRegistry


func before_each() -> void:
	# Not in the tree, so it does not load the base pack.
	_registry = autofree(ContentRegistry.new())
	_write("asset.json", _asset("test:box"))
	_write("prop.json", _prop("test:crate", "test:box"))


func test_base_pack_is_valid() -> void:
	assert_eq(_registry.load_pack(ContentRegistry.BASE_PACK), [] as Array[String])
	assert_gt(_registry.size(), 0)


func test_base_manifest_lists_every_file() -> void:
	var errors: Array[String] = []
	var base: String = ContentRegistry.BASE_PACK
	var manifest: Dictionary = JsonFile.read(base.path_join(ContentRegistry.MANIFEST), errors)
	var listed: Array = manifest["files"]
	for dir: String in DirAccess.get_directories_at(base):
		for file: String in DirAccess.get_files_at(base.path_join(dir)):
			assert_has(listed, dir.path_join(file))


func test_every_type_has_a_schema() -> void:
	for type: String in ContentRegistry.TYPES + ["mod"]:
		assert_file_exists(ContentRegistry.SCHEMA_DIR.path_join(type + ".json"))


func test_query_uses_hierarchical_tags() -> void:
	assert_eq(_load(["asset.json", "prop.json"]), [] as Array[String])
	assert_eq(_ids(_registry.query("prop")), ["test:crate"])
	assert_eq(_ids(_registry.query("prop.physics")), ["test:crate"])
	assert_eq(_registry.query("pro").size(), 0)


func test_entries_cannot_be_changed_through_a_query() -> void:
	_load(["asset.json", "prop.json"])
	_registry.query("prop")[0]["size"][0] = 99.0
	assert_eq(_registry.get_entry("test:crate")["size"][0], 1.0)


func test_order_of_files_does_not_matter_for_references() -> void:
	assert_eq(_load(["prop.json", "asset.json"]).size(), 0)


func test_pack_with_an_error_adds_nothing() -> void:
	_write("bad.json", { "id": "test:bad", "type": "prop", "tags": ["prop"] })
	assert_gt(_load(["asset.json", "bad.json"]).size(), 0)
	assert_eq(_registry.size(), 0)


func test_broken_files_are_reported() -> void:
	_write("namespace.json", _asset("other:box"))
	_write("type.json", { "id": "test:x", "type": "nonsense", "tags": ["x"] })
	_write("reference.json", _prop("test:lost", "test:nothing"))
	var scene: Dictionary = _asset("test:scene")
	scene["scene"] = "res://missing.tscn"
	_write("scene.json", scene)
	var file: FileAccess = FileAccess.open(DIR.path_join("syntax.json"), FileAccess.WRITE)
	file.store_string("{ nope")
	file.close()
	for name: String in ["namespace", "type", "reference", "scene", "syntax", "missing"]:
		assert_eq(_load([name + ".json"]).size(), 1, name)


func test_duplicate_ids_are_rejected() -> void:
	assert_eq(_load(["asset.json", "asset.json"]).size(), 1)
	assert_eq(_load(["asset.json"]).size(), 0)
	assert_eq(_load(["asset.json"]).size(), 1)


func test_base_props_match_their_size() -> void:
	for entry: Dictionary in Content.of_type("prop"):
		var prop: Prop = Prop.create(entry)
		add_child_autofree(prop)
		var visual: Node3D = prop.get_child(1)
		var expected: Vector3 = PlayerBody.vector_from(entry["size"])
		if visual is MeshInstance3D:
			var drawn: Vector3 = (visual as MeshInstance3D).get_aabb().size * visual.scale
			assert_almost_eq(drawn, expected, Vector3.ONE * 0.001)
			continue
		# Real models may stick out a little.
		var bounds: AABB = AABB()
		for part: Node in visual.find_children("*", "MeshInstance3D", true, false):
			var mesh: MeshInstance3D = part as MeshInstance3D
			bounds = bounds.merge(mesh.global_transform * mesh.get_aabb())
		assert_almost_eq(bounds.size, expected, Vector3.ONE * 0.1, entry["id"])


func _load(files: Array[String]) -> Array[String]:
	_write(
		"mod.json",
		{
			"id": "test",
			"version": "1.0.0",
			"game_version": "0.0.0",
			"dependencies": [],
			"load_order": 0,
			"files": files,
		},
	)
	return _registry.load_pack(DIR)


func _write(file: String, data: Dictionary) -> void:
	assert_eq(JsonFile.write(DIR.path_join(file), data), OK)


func _asset(id: String) -> Dictionary:
	return {
		"id": id,
		"type": "asset",
		"tags": ["asset.placeholder"],
		"scene": "res://assets/placeholder/box.tscn",
	}


func _prop(id: String, asset: String) -> Dictionary:
	return {
		"id": id,
		"type": "prop",
		"tags": ["prop.physics"],
		"asset": asset,
		"shape": "box",
		"size": [1, 1, 1],
		"mass_kg": 10,
	}


func _ids(entries: Array[Dictionary]) -> Array:
	return entries.map(
		func(entry: Dictionary) -> String:
			return entry["id"],
	)
