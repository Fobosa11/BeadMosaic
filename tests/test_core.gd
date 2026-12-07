extends SceneTree

## Headless rules tests. Run:
##   godot --headless --path . --script res://tests/test_core.gd

const FIRST_LEVEL_PATH := "res://levels/butterfly.json"
const HOLEY_LEVEL_PATH := "res://levels/mushroom.json"

var failures: int = 0
var checks: int = 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("BeadMosaic core tests")
	_test_loaders()
	_test_geometry_and_counts()
	_test_holes_and_ink()
	_test_extraction_and_gravity()
	_test_deposit()
	_test_group_transfer()
	_test_win_and_loss()
	_test_boosters()
	_test_tray_capacity_guard()
	_test_svg_path_parser()
	print("RESULT ", "OK" if failures == 0 else "FAILED", " checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if condition:
		print("  ok  ", message)
	else:
		failures += 1
		print("  FAIL ", message)


func _test_loaders() -> void:
	var levels := LevelLoader.list_levels("res://levels")
	_check(levels.size() == 10, "ten supplied bead-art patterns are discoverable")
	if levels.size() != 10:
		return
	_check(String(levels[0].get("title", "")) == "Butterfly", "first pattern follows the reference order")
	_check(String(levels[9].get("title", "")) == "Mushroom", "last pattern follows the reference order")
	for level in levels:
		_check(float(level.get("bead_radius", 0.0)) >= 8.0, "bead radius present for %s" % String(level.get("id", "?")))
		_check(not (level.get("segments", []) as Array).is_empty(), "segments present for %s" % String(level.get("id", "?")))
		_check(int(level.get("tray_capacity", 0)) == 60 and int(level.get("tray_columns", 0)) == 15, "four-row 60-slot tray for %s" % String(level.get("id", "?")))
		var colors: Dictionary = {}
		for segment: Dictionary in level.get("segments", []):
			colors[String(segment.get("target_hex", ""))] = true
		_check(colors.size() >= 6 and colors.size() <= 9, "six to nine distinct colors for %s" % String(level.get("id", "?")))


func _test_geometry_and_counts() -> void:
	var levels := LevelLoader.list_levels("res://levels")
	for level in levels:
		var state := BeadGameState.new()
		_check(state.setup(level), "state builds for %s" % String(level.get("id", "?")))
		if state.total_cells <= 0:
			continue
		_check(state.total_cells >= 350 and state.total_cells <= 650, "dense level has 350-650 crystals: %s (%d)" % [String(level.get("id", "?")), state.total_cells])
		_check(state.palette.size() >= 6 and state.palette.size() <= 9, "runtime palette keeps distinct level colors")
		_check(state.segments.size() == (level["segments"] as Array).size(), "segment count survives grid generation")
		var board_counts := {}
		var expected_counts := {}
		for segment_index in state.segments.size():
			var target := state.get_segment_target(segment_index)
			expected_counts[target] = int(expected_counts.get(target, 0)) + int(state.segments[segment_index]["cell_count"])
			for cell: Dictionary in state.segments[segment_index]["cells"]:
				var color := int(cell["color"])
				board_counts[color] = int(board_counts.get(color, 0)) + 1
		var valid_neighbours := true
		var capped_neighbours := true
		var valid_bounds := true
		for segment in state.segments:
			var bounds: Rect2 = segment["bounds"]
			for cell: Dictionary in segment["cells"]:
				valid_bounds = valid_bounds and bounds.has_point(cell["pos"])
				var cell_bounds: Rect2 = cell["rect"]
				valid_bounds = valid_bounds and cell_bounds.has_point(cell["pos"])
				var neighbours: Array = cell["neighbours"]
				capped_neighbours = capped_neighbours and neighbours.size() <= 6
				for raw_neighbour in neighbours:
					var neighbour := int(raw_neighbour)
					if neighbour < 0 or neighbour >= (segment["cells"] as Array).size():
						valid_neighbours = false
		_check(valid_neighbours, "all neighbour indices in range")
		_check(capped_neighbours, "hex neighbours capped at six")
		_check(valid_bounds, "segment and cell hit rectangles are cached")
		var expected_counts_ok := true
		for color: int in expected_counts:
			if int(board_counts.get(color, 0)) != int(expected_counts[color]):
				expected_counts_ok = false
		_check(expected_counts_ok, "every colour has exactly the required bead count")
		var radius := float(level.get("bead_radius", 23.0))
		var safe_margin := radius * HexGridGenerator.EDGE_MARGIN_FACTOR - 0.01
		var inset_ok := true
		var unique_positions := true
		var occupied_positions := {}
		for segment in state.segments:
			var polygon: PackedVector2Array = segment["polygon"]
			var holes: Array = segment.get("holes", [])
			for cell: Dictionary in segment["cells"]:
				var cell_position: Vector2 = cell["pos"]
				var key := Vector2i(roundi(cell_position.x * 10.0), roundi(cell_position.y * 10.0))
				if occupied_positions.has(key):
					unique_positions = false
				occupied_positions[key] = true
				if _distance_to_polygon(cell_position, polygon) < safe_margin:
					inset_ok = false
				for hole: PackedVector2Array in holes:
					if _distance_to_polygon(cell_position, hole) < safe_margin:
						inset_ok = false
		_check(unique_positions, "different segments never share a lattice position")
		_check(inset_ok, "every cell centre is inset by at least 0.55R")


func _test_holes_and_ink() -> void:
	var level := LevelLoader.load_level(HOLEY_LEVEL_PATH)
	_check(not level.has("error"), "hole/ink level loads")
	var ink_level := LevelLoader.load_level("res://levels/cat.json")
	_check(not (ink_level.get("ink", []) as Array).is_empty(), "dark line details are extracted")
	var state := BeadGameState.new()
	state.setup(level)
	var holes_seen := 0
	var valid := true
	for segment_index in state.segments.size():
		var segment: Dictionary = state.segments[segment_index]
		var holes: Array = segment.get("holes", [])
		holes_seen += holes.size()
		for cell: Dictionary in segment["cells"]:
			for hole: PackedVector2Array in holes:
				if Geometry2D.is_point_in_polygon(cell["pos"], hole):
					valid = false
	_check(holes_seen > 0, "parent regions keep child holes")
	_check(valid, "no beads are generated inside holes")


func _test_extraction_and_gravity() -> void:
	var level := LevelLoader.load_level(FIRST_LEVEL_PATH)
	var state := BeadGameState.new()
	state.setup(level)
	var picked := _find_group_within_capacity(state)
	_check(not picked.is_empty(), "find a movable cluster")
	if picked.is_empty():
		return
	var before_tray := state.tray.size()
	var result := state.extract_group(int(picked["segment"]), int(picked["cell"]))
	_check(bool(result.get("ok", false)), "extract a connected group")
	if not bool(result.get("ok", false)):
		return
	var count := int(result.get("count", 0))
	_check(state.tray.size() == before_tray + count, "tray receives the whole group")
	_check(state.moves == 1, "extraction increments move counter")
	_check(_segments_are_top_empty(state), "gravity leaves all gaps above surviving crystals")
	_check(int(result.get("removed", []).size()) == count, "removed bead records match group size")
	var seen_ids := {}
	var occupied := 0
	var unique_cells := true
	for segment in state.segments:
		for cell: Dictionary in segment["cells"]:
			var bead_id := int(cell.get("bead_id", -1))
			if bead_id < 0:
				continue
			occupied += 1
			if seen_ids.has(bead_id):
				unique_cells = false
			seen_ids[bead_id] = true
	_check(unique_cells, "no two crystals share a lattice cell")
	_check(occupied == state.total_cells - state.tray.size(), "board and tray conserve every crystal")


func _test_deposit() -> void:
	var level := LevelLoader.load_level(FIRST_LEVEL_PATH)
	var state := BeadGameState.new()
	state.setup(level)
	var target := state.get_segment_target(0)
	var cells: Array = state.segments[0]["cells"]
	# Open three genuine gaps, then offer five matching crystals. The surplus
	# must remain in the tray.
	for i in 3:
		cells[i]["color"] = -1
		cells[i]["bead_id"] = -1
	GravitySolver.collapse_segment(state.segments[0])
	for i in 5:
		state.tray.append(target)
	state.tray.sort()
	var before_tray := state.tray_count_of(target)
	var result := state.deposit_into_segment(0)
	_check(bool(result.get("ok", false)), "player can choose a matching rim to pour into")
	_check(int(result.get("count", 0)) == 3, "pour stops at the available empty cells")
	_check(state.tray_count_of(target) == before_tray - 3, "surplus crystals stay in the tray")
	_check(state.empty_count(0) == 0, "target segment is refilled")


func _test_group_transfer() -> void:
	var level := LevelLoader.load_level(FIRST_LEVEL_PATH)
	var state := BeadGameState.new()
	state.setup(level)
	var transfer := _configure_group_transfer(state)
	var group: Array[int] = transfer["group"]
	var tray_before := state.tray.size()
	state.tray_capacity = tray_before + group.size() - 1
	var moved := state.move_group_into_segment(0, int(transfer["source_cell"]), 1)
	_check(bool(moved.get("ok", false)), "field group can move into a matching segment")
	_check(int(moved.get("placed", 0)) == 1 and int(moved.get("overflow", 0)) == group.size() - 1, "segment space is filled before overflow enters the buffer")
	_check(state.tray.size() == tray_before + group.size() - 1, "surplus field crystals enter the buffer")
	_check(state.moves == 1, "field-to-segment drag counts as one move")
	_check(state.total_cells == _board_bead_count(state) + state.tray.size(), "field transfer conserves every crystal")

	var full_buffer_state := BeadGameState.new()
	full_buffer_state.setup(level)
	var full_transfer := _configure_group_transfer(full_buffer_state)
	full_buffer_state.tray_capacity = 0
	var source_cell: Dictionary = full_buffer_state.segments[0]["cells"][int(full_transfer["source_cell"])]
	var original_id := int(source_cell["bead_id"])
	var rejected := full_buffer_state.move_group_into_segment(0, int(full_transfer["source_cell"]), 1)
	_check(not bool(rejected.get("ok", false)) and String(rejected.get("reason", "")) == "buffer_full", "group transfer rolls back when overflow cannot fit")
	_check(int(source_cell["bead_id"]) == original_id and full_buffer_state.moves == 0, "rejected transfer leaves board and move count unchanged")


func _configure_group_transfer(state: BeadGameState) -> Dictionary:
	var target_color := state.get_segment_target(1)
	var alternate_color := -1
	for color_index in state.palette.size():
		if color_index != target_color:
			alternate_color = color_index
			break
	var source_cells: Array = state.segments[0]["cells"]
	var source_cell := 0
	var neighbour := -1
	for candidate in source_cells[source_cell]["neighbours"]:
		neighbour = int(candidate)
		break
	if neighbour < 0:
		return {"source_cell": source_cell, "group": []}
	for cell: Dictionary in source_cells:
		cell["color"] = alternate_color
	source_cells[source_cell]["color"] = target_color
	source_cells[neighbour]["color"] = target_color
	var target_cells: Array = state.segments[1]["cells"]
	state.tray.append(int(target_cells[0]["color"]))
	target_cells[0]["bead_id"] = -1
	target_cells[0]["color"] = -1
	return {
		"source_cell": source_cell,
		"group": state.get_group(0, source_cell),
	}


func _board_bead_count(state: BeadGameState) -> int:
	var count := 0
	for segment in state.segments:
		for cell: Dictionary in segment["cells"]:
			if int(cell.get("bead_id", -1)) >= 0:
				count += 1
	return count


func _test_win_and_loss() -> void:
	var solved_level := {
		"id": "unit_solved",
		"title": "Solved",
		"bead_radius": 18.0,
		"tray_capacity": 8,
		"seed": 3,
		"segments": [{
			"id": "only",
			"target_color": Color("#ff6f7d"),
			"target_hex": "ff6f7d",
			"polygon": PackedVector2Array([
				Vector2(100, 100), Vector2(500, 100),
				Vector2(500, 500), Vector2(100, 500),
			]),
		}],
	}
	var solved := BeadGameState.new()
	_check(solved.setup(solved_level), "single-colour level builds")
	_check(solved.won, "one-colour board is a win with an empty tray")
	_check(solved.progress_ratio() == 1.0, "sorted board reads 100 percent")

	var state := BeadGameState.new()
	state.setup(LevelLoader.load_level(FIRST_LEVEL_PATH))
	for i in state.tray_capacity:
		state.tray.append(state.get_segment_target(0))
	state._refresh()
	_check(state.lost, "full tray with no legal pour is a loss")
	_check(not state.has_deposit_available(), "loss has no deposit escape")


func _test_boosters() -> void:
	var level := LevelLoader.load_level(FIRST_LEVEL_PATH)
	var state := BeadGameState.new()
	state.setup(level)
	var picked := _find_group_within_capacity(state)
	if not picked.is_empty():
		var extracted := state.extract_group(int(picked["segment"]), int(picked["cell"]))
		_check(bool(extracted.get("ok", false)), "seed tray for booster tests")
		var before_counts := _total_colour_counts(state)
		var broom := state.booster_shuffle()
		_check(bool(broom.get("ok", false)), "broom succeeds")
		_check(state.tray.is_empty(), "broom clears the buffer")
		_check(_counts_equal(_total_colour_counts(state), before_counts), "broom preserves colour counts")
		_check(_all_cells_occupied(state), "broom refills the board")

	var wand_state := BeadGameState.new()
	wand_state.setup(level)
	var wpick := _find_group_within_capacity(wand_state)
	if not wpick.is_empty():
		wand_state.extract_group(int(wpick["segment"]), int(wpick["cell"]))
		var wand := wand_state.booster_wand()
		_check(bool(wand.get("ok", false)), "wand finds a useful fill")
		_check(int(wand.get("filled", 0)) > 0, "wand fills at least one cell")

	var vac_state := BeadGameState.new()
	vac_state.setup(level)
	var vpick := _find_group_within_capacity(vac_state)
	if not vpick.is_empty():
		vac_state.extract_group(int(vpick["segment"]), int(vpick["cell"]))
		var vacuum := vac_state.booster_vacuum()
		_check(bool(vacuum.get("ok", false)), "vacuum resolves a useful action")
		_check(not vacuum_state_has_negative_counts(vac_state), "vacuum keeps counts non-negative")


func _test_tray_capacity_guard() -> void:
	var state := BeadGameState.new()
	state.setup(LevelLoader.load_level(FIRST_LEVEL_PATH))
	state.tray_capacity = 0
	var picked := _find_group_within_capacity(state, true)
	if picked.is_empty():
		picked = _first_occupied(state)
	if not picked.is_empty():
		var result := state.extract_group(int(picked["segment"]), int(picked["cell"]))
		_check(not bool(result.get("ok", false)), "full buffer rejects a pickup")
		_check(String(result.get("reason", "")) == "buffer_full", "rejection reports buffer_full")


func _test_svg_path_parser() -> void:
	var svg := """<svg xmlns="http://www.w3.org/2000/svg">
	<metadata>{"title":"Path Test","id":"path_test","tray_capacity":12}</metadata>
	<path fill="#4db8ff" d="M 80 120 L 320 120 C 420 200 420 400 320 480 L 80 480 Z"/>
	</svg>"""
	var path := "user://beadmosaic_path_test.svg"
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "write temporary SVG path")
	if file != null:
		file.store_string(svg)
		file.close()
		var loaded := LevelLoader.load_level(path)
		_check(not loaded.has("error"), "path-only SVG loads")
		_check(String(loaded.get("title", "")) == "Path Test", "path-only SVG metadata")
		var segments: Array = loaded.get("segments", [])
		_check(segments.size() == 1, "one path becomes one segment")
		if not segments.is_empty():
			_check((segments[0]["polygon"] as PackedVector2Array).size() > 8, "cubic curve is flattened into a polygon")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _find_group_within_capacity(state: BeadGameState, allow_any: bool = false) -> Dictionary:
	var capacity := state.tray_capacity if not allow_any else 4
	for segment_index in state.segments.size():
		var cells: Array = state.segments[segment_index]["cells"]
		for cell_index in cells.size():
			if int(cells[cell_index].get("bead_id", -1)) < 0:
				continue
			var group := state.get_group(segment_index, cell_index)
			if group.is_empty():
				continue
			if allow_any or group.size() <= capacity:
				return {"segment": segment_index, "cell": cell_index, "size": group.size()}
	return {}


