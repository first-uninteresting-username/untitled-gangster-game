extends Node
## Entry point. Shows the project name and version until the M1 playground exists.

@onready var _label: Label = $Label


func _ready() -> void:
	_label.text = "%s %s" % [
		ProjectSettings.get_setting("application/config/name"),
		ProjectSettings.get_setting("application/config/version"),
	]
