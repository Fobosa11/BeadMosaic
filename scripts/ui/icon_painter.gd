class_name IconPainter
extends RefCounted

## Tiny vector icon set drawn directly with CanvasItem calls. Keeping icons in
## code avoids a pile of platform-specific PNGs and stays razor sharp at any DPI.

static func draw_icon(canvas: CanvasItem, kind: String, center: Vector2, size: float, color: Color) -> void:
	var s := maxf(8.0, size)
	var w := maxf(2.0, s * 0.075)
	match kind:
		"gear":
			_draw_gear(canvas, center, s, w, color)
		"pause":
			canvas.draw_rect(Rect2(center + Vector2(-s * 0.25, -s * 0.34), Vector2(s * 0.17, s * 0.68)), color, true)
			canvas.draw_rect(Rect2(center + Vector2(s * 0.08, -s * 0.34), Vector2(s * 0.17, s * 0.68)), color, true)
		"restart":
			_draw_restart(canvas, center, s, w, color)
		"broom":
			_draw_broom(canvas, center, s, w, color)
		"wand":
			_draw_wand(canvas, center, s, w, color)
		"vacuum":
			_draw_vacuum(canvas, center, s, w, color)
		"coin":
			_draw_coin(canvas, center, s, color)
		"bolt":
			_draw_bolt(canvas, center, s, color)
		"lock":
			_draw_lock(canvas, center, s, w, color)
		"star":
			canvas.draw_colored_polygon(_star(center, s * 0.48, s * 0.22, 5, -PI * 0.5), color)
		"play":
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(-s * 0.22, -s * 0.32),
				center + Vector2(s * 0.39, 0.0),
				center + Vector2(-s * 0.22, s * 0.32),
			]), color)
		"close":
			canvas.draw_line(center + Vector2(-s * 0.3, -s * 0.3), center + Vector2(s * 0.3, s * 0.3), color, w, true)
			canvas.draw_line(center + Vector2(s * 0.3, -s * 0.3), center + Vector2(-s * 0.3, s * 0.3), color, w, true)
		"back":
			canvas.draw_line(center + Vector2(s * 0.26, -s * 0.32), center + Vector2(-s * 0.22, 0.0), color, w, true)
			canvas.draw_line(center + Vector2(-s * 0.22, 0.0), center + Vector2(s * 0.26, s * 0.32), color, w, true)
		"home":
			_draw_home(canvas, center, s, w, color)
		"heart":
			_draw_heart(canvas, center, s, color)
		"sparkle":
			_draw_sparkle(canvas, center, s, color)
		_:
			canvas.draw_circle(center, s * 0.32, color)


static func _draw_gear(canvas: CanvasItem, c: Vector2, s: float, w: float, color: Color) -> void:
	var r := s * 0.5
	for i in 8:
		var angle := TAU * float(i) / 8.0
		var d := Vector2(cos(angle), sin(angle))
		canvas.draw_line(c + d * r * 0.58, c + d * r * 0.85, color, w * 1.65, true)
	canvas.draw_arc(c, r * 0.52, 0.0, TAU, 36, color, w, true)
	canvas.draw_circle(c, r * 0.16, color)


static func _draw_restart(canvas: CanvasItem, c: Vector2, s: float, w: float, color: Color) -> void:
	var r := s * 0.33
	canvas.draw_arc(c, r, -PI * 0.72, PI * 0.62, 34, color, w, true)
	var end_angle := PI * 0.62
	var tip := c + Vector2(cos(end_angle), sin(end_angle)) * r
	canvas.draw_colored_polygon(PackedVector2Array([
		tip + Vector2(-s * 0.13, -s * 0.14),
		tip + Vector2(s * 0.14, s * 0.02),
		tip + Vector2(-s * 0.10, s * 0.15),
	]), color)


static func _draw_broom(canvas: CanvasItem, c: Vector2, s: float, w: float, color: Color) -> void:
	canvas.draw_line(c + Vector2(-s * 0.30, -s * 0.40), c + Vector2(s * 0.17, s * 0.12), color, w * 1.15, true)
	canvas.draw_circle(c + Vector2(-s * 0.31, -s * 0.41), w * 0.65, color)
	var brush := PackedVector2Array([
		c + Vector2(-s * 0.10, -s * 0.03),
		c + Vector2(s * 0.22, s * 0.10),
		c + Vector2(s * 0.33, s * 0.39),
		c + Vector2(-s * 0.22, s * 0.42),
		c + Vector2(-s * 0.31, s * 0.14),
	])
	canvas.draw_colored_polygon(brush, color)
	for i in 3:
		var x := c.x - s * 0.16 + float(i) * s * 0.13
		canvas.draw_line(Vector2(x, c.y + s * 0.27), Vector2(x + s * 0.025, c.y + s * 0.41), BeadPalette.alpha(BeadPalette.INK, 0.30), w * 0.55, true)
	canvas.draw_line(c + Vector2(-s * 0.24, s * 0.19), c + Vector2(s * 0.27, s * 0.29), BeadPalette.alpha(BeadPalette.INK, 0.26), w * 0.6, true)


static func _draw_wand(canvas: CanvasItem, c: Vector2, s: float, w: float, color: Color) -> void:
	canvas.draw_line(c + Vector2(-s * 0.30, s * 0.34), c + Vector2(s * 0.13, -s * 0.13), color, w * 1.15, true)
	canvas.draw_colored_polygon(_star(c + Vector2(s * 0.23, -s * 0.24), s * 0.23, s * 0.10, 5, -PI * 0.5), color)
	canvas.draw_circle(c + Vector2(-s * 0.34, -s * 0.25), s * 0.045, color)
	canvas.draw_circle(c + Vector2(s * 0.38, s * 0.08), s * 0.035, color)
	canvas.draw_circle(c + Vector2(s * 0.02, -s * 0.37), s * 0.03, color)


