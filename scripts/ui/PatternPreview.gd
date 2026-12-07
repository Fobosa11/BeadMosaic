class_name PatternPreview
extends Control

## A solved miniature of a level, drawn with the same generated hex lattice as
## the real board. All levels are procedural, so level cards need no bespoke PNGs.

var level: Dictionary = {}
var generated_segments: Array[Dictionary] = []
var preview_radius: float = 23.0
var locked: bool = false
var accent: Color = BeadPalette.CORAL
var _phase: float = 0.0
var _animate: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	set_process(false)


func set_level(level_data: Dictionary, animate_motif: bool = false) -> void:
	level = level_data
	generated_segments.clear()
	if level.is_empty():
		queue_redraw()
		return
	var raw_segments: Array = level.get("segments", [])
	var typed_segments: Array[Dictionary] = []
	for segment in raw_segments:
		typed_segments.append(segment)
	var gene := HexGridGenerator.build(typed_segments, float(level.get("bead_radius", 23.0)))
	generated_segments = gene["segments"]
	preview_radius = float(level.get("bead_radius", 23.0))
	if not raw_segments.is_empty():
		accent = raw_segments[0]["target_color"]
	_animate = animate_motif and SaveManager.motion_enabled
	set_process(_animate)
	queue_redraw()


func _process(delta: float) -> void:
	_phase += delta
	queue_redraw()


func _draw() -> void:
	if generated_segments.is_empty() or size.x <= 2.0 or size.y <= 2.0:
		return
	var bounds: Rect2 = level.get("bounds", Rect2(Vector2.ZERO, Vector2(900.0, 900.0)))
	var padding := minf(size.x, size.y) * 0.055
	var scale := minf((size.x - padding * 2.0) / bounds.size.x, (size.y - padding * 2.0) / bounds.size.y)
	var offset := (size - bounds.size * scale) * 0.5 - bounds.position * scale
	draw_set_transform(offset, 0.0, Vector2(scale, scale))

	var segment_order: Array[int] = []
	for i in generated_segments.size():
		segment_order.append(i)
	segment_order.sort_custom(func(a: int, b: int) -> bool:
		return _polygon_area(generated_segments[a]["polygon"]) > _polygon_area(generated_segments[b]["polygon"])
	)

	for segment_index in segment_order:
		var segment: Dictionary = generated_segments[segment_index]
		var polygon: PackedVector2Array = segment["polygon"]
		var target: Color = segment["target_color"]
		draw_colored_polygon(polygon, Color(target.r, target.g, target.b, 0.25))

	for segment_index in segment_order:
		var segment: Dictionary = generated_segments[segment_index]
		var polygon: PackedVector2Array = segment["polygon"]
		var target: Color = segment["target_color"]
		var line_color := target.lerp(BeadPalette.INK, 0.58)
		var line_width := 4.0 / maxf(scale, 0.001)
		draw_polyline(_closed(polygon), line_color, line_width, true)
		for point in polygon:
			draw_circle(point, line_width * 0.5, line_color)

	for segment_index in segment_order:
		var segment: Dictionary = generated_segments[segment_index]
		var target: Color = segment["target_color"]
		for cell: Dictionary in segment["cells"]:
			var center: Vector2 = cell["pos"]
			CrystalLibrary.draw_crystal(self, target, center, preview_radius * 1.78, false)

	BeadDecor.draw_motif(self, String(level.get("motif", "none")), bounds, _phase)
	var ink: Array = level.get("ink", [])
	if not ink.is_empty():
		var ink_color: Color = level.get("ink_color", BeadPalette.INK)
		for raw_polygon: Variant in ink:
			var polygon: PackedVector2Array = raw_polygon
			if polygon.size() >= 3:
				draw_colored_polygon(polygon, ink_color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if locked:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.17, 0.23, 0.36, 0.16))


func _closed(polygon: PackedVector2Array) -> PackedVector2Array:
	var result := polygon.duplicate()
	if not result.is_empty():
		result.append(result[0])
	return result


static func _polygon_area(polygon: PackedVector2Array) -> float:
	var area := 0.0
	for i in polygon.size():
		var p1 := polygon[i]
		var p2 := polygon[(i + 1) % polygon.size()]
		area += p1.x * p2.y - p2.x * p1.y
	return absf(area * 0.5)


