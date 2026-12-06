class_name GravitySolver
extends RefCounted

## Collapse all beads inside one segment toward the bottom of the lattice.
##
## We compute a stable "sand pile" ordering (bottom rows first, left to right)
## and repack the surviving beads into the lowest cells. The returned movement
## records are consumed by the renderer to tween every bead individually.

static func collapse_segment(segment: Dictionary) -> Array[Dictionary]:
	var cells: Array = segment["cells"]
	var gravity_order := _gravity_order(cells)
	var occupied: Array[int] = []
	for index in gravity_order:
		var cell: Dictionary = cells[index]
		if int(cell.get("bead_id", -1)) >= 0 and int(cell.get("color", -1)) >= 0:
			occupied.append(index)
	if occupied.is_empty():
		return []

	var payloads: Array[Dictionary] = []
	for index in occupied:
		var cell: Dictionary = cells[index]
		payloads.append({
			"bead_id": int(cell["bead_id"]),
			"color": int(cell["color"]),
			"from": cell["pos"],
			"from_index": index,
		})

	for cell in cells:
		cell["bead_id"] = -1
		cell["color"] = -1

	var moved: Array[Dictionary] = []
	for slot in occupied.size():
		var destination_index: int = gravity_order[slot]
		var destination: Dictionary = cells[destination_index]
		var payload: Dictionary = payloads[slot]
		destination["bead_id"] = payload["bead_id"]
		destination["color"] = payload["color"]
		if int(payload["from_index"]) != destination_index:
			moved.append({
				"bead_id": int(payload["bead_id"]),
				"color": int(payload["color"]),
				"from": payload["from"],
				"to": destination["pos"],
				"from_index": int(payload["from_index"]),
				"to_index": destination_index,
			})
	return moved


static func empty_cells_top_first(segment: Dictionary) -> Array[int]:
	var cells: Array = segment["cells"]
	var result: Array[int] = []
	for i in cells.size():
		if int(cells[i].get("bead_id", -1)) < 0:
			result.append(i)
	result.sort_custom(func(a: int, b: int) -> bool:
		var pa: Vector2 = cells[a]["pos"]
		var pb: Vector2 = cells[b]["pos"]
		if not is_equal_approx(pa.y, pb.y):
			return pa.y < pb.y
		return pa.x < pb.x
	)
	return result


static func _gravity_order(cells: Array) -> Array[int]:
	var order: Array[int] = []
	for i in cells.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		var pa: Vector2 = cells[a]["pos"]
		var pb: Vector2 = cells[b]["pos"]
		if not is_equal_approx(pa.y, pb.y):
			return pa.y > pb.y
		return pa.x < pb.x
	)
	return order
