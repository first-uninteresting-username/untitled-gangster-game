extends CanvasLayer
## Autoload `Debug`: the on-screen debug tools (SPEC.md section 14).
##
## Always on in debug builds. A release build needs `-- --debug-tools` on its command line.

const FLAG: String = "--debug-tools"
const KEYS: String = "` console  F1 overlay  F2 tuning  F3 graph  F4 noclip  F5 record  F6 replay"
const LOG_LINES: int = 200

## Null when the tools are off.
var commands: DebugCommands = null

var _overlay: Label
var _graph: SpeedGraph
var _tuning: TuningPanel
var _console: PanelContainer
var _log: RichTextLabel
var _line: LineEdit
var _history: Array[String] = []
var _history_index: int = 0


func _ready() -> void:
	var is_enabled: bool = OS.is_debug_build() or FLAG in OS.get_cmdline_user_args()
	set_process(is_enabled)
	set_process_input(is_enabled)
	if not is_enabled:
		return
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	commands = DebugCommands.new(get_tree())
	commands.register("overlay", "overlay: show or hide the state overlay", _cmd_overlay)
	commands.register("graph", "graph: show or hide the speed graph", _cmd_graph)
	_build_ui()
	PlayerInput.replay_finished.connect(_on_replay_finished)


func _process(_delta: float) -> void:
	if _overlay.visible:
		# Keep out of the pause menu's way.
		_overlay.text = "" if get_tree().paused else _overlay_text()


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.physical_keycode:
		KEY_QUOTELEFT:
			_toggle_panel(_console)
		KEY_F1:
			_cmd_overlay([])
		KEY_F2:
			_toggle_panel(_tuning)
		KEY_F3:
			_cmd_graph([])
		KEY_F4:
			execute("noclip")
		KEY_F5:
			execute("record")
		KEY_F6:
			execute("replay")
		KEY_ESCAPE when is_open():
			_console.hide()
			_tuning.hide()
			_update_focus()
		KEY_UP when _line.has_focus():
			_browse_history(-1)
		KEY_DOWN when _line.has_focus():
			_browse_history(1)
		_:
			return
	get_viewport().set_input_as_handled()


## Adds a console command, if the tools are on.
func register_command(name: String, help: String, callback: Callable) -> void:
	if commands != null:
		commands.register(name, help, callback)


## Runs a console command and prints its result.
func execute(line: String) -> void:
	print_line("> " + line)
	print_line(commands.run(line))


func print_line(text: String) -> void:
	if text.is_empty():
		return
	_log.add_text(text + "\n")
	while _log.get_paragraph_count() > LOG_LINES:
		_log.remove_paragraph(0)


## Whether a debug panel has taken the mouse and keyboard from the game.
func is_open() -> bool:
	return commands != null and (_console.visible or _tuning.visible)


func _build_ui() -> void:
	_overlay = Label.new()
	_overlay.position = Vector2(12.0, 8.0)
	_overlay.add_theme_constant_override(&"outline_size", 6)
	_overlay.add_theme_color_override(&"font_outline_color", Color.BLACK)
	add_child(_overlay)

	_graph = SpeedGraph.new()
	_graph.hide()
	add_child(_graph)
	_graph.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_graph.offset_left = 12.0
	_graph.offset_right = 12.0 + SpeedGraph.SIZE.x
	_graph.offset_top = -12.0 - SpeedGraph.SIZE.y
	_graph.offset_bottom = -12.0

	_tuning = TuningPanel.new()
	_tuning.hide()
	_tuning.message.connect(print_line)
	add_child(_tuning)
	_tuning.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_tuning.offset_left = -TuningPanel.WIDTH

	_console = PanelContainer.new()
	_console.hide()
	add_child(_console)
	_console.anchor_right = 0.6
	_console.anchor_bottom = 0.7
	# Below the state overlay.
	_console.offset_top = 270.0
	var column: VBoxContainer = VBoxContainer.new()
	_console.add_child(column)
	_log = RichTextLabel.new()
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_log)
	_line = LineEdit.new()
	_line.placeholder_text = "help"
	_line.keep_editing_on_text_submit = true
	_line.text_submitted.connect(_on_submitted)
	column.add_child(_line)


