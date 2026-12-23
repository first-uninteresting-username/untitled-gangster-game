class_name TuningPanel
extends PanelContainer
## Edits every tuning value while the game runs.

signal message(text: String)

const WIDTH: float = 400.0

var _boxes: Dictionary[String, SpinBox] = { }


func _ready() -> void:
	var column: VBoxContainer = VBoxContainer.new()
	add_child(column)
	var buttons: HBoxContainer = HBoxContainer.new()
	column.add_child(buttons)
	_add_button(buttons, "Export JSON", _export)
	_add_button(buttons, "Reset all", _reset)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	var entry: String = ""
	for path: String in Tuning.paths():
		if path.get_slice(".", 0) != entry:
			entry = path.get_slice(".", 0)
			_add_heading(grid, entry)
		_add_row(grid, path)
	Events.tuning_changed.connect(_on_tuning_changed)


func _add_button(parent: Control, text: String, callback: Callable) -> void:
	var button: Button = Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)


func _add_heading(grid: GridContainer, entry: String) -> void:
	var label: Label = Label.new()
	label.text = entry.to_upper()
	grid.add_child(label)
	# The second column.
	grid.add_child(Control.new())


func _add_row(grid: GridContainer, path: String) -> void:
	var label: Label = Label.new()
	label.text = path.get_slice(".", 1)
	label.tooltip_text = "%s\ndefault %s" % [path, Tuning.get_default(path)]
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(label)
	var box: SpinBox = SpinBox.new()
	box.step = 0.001
	box.custom_arrow_step = 0.01 if absf(Tuning.get_default(path)) < 5.0 else 0.5
	box.allow_greater = true
	box.allow_lesser = true
	box.value = Tuning.get_value(path)
	box.value_changed.connect(
		func(value: float) -> void:
			Tuning.set_value(path, value),
	)
	grid.add_child(box)
	_boxes[path] = box


func _on_tuning_changed(path: String, value: float) -> void:
	_boxes[path].set_value_no_signal(value)


func _export() -> void:
	var written: Array[String] = Tuning.export_json()
	message.emit("export failed" if written.is_empty() else "wrote " + "\n".join(written))


func _reset() -> void:
	for path: String in Tuning.paths():
		Tuning.set_value(path, Tuning.get_default(path))
