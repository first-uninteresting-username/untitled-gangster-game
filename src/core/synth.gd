class_name Synth
extends RefCounted
## Generates placeholder sounds. The same seed gives the same noise in every run.

const RATE: int = 22050

var _noise: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(seed_value: int = 1) -> void:
	_noise.seed = seed_value


## A sine that glides from one pitch to another, with a little noise at the start.
func tone(seconds: float, from_hz: float, to_hz: float, noise: float) -> AudioStreamWAV:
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
func hiss(seconds: float, brightness: float, attack: float) -> AudioStreamWAV:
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


## A gunshot: a burst of noise over a falling thump, driven into distortion so it hits harder.
func bang(seconds: float, brightness: float, thump_hz: float) -> AudioStreamWAV:
	var samples: PackedFloat32Array = []
	var value: float = 0.0
	var phase: float = 0.0
	var count: int = int(seconds * RATE)
	for i: int in count:
		var t: float = float(i) / count
		value += (_noise.randf_range(-1.0, 1.0) - value) * brightness
		phase += TAU * thump_hz * (1.0 - t * 0.7) / RATE
		var crack: float = value / sqrt(brightness) * exp(-t * 9.0)
		samples.append(tanh((crack + sin(phase) * exp(-t * 5.0)) * 2.4) * (1.0 - t))
	return _wav(samples)


static func loop(stream: AudioStreamWAV) -> AudioStreamWAV:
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
