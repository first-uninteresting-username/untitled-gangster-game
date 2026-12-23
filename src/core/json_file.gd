class_name JsonFile
## Reads and writes JSON objects, and reports problems as text instead of engine errors.


## Reads an object. On failure, returns an empty dictionary and appends to [param errors].
static func read(path: String, errors: Array[String]) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("%s: %s" % [path, error_string(FileAccess.get_open_error())])
		return { }
	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) != OK:
		errors.append("%s:%d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return { }
	if json.data is not Dictionary:
		errors.append("%s: expected a JSON object" % path)
		return { }
	return json.data


## Writes [param data] with full number precision, creating the directory if necessary.
static func write(path: String, data: Dictionary, indent: String = "  ") -> Error:
	var error: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error != OK:
		return error
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	return OK if file.store_string(JSON.stringify(data, indent, false, true) + "\n") else FAILED
