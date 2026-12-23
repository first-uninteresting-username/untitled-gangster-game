class_name SaveGame
extends Node
## Autoload `Save`: the one save slot (SPEC.md section 13).
##
## Versioned JSON, written to a new file that then replaces the old one, which stays as a backup.
## Reading falls back to the backup. World changes are stored by ID, never as scenes.

const PATH: String = "user://save.json"
const VERSION: int = 1

## The ID of the last safehouse visited. Empty before the first one.
var checkpoint: String = ""

## Every safehouse visited.
var found: Array[String] = []

## Souls the player carries.
var souls: int = 0

## Souls lying where the player died. Zero means that there are none.
var drop_souls: int = 0
var drop_position: Vector3 = Vector3.ZERO

var best_combo: int = 0

var _path: String = PATH


func _enter_tree() -> void:
	load_file()


## Forgets everything, on disk too.
func reset() -> void:
	_clear()
	for path: String in [_path, _backup(), _path + ".new"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


## Writes the save. On failure the old file is still there.
func write() -> Error:
	var data: Dictionary = {
		"version": VERSION,
		"checkpoint": checkpoint,
		"found": found,
		"souls": souls,
		"drop": {
			"souls": drop_souls,
			"position": [drop_position.x, drop_position.y, drop_position.z],
		},
		"best_combo": best_combo,
	}
	var fresh: String = _path + ".new"
	var error: Error = JsonFile.write(fresh, data)
	# Only a readable save may become the backup.
	if error == OK and not _read(_path).is_empty():
		error = DirAccess.rename_absolute(_path, _backup())
	if error == OK:
		error = DirAccess.rename_absolute(fresh, _path)
	if error != OK:
		push_warning("The game could not be saved: " + error_string(error))
	return error


func load_file(path: String = PATH) -> void:
	_path = path
	_clear()
	var data: Dictionary = _read(_path)
	if data.is_empty() and FileAccess.file_exists(_path):
		# Keep it: it may be from a newer version, or worth repairing by hand.
		push_warning("The save cannot be read. It was kept as " + _path + ".broken")
		DirAccess.rename_absolute(_path, _path + ".broken")
	if data.is_empty():
		data = _read(_backup())
	if data.is_empty():
		return
	checkpoint = data["checkpoint"]
	found.assign(data["found"])
	souls = int(data["souls"] as float)
	best_combo = int(data["best_combo"] as float)
	var drop: Dictionary = data["drop"]
	drop_souls = int(drop["souls"] as float)
	drop_position = Vector3(drop["position"][0], drop["position"][1], drop["position"][2])


func _clear() -> void:
	checkpoint = ""
	found = []
	souls = 0
	drop_souls = 0
	drop_position = Vector3.ZERO
	best_combo = 0


func _backup() -> String:
	return _path + ".bak"


## Returns the save in the current format, or an empty dictionary if it is missing or unusable.
static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return { }
	var errors: Array[String] = []
	var data: Dictionary = migrate(JsonFile.read(path, errors))
	var schema: Dictionary = JsonFile.read("res://content/schemas/save.json", errors)
	errors.append_array(JsonSchema.validate(data, schema))
	return data if errors.is_empty() else { }


## Brings older data to the current version, one version at a time. There is only one so far.
## Data from a newer game is returned unchanged, and then fails validation.
static func migrate(data: Dictionary) -> Dictionary:
	return data
