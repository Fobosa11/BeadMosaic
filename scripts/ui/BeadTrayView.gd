class_name BeadTrayView
extends Control

## The buffer tray. Colours are kept grouped by the rules engine; this view draws
## one inset well per slot and one faceted crystal per collected bead.

signal tray_drag_started(color_index: int, count: int, slot_indices: Array[int])
signal tray_drag_moved(global_position: Vector2)
signal tray_drag_ended(global_position: Vector2, target_segment: int)

var state: BeadGameState
var board_view: BeadBoardView
var interactive: bool = true
var bead_diameter_px: float = 30.0

var _dragging: bool = false
var _drag_color: int = -1
var _drag_slot_indices: Array[int] = []
var _drag_start_pos: Vector2 = Vector2.ZERO
var _drag_current_pos: Vector2 = Vector2.ZERO
var _drag_activated: bool = false

const DRAG_THRESHOLD := 10.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(queue_redraw)


func set_state(game_state: BeadGameState) -> void:
	state = game_state
	queue_redraw()


func set_board_view(view: BeadBoardView) -> void:
	board_view = view


func set_interactive(value: bool) -> void:
	interactive = value
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if value else Control.CURSOR_ARROW


func set_bead_diameter_px(value: float) -> void:
	bead_diameter_px = maxf(12.0, value)
	queue_redraw()


func _draw() -> void:
	if state == null or size.x < 2.0 or size.y < 2.0:
		return
	var columns := maxi(1, int(state.level.get("tray_columns", 15)))
	var capacity := maxi(1, int(state.level.get("tray_capacity", 60)))
	var rows := int(ceil(float(capacity) / float(columns)))
	var cell_width := size.x / float(columns)
	var cell_height := size.y / float(rows)
	var diameter := minf(cell_width * 0.90, cell_height * 0.88)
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
		
		var is_dragging := _drag_activated and _drag_slot_indices.has(index)
		if index < state.tray.size() and not is_dragging:
			var color_index := int(state.tray[index])
			if color_index >= 0 and color_index < state.palette.size():
				var crystal_size := minf(74.0, diameter)
				CrystalLibrary.draw_crystal(self, state.palette[color_index], center, crystal_size, false)
		elif index < state.tray.size() and is_dragging:
			var color_index := int(state.tray[index])
			if color_index >= 0 and color_index < state.palette.size():
				var offset := _drag_current_pos - _drag_start_pos
				var crystal_size := minf(74.0, diameter)
				CrystalLibrary.draw_crystal(self, state.palette[color_index], center + offset, crystal_size, false)


func slot_local_position(index: int) -> Vector2:
	var columns := maxi(1, int(state.level.get("tray_columns", 15))) if state != null else 15
	var capacity := maxi(1, int(state.level.get("tray_capacity", 60))) if state != null else 60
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


func _gui_input(event: InputEvent) -> void:
	if state == null or not interactive:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_handle_touch_down(touch.position)
		elif _dragging:
			_handle_touch_up(touch.position)
		accept_event()
	elif event is InputEventScreenDrag:
		if _dragging:
			_handle_touch_move(event.position)
		accept_event()
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			if mouse.pressed:
				_handle_touch_down(mouse.position)
			elif _dragging:
				_handle_touch_up(mouse.position)
			accept_event()
	elif event is InputEventMouseMotion:
		if _dragging:
			_handle_touch_move(event.position)
			accept_event()


func _handle_touch_down(local_position: Vector2) -> void:
	if _dragging or state == null or not interactive:
		return
	var slot_idx := _pick_slot(local_position)
	if slot_idx < 0 or slot_idx >= state.tray.size():
		return
	var color_index := int(state.tray[slot_idx])
	if color_index < 0 or color_index >= state.palette.size():
		return
	
	var count := 0
	_drag_slot_indices.clear()
	for i in state.tray.size():
		if int(state.tray[i]) == color_index:
			_drag_slot_indices.append(i)
			count += 1
	
	if count == 0:
		return
	
	_dragging = true
	_drag_color = color_index
	_drag_start_pos = local_position
	_drag_current_pos = local_position
	_drag_activated = false
	
	tray_drag_started.emit(color_index, count, _drag_slot_indices)
	queue_redraw()


func _handle_touch_move(local_position: Vector2) -> void:
	if not _dragging:
		return
	_drag_current_pos = local_position
	if not _drag_activated and _drag_current_pos.distance_to(_drag_start_pos) >= DRAG_THRESHOLD:
		_drag_activated = true
	if _drag_activated:
		tray_drag_moved.emit(get_global_transform() * local_position)
		queue_redraw()


func _handle_touch_up(local_position: Vector2) -> void:
	if not _dragging:
		return
	_handle_touch_move(local_position)
	var global_position := get_global_transform() * local_position
	var target_segment := _find_segment_at_global(global_position)
	tray_drag_ended.emit(global_position, target_segment)
	
	_dragging = false
	_drag_activated = false
	_drag_color = -1
	_drag_slot_indices.clear()
	queue_redraw()


func _pick_slot(local_position: Vector2) -> int:
	if state == null:
		return -1
	var columns := maxi(1, int(state.level.get("tray_columns", 15)))
	var capacity := maxi(1, int(state.level.get("tray_capacity", 60)))
	var rows := int(ceil(float(capacity) / float(columns)))
	var cell_width := size.x / float(columns)
	var cell_height := size.y / float(rows)
	if local_position.x < 0.0 or local_position.y < 0.0 or local_position.x >= size.x or local_position.y >= size.y:
		return -1
	var col := int(local_position.x / cell_width)
	var row := int(local_position.y / cell_height)
	return row * columns + col


func _find_segment_at_global(global_position: Vector2) -> int:
	if state == null or not is_instance_valid(board_view):
		return -1
	var board_position: Vector2 = board_view.get_global_transform().affine_inverse() * global_position
	return board_view._find_segment_at(board_position)