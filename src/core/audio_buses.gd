extends Node
## Autoload `Audio`: the mixer buses, their volumes, and the slow-motion sound.

const MUSIC: StringName = &"Music"
const EFFECTS: StringName = &"Effects"
const OPEN_CUTOFF_HZ: float = 20500.0
const SLOW_CUTOFF_HZ: float = 1400.0

## Pitch follows the time scale only part of the way: at full depth, slow motion is a rumble.
const MIN_PITCH: float = 0.5

var _filter: AudioEffectLowPassFilter = AudioEffectLowPassFilter.new()


func _ready() -> void:
	for bus: StringName in [MUSIC, EFFECTS]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		AudioServer.set_bus_send(AudioServer.bus_count - 1, &"Master")
	_filter.cutoff_hz = OPEN_CUTOFF_HZ
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Master"), _filter)
	Events.setting_changed.connect(_on_setting_changed)
	Events.time_scale_changed.connect(_on_time_scale_changed)
	_apply_volumes()


func _apply_volumes() -> void:
	_set_volume(&"Master", "master_volume")
	_set_volume(MUSIC, "music_volume")
	_set_volume(EFFECTS, "effects_volume")


func _set_volume(bus: StringName, key: String) -> void:
	# Squared, because loudness is not heard linearly.
	var volume: float = Settings.number(key)
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(bus), volume * volume)


func _on_setting_changed(key: String) -> void:
	if key.ends_with("_volume"):
		_apply_volumes()


func _on_time_scale_changed(scale: float) -> void:
	AudioServer.playback_speed_scale = clampf(sqrt(scale), MIN_PITCH, 2.0)
	var openness: float = clampf(inverse_lerp(0.2, 1.0, scale), 0.0, 1.0)
	_filter.cutoff_hz = SLOW_CUTOFF_HZ * pow(OPEN_CUTOFF_HZ / SLOW_CUTOFF_HZ, openness)
