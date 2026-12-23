class_name CombatAudio
extends Node3D
## Plays combat sounds at their place in the world. They are generated here, as placeholders.

const VOICES: int = 24

var _sounds: Dictionary[StringName, AudioStreamWAV] = { }
var _volumes: Dictionary[StringName, float] = { }
var _voices: Array[AudioStreamPlayer3D] = []
var _next: int = 0


func _ready() -> void:
	var synth: Synth = Synth.new(2)
	_add(&"pistol", synth.bang(0.42, 0.5, 105.0), 1.0)
	_add(&"pistol_alt", synth.bang(0.75, 0.6, 62.0), 4.0)
	_add(&"smg", synth.bang(0.16, 0.55, 130.0), -3.0)
	_add(&"smg_alt", synth.bang(0.16, 0.7, 115.0), -2.0)
	_add(&"shotgun", synth.bang(0.6, 0.3, 72.0), 4.0)
	_add(&"shotgun_alt", synth.bang(0.9, 0.2, 48.0), 6.0)
	_add(&"cop_shot", synth.bang(0.2, 0.45, 210.0), -4.0)
	_add(&"cop_aim", synth.tone(0.3, 700.0, 1250.0, 0.0), -8.0)
	_add(&"explosion", synth.bang(1.3, 0.12, 40.0), 8.0)
	_add(&"pump", synth.hiss(0.09, 0.7, 0.15), -5.0)
	_add(&"reload", synth.tone(0.06, 500.0, 300.0, 0.8), -12.0)
	_add(&"reload_perfect", synth.tone(0.16, 900.0, 1700.0, 0.1), -6.0)
	_add(&"reload_missed", synth.tone(0.1, 240.0, 160.0, 0.4), -10.0)
	_add(&"empty", synth.tone(0.04, 1200.0, 900.0, 0.5), -14.0)
	_add(&"switch", synth.tone(0.05, 420.0, 620.0, 0.6), -14.0)
	_add(&"swing", synth.hiss(0.18, 0.4, 0.2), -4.0)
	_add(&"punch", synth.bang(0.16, 0.2, 120.0), 0.0)
	_add(&"deflect", synth.tone(0.3, 1900.0, 1300.0, 0.2), -4.0)
	_add(&"hit", synth.tone(0.05, 900.0, 700.0, 0.6), -12.0)
	_add(&"headshot", synth.tone(0.12, 1500.0, 1100.0, 0.3), -7.0)
	_add(&"splat", synth.bang(0.3, 0.12, 80.0), 2.0)
	_add(&"hurt", synth.tone(0.18, 190.0, 90.0, 0.7), -4.0)
	_add(&"heal", synth.tone(0.4, 330.0, 880.0, 0.05), -6.0)
	_add(&"death", synth.tone(1.1, 220.0, 40.0, 0.4), 0.0)
	_add(&"souls", synth.tone(0.7, 520.0, 1040.0, 0.02), -4.0)
	_add(&"checkpoint", synth.tone(0.5, 440.0, 660.0, 0.02), -6.0)
	for i: int in VOICES:
		var voice: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		voice.bus = &"Effects"
		voice.unit_size = 14.0
		voice.max_distance = 180.0
		add_child(voice)
		_voices.append(voice)
	Events.sound_made.connect(play)


func play(sound: StringName, at: Vector3) -> void:
	if not _sounds.has(sound):
		push_error("Audio: unknown sound \"%s\"" % sound)
		return
	var voice: AudioStreamPlayer3D = _voices[_next]
	_next = (_next + 1) % VOICES
	voice.stream = _sounds[sound]
	voice.volume_db = _volumes[sound]
	voice.global_position = at
	# The same sample twice in a row sounds like a machine.
	voice.pitch_scale = randf_range(0.94, 1.06)
	voice.play()


func _add(sound: StringName, stream: AudioStreamWAV, volume_db: float) -> void:
	_sounds[sound] = stream
	_volumes[sound] = volume_db
