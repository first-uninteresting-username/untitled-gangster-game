class_name DebugCommands
extends RefCounted
## The debug console's commands. Kept apart from its UI so tests can run them.
##
## Systems add their own with [method register], and make content spawnable with
## [method register_spawner].

const HEAT_MAX: int = 6
const AIM_RANGE: float = 500.0
const MAX_SPAWN: int = 200

var _tree: SceneTree
var _commands: Dictionary[String, Callable] = { }
var _help: Dictionary[String, String] = { }
var _spawners: Dictionary[String, Callable] = { }


func _init(tree: SceneTree) -> void:
	_tree = tree
	register("help", "help: list commands", _cmd_help)
	register("noclip", "noclip: fly through geometry", _cmd_noclip)
	register("god", "god: ignore damage", _cmd_god)
	register("tp", "tp [x y z]: teleport there, or to the crosshair", _cmd_tp)
	register("list", "list [tag]: list content", _cmd_list)
	register("spawn", "spawn <id> [count]: spawn at the crosshair", _cmd_spawn)
	register(
		"heat",
		"heat <0-6|off>: 0 keeps the law away, more keeps it alert (levels come in M3)",
		_cmd_heat,
	)
	register("timescale", "timescale <factor>: change game speed", _cmd_timescale)
	register("tune", "tune [name [value]]: show or change tuning; tune export", _cmd_tune)
	register("record", "record [name]: start, or stop and save", _cmd_record)
	register("replay", "replay [name]: play a recording; again to stop", _cmd_replay)
	register("refill", "refill: fill health, magazines, dash charges and slow motion", _cmd_refill)
	register("hurt", "hurt <amount>: damage the player", _cmd_hurt)
	register("souls", "souls <amount>: set the carried souls", _cmd_souls)
	register("save", "save [reset]: show the save, or erase it", _cmd_save)
	register_spawner("prop", Prop.create)
	register_spawner("npc", CopFactory.create)


## [param callback] takes a PackedStringArray of arguments and returns the text to print.
func register(name: String, help: String, callback: Callable) -> void:
	_commands[name] = callback
	_help[name] = help


## [param factory] takes a content entry of [param type] and returns a Node3D.
func register_spawner(type: String, factory: Callable) -> void:
	_spawners[type] = factory


func run(line: String) -> String:
	var words: PackedStringArray = line.strip_edges().split(" ", false)
	if words.is_empty():
		return ""
	if not _commands.has(words[0]):
		return "unknown command \"%s\"; try help" % words[0]
	return _commands[words[0]].call(words.slice(1))


func player() -> PlayerBody:
	return _tree.get_first_node_in_group(PlayerBody.GROUP) as PlayerBody


func _cmd_help(_args: PackedStringArray) -> String:
	return "\n".join(_help.values())


func _cmd_noclip(_args: PackedStringArray) -> String:
	Cheats.noclip = not Cheats.noclip
	return "noclip %s" % _on_off(Cheats.noclip)


func _cmd_god(_args: PackedStringArray) -> String:
	Cheats.god_mode = not Cheats.god_mode
	return "god mode %s" % _on_off(Cheats.god_mode)


func _cmd_tp(args: PackedStringArray) -> String:
	if player() == null:
		return "no player"
	var target: Vector3
	if args.is_empty():
		target = _aim_point()
	elif args.size() == 3 and _all_numbers(args):
		target = Vector3(args[0].to_float(), args[1].to_float(), args[2].to_float())
	else:
		return _usage("tp")
	player().teleport(target)
	return "teleported to %.1v" % target


func _cmd_list(args: PackedStringArray) -> String:
	var lines: PackedStringArray = []
	for type: String in ContentRegistry.TYPES:
		for entry: Dictionary in Content.of_type(type):
			var tags: Array[String] = ContentRegistry.tags_of(entry)
			if args.is_empty() or Tags.any_match(tags, args[0]):
				lines.append("%s (%s) %s" % [entry["id"], type, ", ".join(tags)])
	return "nothing found" if lines.is_empty() else "\n".join(lines)


func _cmd_spawn(args: PackedStringArray) -> String:
	if args.is_empty() or args.size() > 2 or (args.size() == 2 and not args[1].is_valid_int()):
		return _usage("spawn")
	if player() == null:
		return "no player"
	var id: String = args[0] if ":" in args[0] else "base:" + args[0]
	var entry: Dictionary = Content.get_entry(id)
	if entry.is_empty():
		return "unknown ID \"%s\"; try list" % id
	if not _spawners.has(entry["type"]):
		return "cannot spawn content of type \"%s\"" % entry["type"]
	var count: int = clampi(args[1].to_int(), 1, MAX_SPAWN) if args.size() == 2 else 1
	var at: Vector3 = _aim_point()
	for i: int in count:
		var node: Node3D = _spawners[entry["type"]].call(entry)
		# Stack upward, so spawned bodies do not start inside each other.
		node.position = at + Vector3.UP * 2.0 * i
		player().get_parent().add_child(node)
	return "spawned %d x %s" % [count, id]


func _cmd_heat(args: PackedStringArray) -> String:
	if args.size() == 1 and args[0] == "off":
		Cheats.forced_heat = -1
		return "heat is no longer forced"
	if args.size() != 1 or not args[0].is_valid_int():
		return _usage("heat")
	if args[0].to_int() < 0 or args[0].to_int() > HEAT_MAX:
		return _usage("heat")
	Cheats.forced_heat = args[0].to_int()
	return "heat forced to %d" % Cheats.forced_heat


