class_name TuningGroup
extends RefCounted
## The live numbers of one content entry, for systems that read them every tick.

var id: String

var _values: Dictionary[String, float] = { }


func _init(entry_id: String) -> void:
	id = entry_id
	for path: String in Tuning.paths():
		_on_tuning_changed(path, Tuning.get_value(path))
	Events.tuning_changed.connect(_on_tuning_changed)


func number(key: String) -> float:
	if not _values.has(key):
		push_error("Tuning: \"%s\" has no value \"%s\"" % [id, key])
		return 0.0
	return _values[key]


func _on_tuning_changed(path: String, value: float) -> void:
	if path.get_slice(".", 0) == id:
		_values[path.get_slice(".", 1)] = value
