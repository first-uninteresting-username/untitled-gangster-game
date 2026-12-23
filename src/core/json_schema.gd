class_name JsonSchema
## Validates parsed JSON against the subset of JSON Schema that the content files use.
##
## An unsupported keyword is an error, so a schema cannot promise a check that never runs.

const ANNOTATIONS: Array[String] = ["$schema", "title", "description"]


## Returns one message per problem, or an empty array if [param value] is valid.
static func validate(value: Variant, schema: Dictionary, path: String = "$") -> Array[String]:
	var errors: Array[String] = []
	if schema.has("type") and not _is_type(value, schema["type"]):
		errors.append("%s: expected %s" % [path, schema["type"]])
		return errors
	for keyword: String in schema:
		var rule: Variant = schema[keyword]
		match keyword:
			"type":
				pass
			"const":
				if value != rule:
					errors.append("%s: must be %s" % [path, rule])
			"enum":
				if value not in (rule as Array):
					errors.append("%s: must be one of %s" % [path, rule])
			"pattern":
				if value is String and RegEx.create_from_string(rule).search(value) == null:
					errors.append("%s: \"%s\" does not match %s" % [path, value, rule])
			"minimum":
				if value is float and value < rule:
					errors.append("%s: must be at least %s" % [path, rule])
			"exclusiveMinimum":
				if value is float and value <= rule:
					errors.append("%s: must be more than %s" % [path, rule])
			"minItems":
				if value is Array and (value as Array).size() < rule:
					errors.append("%s: needs at least %d items" % [path, rule])
			"maxItems":
				if value is Array and (value as Array).size() > rule:
					errors.append("%s: allows at most %d items" % [path, rule])
			"items":
				if value is Array:
					for i: int in (value as Array).size():
						errors.append_array(validate(value[i], rule, "%s[%d]" % [path, i]))
			"required":
				if value is Dictionary:
					for key: String in rule:
						if not (value as Dictionary).has(key):
							errors.append("%s: missing \"%s\"" % [path, key])
			"properties", "additionalProperties":
				pass
			_:
				if keyword not in ANNOTATIONS:
					errors.append("%s: unsupported schema keyword \"%s\"" % [path, keyword])
	if value is Dictionary:
		errors.append_array(_validate_properties(value, schema, path))
	return errors


static func _validate_properties(
	object: Dictionary,
	schema: Dictionary,
	path: String,
) -> Array[String]:
	var errors: Array[String] = []
	var known: Dictionary = schema.get("properties", { })
	var additional: Variant = schema.get("additionalProperties", true)
	for key: String in object:
		var child: String = "%s.%s" % [path, key]
		if known.has(key):
			errors.append_array(validate(object[key], known[key], child))
		elif additional is Dictionary:
			errors.append_array(validate(object[key], additional, child))
		elif not additional:
			errors.append("%s: unknown property" % child)
	return errors


## Godot parses every JSON number as a float.
static func _is_type(value: Variant, type: String) -> bool:
	match type:
		"object":
			return value is Dictionary
		"array":
			return value is Array
		"string":
			return value is String
		"boolean":
			return value is bool
		"number":
			return value is float
		"integer":
			return value is float and value == floorf(value)
	return false
