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
	_check(state != null and state.total_cells > 100, "gameplay generated a real bead lattice")
	_check(game.get("_board") != null, "board view is present")
	_check(game.get("_tray") != null, "tray view is present")

	var picked := _find_group(state)
	if not picked.is_empty():
		var moves_before := state.moves
		var board: BeadBoardView = game.get("_board")
		var touch := InputEventScreenTouch.new()
		touch.pressed = true
		touch.position = board.cell_screen_position(int(picked["segment"]), int(picked["cell"]))
		board.call("_gui_input", touch)
		await get_tree().create_timer(1.0).timeout
		_check(state.moves == moves_before + 1, "screen-touch cluster is collected as one move")

	# Make sure there is an empty segment and matching crystals in the tray, then
	# explicitly tap that segment. This is the player choice required by the rules.
	var pour_segment := _first_empty_segment(state)
	if pour_segment >= 0:
		var target_color := state.get_segment_target(pour_segment)
		if state.tray_count_of(target_color) <= 0:
			var matching := _find_group_of_colour(state, target_color)
			if not matching.is_empty():
				game.call("_on_group_pressed", int(matching["segment"]), int(matching["cell"]))
				await get_tree().create_timer(1.0).timeout
		if state.tray_count_of(target_color) > 0:
			var tray_before := state.tray.size()
			game.call("_on_segment_pressed", pour_segment)
			await get_tree().create_timer(1.0).timeout
			_check(state.tray.size() <= tray_before, "player-selected pour is accepted")
			_check(state.empty_count(pour_segment) == 0 or state.tray_count_of(target_color) == 0, "pour fills the chosen rim or leaves surplus")

	var coins_before: int = SaveManager.coins
	game.call("_use_booster", "broom")
	await get_tree().create_timer(0.95).timeout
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
	var board_view: BeadBoardView = game.get("_board")
	board_view.sync_from_state(false)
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
			if group.size() > 0 and group.size() <= state.free_tray_space():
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
