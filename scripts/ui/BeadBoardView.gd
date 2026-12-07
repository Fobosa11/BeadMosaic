class_name BeadBoardView
extends Control

## Custom-drawn puzzle board. Settled crystals live in one cached field renderer;
## only active drags and flights are drawn here.

signal group_drag_started(segment_index: int, cell_index: int, group_cells: Array[int])
signal group_drag_moved(global_position: Vector2)
signal group_drag_ended(global_position: Vector2, target_segment: int)

const FALL_DURATION := 0.34
const FLIGHT_DURATION := 0.46
const DRAG_THRESHOLD := 10.0
const DRAG_SCALE := 1.15
const DRAG_Z_OFFSET := 100
const ZOOM_MIN := 1.0
const ZOOM_MAX := 3.0
const ZOOM_STEP := 1.12
const DOUBLE_TAP_MS := 280
const VIEW_MARGIN_FACTOR := 0.18

var state: BeadGameState
var interactive: bool = true
var motion_enabled: bool = true

var _scale: float = 1.0
var _offset: Vector2 = Vector2.ZERO
var _bead_radius_px: float = 23.0
var _layout_bounds: Rect2 = Rect2()
var _visuals: Dictionary = {}
var _field_snapshot: Dictionary = {}
var _field_renderer: CrystalFieldRenderer
var _pulse: float = 0.0
var _layout_ready: bool = false
var _segment_centers: Array[Vector2] = []
var _segment_order: Array[int] = []
var _segment_rects: Array[Rect2] = []
var _cell_rects: Array = []
var _depositable_segments: Dictionary = {}
var _victory_active: bool = false
var _victory_time: float = 0.0

# Drag state
var _dragging: bool = false
var _drag_group: Dictionary = {}
var _drag_start_pos: Vector2 = Vector2.ZERO
var _drag_current_pos: Vector2 = Vector2.ZERO
var _drag_segment: int = -1
var _drag_activated: bool = false
var _drop_preview_segment: int = -1
var _drop_preview_color: int = -1

# View transform: pinch zoom and two-finger pan on top of the fitted layout.
var _zoom: float = 1.0
var _pan: Vector2 = Vector2.ZERO
var _base_scale: float = 1.0
var _base_offset: Vector2 = Vector2.ZERO
var _touches: Dictionary = {}
var _pinching: bool = false
var _pinch_spread: float = 0.0
var _pinch_zoom: float = 1.0
var _pinch_mid: Vector2 = Vector2.ZERO
var _suppress_touch: bool = false
var _last_empty_tap_ms: int = -1000

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(_on_resized)
	_field_renderer = CrystalFieldRenderer.new()
	_field_renderer.z_index = -1
	add_child(_field_renderer)
	set_process(false)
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
	_drag_activated = false
	_drag_group.clear()
	_field_snapshot.clear()
	if state == null:
		_refresh_field_renderer()
		queue_redraw()
		return
	CrystalLibrary.prepare(state.palette)
	sync_from_state(animate)
	queue_redraw()


func set_interactive(value: bool) -> void:
	interactive = value
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if interactive else Control.CURSOR_ARROW
	_refresh_deposit_cache()
	queue_redraw()


func set_drop_preview(color_index: int, global_position: Vector2) -> void:
	_drop_preview_color = color_index
	_drop_preview_segment = _find_segment_at(get_global_transform().affine_inverse() * global_position)
	queue_redraw()


func clear_drop_preview() -> void:
	_drop_preview_segment = -1
	_drop_preview_color = -1
	queue_redraw()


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
	_segment_rects.clear()
	_cell_rects.clear()
	if state == null:
		return
	for segment_index in state.segments.size():
		var segment: Dictionary = state.segments[segment_index]
		_segment_rects.append(segment.get("bounds", HexGridGenerator._bounds_of(segment["polygon"])))
		var sum := Vector2.ZERO
		var count := 0
		var cell_rects: Array[Rect2] = []
		for cell: Dictionary in segment["cells"]:
			sum += cell["pos"]
			count += 1
			cell_rects.append(cell.get("rect", Rect2(cell["pos"], Vector2.ZERO)))
		_cell_rects.append(cell_rects)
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
	for segment_index in state.segments.size():
		for cell: Dictionary in state.segments[segment_index]["cells"]:
			var bead_id := int(cell.get("bead_id", -1))
			if bead_id < 0:
				continue
			var color_index := int(cell.get("color", -1))
			if color_index < 0 or color_index >= state.palette.size():
				continue
			var visual := _new_visual(
				bead_id,
				state.palette[color_index],
				segment_index,
				_level_to_local(cell["pos"])
			)
			_visuals[bead_id] = visual
	_victory_active = true
	_victory_time = 0.0
	_refresh_field_renderer()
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
	_base_scale = maxf(0.2, minf(size.x / content_size.x, size.y / content_size.y))
	_base_offset = (size - bounds.size * _base_scale) * 0.5 - bounds.position * _base_scale
	_base_offset.y -= 12.0 * _base_scale
	_layout_bounds = bounds
	_layout_ready = true
	_apply_view_transform()


