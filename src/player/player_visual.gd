class_name PlayerVisual
extends Node3D
## The body, seen in third person, and the hook's rope.

const MODEL: String = "base:model/gangster"
const ROPE_RADIUS: float = 0.025

## First person: the rope leaves from the lower right of the view.
const HAND: Vector3 = Vector3(0.35, -0.35, -0.7)

var _figure: PersonVisual

@onready var _body: PlayerBody = get_parent()
@onready var _rope: MeshInstance3D = $Rope


func _ready() -> void:
	top_level = true
	_rope.top_level = true
	_figure = PersonVisual.create(Content.create_asset(MODEL))
	add_child(_figure)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(delta: float) -> void:
	# After the camera, which is an earlier sibling.
	global_position = _body.get_global_transform_interpolated().origin
	_figure.visible = _body.third_person
	if _figure.visible:
		_pose(delta)
	# The dead lie on their back.
	_figure.rotation.x = PI / 2.0 if _body.is_down else 0.0
	_figure.position.y = PlayerBody.RADIUS if _body.is_down else 0.0
	_rope.visible = _body.hook.attached != GrappleHook.Kind.NONE
	if _rope.visible:
		_stretch_rope()


func _pose(delta: float) -> void:
	_figure.facing = _body.yaw + PlayerInput.pending_look().x
	# No lag, or the arms would trail behind the weapon.
	_figure.rotation.y = _figure.facing
	var low: float = PlayerBody.STAND_HEIGHT - PlayerBody.EYE_BELOW_TOP - _body.eye_height()
	_figure.crouch = clampf(low / PersonVisual.CROUCH_DROP, 0.0, 1.0)
	var walk: Vector3 = Vector3(_body.velocity.x, 0.0, _body.velocity.z)
	_figure.velocity = walk if _body.grounded else Vector3.ZERO
	_figure.aim = 0.0 if _body.is_down else 1.0
	_figure.pitch = _body.pitch
	_figure.animate(delta)


func _stretch_rope() -> void:
	var from: Vector3 = _body.camera.global_transform * HAND
	if _body.third_person:
		from = global_position + _body.chest() - _body.global_position
	var to: Vector3 = _body.hook.anchor()
	var along: Vector3 = to - from
	if along.length() < 0.05:
		_rope.hide()
		return
	var up: Vector3 = along.normalized()
	var side: Vector3 = up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	_rope.global_transform = Transform3D(
		Basis(side * ROPE_RADIUS, along, side.cross(up) * ROPE_RADIUS),
		(from + to) / 2.0,
	)
