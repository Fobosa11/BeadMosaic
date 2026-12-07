class_name BeadGameState
extends RefCounted

## Rules engine for one level. UI never changes cell state directly: every tap
## and booster goes through this class, which keeps the marble-count invariant:
##
##     beads on the board + beads in the tray == total cells
##
## That invariant is what makes a filled tray and a stuck board equivalent.

signal changed(action: String)
signal game_over(won: bool)

var level: Dictionary
var segments: Array[Dictionary] = []
var palette: Array[Color] = []
var palette_hex: Array[String] = []
var segment_color: PackedInt32Array = PackedInt32Array()
var tray: Array[int] = []
var tray_capacity: int = 36
var tray_columns: int = 12
var total_cells: int = 0
var moves: int = 0
var boosters_used: int = 0
var won: bool = false
var lost: bool = false
var next_bead_id: int = 1

var _rng := RandomNumberGenerator.new()
var _color_to_index: Dictionary = {}


func setup(level_data: Dictionary) -> bool:
	level = level_data
	segments.clear()
	palette.clear()
	palette_hex.clear()
	segment_color.clear()
	_color_to_index.clear()
	tray.clear()
	moves = 0
	boosters_used = 0
	won = false
	lost = false
	next_bead_id = 1
	tray_capacity = int(level.get("tray_capacity", 36))
	tray_columns = int(level.get("tray_columns", 12))

	var raw_segments: Array = level.get("segments", [])
	if raw_segments.is_empty():
		push_error("Level has no segments: %s" % String(level.get("id", "?")))
		return false
	var typed_segments: Array[Dictionary] = []
	for raw_segment in raw_segments:
		if raw_segment is Dictionary:
			typed_segments.append(raw_segment)
	if typed_segments.is_empty():
		push_error("Level has no dictionary segments: %s" % String(level.get("id", "?")))
		return false

	for segment in typed_segments:
		var hex := String(segment.get("target_hex", Color(segment["target_color"]).to_html(false)))
		hex = hex.to_lower()
		if not _color_to_index.has(hex):
			_color_to_index[hex] = palette.size()
			palette.append(segment["target_color"])
			palette_hex.append(hex)
		segment_color.append(int(_color_to_index[hex]))

	var gene := HexGridGenerator.build(typed_segments, float(level.get("bead_radius", 23.0)))
	segments = gene["segments"]
	total_cells = int(gene["total_cells"])
	if total_cells <= 0:
		push_error("Hex grid produced no cells for level %s" % String(level.get("id", "?")))
		return false

	var bag: Array[int] = []
	for index in segments.size():
		var count: int = int(segments[index]["cell_count"])
		for i in count:
			bag.append(segment_color[index])
	_rng.seed = int(level.get("seed", 202604))
	_shuffle(bag)

	var cursor := 0
	for segment in segments:
		var cells: Array = segment["cells"]
		for cell in cells:
			if cursor >= bag.size():
				break
			cell["color"] = bag[cursor]
			cell["bead_id"] = next_bead_id
			next_bead_id += 1
			cursor += 1
	_refresh()
	return true


func get_segment_target(segment_index: int) -> int:
	if segment_index < 0 or segment_index >= segment_color.size():
		return -1
	return segment_color[segment_index]


func get_segment_target_color(segment_index: int) -> Color:
	var color_index := get_segment_target(segment_index)
	if color_index < 0:
		return BeadPalette.INK
	return palette[color_index]


func get_cell(segment_index: int, cell_index: int) -> Dictionary:
	if segment_index < 0 or segment_index >= segments.size():
		return {}
	var cells: Array = segments[segment_index]["cells"]
	if cell_index < 0 or cell_index >= cells.size():
		return {}
	return cells[cell_index]


func get_group(segment_index: int, cell_index: int) -> Array[int]:
	if segment_index < 0 or segment_index >= segments.size():
		return []
	var cells: Array = segments[segment_index]["cells"]
	return FloodFill.connected_group(cells, cell_index)


func tray_count_of(color_index: int) -> int:
	var count := 0
	for color in tray:
		if color == color_index:
			count += 1
	return count


func tray_counts() -> Dictionary:
	var counts: Dictionary = {}
	for color in tray:
		counts[color] = int(counts.get(color, 0)) + 1
	return counts


func free_tray_space() -> int:
	return maxi(0, tray_capacity - tray.size())


