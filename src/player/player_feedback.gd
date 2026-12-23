class_name PlayerFeedback
extends Node
## Sound and controller vibration for the player's moves. All sounds are generated here.

const RATE: int = 22050
const WIND_FULL_SPEED: float = 45.0
const SILENT_DB: float = -60.0

var _voices: Dictionary[StringName, AudioStreamPlayer] = { }
var _noise: RandomNumberGenerator = RandomNumberGenerator.new()

@onready var _body: PlayerBody = get_parent()


func _ready() -> void:
	# The same noise in every run.
	_noise.seed = 1
	_add(&"jump", _tone(0.12, 220.0, 420.0, 0.25), -10.0)
	_add(&"wall_jump", _tone(0.14, 300.0, 620.0, 0.35), -8.0)
	_add(&"dash", _hiss(0.28, 0.35, 0.04), -4.0)
	_add(&"land", _tone(0.12, 120.0, 55.0, 0.3), -8.0)
	_add(&"slam", _tone(0.5, 95.0, 28.0, 0.5), 0.0)
	_add(&"bounce", _tone(0.3, 90.0, 520.0, 0.3), -4.0)
	_add(&"hook", _tone(0.09, 900.0, 1500.0, 0.3), -10.0)
	_add(&"unhook", _tone(0.07, 800.0, 420.0, 0.2), -14.0)
	_add(&"slide", _loop(_hiss(1.0, 0.12, 0.0)), SILENT_DB)
	_add(&"wind", _loop(_hiss(2.0, 0.03, 0.0)), SILENT_DB)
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


## A sine that glides from one pitch to another, with a little noise at the start.
func _tone(seconds: float, from_hz: float, to_hz: float, noise: float) -> AudioStreamWAV:
	var samples: PackedFloat32Array = []
	var phase: float = 0.0
	var count: int = int(seconds * RATE)
	for i: int in count:
		var t: float = float(i) / count
		phase += TAU * lerpf(from_hz, to_hz, t) / RATE
		var grain: float = _noise.randf_range(-1.0, 1.0) * noise * exp(-t * 14.0)
		samples.append((sin(phase) * 0.7 + grain) * (1.0 - t) * minf(i / 40.0, 1.0))
	return _wav(samples)


## Noise through a low-pass filter. [param attack] is the rise time as a share of the length, and
## 0 gives a steady sound.
func _hiss(seconds: float, brightness: float, attack: float) -> AudioStreamWAV:
	var samples: PackedFloat32Array = []
	var value: float = 0.0
	var count: int = int(seconds * RATE)
	for i: int in count:
		var t: float = float(i) / count
		value += (_noise.randf_range(-1.0, 1.0) - value) * brightness
		var envelope: float = 1.0
		if attack > 0.0:
			envelope = minf(t / attack, 1.0) * (1.0 - t) * (1.0 - t)
		samples.append(value * envelope / sqrt(brightness))
	return _wav(samples)


func _loop(stream: AudioStreamWAV) -> AudioStreamWAV:
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = stream.data.size() / 2
	return stream


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes: PackedByteArray = []
	bytes.resize(samples.size() * 2)
	for i: int in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	return stream