func _cmd_timescale(args: PackedStringArray) -> String:
	if args.size() != 1 or not args[0].is_valid_float() or args[0].to_float() <= 0.0:
		return _usage("timescale")
	Clock.set_scale(&"debug", args[0].to_float())
	return "game speed is now %s" % Engine.time_scale


func _cmd_tune(args: PackedStringArray) -> String:
	if args.size() == 1 and args[0] == "export":
		var written: Array[String] = Tuning.export_json()
		return "export failed" if written.is_empty() else "wrote " + "\n".join(written)
	var matches: Array[String] = []
	var exact: Array[String] = []
	for path: String in Tuning.paths():
		if args.is_empty() or args[0] in path:
			matches.append(path)
		if args.size() > 0 and (path == args[0] or path.ends_with("." + args[0])):
			exact.append(path)
	if not exact.is_empty():
		matches = exact
	if matches.is_empty():
		return "no tuning value matches \"%s\"" % args[0]
	if args.size() < 2:
		var lines: PackedStringArray = []
		for path: String in matches:
			var value: float = Tuning.get_value(path)
			lines.append("%s = %s (default %s)" % [path, value, Tuning.get_default(path)])
		return "\n".join(lines)
	if args.size() > 2 or not args[1].is_valid_float():
		return _usage("tune")
	if matches.size() > 1:
		return "several values match: " + ", ".join(matches)
	Tuning.set_value(matches[0], args[1].to_float())
	return "%s = %s" % [matches[0], Tuning.get_value(matches[0])]


func _cmd_record(args: PackedStringArray) -> String:
	if player() == null:
		return "no player"
	if not PlayerInput.is_recording():
		PlayerInput.start_recording(player().get_state())
		return "recording; run record [name] again to save"
	var path: String = _recording_path(args)
	if path.is_empty():
		return "names may use letters, digits, - and _"
	var recording: InputRecording = PlayerInput.stop_recording(player().get_state())
	var error: Error = recording.save(path)
	if error != OK:
		return "could not save: " + error_string(error)
	return "saved %d ticks to %s" % [recording.frames.size(), ProjectSettings.globalize_path(path)]


func _cmd_refill(_args: PackedStringArray) -> String:
	if player() == null:
		return "no player"
	player().refill()
	player().combat.refill()
	return "refilled"


func _cmd_hurt(args: PackedStringArray) -> String:
	if args.size() != 1 or not args[0].is_valid_float() or args[0].to_float() <= 0.0:
		return _usage("hurt")
	if player() == null:
		return "no player"
	var at: Vector3 = player().chest()
	var hit: Damage = Damage.create(null, args[0].to_float(), at, Vector3.ZERO, ["damage.debug"])
	Damage.deal(player(), hit)
	return "health is now %d" % player().combat.health.current


func _cmd_souls(args: PackedStringArray) -> String:
	if args.size() != 1 or not args[0].is_valid_int() or args[0].to_int() < 0:
		return _usage("souls")
	Save.souls = args[0].to_int()
	return "carrying %d souls" % Save.souls


func _cmd_save(args: PackedStringArray) -> String:
	if args.size() == 1 and args[0] == "reset":
		Save.reset()
		return "save erased; restart the game to begin again"
	if not args.is_empty():
		return _usage("save")
	return "checkpoint %s, %d souls, %d dropped at %.1v, best combo %d" % [
		Save.checkpoint if not Save.checkpoint.is_empty() else "none",
		Save.souls,
		Save.drop_souls,
		Save.drop_position,
		Save.best_combo,
	]


func _cmd_replay(args: PackedStringArray) -> String:
	if player() == null:
		return "no player"
	if PlayerInput.is_replaying():
		PlayerInput.stop_replay()
		return "replay stopped"
	if PlayerInput.is_recording():
		return "stop recording first"
	var path: String = _recording_path(args)
	if path.is_empty():
		return "names may use letters, digits, - and _"
	var errors: Array[String] = []
	var recording: InputRecording = InputRecording.load_file(path, errors)
	if recording == null:
		return "\n".join(errors)
	player().set_state(recording.start_state)
	PlayerInput.start_replay(recording)
	return "replaying %d ticks" % recording.frames.size()


## Returns an empty string if the name could escape the recordings directory.
func _recording_path(args: PackedStringArray) -> String:
	var name: String = args[0] if args.size() > 0 else "last"
	if RegEx.create_from_string("^[A-Za-z0-9_-]+$").search(name) == null:
		return ""
	return InputRecording.DIR.path_join(name + ".json")


## Returns a point 1 m off the surface under the crosshair, or a point in front of the camera.
func _aim_point() -> Vector3:
	var from: Vector3 = player().view_origin()
	var forward: Vector3 = -player().view_basis().z
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		from,
		from + forward * AIM_RANGE,
	)
	ray.exclude = [player().get_rid()]
	var hit: Dictionary = player().get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return from + forward * 10.0
	return (hit["position"] as Vector3) + (hit["normal"] as Vector3)


func _usage(name: String) -> String:
	return "usage: " + _help[name]


static func _all_numbers(args: PackedStringArray) -> bool:
	for arg: String in args:
		if not arg.is_valid_float():
			return false
	return true


static func _on_off(value: bool) -> String:
	return "on" if value else "off"
