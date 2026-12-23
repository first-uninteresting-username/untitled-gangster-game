class_name Hud
extends CanvasLayer
## The M1 heads-up display: crosshair with hook state, dash charges, slow-motion meter, speed and
## the vehicle prompt. It reads the player and changes nothing.

const INK: Color = Color(0.96, 0.95, 0.9)
const DIM: Color = Color(0.96, 0.95, 0.9, 0.28)
const SHADE: Color = Color(0.05, 0.06, 0.09, 0.55)
const PULL_COLOR: Color = Color(1.0, 0.78, 0.25)
const YANK_COLOR: Color = Color(0.35, 0.9, 1.0)
const BLOCKED_COLOR: Color = Color(1.0, 0.35, 0.3)
const TINT: Color = Color(0.25, 0.45, 0.85, 0.12)

const MARGIN: float = 32.0
const PIP: Vector2 = Vector2(34.0, 8.0)
const METER: Vector2 = Vector2(180.0, 8.0)
const PIP_GAP: float = 6.0

## Seconds for the flash when slow motion starts.
const FLASH_S: float = 0.25

var _flash: float = 0.0
var _was_slow: bool = false
var _canvas: Control = Control.new()


func _ready() -> void:
	layer = 10
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)


func _process(delta: float) -> void:
	_flash = maxf(_flash - delta / Engine.time_scale / FLASH_S, 0.0)
	_canvas.queue_redraw()


func _draw_all() -> void:
	var player: PlayerBody = get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody
	if player == null:
		return
	_draw_slow_motion_tint(player)
	_draw_hook(player)
	_draw_crosshair()
	_draw_meters(player)
	_draw_course()
	if player.vehicle_in_reach() != null:
		_draw_prompt(Controls.GameButton.INTERACT, "take over")
	elif player.vehicle != null:
		_draw_prompt(Controls.GameButton.JUMP, "jump out")


func _draw_slow_motion_tint(player: PlayerBody) -> void:
	var is_slow: bool = player.slow_motion.is_active
	if is_slow and not _was_slow and Settings.flag("flashing_effects"):
		_flash = 1.0
	_was_slow = is_slow
	if is_slow:
		_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), TINT)
	if _flash > 0.0:
		_canvas.draw_rect(Rect2(Vector2.ZERO, _canvas.size), Color(INK, _flash * 0.25))


func _draw_crosshair() -> void:
	var center: Vector2 = _canvas.size / 2.0
	_canvas.draw_circle(center, 3.5, SHADE)
	_canvas.draw_circle(center, 2.0, INK)


## A ring means the hook pulls you there; a diamond means it yanks the target to you.
func _draw_hook(player: PlayerBody) -> void:
	var hook: GrappleHook = player.hook
	var kind: GrappleHook.Kind = hook.target.kind
	var at: Vector3 = hook.target.point
	var is_attached: bool = hook.attached != GrappleHook.Kind.NONE
	if is_attached:
		kind = hook.attached
		at = hook.anchor()
	if hook.target.is_too_far and not is_attached:
		_draw_too_far(player)
		return
	if kind == GrappleHook.Kind.NONE or player.camera.is_position_behind(at):
		return
	var center: Vector2 = player.camera.unproject_position(at)
	var is_blocked: bool = hook.target.is_blocked and not is_attached
	var color: Color = YANK_COLOR if kind == GrappleHook.Kind.YANK else PULL_COLOR
	if is_blocked:
		color = BLOCKED_COLOR
	var is_ready: bool = is_attached or hook.refire <= 0.0
	color.a = 1.0 if is_ready else 0.35
	var size: float = 9.0 if is_attached else 14.0
	if kind == GrappleHook.Kind.YANK:
		var points: PackedVector2Array = [
			center + Vector2(0.0, -size),
			center + Vector2(size, 0.0),
			center + Vector2(0.0, size),
			center + Vector2(-size, 0.0),
			center + Vector2(0.0, -size),
		]
		_canvas.draw_polyline(points, SHADE, 5.0, true)
		_canvas.draw_polyline(points, color, 2.5, true)
	else:
		_canvas.draw_arc(center, size, 0.0, TAU, 32, SHADE, 5.0, true)
		_canvas.draw_arc(center, size, 0.0, TAU, 32, color, 2.5, true)
	if is_blocked:
		var arm: Vector2 = Vector2(size, size) * 0.5
		_canvas.draw_line(center - arm, center + arm, color, 2.5, true)
		arm.x = -arm.x
		_canvas.draw_line(center - arm, center + arm, color, 2.5, true)


## A dim ring with the distance: something is there, but out of range.
func _draw_too_far(player: PlayerBody) -> void:
	var point: Vector3 = player.hook.target.point
	if player.camera.is_position_behind(point):
		return
	var center: Vector2 = player.camera.unproject_position(point)
	_canvas.draw_arc(center, 14.0, 0.0, TAU, 32, DIM, 1.5, true)
	var distance: String = "%d m" % roundi(player.chest().distance_to(point))
	_draw_text(center + Vector2(20.0, 5.0), distance, 13)


## The timed course: the running time while on it, otherwise the last and best time.
func _draw_course() -> void:
	var course: TimedCourse = (get_tree().get_first_node_in_group(TimedCourse.GROUP) as TimedCourse)
	if course == null or course.status().is_empty():
		return
	var text: String = course.status()
	var font: Font = _canvas.get_theme_default_font()
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	_draw_text(Vector2((_canvas.size.x - width) / 2.0, 48.0), text, 24)


func _draw_meters(player: PlayerBody) -> void:
	var at: Vector2 = Vector2(MARGIN, _canvas.size.y - MARGIN)
	var charges: int = int(player.values.dash_charges)
	for i: int in charges:
		var pip: Rect2 = Rect2(at + Vector2(i * (PIP.x + PIP_GAP), 0.0), PIP)
		var fill: float = clampf(player.dash_charge - i, 0.0, 1.0)
		_draw_bar(pip, fill, INK if fill >= 1.0 else DIM)
	at.y -= 44.0
	_draw_text(at + Vector2(0.0, 36.0), "DASH", 13)
	_draw_bar(Rect2(at, METER), player.slow_motion.meter, YANK_COLOR)
	_draw_text(at + Vector2(0.0, -8.0), "SLOW MOTION", 13)
	var speed: String = "%d" % roundi(player.velocity.length())
	_draw_text(Vector2(_canvas.size.x - MARGIN - 110.0, _canvas.size.y - MARGIN), speed, 40)
	_draw_text(Vector2(_canvas.size.x - MARGIN - 40.0, _canvas.size.y - MARGIN), "m/s", 16)


func _draw_bar(rect: Rect2, fill: float, color: Color) -> void:
	_canvas.draw_rect(rect.grow(2.0), SHADE)
	_canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x * fill, rect.size.y)), color)


func _draw_prompt(button: Controls.GameButton, what: String) -> void:
	var text: String = "[%s] %s" % [Controls.prompt(button, PlayerInput.is_gamepad), what]
	var font: Font = _canvas.get_theme_default_font()
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	_draw_text(Vector2((_canvas.size.x - width) / 2.0, _canvas.size.y * 0.66), text, 22)


func _draw_text(at: Vector2, text: String, size: int) -> void:
	var font: Font = _canvas.get_theme_default_font()
	_canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, SHADE)
	_canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, INK)