func empty_count(segment_index: int) -> int:
	if segment_index < 0 or segment_index >= segments.size():
		return 0
	var count := 0
	for cell: Dictionary in segments[segment_index]["cells"]:
		if int(cell.get("bead_id", -1)) < 0:
			count += 1
	return count


func can_deposit(segment_index: int) -> bool:
	var target := get_segment_target(segment_index)
	return target >= 0 and empty_count(segment_index) > 0 and tray_count_of(target) > 0


func has_deposit_available() -> bool:
	for segment_index in segments.size():
		if can_deposit(segment_index):
			return true
	return false


func progress_ratio() -> float:
	if total_cells <= 0:
		return 0.0
	var correct := 0
	for segment_index in segments.size():
		var target := get_segment_target(segment_index)
		for cell: Dictionary in segments[segment_index]["cells"]:
			if int(cell.get("color", -1)) == target:
				correct += 1
	return float(correct) / float(total_cells)


func extract_group(segment_index: int, cell_index: int) -> Dictionary:
	if won or lost:
		return {"ok": false, "reason": "finished"}
	if segment_index < 0 or segment_index >= segments.size():
		return {"ok": false, "reason": "invalid_segment"}
	var cells: Array = segments[segment_index]["cells"]
	if cell_index < 0 or cell_index >= cells.size():
		return {"ok": false, "reason": "invalid_cell"}
	var cell: Dictionary = cells[cell_index]
	if int(cell.get("bead_id", -1)) < 0:
		return {"ok": false, "reason": "empty_cell"}
	var color := int(cell["color"])
	var group := FloodFill.connected_group(cells, cell_index)
	if group.is_empty():
		return {"ok": false, "reason": "empty_group"}
	if group.size() > free_tray_space():
		return {"ok": false, "reason": "buffer_full", "group_size": group.size(), "free": free_tray_space(), "color": color}

	var removed: Array[Dictionary] = []
	for index in group:
		var chosen: Dictionary = cells[index]
		removed.append({
			"segment": segment_index,
			"cell": index,
			"bead_id": int(chosen["bead_id"]),
			"color": color,
			"from": chosen["pos"],
		})
		chosen["bead_id"] = -1
		chosen["color"] = -1
	for i in group.size():
		tray.append(color)
	tray.sort()
	var falls := GravitySolver.collapse_segment(segments[segment_index])
	moves += 1
	_refresh()
	changed.emit("extract")
	return {
		"ok": true,
		"segment": segment_index,
		"color": color,
		"count": group.size(),
		"removed": removed,
		"falls": falls,
		"tray_size": tray.size(),
	}


func deposit_into_segment(segment_index: int) -> Dictionary:
	if won or lost:
		return {"ok": false, "reason": "finished"}
	var result := _deposit_internal(segment_index)
	if not bool(result.get("ok", false)):
		return result
	moves += 1
	_refresh()
	changed.emit("deposit")
	return result


func move_group_into_segment(source_segment: int, source_cell: int, target_segment: int) -> Dictionary:
	if won or lost:
		return {"ok": false, "reason": "finished"}
	if source_segment < 0 or source_segment >= segments.size() or target_segment < 0 or target_segment >= segments.size():
		return {"ok": false, "reason": "invalid_segment"}
	if source_segment == target_segment:
		return {"ok": false, "reason": "same_segment"}
	var source_cells: Array = segments[source_segment]["cells"]
	if source_cell < 0 or source_cell >= source_cells.size():
		return {"ok": false, "reason": "invalid_cell"}
	var selected: Dictionary = source_cells[source_cell]
	if int(selected.get("bead_id", -1)) < 0:
		return {"ok": false, "reason": "empty_cell"}
	var color := int(selected["color"])
	if get_segment_target(target_segment) != color:
		return {"ok": false, "reason": "wrong_color"}
	var group := FloodFill.connected_group(source_cells, source_cell)
	var empty_indices := GravitySolver.empty_cells_top_first(segments[target_segment])
	var to_place := mini(group.size(), empty_indices.size())
	var overflow := group.size() - to_place
	if overflow > free_tray_space():
		return {"ok": false, "reason": "buffer_full", "required": overflow, "free": free_tray_space()}

	var moved: Array[Dictionary] = []
	for cell_index in group:
		var cell: Dictionary = source_cells[cell_index]
		moved.append({
			"bead_id": int(cell["bead_id"]),
			"color": color,
			"from": cell["pos"],
		})
		cell["bead_id"] = -1
		cell["color"] = -1

	var added: Array[Dictionary] = []
	for i in to_place:
		var cell_index: int = empty_indices[i]
		var cell: Dictionary = segments[target_segment]["cells"][cell_index]
		cell["bead_id"] = int(moved[i]["bead_id"])
		cell["color"] = color
		added.append({
			"bead_id": int(moved[i]["bead_id"]),
			"color": color,
			"target": cell["pos"],
			"cell": cell_index,
		})
	for i in range(to_place, moved.size()):
		tray.append(color)
	tray.sort()

	var source_falls := GravitySolver.collapse_segment(segments[source_segment])
	var target_falls := GravitySolver.collapse_segment(segments[target_segment])
	for entry in added:
		var final_cell := _find_cell_by_bead_id(target_segment, int(entry["bead_id"]))
		if not final_cell.is_empty():
			entry["target"] = final_cell["pos"]
	var overflow_bead_ids: Array[int] = []
	for i in range(to_place, moved.size()):
		overflow_bead_ids.append(int(moved[i]["bead_id"]))
	moves += 1
	_refresh()
	changed.emit("move_group")
	return {
		"ok": true,
		"segment": target_segment,
		"color": color,
		"count": group.size(),
		"placed": to_place,
		"overflow": overflow,
		"added": added,
		"overflow_bead_ids": overflow_bead_ids,
		"falls": source_falls + target_falls,
		"tray_size": tray.size(),
	}


