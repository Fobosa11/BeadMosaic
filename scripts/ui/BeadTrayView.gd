class_name BeadTrayView
extends Control

## The buffer tray. Colours are kept grouped by the rules engine; this view draws
## one inset well per slot and one faceted crystal per collected bead.

var state: BeadGameState
var bead_diameter_px: float = 30.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func set_state(game_state: BeadGameState) -> void:
	state = game_state
	queue_redraw()


func set_bead_diameter_px(value: float) -> void:
	bead_diameter_px = maxf(12.0, value)
	queue_redraw()


func _draw() -> void:
	if state == null or size.x < 2.0 or size.y < 2.0:
		return
	var columns := maxi(1, int(state.level.get("tray_columns", 12)))
	var capacity := maxi(1, int(state.level.get("tray_capacity", 36)))
	var rows := int(ceil(float(capacity) / float(columns)))
	var cell_width := size.x / float(columns)
	var cell_height := size.y / float(rows)
	var diameter := minf(cell_width * 0.74, cell_height * 0.80)
	var radius := diameter * 0.5
	for index in capacity:
		var row := index / columns
		var column := index % columns
		var center := Vector2(
			(column + 0.5) * cell_width,
			(row + 0.5) * cell_height
		)
		var well_color := Color(0.80, 0.86, 0.97, 0.62)
		draw_circle(center + Vector2(0.0, 2.0), radius, Color(0.18, 0.25, 0.39, 0.06))
		draw_circle(center, radius, well_color)
		draw_arc(center, radius, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.72), 2.0, true)
		draw_arc(center, radius * 0.86, PI * 0.1, PI * 0.7, 12, Color(0.38, 0.48, 0.66, 0.10), 2.0, true)
		if index < state.tray.size():
			var color_index := int(state.tray[index])
			if color_index >= 0 and color_index < state.palette.size():
				var crystal_size := minf(bead_diameter_px, diameter * 1.08)
				CrystalLibrary.draw_crystal(self, state.palette[color_index], center, crystal_size, false)


func slot_local_position(index: int) -> Vector2:
	var columns := maxi(1, int(state.level.get("tray_columns", 12))) if state != null else 12
	var capacity := maxi(1, int(state.level.get("tray_capacity", 36))) if state != null else 36
	var rows := int(ceil(float(capacity) / float(columns)))
	var cell_width := size.x / float(columns)
	var cell_height := size.y / float(rows)
	var row := index / columns
	var column := index % columns
	return Vector2((column + 0.5) * cell_width, (row + 0.5) * cell_height)


func slot_global_position(index: int) -> Vector2:
	return get_global_transform() * slot_local_position(index)


func color_center_local(color_index: int) -> Vector2:
	if state == null:
		return size * 0.5
	var total := Vector2.ZERO
	var count := 0
	for i in state.tray.size():
		if int(state.tray[i]) == color_index:
			total += slot_local_position(i)
			count += 1
	if count == 0:
		return size * 0.5
	return total / float(count)


func color_center_global(color_index: int) -> Vector2:
	return get_global_transform() * color_center_local(color_index)
