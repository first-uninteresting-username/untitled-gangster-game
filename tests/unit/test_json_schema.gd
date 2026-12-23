extends GutTest

const SCHEMA: Dictionary = {
	"type": "object",
	"properties": {
		"id": { "type": "string", "pattern": "^[a-z]+$" },
		"count": { "type": "integer", "minimum": 1.0 },
		"kind": { "enum": ["a", "b"] },
		"list": { "type": "array", "minItems": 1, "maxItems": 2, "items": { "type": "number" } },
	},
	"required": ["id"],
	"additionalProperties": false,
}

var _invalid: Array[Array] = [
	["not an object", []],
	["missing key", { "count": 1.0 }],
	["pattern", { "id": "A1" }],
	["wrong type", { "id": 3.0 }],
	["fraction", { "id": "a", "count": 1.5 }],
	["minimum", { "id": "a", "count": 0.0 }],
	["enum", { "id": "a", "kind": "c" }],
	["too few items", { "id": "a", "list": [] }],
	["too many items", { "id": "a", "list": [1.0, 2.0, 3.0] }],
	["item type", { "id": "a", "list": ["x"] }],
	["unknown property", { "id": "a", "extra": true }],
]


func test_valid_object_has_no_errors() -> void:
	var value: Dictionary = { "id": "a", "count": 2.0, "kind": "b", "list": [1.0, 2.5] }
	assert_eq(JsonSchema.validate(value, SCHEMA), [] as Array[String])


func test_each_rule_reports_one_error() -> void:
	for case: Array in _invalid:
		assert_eq(JsonSchema.validate(case[1], SCHEMA).size(), 1, case[0])


func test_errors_name_the_path() -> void:
	var errors: Array[String] = JsonSchema.validate({ "id": "a", "list": [1.0, "x"] }, SCHEMA)
	assert_string_starts_with(errors[0], "$.list[1]:")


func test_unsupported_keyword_is_an_error() -> void:
	assert_eq(JsonSchema.validate("a", { "maxLength": 3.0 }).size(), 1)


func test_additional_properties_can_have_a_schema() -> void:
	var schema: Dictionary = { "additionalProperties": { "type": "number" } }
	assert_eq(JsonSchema.validate({ "a": 1.0 }, schema).size(), 0)
	assert_eq(JsonSchema.validate({ "a": "x" }, schema).size(), 1)
