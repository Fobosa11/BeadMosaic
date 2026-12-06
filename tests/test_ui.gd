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
	_check(int(menu.get("levels").size()) == 3 if menu.get("levels") != null else false, "menu discovers all levels")
	var cards: Array = menu.get("_cards")
	_check(cards.size() == 3, "menu builds three level cards")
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
		var before_tray := state.tray.size()
		var board: BeadBoardView = game.get("_board")
		var touch := InputEventScreenTouch.new()
		touch.pressed = true
		touch.position = board.cell_screen_position(int(picked["segment"]), int(picked["cell"]))
		board.call("_gui_input", touch)
		await get_tree().create_timer(0.9).timeout
		_check(state.tray.size() > before_tray, "screen-touch cluster reaches the tray")

	# Keep collecting until at least one tray colour can be poured home, then
	# exercise the segment-tap path too.
	for step in 5:
		if _find_deposit(state) >= 0:
			break
		var extra := _find_group(state)
		if extra.is_empty():
			break
		game.call("_on_group_pressed", int(extra["segment"]), int(extra["cell"]))
		await get_tree().create_timer(0.75).timeout
	var deposit_segment := _find_deposit(state)
	if deposit_segment >= 0:
		var before_deposit := state.tray.size()
		game.call("_on_segment_pressed", deposit_segment)
		await get_tree().create_timer(0.9).timeout
		_check(state.tray.size() < before_deposit, "UI pour moves crystals back to a rim")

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


func _find_deposit(state: BeadGameState) -> int:
	for segment_index in state.segments.size():
		if state.can_deposit(segment_index):
			return segment_index
	return -1