func _toggle_panel(panel: Control) -> void:
	panel.visible = not panel.visible
	_update_focus()


func _update_focus() -> void:
	PlayerInput.enabled = not is_open()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_open() else Input.MOUSE_MODE_CAPTURED
	if get_tree().paused:
		# The pause menu keeps the input when a panel closes over it.
		PlayerInput.enabled = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _console.visible:
		_line.grab_focus()
	else:
		get_viewport().gui_release_focus()


func _on_submitted(line: String) -> void:
	_line.clear()
	if line.strip_edges().is_empty():
		return
	_history.append(line)
	_history_index = _history.size()
	execute(line)


func _browse_history(step: int) -> void:
	_history_index = clampi(_history_index + step, 0, _history.size())
	_line.text = _history[_history_index] if _history_index < _history.size() else ""
	_line.caret_column = _line.text.length()


func _on_replay_finished(recording: InputRecording) -> void:
	var player: PlayerBody = commands.player()
	if player == null or recording.end_state.is_empty():
		return
	var end: Vector3 = PlayerBody.vector_from(recording.end_state["position"])
	var drift: float = player.global_position.distance_to(end)
	print_line("replay finished %.4f m from the recorded end" % drift)


func _cmd_overlay(_args: PackedStringArray) -> String:
	_overlay.visible = not _overlay.visible
	return ""


func _cmd_graph(_args: PackedStringArray) -> String:
	_graph.visible = not _graph.visible
	return ""


func _overlay_text() -> String:
	var lines: PackedStringArray = [KEYS]
	var frame_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var tick_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	lines.append(
		"%d fps  process %.2f ms  physics %.2f ms"
		% [Engine.get_frames_per_second(), frame_ms, tick_ms],
	)
	var player: PlayerBody = commands.player()
	if player != null:
		var flat: float = Vector2(player.velocity.x, player.velocity.z).length()
		lines.append("state %s  position %.2v" % [player.state_name(), player.global_position])
		lines.append("speed %.1f m/s  horizontal %.1f m/s" % [player.velocity.length(), flat])
		var target: String = GrappleHook.Kind.find_key(player.hook.target.kind)
		lines.append(
			"dash %.2f  wall jumps %d  slow motion %.2f  hook target %s"
			% [
				player.dash_charge,
				player.wall_jumps_left,
				player.slow_motion.meter,
				target.to_lower(),
			],
		)
		var combat: PlayerCombat = player.combat
		lines.append(
			"health %.0f  %s %d  reload %.2f  bullets %d"
			% [
				combat.health.current,
				combat.weapon.id,
				combat.weapon.rounds,
				combat.reload_progress(),
				_bullet_count(),
			],
		)
	var law: Law = get_tree().get_first_node_in_group(Law.GROUP) as Law
	if law != null:
		lines.append(
			"law alert %s  cops %d/%d  kills %d"
			% [law.is_alert, law.cops().size(), law.wanted_cops(), law.kills],
		)
	var device: String = "controller" if PlayerInput.is_gamepad else "keyboard and mouse"
	lines.append("input %s  buttons %s" % [device, _held_buttons()])
	var heat: String = "off" if Cheats.forced_heat < 0 else str(Cheats.forced_heat)
	lines.append("time x%.2f  god %s  forced heat %s" % [Engine.time_scale, Cheats.god_mode, heat])
	if PlayerInput.is_recording():
		lines.append("RECORDING")
	if PlayerInput.is_replaying():
		lines.append("REPLAY")
	return "\n".join(lines)


func _bullet_count() -> int:
	var shots: Projectiles = Projectiles.of(get_tree())
	return 0 if shots == null else shots.active_count()


func _held_buttons() -> String:
	var names: PackedStringArray = []
	for button: Controls.GameButton in Controls.GameButton.values():
		if PlayerInput.current.is_held(button):
			names.append(Controls.action(button))
	return "-" if names.is_empty() else " ".join(names)
