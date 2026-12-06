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

	for segment_index in generated_segments.size():
		var segment: Dictionary = generated_segments[segment_index]
		var polygon: PackedVector2Array = segment["polygon"]
		var target: Color = segment["target_color"]
		var shadow_polygon := PackedVector2Array()
		for point in polygon:
			shadow_polygon.append(point + Vector2(0.0, 11.0))
		draw_colored_polygon(shadow_polygon, Color(0.16, 0.22, 0.36, 0.10))
		draw_colored_polygon(polygon, BeadPalette.white_mix(target, 0.55))
		draw_polyline(_closed(polygon), BeadPalette.alpha(target, 0.85), 22.0, true)
		draw_polyline(_closed(polygon), BeadPalette.INK, 9.0, true)

		for cell: Dictionary in segment["cells"]:
			var radius := preview_radius * 0.84
			var center: Vector2 = cell["pos"]
			CrystalLibrary.draw_crystal(self, target, center, radius * 2.18, false)

	BeadDecor.draw_motif(self, String(level.get("motif", "none")), bounds, _phase)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if locked:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.17, 0.23, 0.36, 0.16))


func _closed(polygon: PackedVector2Array) -> PackedVector2Array:
	var result := polygon.duplicate()
	if not result.is_empty():
		result.append(result[0])
	return result


