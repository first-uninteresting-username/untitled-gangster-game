class_name TimedCourse
extends Node3D
## A run through the playground against the clock: every ring in order, starting at the first.

const GROUP: StringName = &"timed_course"
const RECORDS: String = "user://records.json"
const RECORD_KEY: String = "playground_course"

## Along the street between the towers, back over the hill, down the slide and up the wall-jump
## shaft.
const GATES: Array[Vector3] = [
	Vector3(0.0, 4.0, -18.0),
	Vector3(0.0, 18.0, -70.0),
	Vector3(0.0, 28.0, -110.0),
	Vector3(40.0, 30.0, -110.0),
	Vector3(40.0, 24.0, -50.0),
	Vector3(70.0, 28.0, 12.0),
	Vector3(70.0, 4.0, 95.0),
	Vector3(0.0, 11.0, 80.0),
	Vector3(-40.0, 10.0, 2.0),
	Vector3(-16.0, 4.0, 6.0),
]
const RADIUS: float = 5.0

## Moving further than this in one tick is a teleport.
const JUMP_DISTANCE: float = 20.0

const NEXT_COLOR: Color = Color(1.0, 0.78, 0.25)
const LATER_COLOR: Color = Color(1.0, 1.0, 1.0, 0.18)

var next_gate: int = 0

## In seconds. Zero means none yet.
var last_time: float = 0.0
var best_time: float = 0.0

var _time: float = 0.0
var _last_position: Vector3 = Vector3.INF
var _rings: Array[MeshInstance3D] = []
var _next_material: StandardMaterial3D = _material(NEXT_COLOR)
var _later_material: StandardMaterial3D = _material(LATER_COLOR)


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	best_time = _load_best()
	for i: int in GATES.size():
		_rings.append(_ring(i))
	_paint()
	Debug.register_command("course", "course [reset]: show or clear the best time", _cmd_course)


func _physics_process(_delta: float) -> void:
	var player: PlayerBody = get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody
	if player == null:
		return
	if Cheats.noclip:
		cancel()
		return
	# Real time, so slow motion is a choice with a price.
	advance(player.chest(), 1.0 / Engine.physics_ticks_per_second)


## Advances the clock with the player at [param at].
func advance(at: Vector3, real_delta: float) -> void:
	var has_jumped: bool = _last_position.is_finite() and is_running()
	has_jumped = has_jumped and at.distance_to(_last_position) > JUMP_DISTANCE
	_last_position = at
	if is_running():
		_time += real_delta
	if at.distance_to(GATES[next_gate]) > RADIUS:
		if has_jumped:
			cancel()
		return
	if next_gate == 0:
		_time = 0.0
	next_gate += 1
	if next_gate == GATES.size():
		_finish()
	_paint()


func is_running() -> bool:
	return next_gate > 0


func cancel() -> void:
	if is_running():
		next_gate = 0
		_paint()


## One line for the HUD. Empty before the first run.
func status() -> String:
	var best: String = "" if best_time <= 0.0 else "   best %.2f" % best_time
	if is_running():
		return "%.2f   ring %d/%d%s" % [_time, next_gate, GATES.size(), best]
	if last_time <= 0.0:
		return best.strip_edges()
	return "last %.2f%s" % [last_time, best]


func clear_best() -> void:
	best_time = 0.0
	_save_best()


func _finish() -> void:
	next_gate = 0
	last_time = _time
	if best_time <= 0.0 or _time < best_time:
		best_time = _time
		_save_best()


func _load_best() -> float:
	if not FileAccess.file_exists(RECORDS):
		return 0.0
	var errors: Array[String] = []
	var value: Variant = JsonFile.read(RECORDS, errors).get(RECORD_KEY)
	return value if value is float and is_finite(value as float) else 0.0


func _save_best() -> void:
	if JsonFile.write(RECORDS, { RECORD_KEY: best_time }) != OK:
		push_warning("The best time could not be saved")


func _paint() -> void:
	for i: int in _rings.size():
		_rings[i].material_override = _next_material if i == next_gate else _later_material


func _ring(index: int) -> MeshInstance3D:
	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = RADIUS - 0.35
	torus.outer_radius = RADIUS
	ring.mesh = torus
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Face along the route. The torus lies flat, so its Y axis is the way through.
	var before: Vector3 = GATES[maxi(index - 1, 0)]
	var after: Vector3 = GATES[mini(index + 1, GATES.size() - 1)]
	var through: Vector3 = Vector3(after.x - before.x, 0.0, after.z - before.z).normalized()
	ring.basis = Basis(through.cross(Vector3.UP), through, Vector3.UP).orthonormalized()
	ring.position = GATES[index]
	add_child(ring)
	return ring


func _cmd_course(args: PackedStringArray) -> String:
	if args.size() == 1 and args[0] == "reset":
		clear_best()
		return "best time cleared"
	return "no best time yet" if best_time <= 0.0 else "best time %.2f s" % best_time


static func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	if color.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material
