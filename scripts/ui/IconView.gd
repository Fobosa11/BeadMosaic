class_name IconView
extends Control

var kind: String = "gear"
var color: Color = BeadPalette.INK
var icon_scale: float = 0.66


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func configure(icon_kind: String, icon_color: Color = BeadPalette.INK, scale_value: float = 0.66) -> void:
	kind = icon_kind
	color = icon_color
	icon_scale = scale_value
	queue_redraw()


func _draw() -> void:
	var side := minf(size.x, size.y) * icon_scale
	IconPainter.draw_icon(self, kind, size * 0.5, side, color)
