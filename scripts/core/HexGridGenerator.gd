class_name HexGridGenerator
extends RefCounted

## Builds a globally aligned triangular lattice inside arbitrary closed polygons.
## Every lattice point becomes one bead cell. Cells never cross a segment border,
## and the 6-neighbour graph is restricted to the segment that owns the cell.

const CIRCLE_PACK := 1.0
const EDGE_MARGIN_FACTOR := 0.55
const BEAD_DIAMETER_FACTOR := 2.30940107676


static func build(segments: Array[Dictionary], bead_radius: float) -> Dictionary:
	var col_step := 2.0 * bead_radius * CIRCLE_PACK
	var row_step := sqrt(3.0) * bead_radius * CIRCLE_PACK
	var margin := bead_radius * EDGE_MARGIN_FACTOR
	var built_segments: Array[Dictionary] = []
	var total_cells := 0

	for segment in segments:
		var polygon: PackedVector2Array = segment["polygon"]
		var holes: Array = segment.get("holes", [])
		var cells := _cells_in_polygon(polygon, holes, col_step, row_step, margin)
		var segment_bounds := _bounds_of(polygon)
		var key_to_index: Dictionary = {}
		for i in cells.size():
			key_to_index[Vector2i(int(cells[i]["col"]), int(cells[i]["row"]))] = i
		for i in cells.size():
			var cell: Dictionary = cells[i]
			var col := int(cell["col"])
			var row := int(cell["row"])
			var neighbours: Array[int] = []
			var offsets: Array[Vector2i] = []
			if row % 2 == 0:
				offsets = [
					Vector2i(-1, -1), Vector2i(0, -1),
					Vector2i(-1, 0), Vector2i(1, 0),
					Vector2i(-1, 1), Vector2i(0, 1),
				]
			else:
				offsets = [
					Vector2i(0, -1), Vector2i(1, -1),
					Vector2i(-1, 0), Vector2i(1, 0),
					Vector2i(0, 1), Vector2i(1, 1),
				]
			for offset in offsets:
				var key := Vector2i(col + offset.x, row + offset.y)
				if key_to_index.has(key):
					neighbours.append(int(key_to_index[key]))
			cell["neighbours"] = neighbours
			cell["color"] = -1
			cell["bead_id"] = -1
		var built := segment.duplicate(false)
		built["cells"] = cells
		built["cell_count"] = cells.size()
		built["bounds"] = segment_bounds
		built["decorative"] = cells.is_empty()
		built_segments.append(built)
		total_cells += cells.size()

	return {
		"segments": built_segments,
		"total_cells": total_cells,
		"col_step": col_step,
		"row_step": row_step,
	}


static func _cells_in_polygon(polygon: PackedVector2Array, holes: Array, col_step: float, row_step: float, margin: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if polygon.size() < 3:
		return result
	var hit_radius := margin / EDGE_MARGIN_FACTOR * 1.12
	var bounds := _bounds_of(polygon)
	bounds = bounds.grow(col_step * 0.5)
	var row_start := int(floor(bounds.position.y / row_step)) - 1
	var row_end := int(ceil(bounds.end.y / row_step)) + 1
	for row in range(row_start, row_end + 1):
		var row_offset := 0.5 if row % 2 != 0 else 0.0
		var col_start := int(floor(bounds.position.x / col_step - row_offset)) - 1
		var col_end := int(ceil(bounds.end.x / col_step - row_offset)) + 1
		for col in range(col_start, col_end + 1):
			var center := Vector2((float(col) + row_offset) * col_step, float(row) * row_step)
			if not Geometry2D.is_point_in_polygon(center, polygon):
				continue
			if _distance_to_polygon(center, polygon) < margin:
				continue
			var in_hole := false
			for hole: PackedVector2Array in holes:
				if Geometry2D.is_point_in_polygon(center, hole) or _distance_to_polygon(center, hole) < margin:
					in_hole = true
					break
			if in_hole:
				continue
			result.append({
				"pos": center,
				"rect": Rect2(center - Vector2.ONE * hit_radius, Vector2.ONE * hit_radius * 2.0),
				"col": col,
				"row": row,
				"neighbours": [],
				"color": -1,
				"bead_id": -1,
			})
	return result


static func _bounds_of(polygon: PackedVector2Array) -> Rect2:
	var first := polygon[0]
	var minimum := first
	var maximum := first
	for point in polygon:
		minimum.x = minf(minimum.x, point.x)
		minimum.y = minf(minimum.y, point.y)
		maximum.x = maxf(maximum.x, point.x)
		maximum.y = maxf(maximum.y, point.y)
	return Rect2(minimum, maximum - minimum)


static func _distance_to_polygon(point: Vector2, polygon: PackedVector2Array) -> float:
	var best := INF
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		var closest := Geometry2D.get_closest_point_to_segment(point, a, b)
		best = minf(best, point.distance_to(closest))
	return best


static func find_cell_at(cells: Array[Dictionary], local_point: Vector2, radius: float) -> int:
	var best_index := -1
	var best_distance := radius * 1.08
	for i in cells.size():
		if int(cells[i].get("bead_id", -1)) < 0:
			continue
		var center: Vector2 = cells[i]["pos"]
		var distance := local_point.distance_to(center)
		if distance <= best_distance:
			best_distance = distance
			best_index = i
	return best_index


static func bounds_for_segments(segments: Array[Dictionary]) -> Rect2:
	var first := true
	var bounds := Rect2()
	for segment in segments:
		var polygon: PackedVector2Array = segment["polygon"]
		for point in polygon:
			if first:
				bounds = Rect2(point, Vector2.ZERO)
				first = false
			else:
				bounds = bounds.expand(point)
	return bounds
