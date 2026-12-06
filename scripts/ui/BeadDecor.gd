class_name BeadDecor
extends RefCounted

## Optional non-interactive art layered around a level. The silhouette remains
## the sole source of truth for cells; decoration just gives each pattern a
## recognisable personality (butterfly body, balloon basket, gem sparkle).

static func draw_motif(canvas: CanvasItem, motif: String, bounds: Rect2, phase: float = 0.0) -> void:
	match motif:
		"butterfly":
			_draw_butterfly(canvas, bounds)
		"balloon":
			_draw_balloon(canvas, bounds)
		"gem":
			_draw_gem_sparkles(canvas, bounds, phase)
		"sun":
			_draw_sun_rays(canvas, bounds)


static func _draw_butterfly(canvas: CanvasItem, bounds: Rect2) -> void:
	var c := bounds.get_center()
	var top := c.y - bounds.size.y * 0.17
	var bottom := c.y + bounds.size.y * 0.23
	var body_width := bounds.size.x * 0.045
	# Antennae are drawn first so the body sits on top of their roots.
	var left_curve := _quadratic_points(
		Vector2(c.x - body_width * 0.25, top + 4.0),
		Vector2(c.x - body_width * 3.2, top - bounds.size.y * 0.10),
		Vector2(c.x - bounds.size.x * 0.10, top - bounds.size.y * 0.14)
	)
	var right_curve := _quadratic_points(
		Vector2(c.x + body_width * 0.25, top + 4.0),
		Vector2(c.x + body_width * 3.2, top - bounds.size.y * 0.10),
		Vector2(c.x + bounds.size.x * 0.10, top - bounds.size.y * 0.14)
	)
	canvas.draw_polyline(left_curve, BeadPalette.INK, maxf(3.0, bounds.size.x * 0.006), true)
	canvas.draw_polyline(right_curve, BeadPalette.INK, maxf(3.0, bounds.size.x * 0.006), true)
	canvas.draw_circle(left_curve[left_curve.size() - 1], maxf(4.0, bounds.size.x * 0.009), BeadPalette.INK)
	canvas.draw_circle(right_curve[right_curve.size() - 1], maxf(4.0, bounds.size.x * 0.009), BeadPalette.INK)

	var body := Rect2(
		c.x - body_width,
		top,
		body_width * 2.0,
		bottom - top
	)
	var style := StyleBoxFlat.new()
	style.bg_color = BeadPalette.INK
	style.corner_radius_top_left = int(body_width)
	style.corner_radius_top_right = int(body_width)
	style.corner_radius_bottom_left = int(body_width)
	style.corner_radius_bottom_right = int(body_width)
	canvas.draw_style_box(style, body)
	canvas.draw_circle(Vector2(c.x, top + body_width * 0.85), body_width * 1.08, BeadPalette.INK)
	for i in 4:
		var t := float(i + 1) / 5.0
		var y := top + (bottom - top) * t
		canvas.draw_circle(Vector2(c.x - body_width * 0.34, y), body_width * 0.26, BeadPalette.alpha(BeadPalette.PAPER, 0.13))
	# Friendly little highlights on the head.
	canvas.draw_circle(Vector2(c.x - body_width * 0.36, top - body_width * 0.10), body_width * 0.18, BeadPalette.alpha(BeadPalette.PAPER, 0.55))
	canvas.draw_circle(Vector2(c.x + body_width * 0.36, top - body_width * 0.10), body_width * 0.18, BeadPalette.alpha(BeadPalette.PAPER, 0.55))


static func _draw_balloon(canvas: CanvasItem, bounds: Rect2) -> void:
	var center := bounds.get_center()
	var bottom := Vector2(center.x, bounds.end.y + bounds.size.y * 0.01)
	var basket_top := bottom.y + bounds.size.y * 0.075
	var basket_size := Vector2(bounds.size.x * 0.17, bounds.size.y * 0.09)
	var basket := Rect2(Vector2(bottom.x - basket_size.x * 0.5, basket_top), basket_size)
	var rope_color := BeadPalette.alpha(BeadPalette.INK, 0.72)
	canvas.draw_line(Vector2(bottom.x - basket_size.x * 0.34, bottom.y), Vector2(basket.position.x + basket_size.x * 0.18, basket_top), rope_color, maxf(3.0, bounds.size.x * 0.005), true)
	canvas.draw_line(Vector2(bottom.x + basket_size.x * 0.34, bottom.y), Vector2(basket.position.x + basket_size.x * 0.82, basket_top), rope_color, maxf(3.0, bounds.size.x * 0.005), true)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.72, 0.48, 0.26, 1.0)
	style.border_color = BeadPalette.INK
	style.border_width_left = 4
	style.border_width_right = 4
	style.border_width_top = 4
	style.border_width_bottom = 4
	style.corner_radius_top_left = int(basket_size.x * 0.26)
	style.corner_radius_top_right = int(basket_size.x * 0.26)
	style.corner_radius_bottom_left = int(basket_size.x * 0.38)
	style.corner_radius_bottom_right = int(basket_size.x * 0.38)
	canvas.draw_style_box(style, basket)
	for i in 3:
		var y := basket.position.y + basket_size.y * (0.25 + float(i) * 0.24)
		canvas.draw_line(Vector2(basket.position.x + 8.0, y), Vector2(basket.end.x - 8.0, y), BeadPalette.alpha(BeadPalette.PAPER, 0.32), 2.0, true)


static func _draw_gem_sparkles(canvas: CanvasItem, bounds: Rect2, phase: float) -> void:
	var sparkle_color := BeadPalette.alpha(BeadPalette.PAPER, 0.75)
	var points := [
		bounds.position + bounds.size * Vector2(0.08, 0.18),
		bounds.position + bounds.size * Vector2(0.91, 0.13),
		bounds.position + bounds.size * Vector2(0.87, 0.83),
		bounds.position + bounds.size * Vector2(0.13, 0.88),
	]
	for i in points.size():
		var p: Vector2 = points[i]
		var pulse := 0.72 + 0.28 * sin(phase * 1.6 + float(i) * 1.7)
		_draw_sparkle(canvas, p, bounds.size.x * 0.022 * pulse, sparkle_color)


static func _draw_sun_rays(canvas: CanvasItem, bounds: Rect2) -> void:
	var center := bounds.get_center()
	var inner := bounds.size.x * 0.49
	var outer := bounds.size.x * 0.58
	for i in 16:
		var angle := TAU * float(i) / 16.0
		var start := center + Vector2(cos(angle), sin(angle)) * inner
		var end := center + Vector2(cos(angle), sin(angle)) * outer
		canvas.draw_line(start, end, BeadPalette.alpha(BeadPalette.AMBER, 0.70), 6.0, true)


static func _draw_sparkle(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var points := PackedVector2Array([
		center + Vector2(0.0, -radius * 2.2),
		center + Vector2(radius * 0.44, -radius * 0.44),
		center + Vector2(radius * 2.2, 0.0),
		center + Vector2(radius * 0.44, radius * 0.44),
		center + Vector2(0.0, radius * 2.2),
		center + Vector2(-radius * 0.44, radius * 0.44),
		center + Vector2(-radius * 2.2, 0.0),
		center + Vector2(-radius * 0.44, -radius * 0.44),
	])
	canvas.draw_colored_polygon(points, color)


static func _quadratic_points(a: Vector2, b: Vector2, c: Vector2, steps: int = 16) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps + 1:
		var t := float(i) / float(steps)
		var omt := 1.0 - t
		points.append(a * omt * omt + b * 2.0 * omt * t + c * t * t)
	return points

