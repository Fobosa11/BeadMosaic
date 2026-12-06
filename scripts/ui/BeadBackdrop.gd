class_name BeadBackdrop
extends Control

## Soft pastel stage with a giant, almost invisible honeycomb and a few floating
## bead bouquets. Redrawn only on resize, so it costs practically nothing during
## gameplay on mobile.

var variant: String = "game"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var s := size
	if s.x <= 1.0 or s.y <= 1.0:
		return
	_draw_gradient(s)
	_draw_glows(s)
	_draw_honeycomb(s)
	_draw_bouquets(s)


func _draw_gradient(s: Vector2) -> void:
	var steps := 36
	var top := BeadPalette.BG_TOP
	var bottom := BeadPalette.BG_BOTTOM
	for i in steps:
		var t := float(i) / float(steps - 1)
		var color := top.lerp(bottom, t)
		draw_rect(Rect2(0.0, s.y * float(i) / steps, s.x, s.y / steps + 1.0), color)


func _draw_glows(s: Vector2) -> void:
	draw_circle(Vector2(s.x * 0.90, s.y * 0.10), s.x * 0.42, Color(1.0, 1.0, 1.0, 0.25))
	draw_circle(Vector2(s.x * 0.08, s.y * 0.78), s.x * 0.50, Color(0.76, 0.86, 1.0, 0.18))
	draw_circle(Vector2(s.x * 0.78, s.y * 0.91), s.x * 0.38, Color(1.0, 0.86, 0.77, 0.10))
	draw_circle(Vector2(s.x * 0.05, s.y * 0.12), s.x * 0.28, Color(1.0, 0.76, 0.84, 0.07))


func _draw_honeycomb(s: Vector2) -> void:
	var radius := clampf(s.x * 0.052, 34.0, 58.0)
	var step_x := radius * 1.732
	var step_y := radius * 1.5
	var line_color := Color(1.0, 1.0, 1.0, 0.12)
	var rows := int(ceil(s.y / step_y)) + 2
	var cols := int(ceil(s.x / step_x)) + 2
	for row in rows:
		for col in cols:
			var center := Vector2(col * step_x + (radius * 0.866 if row % 2 == 1 else 0.0), row * step_y)
			_draw_hex(center, radius * 0.92, line_color)


func _draw_hex(center: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 6:
		var angle := deg_to_rad(60.0 * float(i)) + PI / 6.0
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	draw_polyline(points, color, 2.0, true)


func _draw_bouquets(s: Vector2) -> void:
	var left := Vector2(s.x * 0.06, s.y * 0.32)
	var right := Vector2(s.x * 0.94, s.y * 0.53)
	var bottom := Vector2(s.x * 0.12, s.y * 0.94)
	_draw_cluster(left, s.x * 0.028, [BeadPalette.CORAL, BeadPalette.AMBER, BeadPalette.PINK, BeadPalette.VIOLET], 0.18)
	_draw_cluster(right, s.x * 0.023, [BeadPalette.MINT, BeadPalette.SKY, BeadPalette.TEAL, BeadPalette.AMBER], -0.10)
	_draw_cluster(bottom, s.x * 0.026, [BeadPalette.VIOLET, BeadPalette.CORAL, BeadPalette.SKY, BeadPalette.MINT], 0.32)


func _draw_cluster(origin: Vector2, radius: float, colors: Array, alpha: float) -> void:
	var lattice := [
		Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(-1.0, 0.0),
		Vector2(0.5, 0.9), Vector2(-0.5, 0.9), Vector2(1.5, 0.9),
		Vector2(0.0, 1.8), Vector2(1.0, 1.8), Vector2(-0.5, 1.8),
	]
	for i in lattice.size():
		var center := origin + Vector2(lattice[i]) * radius * 1.06
		var tint: Color = colors[i % colors.size()]
		draw_circle(center + Vector2(0.0, radius * 0.16), radius * 0.88, Color(0.17, 0.24, 0.38, alpha * 0.4))
		draw_circle(center, radius * 0.88, BeadPalette.alpha(tint, alpha))
		draw_circle(center + Vector2(-radius * 0.22, -radius * 0.24), radius * 0.30, Color(1.0, 1.0, 1.0, alpha * 1.4))