func _deposit_internal(segment_index: int) -> Dictionary:
	if segment_index < 0 or segment_index >= segments.size():
		return {"ok": false, "reason": "invalid_segment"}
	var target := get_segment_target(segment_index)
	var available := tray_count_of(target)
	if available <= 0:
		return {"ok": false, "reason": "no_color", "color": target}
	var empty_indices := GravitySolver.empty_cells_top_first(segments[segment_index])
	if empty_indices.is_empty():
		return {"ok": false, "reason": "no_space", "color": target}
	var amount := mini(available, empty_indices.size())
	_remove_tray_color(target, amount)
	var cells: Array = segments[segment_index]["cells"]
	var added: Array[Dictionary] = []
	for i in amount:
		var index: int = empty_indices[i]
		var cell: Dictionary = cells[index]
		var bead_id := next_bead_id
		next_bead_id += 1
		cell["color"] = target
		cell["bead_id"] = bead_id
		added.append({
			"bead_id": bead_id,
			"color": target,
			"target": cell["pos"],
			"cell": index,
		})
	var falls := GravitySolver.collapse_segment(segments[segment_index])
	for entry in added:
		var final_cell := _find_cell_by_bead_id(segment_index, int(entry["bead_id"]))
		if not final_cell.is_empty():
			entry["target"] = final_cell["pos"]
	return {
		"ok": true,
		"segment": segment_index,
		"color": target,
		"count": amount,
		"added": added,
		"falls": falls,
		"tray_size": tray.size(),
	}


func _remove_tray_color(color_index: int, amount: int) -> void:
	var remaining := amount
	for i in range(tray.size() - 1, -1, -1):
		if remaining <= 0:
			break
		if tray[i] == color_index:
			tray.remove_at(i)
			remaining -= 1


func _find_cell_by_bead_id(segment_index: int, bead_id: int) -> Dictionary:
	if segment_index < 0 or segment_index >= segments.size():
		return {}
	for cell: Dictionary in segments[segment_index]["cells"]:
		if int(cell.get("bead_id", -1)) == bead_id:
			return cell
	return {}


func _refresh() -> void:
	var was_over := won or lost
	won = _compute_won()
	lost = false if won else _compute_lost()
	if (won or lost) and not was_over:
		game_over.emit(won)
		changed.emit("game_over")


func _compute_won() -> bool:
	if not tray.is_empty():
		return false
	for segment_index in segments.size():
		var target := get_segment_target(segment_index)
		for cell: Dictionary in segments[segment_index]["cells"]:
			if int(cell.get("color", -1)) != target or int(cell.get("bead_id", -1)) < 0:
				return false
	return true


func _compute_lost() -> bool:
	if tray.size() < tray_capacity:
		return false
	return not has_deposit_available()


