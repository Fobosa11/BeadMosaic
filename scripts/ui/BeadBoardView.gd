class_name BeadBoardView
extends Control

## Custom-drawn puzzle board. The silhouette, the empty wells, the crystals and
## all flight/fall motion live in one lightweight CanvasItem. Nothing is
## instantiated per bead, which keeps the game comfortable on modest phones.

signal group_drag_started(segment_index: int, cell_index: int, group_cells: Array[int])
signal group_drag_moved(global_position: Vector2)
signal group_drag_ended(global_position: Vector2, target_segment: int)
signal segment_tapped(segment_index: int)

const FALL_DURATION := 0.34
const FLIGHT_DURATION := 0.46
const TAP_GUARD_MS := 70
const DRAG_SCALE := 1.15
const DRAG_Z_OFFSET := 100

var state: BeadGameState
var interactive: bool = true
var motion_enabled: bool = true

var _scale: float = 1.0
var _offset: Vector2 = Vector2.ZERO
var _bead_radius_px: float = 23.0
var _layout_bounds: Rect2 = Rect2()
var _visuals: Dictionary = {}
var _pulse: float = 0.0
var _last_pointer_ms: int = -1000
var _layout_ready: bool = false
var _segment_centers: Array[Vector2] = []
var _segment_order: Array[int] = []
var _victory_active: bool = false
var _victory_time: float = 0.0

# Drag state
var _dragging: bool = false
var _drag_group: Dictionary = {}
var _drag_start_pos: Vector2 = Vector2.ZERO
var _drag_current_pos: Vector2 = Vector2.ZERO
var _drag_segment: int = -1

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(_on_resized)
	set_process(true)
	queue_redraw()


func set_state(game_state: BeadGameState, animate: bool = false) -> void:
	state = game_state
	_layout_ready = false
	_update_layout()
	_rebuild_segment_data()
	_visuals.clear()
	_victory_active = false
	_victory_time = 0.0
	_dragging = false
	_drag_group.clear()
	if state == null:
		queue_redraw()
		return
	CrystalLibrary.prepare(state.palette)
	sync_from_state(animate)
	queue_redraw()


func set_interactive(value: bool) -> void:
	interactive = value
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if interactive else Control.CURSOR_ARROW


func _on_resized() -> void:
	_layout_ready = false
	_update_layout()
	_rebuild_segment_data()
	if state != null:
		_visuals.clear()
		sync_from_state(false)
	queue_redraw()


func _rebuild_segment_data() -> void:
	_segment_centers.clear()
	_segment_order.clear()
	if state == null:
		return
	for segment_index in state.segments.size():
		var segment: Dictionary = state.segments[segment_index]
		var sum := Vector2.ZERO
		var count := 0
		for cell: Dictionary in segment["cells"]:
			sum += cell["pos"]
			count += 1
		var center: Vector2
		if count > 0:
			center = sum / float(count)
		else:
			var polygon: PackedVector2Array = segment["polygon"]
			var bounds := Rect2(polygon[0], Vector2.ZERO)
			for point in polygon:
				bounds = bounds.expand(point)
			center = bounds.get_center()
		_segment_centers.append(_level_to_local(center))
		_segment_order.append(segment_index)
	_segment_order.sort_custom(func(a: int, b: int) -> bool:
		return _polygon_area(state.segments[a]["polygon"]) > _polygon_area(state.segments[b]["polygon"])
	)


func play_victory_settle() -> float:
	if not motion_enabled:
		return 0.0
	_victory_active = true
	_victory_time = 0.0
	set_process(true)
	queue_redraw()
	return 1.15


static func _polygon_area(polygon: PackedVector2Array) -> float:
	var area := 0.0
	for i in polygon.size():
		var p1 := polygon[i]
		var p2 := polygon[(i + 1) % polygon.size()]
		area += p1.x * p2.y - p2.x * p1.y
	return absf(area * 0.5)


func _update_layout() -> void:
	if state == null or state.level.is_empty():
		_layout_ready = false
		return
	var level: Dictionary = state.level
	var bounds: Rect2 = level.get("bounds", Rect2(Vector2(40.0, 40.0), Vector2(820.0, 820.0)))
	var content_size := Vector2(940.0, 980.0)
	var scale_value := minf(size.x / content_size.x, size.y / content_size.y)
	scale_value = maxf(0.2, scale_value)
	_scale = scale_value
	_offset = (size - bounds.size * _scale) * 0.5 - bounds.position * _scale
	_offset.y -= 12.0 * _scale
	_bead_radius_px = float(level.get("bead_radius", 23.0)) * _scale
	_layout_bounds = bounds
	_layout_ready = true