## Recomputes the level -> local transform from the fitted layout plus the
## current zoom and pan. Everything else (picking, drawing, hit testing) reads
## _scale/_offset, so one call keeps them consistent.
func _apply_view_transform() -> void:
	if not _layout_ready or state == null:
		return
	_clamp_pan()
	_scale = _base_scale * _zoom
	var center := size * 0.5
	_offset = center + (_base_offset - center) * _zoom + _pan
	_bead_radius_px = float(state.level.get("bead_radius", 23.0)) * _scale
	if not _dragging and not _visuals.is_empty():
		# Active flights belong to the previous transform; settled crystals are
		# redrawn by the field renderer at the new scale.
		_visuals.clear()
	_update_clip()
	_refresh_field_renderer()
	queue_redraw()


## Zoomed artwork must not spill over the HUD and the buffer, but a dragged
## cluster and a flight to the tray have to be visible outside the board rect.
func _update_clip() -> void:
	clip_contents = _zoom > ZOOM_MIN + 0.001 and not _dragging and _visuals.is_empty()


func _clamp_pan() -> void:
	if not _layout_ready:
		_pan = Vector2.ZERO
		return
	var zoomed_scale := _base_scale * _zoom
	var center := size * 0.5
	var base := center + (_base_offset - center) * _zoom
	var art_position := _layout_bounds.position * zoomed_scale + base
	var art_size := _layout_bounds.size * zoomed_scale
	var margin := minf(size.x, size.y) * VIEW_MARGIN_FACTOR
	var min_dx := margin - (art_position.x + art_size.x)
	var max_dx := (size.x - margin) - art_position.x
	var min_dy := margin - (art_position.y + art_size.y)
	var max_dy := (size.y - margin) - art_position.y
	if min_dx > max_dx:
		var mid_x := (min_dx + max_dx) * 0.5
		min_dx = mid_x
		max_dx = mid_x
	if min_dy > max_dy:
		var mid_y := (min_dy + max_dy) * 0.5
		min_dy = mid_y
		max_dy = mid_y
	_pan.x = clampf(_pan.x, min_dx, max_dx)
	_pan.y = clampf(_pan.y, min_dy, max_dy)


## Zooms so the level point under focus_local stays under the finger.
func _zoom_about(target_zoom: float, focus_local: Vector2) -> void:
	if state == null or not _layout_ready:
		return
	var clamped := clampf(target_zoom, ZOOM_MIN, ZOOM_MAX)
	if absf(clamped - _zoom) < 0.0005:
		return
	var level_point := local_to_level(focus_local)
	_zoom = clamped
	_apply_view_transform()
	var moved := _level_to_local(level_point)
	_pan += focus_local - moved
	_apply_view_transform()


func reset_view() -> void:
	_zoom = ZOOM_MIN
	_pan = Vector2.ZERO
	_apply_view_transform()


func view_zoom() -> float:
	return _zoom


func view_pan() -> Vector2:
	return _pan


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
	var next_snapshot: Dictionary = {}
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
			next_snapshot[bead_id] = {
				"pos": target,
				"color": color,
				"segment": segment_index,
			}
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
				continue
			var had_previous := _field_snapshot.has(bead_id)
			var has_spawn := spawn_positions.has(bead_id)
			if not should_animate or (not has_spawn and not had_previous):
				continue
			var start := target
			if has_spawn:
				start = spawn_positions[bead_id]
			else:
				start = _field_snapshot[bead_id]["pos"]
			if start.distance_to(target) <= 0.25 and not has_spawn:
				continue
			var fresh := _new_visual(bead_id, color, segment_index, start)
			fresh["scale"] = 0.25 if has_spawn else 1.0
			fresh["scale_from"] = float(fresh["scale"])
			_visuals[bead_id] = fresh
			_start_motion(
				fresh,
				target,
				FLIGHT_DURATION if has_spawn else FALL_DURATION,
				120.0 * _scale if has_spawn else 0.0,
				1.0,
				false,
				has_spawn
			)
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
	_field_snapshot = next_snapshot
	_refresh_deposit_cache()
	_refresh_field_renderer()
	queue_redraw()
	set_process(_victory_active or not _visuals.is_empty())


