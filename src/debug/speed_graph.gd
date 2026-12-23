class_name SpeedGraph
extends Control
## Plots the player's speed over the last seconds of real time.

const SIZE: Vector2 = Vector2(420.0, 160.0)
const SECONDS: float = 10.0
const GRID_STEP: float = 10.0
const TOTAL_COLOR: Color = Color(1.0, 0.75, 0.2)
const HORIZONTAL_COLOR: Color = Color(0.3, 0.85, 1.0)

var _total: PackedFloat32Array = []
var _horizontal: PackedFloat32Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _physics_process(_delta: float) -> void:
	var player: PlayerBody = get_tree().get_first_node_in_group(PlayerBody.GROUP) as PlayerBody
	if player == null:
		return
	_push(_total, player.velocity.length())
	_push(_horizontal, Vector2(player.velocity.x, player.velocity.z).length())


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.6))
	var top: float = GRID_STEP * 3.0
	for speed: float in _total:
		top = maxf(top, ceilf(speed / GRID_STEP) * GRID_STEP)
	var font: Font = get_theme_default_font()
	var line: float = GRID_STEP
	while line < top:
		var y: float = size.y * (1.0 - line / top)
		draw_line(Vector2(0.0, y), Vector2(size.x, y), Color(1.0, 1.0, 1.0, 0.15))
		draw_string(font, Vector2(4.0, y - 2.0), "%d m/s" % line, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		# Keep the labels apart when the scale grows.
		line += GRID_STEP * ceilf(top / (GRID_STEP * 6.0))
	_plot(_total, top, TOTAL_COLOR)
	_plot(_horizontal, top, HORIZONTAL_COLOR)
	var legend: Vector2 = Vector2(size.x - 130.0, 14.0)
	draw_string(font, legend, "total", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TOTAL_COLOR)
	legend.x += 40.0
	draw_string(font, legend, "horizontal", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, HORIZONTAL_COLOR)


func _push(samples: PackedFloat32Array, value: float) -> void:
	samples.append(value)
	if samples.size() > _capacity():
		samples.remove_at(0)


func _plot(samples: PackedFloat32Array, top: float, color: Color) -> void:
	if samples.size() < 2:
		return
	var points: PackedVector2Array = []
	for i: int in samples.size():
		var x: float = size.x * i / (_capacity() - 1)
		points.append(Vector2(x, size.y * (1.0 - samples[i] / top)))
	draw_polyline(points, color, 1.5)


func _capacity() -> int:
	return int(SECONDS * Engine.physics_ticks_per_second)
