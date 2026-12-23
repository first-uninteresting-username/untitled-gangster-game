class_name TuningValues
extends Node
## Autoload `Tuning`: gameplay numbers that can change while the game runs.
##
## Values come from content entries of type "tuning". A path is the entry ID, a dot and the value
## name: "base:player_movement.run_speed".

const EXPORT_DIR: String = "user://tuning"

var _values: Dictionary[String, float] = { }
var _defaults: Dictionary[String, float] = { }


func _ready() -> void:
	reload()


## Reads all values from `Content` again and drops live edits.
func reload() -> void:
	var old: Dictionary[String, float] = _values.duplicate()
	_values.clear()
	for entry: Dictionary in Content.of_type("tuning"):
		for key: String in entry["values"]:
			_values["%s.%s" % [entry["id"], key]] = entry["values"][key]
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


## Writes every tuning entry with its live values. Each file can replace its original in
## `content/base/tuning/`. Returns the absolute paths, or an empty array on failure.
func export_json(dir: String = EXPORT_DIR) -> Array[String]:
	var written: Array[String] = []
	for entry: Dictionary in Content.of_type("tuning"):
		var id: String = entry["id"]
		for key: String in entry["values"]:
			entry["values"][key] = _values["%s.%s" % [id, key]]
		var path: String = dir.path_join(id.replace(":", "/") + ".json")
		if JsonFile.write(path, entry) != OK:
			return []
		written.append(ProjectSettings.globalize_path(path))
	return written