func _shuffle(values: Array) -> void:
	for i in range(values.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var swap: Variant = values[i]
		values[i] = values[j]
		values[j] = swap


# --------------------------------------------------------------------------
# Boosters
# --------------------------------------------------------------------------

func booster_shuffle() -> Dictionary:
	## Broom: pull the tray back into the board and shuffle every bead. Because
	## board + tray always equals the cell count, the board can be refilled fully.
	if won:
		return {"ok": false, "reason": "finished"}
	var payloads: Array[Dictionary] = []
	for segment_index in segments.size():
		for cell: Dictionary in segments[segment_index]["cells"]:
			if int(cell.get("bead_id", -1)) >= 0:
				payloads.append({
					"bead_id": int(cell["bead_id"]),
					"color": int(cell["color"]),
				})
			cell["bead_id"] = -1
			cell["color"] = -1
	for color in tray:
		payloads.append({
			"bead_id": next_bead_id,
			"color": int(color),
		})
		next_bead_id += 1
	tray.clear()
	if payloads.is_empty():
		return {"ok": false, "reason": "nothing_to_shuffle"}
	_shuffle(payloads)
	var cursor := 0
	for segment_index in segments.size():
		for cell: Dictionary in segments[segment_index]["cells"]:
			if cursor >= payloads.size():
				break
			cell["bead_id"] = payloads[cursor]["bead_id"]
			cell["color"] = payloads[cursor]["color"]
			cursor += 1
		# A shuffle can never be complete unless the invariant was broken; but
		# still let gravity settle any unexpected gaps.
		GravitySolver.collapse_segment(segments[segment_index])
	boosters_used += 1
	_refresh()
	changed.emit("booster_broom")
	return {
		"ok": true,
		"kind": "broom",
		"shuffled": payloads.size(),
		"tray_size": tray.size(),
	}


func booster_wand() -> Dictionary:
	## Magic wand: pick the segment where a complete colour can be gathered most
	## effectively, then pull that colour from the field and the tray into it.
	if won:
		return {"ok": false, "reason": "finished"}
	var best_segment := -1
	var best_fill := 0
	var best_empty := 0
	for segment_index in segments.size():
		var empties := empty_count(segment_index)
		if empties <= 0:
			continue
		var target := get_segment_target(segment_index)
		var available := _count_color_on_board(target, segment_index) + tray_count_of(target)
		var fill := mini(empties, available)
		if fill > best_fill or (fill == best_fill and fill > 0 and empties > best_empty):
			best_fill = fill
			best_empty = empties
			best_segment = segment_index
	if best_segment < 0 or best_fill <= 0:
		return {"ok": false, "reason": "no_target"}

	var target_color := get_segment_target(best_segment)
	var empty_indices := GravitySolver.empty_cells_top_first(segments[best_segment])
	var needed := best_fill
	var source_entries: Array[Dictionary] = []
	var touched_segments: Dictionary = {}
	for segment_index in segments.size():
		if segment_index == best_segment:
			continue
		var cells: Array = segments[segment_index]["cells"]
		for cell_index in cells.size():
			if source_entries.size() >= needed:
				break
			var cell: Dictionary = cells[cell_index]
			if int(cell.get("color", -1)) == target_color and int(cell.get("bead_id", -1)) >= 0:
				source_entries.append({
					"bead_id": int(cell["bead_id"]),
					"color": target_color,
					"segment": segment_index,
					"cell": cell_index,
					"from": cell["pos"],
				})
				cell["bead_id"] = -1
				cell["color"] = -1
				touched_segments[segment_index] = true
		if source_entries.size() >= needed:
			break
	var tray_needed := needed - source_entries.size()
	if tray_needed > 0:
		_remove_tray_color(target_color, tray_needed)

	var target_cells: Array = segments[best_segment]["cells"]
	var added: Array[Dictionary] = []
	for i in source_entries.size():
		var cell_index: int = empty_indices[i]
		var cell: Dictionary = target_cells[cell_index]
		cell["bead_id"] = source_entries[i]["bead_id"]
		cell["color"] = target_color
		added.append({
			"bead_id": int(source_entries[i]["bead_id"]),
			"color": target_color,
			"target": cell["pos"],
			"cell": cell_index,
		})
	for i in tray_needed:
		var cell_index: int = empty_indices[source_entries.size() + i]
		var cell: Dictionary = target_cells[cell_index]
		var bead_id := next_bead_id
		next_bead_id += 1
		cell["bead_id"] = bead_id
		cell["color"] = target_color
		added.append({
			"bead_id": bead_id,
			"color": target_color,
			"target": cell["pos"],
			"cell": cell_index,
		})
	touched_segments[best_segment] = true
	var falls: Array[Dictionary] = []
	for segment_index: int in touched_segments.keys():
		var segment_falls := GravitySolver.collapse_segment(segments[segment_index])
		falls.append_array(segment_falls)
	for entry in added:
		var final_cell := _find_cell_by_bead_id(best_segment, int(entry["bead_id"]))
		if not final_cell.is_empty():
			entry["target"] = final_cell["pos"]
	boosters_used += 1
	_refresh()
	changed.emit("booster_wand")
	return {
		"ok": true,
		"kind": "wand",
		"segment": best_segment,
		"color": target_color,
		"filled": needed,
		"from_board": source_entries.size(),
		"from_tray": tray_needed,
		"added": added,
		"falls": falls,
	}


func booster_vacuum() -> Dictionary:
	## Vacuum: first auto-deliver every tray colour that has a home. If nothing
	## can be delivered, pull the tray's dominant colour off the field instead.
	if won:
		return {"ok": false, "reason": "finished"}
	var delivered := 0
	var added_all: Array[Dictionary] = []
	var falls_all: Array[Dictionary] = []
	for segment_index in segments.size():
		var result := _deposit_internal(segment_index)
		if bool(result.get("ok", false)):
			delivered += int(result["count"])
			added_all.append_array(result.get("added", []))
			falls_all.append_array(result.get("falls", []))
	if delivered > 0:
		boosters_used += 1
		_refresh()
		changed.emit("booster_vacuum")
		return {
			"ok": true,
			"kind": "vacuum",
			"mode": "deliver",
			"delivered": delivered,
			"added": added_all,
			"falls": falls_all,
			"tray_size": tray.size(),
		}

	if free_tray_space() <= 0:
		return {"ok": false, "reason": "no_space"}
	var chosen_color := _dominant_color()
	if chosen_color < 0:
		return {"ok": false, "reason": "nothing_to_collect"}
	var capacity := free_tray_space()
	var collected: Array[Dictionary] = []
	var touched_segments: Dictionary = {}
	for segment_index in segments.size():
		if collected.size() >= capacity:
			break
		for cell: Dictionary in segments[segment_index]["cells"]:
			if collected.size() >= capacity:
				break
			if int(cell.get("color", -1)) == chosen_color and int(cell.get("bead_id", -1)) >= 0:
				collected.append({
					"bead_id": int(cell["bead_id"]),
					"color": chosen_color,
					"from": cell["pos"],
					"segment": segment_index,
				})
				cell["bead_id"] = -1
				cell["color"] = -1
				tray.append(chosen_color)
				touched_segments[segment_index] = true
	tray.sort()
	for segment_index: int in touched_segments.keys():
		falls_all.append_array(GravitySolver.collapse_segment(segments[segment_index]))
	if collected.is_empty():
		return {"ok": false, "reason": "nothing_to_collect"}
	boosters_used += 1
	_refresh()
	changed.emit("booster_vacuum")
	return {
		"ok": true,
		"kind": "vacuum",
		"mode": "collect",
		"color": chosen_color,
		"collected": collected.size(),
		"items": collected,
		"falls": falls_all,
		"tray_size": tray.size(),
	}


func _count_color_on_board(color_index: int, except_segment: int = -1) -> int:
	var count := 0
	for segment_index in segments.size():
		if segment_index == except_segment:
			continue
		for cell: Dictionary in segments[segment_index]["cells"]:
			if int(cell.get("color", -1)) == color_index and int(cell.get("bead_id", -1)) >= 0:
				count += 1
	return count


func _dominant_color() -> int:
	var counts := tray_counts()
	if counts.is_empty():
		for segment_index in segments.size():
			for cell: Dictionary in segments[segment_index]["cells"]:
				var color := int(cell.get("color", -1))
				if color >= 0:
					counts[color] = int(counts.get(color, 0)) + 1
	if counts.is_empty():
		return -1
	var best_color := -1
	var best_count := -1
	for color: int in counts:
		var count := int(counts[color])
		if count > best_count:
			best_count = count
			best_color = color
	return best_color


func get_stars() -> int:
	var par := int(level.get("par_moves", 24))
	if moves <= par:
		return 3
	if moves <= int(round(float(par) * 1.5)):
		return 2
	return 1
