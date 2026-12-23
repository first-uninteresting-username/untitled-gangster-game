class_name PersonVisual
extends Node3D
## Animates a jointed character model from code: walking, crouching, aiming, swinging, flinching and
## flailing. It is told what the body does and decides nothing.

const TURN_RATE: float = 14.0
const POSE_RATE: float = 16.0
const STRIDE: float = 2.3
const LEG_LENGTH: float = 0.6
const CROUCH_DROP: float = 0.42
const BARK_S: float = 1.3

## The model's gun arm is this far from its middle and this high.
const GUN_SIDE: float = 0.335
const GUN_HEIGHT: float = 1.14
const GUN_REACH: float = 0.87

## Horizontal speed in m/s, and the direction faced.
var velocity: Vector3 = Vector3.ZERO
var facing: float = 0.0

## 0 to 1.
var aim: float = 0.0
var crouch: float = 0.0
var pitch: float = 0.0

## Baton: 0 is at rest, 1 is raised.
var windup: float = 0.0
## How the whole body leans, in radians: forward is negative x, to the right is negative y.
var lean: Vector2 = Vector2.ZERO

## 0 to 1: legs pulled up in the air, and lying back in a slide.
var air: float = 0.0
var slide: float = 0.0

## Where the upper body and the head look, relative to the legs.
var twist: float = 0.0

## A point in the world that the left hand reaches for, or an infinite one.
var reach: Vector3 = Vector3.INF
var is_launched: bool = false
var is_dodging: bool = false
var is_panicking: bool = false

var _joints: Dictionary[StringName, Node3D] = { }
var _rest: Dictionary[StringName, Vector3] = { }
var _model: Node3D
var _phase: float = 0.0
var _time: float = 0.0
var _flinch: float = 0.0
var _strike: float = 0.0
var _kick: float = 0.0
var _roll: float = 0.0
var _bark: Label3D
var _bark_left: float = 0.0


static func create(model: Node3D) -> PersonVisual:
	var visual: PersonVisual = PersonVisual.new()
	visual.setup(model)
	return visual


## The drawn parts, for effects that take the body apart.
func parts() -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		found.append(node as MeshInstance3D)
	return found


func joint(joint_name: StringName) -> Node3D:
	return _joints.get(joint_name, _model)


func flinch() -> void:
	_flinch = 1.0


func strike() -> void:
	_strike = 1.0


func kick() -> void:
	_kick = 1.0


## A short shout over the head.
func bark(text: String) -> void:
	_bark.text = text
	_bark.show()
	_bark_left = BARK_S


func animate(delta: float) -> void:
	_time += delta
	_flinch = maxf(_flinch - delta * 3.5, 0.0)
	_strike = maxf(_strike - delta * 4.0, 0.0)
	_kick = maxf(_kick - delta * 9.0, 0.0)
	_bark_left -= delta
	_bark.visible = _bark_left > 0.0
	_bark.position.y = 2.25 - crouch * CROUCH_DROP + 0.25 * (1.0 - _bark_left / BARK_S)
	rotation.y = lerp_angle(rotation.y, facing, 1.0 - exp(-TURN_RATE * delta))
	if is_launched:
		_flail(delta)
		return
	_roll = 0.0 if not is_dodging else _roll + delta * TAU / 0.38
	var speed: float = velocity.length()
	_phase += speed * STRIDE * delta
	var stride: float = clampf(speed / 6.0, 0.0, 1.0)
	var local: Vector3 = velocity.rotated(Vector3.UP, -rotation.y)
	var ahead: float = signf(-local.z) if absf(local.z) > 0.5 else 1.0
	var swing: float = sin(_phase) * stride * 0.95 * ahead
	var bob: float = absf(cos(_phase)) * 0.09 * stride + 0.012 * sin(_time * 2.5) * (1.0 - stride)
	var low: float = CROUCH_DROP * maxf(crouch, slide)
	var hips: Vector3 = _rest[&"Hips"] + Vector3(0.0, bob * (1.0 - air) - low, 0.0)
	_joints[&"Hips"].position = _joints[&"Hips"].position.lerp(hips, _blend(delta))
	var tip: float = -0.16 * stride * ahead * (1.0 - air) + lean.x + 0.8 * slide
	_turn(&"Hips", Vector3(tip - _roll, 0.0, lean.y), delta, is_dodging)
	# Crouched legs fold forward and back instead of sinking into the ground.
	var left: float = lerpf(swing + 1.25 * crouch, 1.0 + 0.12 * sin(_time * 5.0), air)
	var right: float = lerpf(-swing - 0.9 * crouch, -0.45 - 0.12 * sin(_time * 5.0), air)
	_turn(&"LegL", Vector3(lerpf(left, 0.95, slide), 0.0, 0.0), delta)
	_turn(&"LegR", Vector3(lerpf(right, 0.55, slide), 0.0, 0.0), delta)
	var sway: float = sin(_phase) * 0.12 * stride * (1.0 - aim)
	var bend: float = -0.22 * crouch - 0.45 * slide
	_turn(&"Torso", Vector3(bend + 0.5 * _flinch, sway + twist, 0.35 * _flinch), delta)
	var nod: float = 0.3 * _flinch + pitch * 0.6 - (tip + bend) * 0.7
	_turn(&"Head", Vector3(nod, -sway, 0.06 * sin(_time * 1.7)), delta)
	_move_arms(swing, tip + bend, delta)


