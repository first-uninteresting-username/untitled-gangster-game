class_name ContentRegistry
extends Node
## Autoload `Content`: loads content packs and answers queries by ID and tag (SPEC.md section 13).
##
## A pack is a directory with a `mod.json` manifest that lists every content file. The base game is
## a pack like any other. A pack with any error is rejected as a whole.
##
## Rules query tags. Look up an ID only when it comes from data, a save or a debug command.

const BASE_PACK: String = "res://content/base"
const SCHEMA_DIR: String = "res://content/schemas"
const MANIFEST: String = "mod.json"

## Content types. Each one has a schema named after it.
const TYPES: Array[String] = ["asset", "npc", "prop", "tuning", "weapon"]

var _entries: Dictionary[String, Dictionary] = { }
var _schemas: Dictionary[String, Dictionary] = { }


func _ready() -> void:
	for error: String in load_pack(BASE_PACK):
		push_error("Content: " + error)


## Loads the pack in [param dir]. Returns its errors; if there are any, nothing was added.
func load_pack(dir: String) -> Array[String]:
	var errors: Array[String] = []
	var manifest: Dictionary = _read_valid(dir.path_join(MANIFEST), "mod", errors)
	if not errors.is_empty():
		return errors
	var added: Dictionary[String, Dictionary] = { }
	for file: String in manifest["files"]:
		_load_entry(dir.path_join(file), manifest["id"], added, errors)
	for id: String in added:
		var entry: Dictionary = added[id]
		if entry.has("asset") and not _is_asset(entry["asset"], added):
			errors.append("%s: unknown asset \"%s\"" % [id, entry["asset"]])
	if errors.is_empty():
		_entries.merge(added)
	return errors


func size() -> int:
	return _entries.size()


func has_entry(id: String) -> bool:
	return _entries.has(id)


## Returns a copy of the entry, or an empty dictionary if the ID is unknown.
func get_entry(id: String) -> Dictionary:
	return _entries.get(id, { }).duplicate(true)


## Returns copies of all entries with a tag that matches [param tag], in load order.
func query(tag: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for entry: Dictionary in _entries.values():
		if Tags.any_match(tags_of(entry), tag):
			found.append(entry.duplicate(true))
	return found


## Returns copies of all entries of a content type, in load order.
func of_type(type: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for entry: Dictionary in _entries.values():
		if entry["type"] == type:
			found.append(entry.duplicate(true))
	return found


static func tags_of(entry: Dictionary) -> Array[String]:
	var tags: Array[String] = []
	tags.assign(entry["tags"])
	return tags


## Creates the scene behind an asset ID, or returns null with an error if it is missing.
func create_asset(id: String) -> Node3D:
	if not _is_asset(id, { }):
		push_error("Content: unknown asset \"%s\"" % id)
		return null
	return (load(_entries[id]["scene"]) as PackedScene).instantiate() as Node3D


func _load_entry(
	path: String,
	pack_id: String,
	added: Dictionary[String, Dictionary],
	errors: Array[String],
) -> void:
	var entry: Dictionary = JsonFile.read(path, errors)
	if entry.is_empty():
		return
	var type: Variant = entry.get("type")
	if type not in TYPES:
		errors.append("%s: unknown content type \"%s\"" % [path, type])
		return
	var problems: Array[String] = JsonSchema.validate(entry, _schema(type, errors))
	for problem: String in problems:
		errors.append("%s: %s" % [path, problem])
	if not problems.is_empty():
		return
	var id: String = entry["id"]
	if id.get_slice(":", 0) != pack_id:
		errors.append("%s: ID \"%s\" is outside namespace \"%s\"" % [path, id, pack_id])
	elif added.has(id) or _entries.has(id):
		errors.append("%s: duplicate ID \"%s\"" % [path, id])
	elif type == "asset" and not ResourceLoader.exists(entry["scene"], "PackedScene"):
		errors.append("%s: missing scene \"%s\"" % [path, entry["scene"]])
	else:
		added[id] = entry


func _is_asset(id: String, added: Dictionary[String, Dictionary]) -> bool:
	var entry: Dictionary = added.get(id, _entries.get(id, { }))
	return entry.get("type") == "asset"


func _read_valid(path: String, schema: String, errors: Array[String]) -> Dictionary:
	var data: Dictionary = JsonFile.read(path, errors)
	if errors.is_empty():
		for problem: String in JsonSchema.validate(data, _schema(schema, errors)):
			errors.append("%s: %s" % [path, problem])
	return data


func _schema(schema_name: String, errors: Array[String]) -> Dictionary:
	if not _schemas.has(schema_name):
		var path: String = SCHEMA_DIR.path_join(schema_name + ".json")
		_schemas[schema_name] = JsonFile.read(path, errors)
	return _schemas[schema_name]
