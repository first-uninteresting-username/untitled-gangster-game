class_name GameSettings
extends Node
## Autoload `Settings`: the player's options and key bindings, saved to `user://settings.json`.

const PATH: String = "user://settings.json"

## Every option, in menu order. Options with a "min" are numbers; the others are switches.
const OPTIONS: Dictionary[String, Dictionary] = {
	"fov": { "label": "Field of view", "default": 100.0, "min": 70.0, "max": 130.0, "step": 1.0 },
	"mouse_sensitivity": {
		"label": "Mouse sensitivity",
		"default": 1.0,
		"min": 0.1,
		"max": 5.0,
		"step": 0.05,
	},
	"stick_sensitivity": {
		"label": "Stick sensitivity",
		"default": 1.0,
		"min": 0.2,
		"max": 3.0,
		"step": 0.05,
	},
	"invert_look": { "label": "Invert vertical look", "default": false },
	"aim_assist": { "label": "Aim assist", "default": 1.0, "min": 0.0, "max": 1.5, "step": 0.05 },
	"vibration": { "label": "Vibration", "default": 1.0, "min": 0.0, "max": 1.0, "step": 0.05 },
	"toggle_crouch": { "label": "Crouch: toggle instead of hold", "default": false },
	"hold_slow_motion": { "label": "Slow motion: hold instead of toggle", "default": false },
	"screen_shake": {
		"label": "Screen shake",
		"default": 1.0,
		"min": 0.0,
		"max": 2.0,
		"step": 0.05,
	},
	"camera_tilt": { "label": "Camera tilt", "default": 1.0, "min": 0.0, "max": 2.0, "step": 0.05 },
	"speed_effects": {
		"label": "Speed effects",
		"default": 1.0,
		"min": 0.0,
		"max": 1.0,
		"step": 0.05,
	},
	"hit_stop": { "label": "Short freeze on kills", "default": true },
	"flashing_effects": { "label": "Flashing effects", "default": true },
	"master_volume": {
		"label": "Master volume",
		"default": 0.8,
		"min": 0.0,
		"max": 1.0,
		"step": 0.05,
	},
	"music_volume": {
		"label": "Music volume",
		"default": 0.8,
		"min": 0.0,
		"max": 1.0,
		"step": 0.05,
	},
	"effects_volume": {
		"label": "Effects volume",
		"default": 0.8,
		"min": 0.0,
		"max": 1.0,
		"step": 0.05,
	},
}

var _values: Dictionary[String, Variant] = { }

# Changed bindings only, as JSON: {"keyboard:jump": {"kind": "key", "code": 32}}.
var _bindings: Dictionary[String, Dictionary] = { }


func _enter_tree() -> void:
	load_file()


func number(key: String) -> float:
	return _values[key]


func flag(key: String) -> bool:
	return _values[key]


## Changes an option. Call [method save] when the player is done.
func set_value(key: String, value: Variant) -> void:
	var clean: Variant = _clean(key, value)
	if _values[key] != clean:
		_values[key] = clean
		Events.setting_changed.emit(key)


func reset() -> void:
	for key: String in OPTIONS:
		set_value(key, OPTIONS[key]["default"])


## Reads the file. Missing or damaged values become defaults.
func load_file(path: String = PATH) -> void:
	var errors: Array[String] = []
	var data: Dictionary = JsonFile.read(path, errors) if FileAccess.file_exists(path) else { }
	for error: String in errors:
		push_warning("Settings: " + error)
	var options: Variant = data.get("options")
	for key: String in OPTIONS:
		var value: Variant = (options as Dictionary).get(key) if options is Dictionary else null
		_values[key] = _clean(key, value)
	_bindings.clear()
	var bindings: Variant = data.get("bindings")
	if bindings is Dictionary:
		for key: Variant in bindings:
			var binding: Variant = (bindings as Dictionary)[key]
			if key is String and binding is Dictionary:
				_bindings[key as String] = binding


func save(path: String = PATH) -> Error:
	return JsonFile.write(path, { "options": _values, "bindings": _bindings })


## Applies the saved bindings on top of the default input map.
func apply_bindings() -> void:
	for key: String in _bindings:
		var action: StringName = StringName(key.get_slice(":", 1))
		var event: InputEvent = Controls.event_from_json(_bindings[key])
		var controller: bool = key.begins_with("controller:")
		if action not in Controls.rebindable():
			continue
		# An empty entry means "not bound". Anything else unusable keeps the default.
		if event == null and not _bindings[key].is_empty():
			continue
		if event != null and Controls.is_from_controller(event) != controller:
			continue
		var old: InputEvent = Controls.binding(action, controller)
		if old != null:
			InputMap.action_erase_event(action, old)
		if event != null:
			event.device = -1
			InputMap.action_add_event(action, event)


func rebind(action: StringName, event: InputEvent) -> void:
	Controls.rebind(action, event)
	_bindings.clear()
	# A rebind can also change the action it took the key from, so store the whole map.
	for name: StringName in Controls.rebindable():
		for controller: bool in [false, true]:
			var bound: InputEvent = Controls.binding(name, controller)
			var device: String = "controller:" if controller else "keyboard:"
			_bindings[device + name] = { } if bound == null else Controls.event_to_json(bound)
	Events.controls_changed.emit()


func reset_bindings() -> void:
	_bindings.clear()
	Controls.install()
	Events.controls_changed.emit()


## Returns a usable value for the option, whatever was in the file.
static func _clean(key: String, value: Variant) -> Variant:
	var option: Dictionary = OPTIONS[key]
	if option["default"] is bool:
		return value if value is bool else option["default"]
	if (value is not float and value is not int) or not is_finite(value as float):
		return option["default"]
	return clampf(value, option["min"], option["max"])
