class_name BeadBoardView
extends Control

## Custom-drawn puzzle board. The silhouette, the empty wells, the crystals and
## all flight/fall motion live in one lightweight CanvasItem. Nothing is
## instantiated per bead, which keeps the game comfortable on modest phones.

signal group_pressed(segment_index: int, cell_index: int)
signal segment_pressed(segment_index: int)

const FALL_DURATION := 0.34
const FLIGHT_DURATION := 0.46
const TAP_GUARD_MS := 70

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
	_visuals.clear()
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
	# Rebuild positions without animation after a layout change.
	if state != null:
		_visuals.clear()
		sync_from_state(false)
	queue_redraw()


func _update_layout() -> void:
	if state == null or state.level.is_empty():
		_layout_ready = false
		return
	var level: Dictionary = state.level
	var bounds: Rect2 = level.get("bounds", Rect2(Vector2(40.0, 40.0), Vector2(820.0, 820.0)))
	# Reserve a little breathing room for butterflies' antennae and balloon ropes.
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
	if any_animation or _has_deposit_highlight():
		_pulse += delta
		queue_redraw()


func _has_deposit_highlight() -> bool:
	if state == null or not interactive:
		return false
	for segment_index in state.segments.size():
		if state.can_deposit(segment_index):
			return true
	return false


func _draw() -> void:
	if not _layout_ready:
		_update_layout()
	if state == null or not _layout_ready:
		return
	_draw_soft_floor()
	draw_set_transform(_offset, 0.0, Vector2(_scale, _scale))
	for segment_index in state.segments.size():
		_draw_segment_base(segment_index)
	for segment_index in state.segments.size():
		_draw_segment_cells(segment_index)
	BeadDecor.draw_motif(self, String(state.level.get("motif", "none")), _layout_bounds, _pulse)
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


func _draw_segment_base(segment_index: int) -> void:
	var segment: Dictionary = state.segments[segment_index]
	var polygon: PackedVector2Array = segment["polygon"]
	var color := state.get_segment_target_color(segment_index)
	var glowing := state.can_deposit(segment_index) and interactive
	var closed := _closed(polygon)
	if glowing:
		var pulse := 0.5 + 0.5 * sin(_pulse * 3.2)
		draw_polyline(closed, BeadPalette.alpha(color, 0.16 + pulse * 0.10), 38.0, true)
	var shadow_polygon := PackedVector2Array()
	for point in polygon:
		shadow_polygon.append(point + Vector2(0.0, 14.0))
	draw_colored_polygon(shadow_polygon, Color(0.14, 0.20, 0.33, 0.10))
	draw_colored_polygon(polygon, BeadPalette.white_mix(color, 0.76))
	draw_polyline(closed, BeadPalette.alpha(color, 0.92), 24.0, true)
	draw_polyline(closed, BeadPalette.INK, 9.0, true)
	draw_polyline(closed, BeadPalette.alpha(BeadPalette.PAPER, 0.62), 2.4, true)


func _draw_segment_cells(segment_index: int) -> void:
	var segment: Dictionary = state.segments[segment_index]
	var cells: Array = segment["cells"]
	var color := state.get_segment_target_color(segment_index)
	var glow := state.can_deposit(segment_index) and interactive
	var pulse := 0.5 + 0.5 * sin(_pulse * 3.6)
	for cell: Dictionary in cells:
		var center: Vector2 = cell["pos"]
		var radius := float(state.level.get("bead_radius", 23.0)) * 0.80
		if int(cell.get("bead_id", -1)) < 0:
			draw_circle(center, radius, BeadPalette.alpha(BeadPalette.white_mix(color, 0.25), 0.72))
			draw_arc(center, radius, 0.0, TAU, 18, BeadPalette.alpha(color, 0.62), 2.2, true)
			if glow:
				draw_arc(center, radius + 3.0 + pulse * 3.0, 0.0, TAU, 18, Color(1.0, 1.0, 1.0, 0.32 + pulse * 0.30), 2.0, true)
		else:
			draw_circle(center, radius * 0.96, BeadPalette.alpha(color, 0.18))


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
		var diameter := _bead_radius_px * 2.30 * scale_factor
		CrystalLibrary.draw_crystal(self, visual["color"], visual["pos"], diameter, true)


func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if not touch.pressed:
			return
		_handle_pointer(touch.position)
		accept_event()
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index != MOUSE_BUTTON_LEFT or not mouse.pressed:
			return
		_handle_pointer(mouse.position)
		accept_event()


func _handle_pointer(local_position: Vector2) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_pointer_ms < TAP_GUARD_MS:
		return
	_last_pointer_ms = now
	if state == null:
		return
	var hit := _pick_cell(local_position)
	if hit.has("segment"):
		group_pressed.emit(int(hit["segment"]), int(hit["cell"]))
		return
	var level_point := local_to_level(local_position)
	for segment_index in state.segments.size():
		var polygon: PackedVector2Array = state.segments[segment_index]["polygon"]
		if Geometry2D.is_point_in_polygon(level_point, polygon) or _distance_to_polygon(level_point, polygon) <= 18.0:
			segment_pressed.emit(segment_index)
			return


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


