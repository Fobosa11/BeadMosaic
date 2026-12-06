class_name FloodFill
extends RefCounted

## BFS across the 6-neighbour hex graph. Only beads of the tapped colour that are
## connected inside one closed segment are part of the group.

static func connected_group(cells: Array, start_index: int) -> Array[int]:
	var result: Array[int] = []
	if start_index < 0 or start_index >= cells.size():
		return result
	var start_color := int(cells[start_index].get("color", -1))
	if start_color < 0 or int(cells[start_index].get("bead_id", -1)) < 0:
		return result
	var visited: Dictionary = {start_index: true}
	var queue: Array[int] = [start_index]
	var head := 0
	while head < queue.size():
		var index: int = queue[head]
		head += 1
		result.append(index)
		var neighbours: Array = cells[index].get("neighbours", [])
		for raw_neighbour in neighbours:
			var neighbour := int(raw_neighbour)
			if visited.has(neighbour):
				continue
			var cell: Dictionary = cells[neighbour]
			if int(cell.get("color", -1)) != start_color:
				continue
			if int(cell.get("bead_id", -1)) < 0:
				continue
			visited[neighbour] = true
			queue.append(neighbour)
	return result


static func count_colors(cells: Array) -> Dictionary:
	var counts: Dictionary = {}
	for cell: Dictionary in cells:
		var color := int(cell.get("color", -1))
		if color >= 0:
			counts[color] = int(counts.get(color, 0)) + 1
	return counts


static func largest_group(cells: Array) -> Array[int]:
	var best: Array[int] = []
	var visited: Dictionary = {}
	for i in cells.size():
		if visited.has(i) or int(cells[i].get("bead_id", -1)) < 0:
			continue
		var group := connected_group(cells, i)
		for index in group:
			visited[index] = true
		if group.size() > best.size():
			best = group
	return best
