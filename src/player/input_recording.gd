class_name InputRecording
extends RefCounted
## A replayable run: the player's start state and one [InputFrame] per physics tick.

const FORMAT: int = 1
const DIR: String = "user://recordings"

var tick_rate: int = Engine.physics_ticks_per_second

## From [method PlayerBody.get_state].
var start_state: Dictionary = { }

## Where the recorded run ended, to measure how far a replay drifts.
var end_state: Dictionary = { }

var frames: Array[InputFrame] = []


func save(path: String) -> Error:
	var data: Array[Array] = []
	for frame: InputFrame in frames:
		data.append(frame.to_array())
	return JsonFile.write(
		path,
		{
			"format": FORMAT,
			"tick_rate": tick_rate,
			"start_state": start_state,
			"end_state": end_state,
			"frames": data,
		},
		"",
	)


## Returns null and appends to [param errors] if the file is not a usable recording.
static func load_file(path: String, errors: Array[String]) -> InputRecording:
	var data: Dictionary = JsonFile.read(path, errors)
	if data.is_empty():
		return null
	if data.get("format") != float(FORMAT):
		errors.append("%s: unsupported recording format" % path)
		return null
	if data["tick_rate"] != float(Engine.physics_ticks_per_second):
		errors.append("%s: recorded at %d ticks per second" % [path, data["tick_rate"]])
		return null
	var recording: InputRecording = InputRecording.new()
	recording.start_state = data["start_state"]
	recording.end_state = data["end_state"]
	for frame: Array in data["frames"]:
		recording.frames.append(InputFrame.from_array(frame))
	return recording