func _first_occupied(state: BeadGameState) -> Dictionary:
	for segment_index in state.segments.size():
		var cells: Array = state.segments[segment_index]["cells"]
		for cell_index in cells.size():
			if int(cells[cell_index].get("bead_id", -1)) >= 0:
				return {"segment": segment_index, "cell": cell_index}
	return {}


func _segments_are_top_empty(state: BeadGameState) -> bool:
	for segment in state.segments:
		var highest_empty := -INF
		var lowest_occupied := INF
		for cell: Dictionary in segment["cells"]:
			var y: float = cell["pos"].y
			if int(cell.get("bead_id", -1)) < 0:
				highest_empty = maxf(highest_empty, y)
			else:
				lowest_occupied = minf(lowest_occupied, y)
		if highest_empty > -INF and highest_empty > lowest_occupied + 0.01:
			return false
	return true


func _board_colour_counts(state: BeadGameState) -> Dictionary:
	var counts := {}
	for segment in state.segments:
		for cell: Dictionary in segment["cells"]:
			var color := int(cell.get("color", -1))
			if color >= 0:
				counts[color] = int(counts.get(color, 0)) + 1
	return counts


func _total_colour_counts(state: BeadGameState) -> Dictionary:
	var counts := _board_colour_counts(state)
	for color in state.tray:
		counts[color] = int(counts.get(color, 0)) + 1
	return counts


func _counts_equal(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for key: Variant in a:
		if int(b.get(key, -1)) != int(a[key]):
			return false
	return true


func _all_cells_occupied(state: BeadGameState) -> bool:
	for segment in state.segments:
		for cell: Dictionary in segment["cells"]:
			if int(cell.get("bead_id", -1)) < 0:
				return false
	return true


func vacuum_state_has_negative_counts(state: BeadGameState) -> bool:
	for segment in state.segments:
		for cell: Dictionary in segment["cells"]:
			if int(cell.get("color", -1)) < -1:
				return true
	return false


func _distance_to_polygon(point: Vector2, polygon: PackedVector2Array) -> float:
	var best := INF
	for i in polygon.size():
		var closest := Geometry2D.get_closest_point_to_segment(point, polygon[i], polygon[(i + 1) % polygon.size()])
		best = minf(best, point.distance_to(closest))
	return best
