class_name BeadTrayView
extends Control

## The buffer tray. Colours are kept grouped by the rules engine; this view draws
## one inset well per slot and one faceted crystal per collected bead.

signal tray_drag_started(color_index: int, count: int, slot_indices: Array[int])
signal tray_drag_moved(global_position: Vector2)
signal tray_drag_ended(global_position: Vector2, target_segment: int)

var state: BeadGameState
var bead_diameter_px: float = 30.0

var _dragging: bool = false
var _drag_color: int = -1
var _drag_slot_indices: Array[int] = []
var _drag_start_pos: Vector2 = Vector2.ZERO
var _drag_current_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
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
		
		var is_dragging := _dragging and _drag_slot_indices.has(index)
		if index < state.tray.size() and not is_dragging:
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


func _gui_input(event: InputEvent) -> void:
	if state == null:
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
	if _dragging or state == null:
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
	
	tray_drag_started.emit(color_index, count, _drag_slot_indices)
	queue_redraw()


func _handle_touch_move(local_position: Vector2) -> void:
	if not _dragging:
		return
	_drag_current_pos = local_position
	tray_drag_moved.emit(local_position)
	queue_redraw()


func _handle_touch_up(local_position: Vector2) -> void:
	if not _dragging:
		return
	var target_segment := _find_segment_at(local_position)
	tray_drag_ended.emit(local_position, target_segment)
	
	if target_segment >= 0:
		var target_color := state.get_segment_target(target_segment)
		if target_color == _drag_color and state.can_deposit(target_segment):
			var result := state.deposit_into_segment(target_segment)
			if not bool(result.get("ok", false)):
				_toast_show("Cannot deposit there.", BeadPalette.AMBER)
		else:
			_toast_show("Color does not match target segment.", BeadPalette.AMBER)
	else:
		_toast_show("Drop on a matching segment to pour.", BeadPalette.PAPER)
	
	_dragging = false
	_drag_color = -1
	_drag_slot_indices.clear()
	queue_redraw()


func _pick_slot(local_position: Vector2) -> int:
	if state == null:
		return -1
	var columns := maxi(1, int(state.level.get("tray_columns", 12)))
	var capacity := maxi(1, int(state.level.get("tray_capacity", 36)))
	var rows := int(ceil(float(capacity) / float(columns)))
	var cell_width := size.x / float(columns)
	var cell_height := size.y / float(rows)
	var col := int(local_position.x / cell_width)
	var row := int(local_position.y / cell_height)
	col = clampi(col, 0, columns - 1)
	row = clampi(row, 0, rows - 1)
	return row * columns + col


func _find_segment_at(local_position: Vector2) -> int:
	if state == null:
		return -1
	var global_pos := get_global_transform() * local_position
	var board = get_parent().get_parent().get_node_or_null("BeadBoardView")
	if board:
		var local := board.get_global_transform().affine_inverse() * global_pos
		return board._find_segment_at(local)
	return -1


func _toast_show(message: String, color: Color) -> void:
	var toast = get_parent().get_parent().get_node_or_null("ToastBanner")
	if toast:
		toast.show_message(message, 1.8, color)