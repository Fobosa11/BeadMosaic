class_name CrystalFieldRenderer
extends Node2D

## Draws the settled board crystals once per grid change; drag and flight
## crystals are excluded and drawn by BeadBoardView instead.

var state: BeadGameState
var board_scale: float = 1.0
var board_offset: Vector2 = Vector2.ZERO
var bead_diameter: float = 0.0
var excluded_bead_ids: Dictionary = {}


func configure(
		game_state: BeadGameState,
		scale_value: float,
		offset_value: Vector2,
		diameter: float,
		excluded_ids: Dictionary
	) -> void:
	state = game_state
	board_scale = scale_value
	board_offset = offset_value
	bead_diameter = diameter
	excluded_bead_ids = excluded_ids.duplicate()
	queue_redraw()


func _draw() -> void:
	if state == null:
		return
	var half_size := Vector2.ONE * bead_diameter * 0.5
	var well_radius := float(state.level.get("bead_radius", 23.0)) * board_scale * 0.76
	for segment in state.segments:
		var target_color: Color = segment["target_color"]
		var well_color := Color(target_color.r, target_color.g, target_color.b, 0.22)
		for cell: Dictionary in segment["cells"]:
			var bead_id := int(cell.get("bead_id", -1))
			var color_index := int(cell.get("color", -1))
			var center: Vector2 = cell["pos"] * board_scale + board_offset
			if bead_id < 0:
				draw_circle(center, well_radius, well_color)
				continue
			if excluded_bead_ids.has(bead_id):
				continue
			if color_index < 0 or color_index >= state.palette.size():
				continue
			var color: Color = state.palette[color_index]
			var texture := CrystalLibrary.get_texture(color)
			draw_texture_rect(texture, Rect2(center - half_size, half_size * 2.0), false)
