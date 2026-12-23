class_name SpeedLines
extends CanvasLayer
## Streaks at the screen edges that show speed, and burst during a dash.

const FADE_RATE: float = 9.0
const START_SPEED: float = 18.0
const FULL_SPEED: float = 55.0
const DASH_STRENGTH: float = 0.9

var _strength: float = 0.0
var _time: float = 0.0
var _rect: ColorRect = ColorRect.new()
var _material: ShaderMaterial = ShaderMaterial.new()


func _ready() -> void:
	# Below the HUD.
	layer = 5
	_material.shader = load("res://assets/vfx/speed_lines.gdshader")
	_rect.material = _material
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.hide()
	add_child(_rect)


func _process(delta: float) -> void:
	var player: PlayerBody = get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody
	if player == null:
		return
	_time += delta
	var target: float = strength_for(player)
	_strength = lerpf(_strength, target, 1.0 - exp(-FADE_RATE * delta / Engine.time_scale))
	_rect.visible = _strength > 0.01
	_material.set_shader_parameter("strength", _strength)
	_material.set_shader_parameter("time", _time)
	_material.set_shader_parameter("aspect", _rect.size.x / maxf(_rect.size.y, 1.0))


static func strength_for(player: PlayerBody) -> float:
	var speed: float = player.velocity.length()
	var amount: float = clampf(inverse_lerp(START_SPEED, FULL_SPEED, speed), 0.0, 1.0)
	if player.state == PlayerBody.State.DASH:
		amount = maxf(amount, DASH_STRENGTH)
	# Streaks from the middle are wrong when moving sideways.
	var forward: float = absf(player.velocity.normalized().dot(player.view_basis().z))
	return amount * lerpf(0.35, 1.0, forward) * Settings.number("speed_effects")