func _level_to_local(point: Vector2) -> Vector2:
	return point * _scale + _offset


func local_to_level(point: Vector2) -> Vector2:
	return (point - _offset) / maxf(_scale, 0.0001)


func cell_screen_position(segment_index: int, cell_index: int) -> Vector2:
	if state == null or segment_index < 0 or segment_index >= state.segments.size():
		return Vector2.ZERO
	var cells: Array = state.segments[segment_index]["cells"]
	if cell_index < 0 or cell_index >= cells.size():
		return Vector2.ZERO
	return _level_to_local(cells[cell_index]["pos"])


func bead_screen_position(bead_id: int) -> Vector2:
	if _visuals.has(bead_id):
		return _visuals[bead_id]["pos"]
	return Vector2.ZERO


func sync_from_state(
		animate: bool = true,
		spawn_positions: Dictionary = {},
		exit_positions: Dictionary = {}
	) -> void:
	if state == null:
		return
	if not _layout_ready:
		_update_layout()
	var should_animate := animate and motion_enabled
	var seen: Dictionary = {}
	for segment_index in state.segments.size():
		var cells: Array = state.segments[segment_index]["cells"]
		for cell_index in cells.size():
			var cell: Dictionary = cells[cell_index]
			var bead_id := int(cell.get("bead_id", -1))
			if bead_id < 0:
				continue
			seen[bead_id] = true
			var target := _level_to_local(cell["pos"])
			var color_idx := int(cell["color"])
			var color: Color = state.palette[color_idx] if color_idx >= 0 and color_idx < state.palette.size() else BeadPalette.PINK
			if _visuals.has(bead_id):
				var visual: Dictionary = _visuals[bead_id]
				visual["color"] = color
				visual["target_color"] = color
				visual["segment"] = segment_index
				if should_animate and visual["pos"].distance_to(target) > 0.25:
					var duration := FALL_DURATION + minf(0.12, absf(target.y - visual["pos"].y) * 0.00035)
					_start_motion(visual, target, duration, 0.0, 1.0, false, false)
				elif not should_animate:
					visual["pos"] = target
					visual["to"] = target
					visual["animating"] = false
					visual["scale"] = 1.0
			else:
				var start := target
				var has_spawn := spawn_positions.has(bead_id)
				if has_spawn:
					start = spawn_positions[bead_id]
				var fresh := {
					"id": bead_id,
					"color": color,
					"segment": segment_index,
					"pos": start,
					"to": target,
					"from": start,
					"elapsed": 0.0,
					"duration": 0.0,
					"delay": 0.0,
					"arc": 0.0,
					"scale": 0.25 if has_spawn else 0.72,
					"scale_from": 0.25 if has_spawn else 0.72,
					"scale_to": 1.0,
					"animating": false,
					"remove_when_done": false,
				}
				_visuals[bead_id] = fresh
				if should_animate:
					if has_spawn:
						_start_motion(fresh, target, FLIGHT_DURATION, 120.0 * _scale, 1.0, false, true)
					else:
						_start_motion(fresh, target, 0.22, 0.0, 1.0, false, true)
	var to_remove: Array[int] = []
	for bead_id: int in _visuals.keys():
		if seen.has(bead_id):
			continue
		var visual: Dictionary = _visuals[bead_id]
		if should_animate and exit_positions.has(bead_id):
			var destination: Vector2 = exit_positions[bead_id]
			visual["remove_when_done"] = true
			_start_motion(visual, destination, FLIGHT_DURATION * 0.86, -80.0 * _scale, 0.18, false, true)
		elif not should_animate or not visual["animating"] or not visual["remove_when_done"]:
			to_remove.append(bead_id)
	for bead_id in to_remove:
		_visuals.erase(bead_id)
	queue_redraw()
	set_process(true)


func _start_motion(
		visual: Dictionary,
		target: Vector2,
		duration: float,
		arc: float,
		scale_to: float,
		keep_position: bool = false,
		with_delay: bool = false
	) -> void:
	if not keep_position:
		visual["from"] = visual["pos"]
	else:
		visual["from"] = target
	visual["to"] = target
	visual["elapsed"] = 0.0
	visual["duration"] = maxf(0.05, duration)
	visual["arc"] = arc
	visual["scale_from"] = float(visual.get("scale", 1.0))
	visual["scale_to"] = scale_to
	visual["animating"] = true
	visual["delay"] = 0.0
	if with_delay:
		var vertical := absf(target.y - float(visual["from"].y))
		visual["delay"] = clampf(vertical * 0.0007, 0.0, 0.08)