static func _draw_vacuum(canvas: CanvasItem, c: Vector2, s: float, w: float, color: Color) -> void:
	# A compact canister vacuum: floor head, curved hose, canister and wheels.
	var body := Rect2(c + Vector2(s * 0.04, s * 0.04), Vector2(s * 0.29, s * 0.31))
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.border_color = color
	style.set_border_width_all(maxi(2, int(round(w * 0.95))))
	style.corner_radius_top_left = int(s * 0.11)
	style.corner_radius_top_right = int(s * 0.11)
	style.corner_radius_bottom_left = int(s * 0.11)
	style.corner_radius_bottom_right = int(s * 0.11)
	canvas.draw_style_box(style, body)
	canvas.draw_circle(c + Vector2(s * 0.12, s * 0.41), s * 0.055, color)
	canvas.draw_circle(c + Vector2(s * 0.28, s * 0.41), s * 0.055, color)
	canvas.draw_arc(c + Vector2(s * 0.15, s * 0.01), s * 0.15, PI * 1.10, PI * 1.90, 18, color, w * 0.85, true)
	var hose := PackedVector2Array([
		body.position + Vector2(0.0, s * 0.08),
		c + Vector2(s * 0.00, s * 0.08),
		c + Vector2(-s * 0.11, s * 0.02),
		c + Vector2(-s * 0.19, -s * 0.10),
		c + Vector2(-s * 0.22, -s * 0.24),
	])
	canvas.draw_polyline(hose, color, w * 1.05, true)
	canvas.draw_line(c + Vector2(-s * 0.40, -s * 0.31), c + Vector2(-s * 0.22, -s * 0.36), color, w * 1.9, true)
	canvas.draw_line(c + Vector2(-s * 0.30, -s * 0.34), c + Vector2(-s * 0.19, -s * 0.12), color, w * 0.85, true)
	canvas.draw_arc(body.get_center() + Vector2(-s * 0.04, 0.0), s * 0.09, PI * 1.1, PI * 1.9, 14, BeadPalette.alpha(color, 0.60), w * 0.65, true)


static func _draw_coin(canvas: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	canvas.draw_circle(c + Vector2(0.0, s * 0.04), s * 0.40, BeadPalette.alpha(BeadPalette.INK, 0.16))
	canvas.draw_circle(c, s * 0.42, color)
	canvas.draw_arc(c, s * 0.32, 0.0, TAU, 32, BeadPalette.alpha(BeadPalette.PAPER, 0.55), maxf(1.5, s * 0.045), true)
	canvas.draw_colored_polygon(_star(c + Vector2(0.0, s * 0.01), s * 0.19, s * 0.09, 6, -PI * 0.5), BeadPalette.alpha(BeadPalette.PAPER, 0.72))


static func _draw_bolt(canvas: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	var p := PackedVector2Array([
		c + Vector2(s * 0.08, -s * 0.46),
		c + Vector2(-s * 0.27, s * 0.06),
		c + Vector2(-s * 0.03, s * 0.06),
		c + Vector2(-s * 0.13, s * 0.46),
		c + Vector2(s * 0.30, -s * 0.12),
		c + Vector2(s * 0.04, -s * 0.12),
	])
	canvas.draw_colored_polygon(p, color)


static func _draw_lock(canvas: CanvasItem, c: Vector2, s: float, w: float, color: Color) -> void:
	var body := Rect2(c + Vector2(-s * 0.26, -s * 0.02), Vector2(s * 0.52, s * 0.42))
	canvas.draw_rect(body, color, true)
	canvas.draw_arc(c + Vector2(0.0, -s * 0.04), s * 0.19, PI, TAU, 18, color, w, true)
	canvas.draw_circle(c + Vector2(0.0, s * 0.17), s * 0.05, BeadPalette.alpha(BeadPalette.PAPER, 0.85))


static func _draw_home(canvas: CanvasItem, c: Vector2, s: float, w: float, color: Color) -> void:
	var roof := PackedVector2Array([
		c + Vector2(-s * 0.4, -s * 0.02),
		c + Vector2(0.0, -s * 0.38),
		c + Vector2(s * 0.4, -s * 0.02),
	])
	canvas.draw_polyline(roof, color, w, true)
	var body := Rect2(c + Vector2(-s * 0.28, -s * 0.02), Vector2(s * 0.56, s * 0.37))
	canvas.draw_rect(body, color, false, w)
	canvas.draw_rect(Rect2(c + Vector2(-s * 0.06, s * 0.12), Vector2(s * 0.12, s * 0.23)), color, true)


static func _draw_heart(canvas: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 32:
		var t := TAU * float(i) / 32.0
		var x := 16.0 * pow(sin(t), 3.0)
		var y := -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
		points.append(c + Vector2(x, y) * (s / 34.0))
	canvas.draw_colored_polygon(points, color)


static func _draw_sparkle(canvas: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	canvas.draw_colored_polygon(_star(c, s * 0.44, s * 0.12, 4, -PI * 0.5), color)


static func _star(center: Vector2, outer: float, inner: float, points: int, rotation: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in points * 2:
		var radius := outer if i % 2 == 0 else inner
		var angle := rotation + TAU * float(i) / float(points * 2)
		result.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return result