## [param spine] is how far the body leans, which an aiming arm has to make up for.
func _move_arms(swing: float, spine: float, delta: float) -> void:
	if is_panicking:
		var wave: float = sin(_time * 22.0) * 0.35
		_turn(&"ArmL", Vector3(2.8 + wave, 0.0, -0.3), delta)
		_turn(&"ArmR", Vector3(2.8 - wave, 0.0, 0.3), delta)
		return
	var gun: Vector3 = Vector3(lerpf(-swing * 0.8, 0.5, air), 0.0, 0.08 + 0.5 * air)
	gun = gun.lerp(Vector3(PI / 2.0 + pitch - spine + _kick * 0.5, 0.0, 0.0), aim)
	gun = gun.lerp(Vector3(2.9, 0.0, 0.25), windup)
	if _strike > 0.0:
		# From over the head to the ground.
		gun = Vector3(lerpf(0.5, 2.9, _strike * _strike), 0.35 * (1.0 - _strike), 0.0)
	_turn(&"ArmR", gun, delta, _strike > 0.0)
	if reach.is_finite():
		var arm: Node3D = _joints[&"ArmL"]
		var parent: Node3D = arm.get_parent()
		var way: Vector3 = parent.global_basis.inverse() * (reach - arm.global_position)
		if way.length() > 0.01 and way.normalized().y < 0.999:
			arm.quaternion = Quaternion(Vector3.DOWN, way.normalized())
		return
	var support: Vector3 = Vector3(lerpf(swing * 0.8, 0.9, air), 0.0, -0.08 - 0.7 * air)
	_turn(&"ArmL", support.lerp(Vector3(1.35 + pitch - spine, -0.55, 0.0), aim), delta)


func _flail(delta: float) -> void:
	for info: Array in [[&"ArmL", 0.0], [&"ArmR", 2.0], [&"LegL", 1.0], [&"LegR", 3.0]]:
		var beat: float = _time * 19.0 + (info[1] as float)
		var arm: float = 1.7 if (info[0] as StringName).begins_with("Arm") else 0.2
		_turn(info[0], Vector3(arm + sin(beat) * 0.9, 0.0, cos(beat) * 0.5), delta)
	_turn(&"Hips", Vector3(PI / 2.0, 0.0, 0.0), delta)
	# Lying on the back, the hips are near the ground.
	var low: Vector3 = Vector3(0.0, 0.32, 0.0)
	_joints[&"Hips"].position = _joints[&"Hips"].position.lerp(low, _blend(delta) * 0.6)


func _turn(joint_name: StringName, to: Vector3, delta: float, at_once: bool = false) -> void:
	var node: Node3D = _joints[joint_name]
	node.rotation = to if at_once else node.rotation.lerp(to, _blend(delta))


func setup(model: Node3D) -> void:
	_model = model
	add_child(model)
	for joint_name: StringName in [&"Hips", &"Torso", &"Head", &"ArmL", &"ArmR", &"LegL", &"LegR"]:
		var node: Node3D = model.find_child(joint_name, true, false) as Node3D
		if node == null:
			push_error("Person: the model has no joint \"%s\"" % joint_name)
			node = Node3D.new()
			model.add_child(node)
		node.rotation_order = EULER_ORDER_YXZ
		_joints[joint_name] = node
		_rest[joint_name] = node.position
	_bark = Label3D.new()
	_bark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bark.font_size = 72
	_bark.outline_size = 22
	_bark.pixel_size = 0.006
	_bark.hide()
	add_child(_bark)


static func _blend(delta: float) -> float:
	return 1.0 - exp(-POSE_RATE * delta)