func _process(delta: float) -> void:
	if state == null:
		return
	var any_animation := false
	var finished: Array[int] = []
	for bead_id: int in _visuals.keys():
		var visual: Dictionary = _visuals[bead_id]
		if not bool(visual["animating"]):
			continue
		if float(visual["delay"]) > 0.0:
			visual["delay"] = maxf(0.0, float(visual["delay"]) - delta)
			any_animation = true
			continue
		visual["elapsed"] = float(visual["elapsed"]) + delta
		var t := clampf(float(visual["elapsed"]) / float(visual["duration"]), 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - t, 3.0)
		var from: Vector2 = visual["from"]
		var target: Vector2 = visual["to"]
		if absf(float(visual["arc"])) > 0.1:
			var control := (from + target) * 0.5 + Vector2(0.0, float(visual["arc"]))
			visual["pos"] = _quadratic_bezier(from, control, target, eased)
		else:
			visual["pos"] = from.lerp(target, eased)
		visual["scale"] = lerpf(float(visual["scale_from"]), float(visual["scale_to"]), eased)
		any_animation = true
		if t >= 1.0:
			visual["animating"] = false
			visual["pos"] = target
			visual["scale"] = float(visual["scale_to"])
			if bool(visual["remove_when_done"]):
				finished.append(bead_id)
	for bead_id in finished:
		_visuals.erase(bead_id)
	if _victory_active:
		_victory_time += delta
		if _victory_time >= 1.15:
			_victory_active = false
			_victory_time = 0.0
		queue_redraw()
	elif any_animation or _has_deposit_highlight() or _dragging:
		_pulse += delta
		queue_redraw()


func _has_deposit_highlight() -> bool:
	if state == null or not interactive:
		return false
	for segment_index in state.segments.size():
		if state.can_deposit(segment_index):
			return true
	return false


func get_bead_diameter_px() -> float:
	return _bead_radius_px * HexGridGenerator.BEAD_DIAMETER_FACTOR


func _draw() -> void:
	if not _layout_ready:
		_update_layout()
	if state == null or not _layout_ready:
		return
	_draw_soft_floor()
	draw_set_transform(_offset, 0.0, Vector2(_scale, _scale))
	_draw_segment_fills()
	_draw_segment_outlines()
	_draw_empty_wells()
	BeadDecor.draw_motif(self, String(state.level.get("motif", "none")), _layout_bounds, _pulse)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_visuals()
	draw_set_transform(_offset, 0.0, Vector2(_scale, _scale))
	_draw_ink_details()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_soft_floor() -> void:
	var bounds: Rect2 = _layout_bounds
	var center := _level_to_local(Vector2(bounds.get_center().x, bounds.end.y + 24.0))
	var width := bounds.size.x * _scale * 0.36
	var height := 30.0 * _scale
	var points := PackedVector2Array()
	for i in 40:
		var angle := TAU * float(i) / 40.0
		points.append(center + Vector2(cos(angle) * width, sin(angle) * height))
	draw_colored_polygon(points, Color(0.14, 0.20, 0.33, 0.09))


func _draw_segment_fills() -> void:
	for segment_index in _segment_order:
		var polygon: PackedVector2Array = state.segments[segment_index]["polygon"]
		var color := state.get_segment_target_color(segment_index)
		var alpha := 0.24
		if interactive and state.can_deposit(segment_index):
			alpha = 0.34 + 0.05 * sin(_pulse * 3.4)
		draw_colored_polygon(polygon, Color(color.r, color.g, color.b, alpha))


func _draw_segment_outlines() -> void:
	var width := 5.0 / maxf(_scale, 0.001)
	for segment_index in _segment_order:
		var polygon: PackedVector2Array = state.segments[segment_index]["polygon"]
		var color := state.get_segment_target_color(segment_index)
		var line_color := color.lerp(BeadPalette.INK, 0.58)
		var closed := _closed(polygon)
		draw_polyline(closed, line_color, width, true)
		for point in polygon:
			draw_circle(point, width * 0.5, line_color)


func _draw_empty_wells() -> void:
	var bead_radius := float(state.level.get("bead_radius", 23.0))
	for segment_index in _segment_order:
		var color := state.get_segment_target_color(segment_index)
		var well_color := Color(color.r, color.g, color.b, 0.28)
		for cell: Dictionary in state.segments[segment_index]["cells"]:
			if int(cell.get("bead_id", -1)) >= 0:
				continue
			draw_circle(cell["pos"], bead_radius * 0.76, well_color)


