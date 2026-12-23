class_name PauseMenu
extends CanvasLayer
## Pause, options and key bindings. Works with mouse, keyboard and controller.

signal restart_requested

const SIZE: Vector2 = Vector2(760.0, 560.0)

var _root: ColorRect
var _tabs: TabContainer
var _resume: Button
var _status: Label
var _options: VBoxContainer
var _bindings: GridContainer

# The binding being changed. Empty when none is.
var _waiting_for: StringName = &""
var _waiting_on_controller: bool = false


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	if is_open():
		get_tree().paused = false
		PlayerInput.enabled = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not is_open():
		if DisplayServer.get_name() != "headless" and not Debug.is_open():
			open()


# Before the interface, so a captured key does not also press a button.
func _input(event: InputEvent) -> void:
	if _waiting_for != &"":
		_capture(event)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause") or (is_open() and event.is_action_pressed(&"ui_cancel")):
		if is_open():
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _root != null and _root.visible


func open() -> void:
	_root.show()
	_tabs.current_tab = 0
	get_tree().paused = true
	PlayerInput.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_resume.grab_focus()


func close() -> void:
	_waiting_for = &""
	_status.text = ""
	_root.hide()
	get_tree().paused = false
	PlayerInput.enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Settings.save() != OK:
		push_warning("Settings could not be saved")


func _build() -> void:
	_root = ColorRect.new()
	_root.color = Color(0.04, 0.05, 0.08, 0.72)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var column: VBoxContainer = VBoxContainer.new()
	center.add_child(column)
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size = SIZE
	# Shoulder buttons and Ctrl+Tab would need custom code; the tab bar takes focus instead.
	_tabs.tab_focus_mode = Control.FOCUS_ALL
	column.add_child(_tabs)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_status)
	_build_main()
	_options = _add_page("Options")
	_fill_options()
	var page: VBoxContainer = _add_page("Controls")
	_bindings = GridContainer.new()
	_bindings.columns = 3
	_bindings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(_bindings)
	_fill_bindings()


func _build_main() -> void:
	var page: VBoxContainer = _add_page("Paused")
	_resume = _add_button(page, "Resume", close)
	_add_button(
		page,
		"Restart playground",
		func() -> void:
			close()
			restart_requested.emit(),
	)
	_add_button(
		page,
		"Quit",
		func() -> void:
			Settings.save()
			get_tree().quit(),
	)


func _add_page(title: String) -> VBoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = title
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(scroll)
	var margin: MarginContainer = MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		margin.add_theme_constant_override(side, 20)
	scroll.add_child(margin)
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override(&"separation", 10)
	margin.add_child(page)
	return page


func _add_button(parent: Control, text: String, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size.y = 36.0
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _fill_options() -> void:
	for child: Node in _options.get_children():
		child.queue_free()
	for key: String in GameSettings.OPTIONS:
		var option: Dictionary = GameSettings.OPTIONS[key]
		if option["default"] is bool:
			var box: CheckButton = CheckButton.new()
			box.text = option["label"]
			box.button_pressed = Settings.flag(key)
			box.toggled.connect(
				func(on: bool) -> void:
					Settings.set_value(key, on),
			)
			_options.add_child(box)
		else:
			_add_slider(key, option)
	_add_button(
		_options,
		"Reset options",
		func() -> void:
			Settings.reset()
			_fill_options()
			_tabs.get_tab_bar().grab_focus(),
	)


func _add_slider(key: String, option: Dictionary) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	_options.add_child(row)
	var label: Label = Label.new()
	label.text = option["label"]
	label.custom_minimum_size.x = 220.0
	row.add_child(label)
	var slider: HSlider = HSlider.new()
	slider.min_value = option["min"]
	slider.max_value = option["max"]
	slider.step = option["step"]
	slider.value = Settings.number(key)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number: Label = Label.new()
	number.custom_minimum_size.x = 60.0
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.text = str(slider.value)
	row.add_child(number)
	slider.value_changed.connect(
		func(value: float) -> void:
			Settings.set_value(key, value)
			number.text = str(value),
	)


func _fill_bindings() -> void:
	for child: Node in _bindings.get_children():
		_bindings.remove_child(child)
		child.queue_free()
	for title: String in ["Action", "Keyboard and mouse", "Controller"]:
		var header: Label = Label.new()
		header.text = title
		header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bindings.add_child(header)
	for action: StringName in Controls.rebindable():
		var label: Label = Label.new()
		label.text = action.capitalize()
		_bindings.add_child(label)
		_add_binding(action, false)
		_add_binding(action, true)
	_add_button(
		_bindings,
		"Reset controls",
		func() -> void:
			Settings.reset_bindings()
			_fill_bindings()
			_tabs.get_tab_bar().grab_focus(),
	)


func _add_binding(action: StringName, controller: bool) -> void:
	var event: InputEvent = Controls.binding(action, controller)
	var button: Button = _add_button(
		_bindings,
		Controls.describe(event),
		_start_capture.bind(action, controller),
	)
	button.name = _button_name(action, controller)


func _start_capture(action: StringName, controller: bool) -> void:
	_waiting_for = action
	_waiting_on_controller = controller
	var device: String = "a controller button" if controller else "a key or mouse button"
	_status.text = "Press %s for %s. Esc cancels." % [device, action.capitalize()]


func _capture(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	var is_cancel: bool = key != null and key.pressed and Controls.key_of(key) == KEY_ESCAPE
	if is_cancel and (_waiting_for != &"pause" or _waiting_on_controller):
		_stop_capture()
		return
	if event is InputEventMouseMotion or not event.is_pressed() or event.is_echo():
		if event is InputEventJoypadMotion or event is InputEventKey:
			get_viewport().set_input_as_handled()
		return
	if Controls.is_from_controller(event) != _waiting_on_controller:
		return
	# A fresh event: the received one carries modifiers and a device.
	var clean: InputEvent = Controls.event_from_json(Controls.event_to_json(event))
	Settings.rebind(_waiting_for, clean)
	_stop_capture()


func _stop_capture() -> void:
	var focus: String = _button_name(_waiting_for, _waiting_on_controller)
	_waiting_for = &""
	_status.text = ""
	_fill_bindings()
	(_bindings.get_node(focus) as Button).grab_focus()
	get_viewport().set_input_as_handled()


static func _button_name(action: StringName, controller: bool) -> String:
	return "%s_%s" % [action, "controller" if controller else "keyboard"]
