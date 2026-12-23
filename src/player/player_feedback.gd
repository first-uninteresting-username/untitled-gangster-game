class_name PlayerFeedback
extends Node
## Sound and controller vibration for the player's moves. All sounds are generated here.

const WIND_FULL_SPEED: float = 45.0
const SILENT_DB: float = -60.0

var _voices: Dictionary[StringName, AudioStreamPlayer] = { }

@onready var _body: PlayerBody = get_parent()


func _ready() -> void:
	var synth: Synth = Synth.new()
	_add(&"jump", synth.tone(0.12, 220.0, 420.0, 0.25), -10.0)
	_add(&"wall_jump", synth.tone(0.14, 300.0, 620.0, 0.35), -8.0)
	_add(&"dash", synth.hiss(0.28, 0.35, 0.04), -4.0)
	_add(&"land", synth.tone(0.12, 120.0, 55.0, 0.3), -8.0)
	_add(&"slam", synth.tone(0.5, 95.0, 28.0, 0.5), 0.0)
	_add(&"bounce", synth.tone(0.3, 90.0, 520.0, 0.3), -4.0)
	_add(&"hook", synth.tone(0.09, 900.0, 1500.0, 0.3), -10.0)
	_add(&"unhook", synth.tone(0.07, 800.0, 420.0, 0.2), -14.0)
	_add(&"slide", Synth.loop(synth.hiss(1.0, 0.12, 0.0)), SILENT_DB)
	_add(&"wind", Synth.loop(synth.hiss(2.0, 0.03, 0.0)), SILENT_DB)
	_voices[&"slide"].play()
	_voices[&"wind"].play()
	_body.jumped.connect(_play.bind(&"jump"))
	_body.wall_jumped.connect(_on_wall_jumped)
	_body.dashed.connect(_on_dashed)
	_body.landed.connect(_on_landed)
	_body.slammed.connect(_on_slammed)
	_body.bounced.connect(
		func(_height: float) -> void:
			_play(&"bounce"),
	)
	_body.slide_started.connect(_rumble.bind(0.25, 0.0, 0.08))
	_body.hook_attached.connect(_on_hook_attached)
	_body.hook_released.connect(_play.bind(&"unhook"))


func _process(delta: float) -> void:
	var speed: float = _body.velocity.length()
	var is_sliding: bool = _body.state == PlayerBody.State.SLIDE
	_fade(&"slide", clampf(speed / 25.0, 0.2, 1.0) * 0.7 if is_sliding else 0.0, 25.0, delta)
	var wind: float = clampf(inverse_lerp(12.0, WIND_FULL_SPEED, speed), 0.0, 1.0)
	_fade(&"wind", wind * wind, 6.0, delta)


func _on_wall_jumped() -> void:
	_play(&"wall_jump")
	_rumble(0.4, 0.1, 0.1)


func _on_dashed() -> void:
	_play(&"dash")
	_rumble(0.6, 0.2, 0.12)


func _on_landed(impact: float) -> void:
	if impact < 4.0:
		return
	_voices[&"land"].volume_db = lerpf(-18.0, -4.0, clampf(impact / 40.0, 0.0, 1.0))
	_play(&"land")
	_rumble(0.0, clampf(impact / 60.0, 0.0, 0.6), 0.08)


func _on_slammed(_at: Vector3, _fall: float) -> void:
	_play(&"slam")
	_rumble(0.6, 1.0, 0.3)


func _on_hook_attached(_kind: GrappleHook.Kind) -> void:
	_play(&"hook")
	_rumble(0.5, 0.2, 0.08)


func _play(sound: StringName) -> void:
	_voices[sound].play()


func _fade(sound: StringName, volume: float, rate: float, delta: float) -> void:
	var voice: AudioStreamPlayer = _voices[sound]
	var current: float = db_to_linear(voice.volume_db)
	current = lerpf(current, volume, 1.0 - exp(-rate * delta / Engine.time_scale))
	voice.volume_db = maxf(linear_to_db(maxf(current, 0.0001)), SILENT_DB)


func _rumble(weak: float, strong: float, seconds: float) -> void:
	var strength: float = Settings.number("vibration")
	if not PlayerInput.is_gamepad or strength <= 0.0:
		return
	for pad: int in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, weak * strength, strong * strength, seconds)


func _add(sound: StringName, stream: AudioStreamWAV, volume_db: float) -> void:
	var voice: AudioStreamPlayer = AudioStreamPlayer.new()
	voice.stream = stream
	voice.bus = &"Effects"
	voice.volume_db = volume_db
	add_child(voice)
	_voices[sound] = voice