func _draw_visuals() -> void:
	var order: Array[int] = []
	for bead_id: int in _visuals:
		order.append(bead_id)
	order.sort_custom(func(a: int, b: int) -> bool:
		var pa: Vector2 = _visuals[a]["pos"]
		var pb: Vector2 = _visuals[b]["pos"]
		return pa.y < pb.y
	)
	for bead_id in order:
		var visual: Dictionary = _visuals[bead_id]
		var scale_factor := float(visual.get("scale", 1.0))
		if scale_factor <= 0.02:
			continue
		var draw_position: Vector2 = visual["pos"]
		if _victory_active:
			var segment_index := int(visual.get("segment", 0))
			if segment_index >= 0 and segment_index < _segment_centers.size():
				var direction: Vector2 = draw_position - _segment_centers[segment_index]
				if direction.length() > 0.1:
					var delay := clampf(direction.length() / maxf(_bead_radius_px * 5.0, 1.0), 0.0, 0.22)
					var wave_t := clampf((_victory_time - delay) / 0.72, 0.0, 1.0)
					var wave := sin(wave_t * PI)
					draw_position += direction.normalized() * _bead_radius_px * 0.56 * wave
					scale_factor *= 1.0 + 0.11 * wave
		var diameter := get_bead_diameter_px() * scale_factor
		CrystalLibrary.draw_crystal(self, visual["color"], draw_position, diameter, true)


func _draw_ink_details() -> void:
	var ink: Array = state.level.get("ink", [])
	if ink.is_empty():
		return
	var ink_color: Color = state.level.get("ink_color", BeadPalette.INK)
	for raw_polygon: Variant in ink:
		var polygon: PackedVector2Array = raw_polygon
		if polygon.size() >= 3:
			draw_colored_polygon(polygon, ink_color)


func _gui_input(event: InputEvent) -> void:
	if not interactive:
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
	var now := Time.get_ticks_msec()
	if now - _last_pointer_ms < TAP_GUARD_MS:
		return
	_last_pointer_ms = now
	
	var hit := _pick_cell(local_position)
	if hit.has("segment"):
		var segment_index := int(hit["segment"])
		var cell_index := int(hit["cell"])
		_start_drag(segment_index, cell_index, local_position)
		return
	
	var level_point := local_to_level(local_position)
	for segment_index in state.segments.size():
		var polygon: PackedVector2Array = state.segments[segment_index]["polygon"]
		if Geometry2D.is_point_in_polygon(level_point, polygon) or _distance_to_polygon(level_point, polygon) <= 18.0:
			segment_tapped.emit(segment_index)
			return


func _handle_touch_move(local_position: Vector2) -> void:
	if not _dragging:
		return
	_drag_current_pos = local_position
	group_drag_moved.emit(local_position)
	queue_redraw()


func _handle_touch_up(local_position: Vector2) -> void:
	if not _dragging:
		return
	var target_segment := _find_segment_at(local_position)
	group_drag_ended.emit(local_position, target_segment)
	_end_drag(target_segment, local_position)


func _start_drag(segment_index: int, cell_index: int, start_pos: Vector2) -> void:
	if state == null:
		return
	var cells: Array = state.segments[segment_index]["cells"]
	if cell_index < 0 or cell_index >= cells.size():
		return
	var cell: Dictionary = cells[cell_index]
	if int(cell.get("bead_id", -1)) < 0:
		return
	
	var color := int(cell["color"])
	var group := FloodFill.connected_group(cells, cell_index)
	if group.is_empty():
		return
	
	_dragging = true
	_drag_segment = segment_index
	_drag_start_pos = start_pos
	_drag_current_pos = start_pos
	
	_drag_group = {
		"segment": segment_index,
		"cells": group,
		"color": color,
		"bead_ids": [],
		"start_positions": {},
	}
	
	for idx in group:
		var chosen: Dictionary = cells[idx]
		var bead_id := int(chosen["bead_id"])
		_drag_group["bead_ids"].append(bead_id)
		_drag_group["start_positions"][bead_id] = _level_to_local(chosen["pos"])
	
	for bead_id in _drag_group["bead_ids"]:
		if _visuals.has(bead_id):
			_visuals[bead_id]["dragging"] = true
			_visuals[bead_id]["drag_offset"] = Vector2.ZERO
	
	group_drag_started.emit(segment_index, cell_index, group)
	queue_redraw()


