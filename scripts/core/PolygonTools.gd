class_name PolygonTools
extends RefCounted

## Small geometry helpers shared by the board and the menu thumbnails.
##
## The extracted contours intentionally keep their source detail, but raw masks
## produce micro-serrated outlines. We run a closed Ramer–Douglas–Peucker pass,
## then Chaikin corner cutting so each segment reads as one clean shape.

static func smooth_closed(points: PackedVector2Array, tolerance: float = 2.0, iterations: int = 2) -> PackedVector2Array:
	if points.size() < 4:
		return points
	var source := _remove_duplicates(points)
	if source.size() < 4:
		return source
	var simplified := _rdp_closed(source, tolerance)
	if simplified.size() < 3:
		simplified = source
	for i in iterations:
		simplified = _chaikin(simplified)
		# Chaikin doubles the points; one gentle RDP pass keeps draw calls sane.
		simplified = _rdp_closed(simplified, tolerance * 0.35)
	if simplified.size() < 3:
		return source
	return simplified


static func _remove_duplicates(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points:
		if result.is_empty() or result[result.size() - 1].distance_to(point) > 0.01:
			result.append(point)
	if result.size() > 1 and result[0].distance_to(result[result.size() - 1]) <= 0.01:
		result.remove_at(result.size() - 1)
	return result


static func _rdp_closed(points: PackedVector2Array, tolerance: float) -> PackedVector2Array:
	var loop := points.duplicate()
	loop.append(points[0])
	var keep := PackedByteArray()
	keep.resize(loop.size())
	keep.fill(0)
	keep[0] = 1
	keep[keep.size() - 1] = 1
	_rdp_mark(loop, 0, loop.size() - 1, tolerance * tolerance, keep)
	var result := PackedVector2Array()
	for i in loop.size() - 1:
		if keep[i] != 0:
			result.append(loop[i])
	if result.size() < 3:
		return points
	return result


static func _rdp_mark(points: PackedVector2Array, start: int, finish: int, tolerance_sq: float, keep: PackedByteArray) -> void:
	if finish <= start + 1:
		return
	var first := points[start]
	var last := points[finish]
	var segment := last - first
	var segment_length_sq := segment.length_squared()
	var farthest := -1
	var farthest_distance := -1.0
	for i in range(start + 1, finish):
		var point := points[i]
		var distance_sq: float
		if segment_length_sq < 0.000001:
			distance_sq = first.distance_squared_to(point)
		else:
			var t := clampf((point - first).dot(segment) / segment_length_sq, 0.0, 1.0)
			var projected := first + segment * t
			distance_sq = projected.distance_squared_to(point)
		if distance_sq > farthest_distance:
			farthest_distance = distance_sq
			farthest = i
	if farthest >= 0 and farthest_distance > tolerance_sq:
		keep[farthest] = 1
		_rdp_mark(points, start, farthest, tolerance_sq, keep)
		_rdp_mark(points, farthest, finish, tolerance_sq, keep)


static func _chaikin(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() < 4:
		return points
	var result := PackedVector2Array()
	for i in points.size():
		var current := points[i]
		var next := points[(i + 1) % points.size()]
		result.append(current.lerp(next, 0.25))
		result.append(current.lerp(next, 0.75))
	return result