func _new_visual(bead_id: int, color: Color, segment_index: int, position: Vector2) -> Dictionary:
	return {
		"id": bead_id,
		"color": color,
		"segment": segment_index,
		"pos": position,
		"to": position,
		"from": position,
		"elapsed": 0.0,
		"duration": 0.0,
		"delay": 0.0,
		"arc": 0.0,
		"scale": 1.0,
		"scale_from": 1.0,
		"scale_to": 1.0,
		"animating": false,
		"remove_when_done": false,
	}


func _refresh_field_renderer() -> void:
	if not is_instance_valid(_field_renderer):
		return
	# Drop visuals that are neither being dragged nor flying: they are plain
	# settled crystals now, and the cached layer owns them.
	if not _victory_active:
		var stale: Array[int] = []
		for bead_id: int in _visuals:
			var visual: Dictionary = _visuals[bead_id]
			if bool(visual.get("dragging", false)) or bool(visual.get("animating", false)):
				continue
			stale.append(bead_id)
		for bead_id in stale:
			_visuals.erase(bead_id)
	var excluded: Dictionary = {}
	for bead_id: int in _visuals:
		var visual: Dictionary = _visuals[bead_id]
		if _victory_active or bool(visual.get("dragging", false)) or bool(visual.get("animating", false)):
			excluded[bead_id] = true
	_field_renderer.configure(state, _scale, _offset, get_bead_diameter_px(), excluded)


func _has_animations() -> bool:
	for visual: Dictionary in _visuals.values():
		if bool(visual.get("animating", false)):
			return true
	return false


func _refresh_deposit_cache() -> void:
	_depositable_segments.clear()
	if state == null or not interactive:
		return
	for segment_index in state.segments.size():
		if state.can_deposit(segment_index):
			_depositable_segments[segment_index] = true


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
	if not finished.is_empty():
		_refresh_field_renderer()
	# Settled visuals carry no extra information: the cached layer draws those
	# crystals. Sweeping them here guarantees a cancelled gesture can never
	# leave a cluster stranded and invisible.
	if not _victory_active:
		var stale: Array[int] = []
		for bead_id: int in _visuals:
			var settled: Dictionary = _visuals[bead_id]
			if bool(settled.get("dragging", false)) or bool(settled.get("animating", false)):
				continue
			stale.append(bead_id)
		if not stale.is_empty():
			for bead_id in stale:
				_visuals.erase(bead_id)
			_refresh_field_renderer()
	if _victory_active:
		_victory_time += delta
		if _victory_time >= 1.15:
			_victory_active = false
			_victory_time = 0.0
			_visuals.clear()
			_refresh_field_renderer()
		queue_redraw()
	elif any_animation:
		_pulse += delta
		queue_redraw()
	else:
		set_process(false)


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
	BeadDecor.draw_motif(self, String(state.level.get("motif", "none")), _layout_bounds, _pulse)
	draw_set_transform(_offset, 0.0, Vector2(_scale, _scale))
	_draw_ink_details()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_visuals()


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
		var alpha := 0.14 if _depositable_segments.has(segment_index) else 0.10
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
		if segment_index == _drop_preview_segment and _drop_preview_color == state.get_segment_target(segment_index):
			var glow := Color(color.r, color.g, color.b, 0.95)
			draw_polyline(closed, glow, width * 1.8, true)