func _end_drag(target_segment: int, release_pos: Vector2) -> void:
	if not _dragging or _drag_group.is_empty():
		_dragging = false
		_drag_group.clear()
		_drag_segment = -1
		queue_redraw()
		return
	
	var source_segment := int(_drag_group["segment"])
	var color := int(_drag_group["color"])
	var bead_ids: Array = _drag_group["bead_ids"]
	
	if target_segment >= 0 and target_segment != source_segment:
		var target_color := state.get_segment_target(target_segment)
		if target_color == color and state.can_deposit(target_segment):
			var empty_count := state.empty_count(target_segment)
			var tray_free := state.free_tray_space()
			var to_place := min(empty_count, bead_ids.size())
			var overflow := bead_ids.size() - to_place
			
			var source_global := _board_local_from_global(release_pos)
			
			var result := state.deposit_into_segment(target_segment)
			if bool(result.get("ok", false)):
				var spawn_positions := {}
				var i := 0
				for entry: Dictionary in result.get("added", []):
					if i < to_place:
						var id := int(entry["bead_id"])
						spawn_positions[id] = source_global
						i += 1
				_board.sync_from_state(true, spawn_positions, {})
				
				if overflow > 0 and tray_free >= overflow:
					for j in range(to_place, bead_ids.size()):
						var id := bead_ids[j]
						if _visuals.has(id):
							var tray_center := _tray_center_local()
							_visuals[id]["remove_when_done"] = true
							_start_motion(_visuals[id], tray_center, FLIGHT_DURATION * 0.86, -80.0 * _scale, 0.18, false, true)
				elif overflow > 0:
					_return_group_to_origin()
					_toast_show("No space in buffer for extra crystals.", BeadPalette.AMBER)
					_dragging = false
					_drag_group.clear()
					_drag_segment = -1
					queue_redraw()
					return
			else:
				_return_group_to_origin()
				_dragging = false
				_drag_group.clear()
				_drag_segment = -1
				queue_redraw()
				return
		else:
			_return_group_to_origin()
	else:
		_return_group_to_origin()
	
	_dragging = false
	_drag_group.clear()
	_drag_segment = -1
	queue_redraw()


func _return_group_to_origin() -> void:
	var spawn_positions := {}
	for bead_id: int in _drag_group["bead_ids"]:
		if _drag_group["start_positions"].has(bead_id):
			spawn_positions[bead_id] = _drag_group["start_positions"][bead_id]
		if _visuals.has(bead_id):
			_visuals[bead_id]["dragging"] = false
	_board.sync_from_state(true, spawn_positions, {})


func _find_segment_at(local_position: Vector2) -> int:
	if state == null:
		return -1
	var level_point := local_to_level(local_position)
	for segment_index in state.segments.size():
		var polygon: PackedVector2Array = state.segments[segment_index]["polygon"]
		if Geometry2D.is_point_in_polygon(level_point, polygon) or _distance_to_polygon(level_point, polygon) <= 18.0:
			return segment_index
	return -1


func _tray_center_local() -> Vector2:
	if not is_instance_valid(get_parent()):
		return Vector2(504.0, 760.0)
	var tray_node = get_parent().get_node_or_null("TrayPanel/BeadTrayView")
	if tray_node:
		var global_center := tray_node.get_global_rect().get_center()
		return _board_local_from_global(global_center)
	return Vector2(504.0, 1420.0)


func _board_local_from_global(global_point: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * global_point


func _pick_cell(local_position: Vector2) -> Dictionary:
	var best := {}
	var best_distance := _bead_radius_px * 1.12
	for segment_index in state.segments.size():
		var cells: Array = state.segments[segment_index]["cells"]
		for cell_index in cells.size():
			if int(cells[cell_index].get("bead_id", -1)) < 0:
				continue
			var center := _level_to_local(cells[cell_index]["pos"])
			var distance := center.distance_to(local_position)
			if distance <= best_distance:
				best_distance = distance
				best = {"segment": segment_index, "cell": cell_index}
	return best


func _closed(polygon: PackedVector2Array) -> PackedVector2Array:
	var result := polygon.duplicate()
	if not result.is_empty():
		result.append(result[0])
	return result


func _distance_to_polygon(point: Vector2, polygon: PackedVector2Array) -> float:
	var best := INF
	for i in polygon.size():
		var closest := Geometry2D.get_closest_point_to_segment(point, polygon[i], polygon[(i + 1) % polygon.size()])
		best = minf(best, point.distance_to(closest))
	return best


static func _quadratic_bezier(a: Vector2, control: Vector2, b: Vector2, t: float) -> Vector2:
	var omt := 1.0 - t
	return a * omt * omt + control * 2.0 * omt * t + b * t * t