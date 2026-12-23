class_name InputSampler
extends Node
## Autoload `PlayerInput`: turns device input into one [InputFrame] per physics tick, and records
## and replays those frames.

## Emitted on the tick after the last replayed frame was simulated.
signal replay_finished(recording: InputRecording)

const TAP_MAX_MS: int = 250
const MOUSE_RADIANS_PER_PIXEL: float = 0.0022
const STICK_RADIANS_PER_S: float = 4.0

## How far a stick must move to count as switching to the controller. Above typical drift.
const DEVICE_SWITCH_THRESHOLD: float = 0.5

## Controller aim assist: how much a target near the crosshair slows the stick.
const AIM_FRICTION: float = 0.55

## The input for the current physics tick.
var current: InputFrame = InputFrame.new()

## Turn off while a menu or the debug console takes the input.
var enabled: bool = true:
	set(value):
		enabled = value
		_clear_pending()

var is_gamepad: bool = false

## Set by the player when something to aim at is near the crosshair.
var is_near_target: bool = false

## Below 1 while the player takes aim, so the zoomed view does not turn too fast.
var look_scale: float = 1.0

var _mouse_pixels: Vector2 = Vector2.ZERO

# Buttons pressed since the last tick. Keeps presses that end before the next tick samples them.
var _latched: int = 0

# The crouch state while the "toggle crouch" option is on.
var _crouch_toggled: bool = false

# When each tap-or-hold button went down, in real milliseconds.
var _tap_started: Dictionary[StringName, int] = { }

var _recording: InputRecording = null
var _replay: InputRecording = null
var _replay_index: int = 0


func _enter_tree() -> void:
	Controls.install()
	Settings.apply_bindings()
	# Sample before anything simulates.
	process_physics_priority = -1000


func _physics_process(_delta: float) -> void:
	if _replay != null:
		_advance_replay()
	else:
		current = _sample(current.held)
	if _recording != null:
		_recording.frames.append(current)


func _input(event: InputEvent) -> void:
	_track_device(event)


# Unhandled, so clicks and keys that the UI consumes do not also reach the game.
func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_mouse_pixels += (event as InputEventMouseMotion).screen_relative
		return
	for button: Controls.GameButton in Controls.GameButton.values():
		if event.is_action_pressed(Controls.action(button)):
			_latched |= 1 << button
			if button == Controls.GameButton.CROUCH:
				_crouch_toggled = not _crouch_toggled
	for pair: Dictionary in Controls.TAP_HOLDS:
		var action: StringName = pair["action"]
		if event.is_action_pressed(action):
			_tap_started[action] = Time.get_ticks_msec()
		elif event.is_action_released(action) and _tap_started.has(action):
			if Time.get_ticks_msec() - _tap_started[action] < TAP_MAX_MS:
				_latched |= 1 << (pair["tap"] as int)
			_tap_started.erase(action)


func start_recording(start_state: Dictionary) -> void:
	stop_replay()
	_recording = InputRecording.new()
	_recording.start_state = start_state


## Returns the finished recording, or null if none was running.
func stop_recording(end_state: Dictionary) -> InputRecording:
	var recording: InputRecording = _recording
	_recording = null
	if recording != null:
		recording.end_state = end_state
	return recording


## Feeds the recorded frames to the simulation, starting with the next physics tick.
func start_replay(recording: InputRecording) -> void:
	_recording = null
	_replay = recording
	_replay_index = 0


func stop_replay() -> void:
	_replay = null
	current = InputFrame.new()
	_clear_pending()


func is_recording() -> bool:
	return _recording != null


func is_replaying() -> bool:
	return _replay != null


## The view change since the last tick, which the next frame's `look` will contain. The camera adds
## it, so aiming reacts at the display's rate instead of the tick rate.
func pending_look() -> Vector2:
	if not enabled or _replay != null:
		return Vector2.ZERO
	var ticks: float = Engine.get_physics_interpolation_fraction()
	return _look(_mouse_pixels, _stick_look() * ticks)


func _look(mouse_pixels: Vector2, stick: Vector2) -> Vector2:
	var look: Vector2 = -(
		mouse_pixels * MOUSE_RADIANS_PER_PIXEL * Settings.number("mouse_sensitivity")
	)
	look = (look - stick) * look_scale
	if Settings.flag("invert_look"):
		look.y = -look.y
	return look


## The stick's turn during one tick.
func _stick_look() -> Vector2:
	var stick: Vector2 = Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	# Squared response for fine aim. Tick rate is constant in real time, whatever the time scale.
	stick *= stick.length() * STICK_RADIANS_PER_S / Engine.physics_ticks_per_second
	stick *= Settings.number("stick_sensitivity")
	var assist: float = minf(Settings.number("aim_assist"), 1.0) if is_near_target else 0.0
	return stick * lerpf(1.0, AIM_FRICTION, assist)


func _advance_replay() -> void:
	if _replay_index < _replay.frames.size():
		current = _replay.frames[_replay_index]
		_replay_index += 1
	else:
		var finished: InputRecording = _replay
		stop_replay()
		replay_finished.emit(finished)


func _sample(previous_held: int) -> InputFrame:
	var frame: InputFrame = InputFrame.new()
	if not enabled:
		return frame
	frame.move = Input.get_vector(&"move_left", &"move_right", &"move_back", &"move_forward")
	frame.look = _look(_mouse_pixels, _stick_look())
	frame.held = _latched
	for button: Controls.GameButton in Controls.GameButton.values():
		if Input.is_action_pressed(Controls.action(button)):
			frame.held |= 1 << button
	for pair: Dictionary in Controls.TAP_HOLDS:
		var started: int = _tap_started.get(pair["action"], -1)
		if started >= 0 and Time.get_ticks_msec() - started >= TAP_MAX_MS:
			frame.held |= 1 << (pair["hold"] as int)
	if Settings.flag("toggle_crouch"):
		var crouch: int = 1 << Controls.GameButton.CROUCH
		frame.held = frame.held | crouch if _crouch_toggled else frame.held & ~crouch
	frame.pressed = frame.held & ~previous_held
	if Settings.flag("hold_slow_motion"):
		# The simulation toggles on a press, so letting go counts as one too.
		var slow: int = 1 << Controls.GameButton.SLOW_MOTION
		var is_slow: bool = Clock.get_scale(SlowMotion.SOURCE) < 1.0
		frame.pressed &= ~slow
		if frame.held & slow != previous_held & slow and is_slow != (frame.held & slow != 0):
			frame.pressed |= slow
	_latched = 0
	_mouse_pixels = Vector2.ZERO
	return frame


func _clear_pending() -> void:
	_latched = 0
	_mouse_pixels = Vector2.ZERO
	_tap_started.clear()
	_crouch_toggled = false


func _track_device(event: InputEvent) -> void:
	var gamepad: bool = is_gamepad
	if event is InputEventJoypadButton:
		gamepad = true
	elif event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event
		gamepad = gamepad or absf(motion.axis_value) > DEVICE_SWITCH_THRESHOLD
	elif event is InputEventKey or event is InputEventMouse:
		gamepad = false
	if gamepad != is_gamepad:
		is_gamepad = gamepad
		Events.input_device_changed.emit(gamepad)