func _draw_visuals() -> void:
	var order: Array[int] = []
	for bead_id: int in _visuals:
		order.append(bead_id)
	order.sort_custom(func(a: int, b: int) -> bool:
		var a_dragging := bool(_visuals[a].get("dragging", false))
		var b_dragging := bool(_visuals[b].get("dragging", false))
		if a_dragging != b_dragging:
			return not a_dragging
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
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_touches[touch.index] = touch.position
			if _touches.size() >= 2:
				_begin_pinch()
			elif interactive and not _pinching and not _suppress_touch:
				_handle_touch_down(touch.position)
		else:
			_touches.erase(touch.index)
			if _pinching:
				if _touches.size() < 2:
					_pinching = false
			elif _dragging and not _suppress_touch:
				_handle_touch_up(touch.position)
			if _touches.is_empty():
				_suppress_touch = false
		accept_event()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _touches.has(drag.index):
			_touches[drag.index] = drag.position
		if _pinching:
			_update_pinch()
		elif _dragging and not _suppress_touch:
			_handle_touch_move(drag.position)
		accept_event()
	elif event is InputEventMagnifyGesture:
		var magnify := event as InputEventMagnifyGesture
		_zoom_about(_zoom * magnify.factor, magnify.position)
		accept_event()
	elif event is InputEventPanGesture:
		if _zoom > ZOOM_MIN + 0.001:
			_pan -= (event as InputEventPanGesture).delta * 24.0
			_apply_view_transform()
		accept_event()
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			var was_dragging := _dragging
			if mouse.pressed and interactive and not _pinching and not _suppress_touch:
				_handle_touch_down(mouse.position)
			elif was_dragging and not _suppress_touch:
				_handle_touch_up(mouse.position)
			if mouse.pressed or was_dragging:
				accept_event()
		elif mouse.pressed and (mouse.button_index == MOUSE_BUTTON_WHEEL_UP or mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var factor := ZOOM_STEP if mouse.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP
			_zoom_about(_zoom * factor, mouse.position)
			accept_event()
	elif event is InputEventMouseMotion:
		if _dragging and not _suppress_touch:
			_handle_touch_move(event.position)
			accept_event()


func _touch_points() -> Array[Vector2]:
	var points: Array[Vector2] = []
	for index: int in _touches:
		points.append(_touches[index])
	return points


func _begin_pinch() -> void:
	var points := _touch_points()
	if points.size() < 2:
		return
	# A second finger always converts the gesture into camera work: whatever
	# cluster was being lifted flies home instead of being dropped.
	if _dragging:
		group_drag_ended.emit(get_global_transform() * _drag_current_pos, -1)
		_end_drag(-1, _drag_current_pos)
	_pinching = true
	_suppress_touch = true
	_pinch_spread = maxf(1.0, points[0].distance_to(points[1]))
	_pinch_zoom = _zoom
	_pinch_mid = (points[0] + points[1]) * 0.5


func _update_pinch() -> void:
	var points := _touch_points()
	if points.size() < 2 or _pinch_spread <= 1.0:
		return
	var spread := points[0].distance_to(points[1])
	var mid := (points[0] + points[1]) * 0.5
	var ratio := spread / _pinch_spread
	if absf(ratio - 1.0) > 0.002:
		_zoom_about(_pinch_zoom * ratio, mid)
	if mid.distance_to(_pinch_mid) > 0.5 and _zoom > ZOOM_MIN + 0.001:
		_pan += mid - _pinch_mid
		_pinch_mid = mid
		_apply_view_transform()


func _handle_touch_down(local_position: Vector2) -> void:
	if _dragging or state == null:
		return
	var hit := _pick_cell(local_position)
	if hit.has("segment"):
		var segment_index := int(hit["segment"])
		var cell_index := int(hit["cell"])
		_start_drag(segment_index, cell_index, local_position)
		return
	# Double tap on empty space snaps the view back to the fitted scale.
	var now := Time.get_ticks_msec()
	if now - _last_empty_tap_ms <= DOUBLE_TAP_MS:
		_last_empty_tap_ms = -1000
		reset_view()
		return
	_last_empty_tap_ms = now


func _handle_touch_move(local_position: Vector2) -> void:
	if not _dragging:
		return
	_drag_current_pos = local_position
	if not _drag_activated and _drag_current_pos.distance_to(_drag_start_pos) >= DRAG_THRESHOLD:
		_drag_activated = true
		var cells: Array = state.segments[_drag_segment]["cells"]
		for cell_index: int in _drag_group["cells"]:
			var cell: Dictionary = cells[cell_index]
			var bead_id := int(cell["bead_id"])
			var color_index := int(cell["color"])
			if color_index < 0 or color_index >= state.palette.size():
				continue
			_visuals[bead_id] = _new_visual(
				bead_id,
				state.palette[color_index],
				_drag_segment,
				_drag_group["start_positions"][bead_id]
			)
			_visuals[bead_id]["dragging"] = true
		_refresh_field_renderer()
	if _drag_activated:
		var offset := _drag_current_pos - _drag_start_pos
		for bead_id: int in _drag_group["bead_ids"]:
			if not _visuals.has(bead_id):
				continue
			var visual: Dictionary = _visuals[bead_id]
			visual["pos"] = _drag_group["start_positions"][bead_id] + offset
			visual["scale"] = DRAG_SCALE
		group_drag_moved.emit(get_global_transform() * local_position)
		queue_redraw()


func _handle_touch_up(local_position: Vector2) -> void:
	if not _dragging:
		return
	_handle_touch_move(local_position)
	var target_segment := _find_segment_at(local_position)
	group_drag_ended.emit(get_global_transform() * local_position, target_segment)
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
	_drag_activated = false
	_drag_segment = segment_index
	_drag_start_pos = start_pos
	_drag_current_pos = start_pos
	_update_clip()
	
	_drag_group = {
		"segment": segment_index,
		"source_cell": cell_index,
		"cells": group,
		"color": color,
		"bead_ids": [],
		"start_positions": {},
	}
	
	for idx in group:
		var chosen: Dictionary = cells[idx]
		var bead_id := int(chosen["bead_id"])
		var start_position := _level_to_local(chosen["pos"])
		_drag_group["bead_ids"].append(bead_id)
		_drag_group["start_positions"][bead_id] = start_position
	
	group_drag_started.emit(segment_index, cell_index, group)
	queue_redraw()


func _end_drag(target_segment: int, release_pos: Vector2) -> void:
	if not _dragging or _drag_group.is_empty():
		_dragging = false
		_drag_activated = false
		_drag_group.clear()
		_drag_segment = -1
		queue_redraw()
		return
	var was_activated := _drag_activated
	for bead_id: int in _drag_group["bead_ids"]:
		if not _visuals.has(bead_id):
			continue
		var visual: Dictionary = _visuals[bead_id]
		if not was_activated:
			_visuals.erase(bead_id)
			continue
		visual["dragging"] = false
		if bool(visual.get("animating", false)):
			# Let the return/flight animation finish, then hand the crystal back
			# to the field renderer. Leaving it here forever would hide it,
			# because the renderer skips every bead that still has a visual.
			visual["remove_when_done"] = true
		else:
			_visuals.erase(bead_id)
	_dragging = false
	_drag_activated = false
	_drag_group.clear()
	_drag_segment = -1
	_update_clip()
	if was_activated:
		_refresh_field_renderer()
		set_process(true)
	queue_redraw()


func _return_group_to_origin() -> void:
	var spawn_positions := {}
	for bead_id: int in _drag_group["bead_ids"]:
		if _drag_group["start_positions"].has(bead_id):
			spawn_positions[bead_id] = _drag_group["start_positions"][bead_id]
		if _visuals.has(bead_id):
			_visuals[bead_id]["dragging"] = false
	sync_from_state(true, spawn_positions, {})


func _find_segment_at(local_position: Vector2) -> int:
	if state == null:
		return -1
	var level_point := local_to_level(local_position)
	for segment_index in state.segments.size():
		if segment_index >= _segment_rects.size() or not _segment_rects[segment_index].has_point(level_point):
			continue
		var polygon: PackedVector2Array = state.segments[segment_index]["polygon"]
		if Geometry2D.is_point_in_polygon(level_point, polygon):
			return segment_index
	return -1


func _tray_center_local() -> Vector2:
	if not is_instance_valid(get_parent()):
		return Vector2(504.0, 760.0)
	var tray_node = get_parent().get_node_or_null("TrayPanel/BeadTrayView")
	if tray_node:
		var global_center: Vector2 = tray_node.get_global_rect().get_center()
		return _board_local_from_global(global_center)
	return Vector2(504.0, 1420.0)


func _board_local_from_global(global_point: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * global_point


func _pick_cell(local_position: Vector2) -> Dictionary:
	var best := {}
	var level_point := local_to_level(local_position)
	var best_distance := float(state.level.get("bead_radius", 23.0)) * 1.12
	for segment_index in state.segments.size():
		if segment_index >= _segment_rects.size() or not _segment_rects[segment_index].has_point(level_point):
			continue
		var polygon: PackedVector2Array = state.segments[segment_index]["polygon"]
		if not Geometry2D.is_point_in_polygon(level_point, polygon):
			continue
		var cells: Array = state.segments[segment_index]["cells"]
		var rects: Array = _cell_rects[segment_index]
		for cell_index in cells.size():
			if int(cells[cell_index].get("bead_id", -1)) < 0:
				continue
			if cell_index >= rects.size() or not rects[cell_index].has_point(level_point):
				continue
			var center: Vector2 = cells[cell_index]["pos"]
			var distance := center.distance_to(level_point)
			if distance <= best_distance:
				best_distance = distance
				best = {"segment": segment_index, "cell": cell_index}
	return best


func _closed(polygon: PackedVector2Array) -> PackedVector2Array:
	var result := polygon.duplicate()
	if not result.is_empty():
		result.append(result[0])
	return result


static func _quadratic_bezier(a: Vector2, control: Vector2, b: Vector2, t: float) -> Vector2:
	var omt := 1.0 - t
	return a * omt * omt + control * 2.0 * omt * t + b * t * t