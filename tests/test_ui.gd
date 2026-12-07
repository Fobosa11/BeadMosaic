extends Node

## Headless UI smoke test. Exercises the real scene tree, real save autoload and
## real animation timers, without requiring a window:
##   godot --headless --path . res://tests/test_ui.tscn

var failures: int = 0


func _ready() -> void:
	await _run()
	print("RESULT ", "OK" if failures == 0 else "FAILED", " failures=", failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("  ok  ", message)
	else:
		failures += 1
		print("  FAIL ", message)


func _run() -> void:
	get_window().size = Vector2i(1080, 1920)
	await get_tree().process_frame

	var menu_scene: PackedScene = load("res://scenes/main/main_menu.tscn")
	var menu: Node = menu_scene.instantiate()
	add_child(menu)
	for i in 6:
		await get_tree().process_frame
	_check(int(menu.get("levels").size()) == 10 if menu.get("levels") != null else false, "menu discovers all ten levels")
	var cards: Array = menu.get("_cards")
	_check(cards.size() == 10, "menu builds ten level cards")
	_check(menu.get("_hero_preview") != null, "menu builds the hero crystal preview")
	menu.queue_free()
	await get_tree().process_frame

	var game_scene: PackedScene = load("res://scenes/gameplay/gameplay.tscn")
	var game: Node = game_scene.instantiate()
	add_child(game)
	for i in 4:
		await get_tree().process_frame
	var state: BeadGameState = game.get("state")
	_check(state != null, "gameplay owns a rules state")
	_check(state != null and state.total_cells > 0, "gameplay generated a real bead lattice")
	_check(game.get("_board") != null, "board view is present")
	_check(game.get("_tray") != null, "tray view is present")

	var picked := _find_group(state)
	if not picked.is_empty():
		var moves_before := state.moves
		var tray_before := state.tray.size()
		var board: BeadBoardView = game.get("_board")
		var board_position := board.cell_screen_position(int(picked["segment"]), int(picked["cell"]))
		board.call("_handle_touch_down", board_position)
		board.call("_handle_touch_up", board_position)
		_check(state.moves == moves_before and state.tray.size() == tray_before, "a short board tap does not move crystals")

		board.call("_handle_touch_down", board_position)
		board.call("_handle_touch_move", board_position + Vector2(18.0, 0.0))
		var tray: BeadTrayView = game.get("_tray")
		var tray_drop_global := tray.get_global_rect().get_center()
		var tray_drop_local := board.get_global_transform().affine_inverse() * tray_drop_global
		board.call("_handle_touch_move", tray_drop_local)
		board.call("_handle_touch_up", tray_drop_local)
		_check(state.moves == moves_before + 1, "dragging a field cluster to the buffer is one move")
		_check(state.tray.size() > tray_before, "drag-and-drop transfers the connected group to the buffer")

		var empty_segment := _first_empty_segment(state)
		if empty_segment >= 0:
			var empty_cells: Array = state.segments[empty_segment]["cells"]
			var empty_index := -1
			for index in empty_cells.size():
				if int(empty_cells[index].get("bead_id", -1)) < 0:
					empty_index = index
					break
			if empty_index >= 0:
				var before_empty_tap_moves := state.moves
				var before_empty_tap_tray := state.tray.size()
				var empty_position := board.cell_screen_position(empty_segment, empty_index)
				board.call("_handle_touch_down", empty_position)
				board.call("_handle_touch_up", empty_position)
				_check(state.moves == before_empty_tap_moves and state.tray.size() == before_empty_tap_tray, "tapping an empty board cell has no effect")

			var color := state.get_segment_target(empty_segment)
			if state.free_tray_space() > 0:
				state.tray.append(color)
			state.tray.sort()
			tray.queue_redraw()
			var slot_index := -1
			for index in state.tray.size():
				if state.tray[index] == color:
					slot_index = index
					break
			if slot_index >= 0:
				var slot_position := tray.slot_local_position(slot_index)
				var before_buffer_tap_moves := state.moves
				var before_buffer_tap_size := state.tray.size()
				tray.call("_handle_touch_down", slot_position)
				tray.call("_handle_touch_up", slot_position)
				_check(state.moves == before_buffer_tap_moves and state.tray.size() == before_buffer_tap_size, "a short buffer tap does not pour crystals")

				var empty_global := board.get_global_transform() * board.cell_screen_position(empty_segment, maxi(0, empty_index))
				var tray_target_local := tray.get_global_transform().affine_inverse() * empty_global
				tray.call("_handle_touch_down", slot_position)
				tray.call("_handle_touch_move", tray_target_local)
				tray.call("_handle_touch_up", tray_target_local)
				_check(state.moves == before_buffer_tap_moves + 1, "dragging matching buffer crystals into a segment is one move")
				_check(state.tray.size() < before_buffer_tap_size, "buffer-to-field drag deposits matching crystals")

	# A tap with a little finger jitter starts a drag that is cancelled on
	# release. The crystals used to stay in the drag layer forever, and the
	# cached field renderer skips those ids, so they looked like they had
	# vanished until another tap cleared the leftovers.
	var board_view: BeadBoardView = game.get("_board")
	var jitter_pick := _find_group(state)
	if not jitter_pick.is_empty():
		var jitter_position: Vector2 = board_view.cell_screen_position(int(jitter_pick["segment"]), int(jitter_pick["cell"]))
		var before_jitter_moves := state.moves
		board_view.call("_handle_touch_down", jitter_position)
		board_view.call("_handle_touch_move", jitter_position + Vector2(16.0, 0.0))
		board_view.call("_handle_touch_up", jitter_position + Vector2(16.0, 0.0))
		await get_tree().create_timer(1.0).timeout
		var leftover_visuals: Dictionary = board_view.get("_visuals")
		var field: CrystalFieldRenderer = board_view.get("_field_renderer")
		var excluded: Dictionary = field.get("excluded_bead_ids") if field != null else {}
		_check(state.moves == before_jitter_moves, "a jittery tap does not spend a move")
		_check(leftover_visuals.is_empty(), "a jittery tap hands the cluster back to the field layer")
		_check(excluded.is_empty(), "the field layer stops hiding crystals after a cancelled drag")

	# Pinch zoom: two fingers spreading apart zoom in, the level point under the
	# pinch stays under the fingers, and the zoom is clamped to the allowed range.
	var zoom_center: Vector2 = board_view.size * 0.5
	var finger_a := InputEventScreenTouch.new()
	finger_a.index = 0
	finger_a.pressed = true
	finger_a.position = zoom_center + Vector2(-90.0, 0.0)
	board_view.call("_gui_input", finger_a)
	var finger_b := InputEventScreenTouch.new()
	finger_b.index = 1
	finger_b.pressed = true
	finger_b.position = zoom_center + Vector2(90.0, 0.0)
	board_view.call("_gui_input", finger_b)
	var drag_a := InputEventScreenDrag.new()
	drag_a.index = 0
	drag_a.position = zoom_center + Vector2(-180.0, 0.0)
	board_view.call("_gui_input", drag_a)
	var drag_b := InputEventScreenDrag.new()
	drag_b.index = 1
	drag_b.position = zoom_center + Vector2(180.0, 0.0)
	board_view.call("_gui_input", drag_b)
	_check(float(board_view.call("view_zoom")) > 1.5, "spreading two fingers zooms the board in")
	var release_a := InputEventScreenTouch.new()
	release_a.index = 0
	release_a.pressed = false
	release_a.position = drag_a.position
	board_view.call("_gui_input", release_a)
	var release_b := InputEventScreenTouch.new()
	release_b.index = 1
	release_b.pressed = false
	release_b.position = drag_b.position
	board_view.call("_gui_input", release_b)
	board_view.call("_zoom_about", 99.0, zoom_center)
	_check(is_equal_approx(float(board_view.call("view_zoom")), BeadBoardView.ZOOM_MAX), "zoom stops at the maximum factor")
	board_view.call("reset_view")
	_check(is_equal_approx(float(board_view.call("view_zoom")), BeadBoardView.ZOOM_MIN), "double tap or reset returns to the fitted view")

	var coins_before: int = SaveManager.coins
	game.call("_use_booster", "broom")
	await get_tree().create_timer(0.7).timeout
	_check(SaveManager.coins < coins_before, "booster spends coins once")
	_check(state.tray.is_empty(), "broom clears the tray through the UI path")
	SaveManager.add_coins(coins_before - SaveManager.coins)

	game.call("_open_pause")
	await get_tree().process_frame
	var pause: Node = game.get("_pause_overlay")
	_check(pause != null and pause.visible, "pause overlay opens")
	pause.call("close")
	await get_tree().process_frame

	# Force a solved board to exercise the victory settle animation and the
	# result overlay that follows it.
	for segment_index in state.segments.size():
		var target := state.get_segment_target(segment_index)
		for cell: Dictionary in state.segments[segment_index]["cells"]:
			cell["color"] = target
			if int(cell.get("bead_id", -1)) < 0:
				cell["bead_id"] = state.next_bead_id
				state.next_bead_id += 1
	state.tray.clear()
	state._refresh()
	var solved_board: BeadBoardView = game.get("_board")
	solved_board.sync_from_state(false)
	game.call("_check_end")
	await get_tree().create_timer(2.2).timeout
	var result: Node = game.get("_result_overlay")
	_check(result != null and result.visible, "victory settle leads into the result overlay")

	game.queue_free()
	await get_tree().process_frame


func _find_group(state: BeadGameState) -> Dictionary:
	for segment_index in state.segments.size():
		var cells: Array = state.segments[segment_index]["cells"]
		for cell_index in cells.size():
			if int(cells[cell_index].get("bead_id", -1)) < 0:
				continue
			var group := state.get_group(segment_index, cell_index)
			if group.size() > 0 and group.size() < state.free_tray_space():
				return {"segment": segment_index, "cell": cell_index}
	return {}


func _first_empty_segment(state: BeadGameState) -> int:
	for segment_index in state.segments.size():
		if state.empty_count(segment_index) > 0:
			return segment_index
	return -1


func _find_group_of_colour(state: BeadGameState, color_index: int) -> Dictionary:
	for segment_index in state.segments.size():
		var cells: Array = state.segments[segment_index]["cells"]
		for cell_index in cells.size():
			var cell: Dictionary = cells[cell_index]
			if int(cell.get("color", -1)) != color_index:
				continue
			var group := state.get_group(segment_index, cell_index)
			if group.size() > 0 and group.size() <= state.free_tray_space():
				return {"segment": segment_index, "cell": cell_index}
	return {}
