class_name TuningValues
extends Node
## Autoload `Tuning`: gameplay numbers that can change while the game runs.
##
## Values come from content entries of type "tuning", and from the "stats" of weapons and NPCs. A
## path is the entry ID, a dot and the value name: "base:player_movement.run_speed".

const EXPORT_DIR: String = "user://tuning"

var _values: Dictionary[String, float] = { }
var _defaults: Dictionary[String, float] = { }


func _ready() -> void:
	reload()


## Reads all values from `Content` again and drops live edits.
func reload() -> void:
	var old: Dictionary[String, float] = _values.duplicate()
	_values.clear()
	for entry: Dictionary in _entries():
		var numbers: Dictionary = _numbers(entry)
		for key: String in numbers:
			_values["%s.%s" % [entry["id"], key]] = numbers[key]
	_defaults = _values.duplicate()
	# Announce the first load too: the main scene is created before this node is ready.
	for path: String in _values:
		if not old.has(path) or old[path] != _values[path]:
			Events.tuning_changed.emit(path, _values[path])


func paths() -> Array[String]:
	return _values.keys()


func get_value(path: String) -> float:
	if not _values.has(path):
		push_error("Tuning: unknown value \"%s\"" % path)
		return 0.0
	return _values[path]


func get_default(path: String) -> float:
	return _defaults.get(path, 0.0)


## Changes a value for this session. Returns false if the path is unknown.
func set_value(path: String, value: float) -> bool:
	if not _values.has(path) or not is_finite(value):
		return false
	if _values[path] != value:
		_values[path] = value
		Events.tuning_changed.emit(path, value)
	return true


## Writes every entry that has live values. Each file can replace its original in
## `content/base/`. Returns the absolute paths, or an empty array on failure.
func export_json(dir: String = EXPORT_DIR) -> Array[String]:
	var written: Array[String] = []
	for entry: Dictionary in _entries():
		var id: String = entry["id"]
		var numbers: Dictionary = _numbers(entry)
		for key: String in numbers:
			numbers[key] = _values["%s.%s" % [id, key]]
		var path: String = dir.path_join(id.replace(":", "/") + ".json")
		if JsonFile.write(path, entry) != OK:
			return []
		written.append(ProjectSettings.globalize_path(path))
	return written


static func _entries() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for type: String in ContentRegistry.TYPES:
		for entry: Dictionary in Content.of_type(type):
			if not _numbers(entry).is_empty():
				found.append(entry)
	return found


static func _numbers(entry: Dictionary) -> Dictionary:
	return entry.get("values", entry.get("stats", { }))
