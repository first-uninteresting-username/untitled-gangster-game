class_name MoveSign
extends Label3D
## A floating hint. `{jump}` in its text becomes the current binding on the device used last.

var template: String = ""


static func create(text: String, at: Vector3) -> MoveSign:
	var sign_label: MoveSign = MoveSign.new()
	sign_label.template = text
	sign_label.position = at
	sign_label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sign_label.font_size = 96
	sign_label.outline_size = 24
	sign_label.pixel_size = 0.008
	return sign_label


func _ready() -> void:
	_refresh()
	Events.input_device_changed.connect(
		func(_is_gamepad: bool) -> void:
			_refresh(),
	)
	Events.controls_changed.connect(_refresh)


func _refresh() -> void:
	var words: Dictionary[String, String] = { }
	for button: Controls.GameButton in Controls.GameButton.values():
		words[Controls.action(button)] = Controls.prompt(button, PlayerInput.is_gamepad)
	text = template.format(words)
