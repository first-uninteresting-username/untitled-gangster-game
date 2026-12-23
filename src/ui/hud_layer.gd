class_name HudLayer
extends CanvasLayer
## Base for the parts of the heads-up display: a full-screen canvas, redrawn every frame.

const INK: Color = Color(0.96, 0.95, 0.9)
const DIM: Color = Color(0.96, 0.95, 0.9, 0.28)
const SHADE: Color = Color(0.05, 0.06, 0.09, 0.55)
const MARGIN: float = 32.0

var _canvas: Control = Control.new()


func _ready() -> void:
	layer = 10
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)


func _process(_delta: float) -> void:
	_canvas.queue_redraw()


func _draw_all() -> void:
	pass


func _draw_bar(rect: Rect2, fill: float, color: Color) -> void:
	_canvas.draw_rect(rect.grow(2.0), SHADE)
	_canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x * fill, rect.size.y)), color)


func _draw_text(at: Vector2, text: String, size: int, color: Color = INK) -> void:
	var font: Font = _canvas.get_theme_default_font()
	_canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, SHADE)
	_canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Draws text around the horizontal position in [param at].
func _draw_centered(at: Vector2, text: String, size: int, color: Color = INK) -> void:
	_draw_text(at - Vector2(_text_width(text, size) / 2.0, 0.0), text, size, color)


func _text_width(text: String, size: int) -> float:
	var font: Font = _canvas.get_theme_default_font()
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
