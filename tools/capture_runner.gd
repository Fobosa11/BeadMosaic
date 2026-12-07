extends Node

## Development helper: launches a screen at 1080 x 1920, waits for layout and
## fonts, then saves a real viewport PNG into docs/screenshots/. Run it with the
## regular (non-headless) executable, because the headless display server has no
## viewport texture to read back:
##
##   godot --path . res://tools/capture_runner.tscn -- --shot menu
##   godot --path . res://tools/capture_runner.tscn -- --shot midgame --level 2
##
## Available shots: menu, gameplay, midgame, drag, pause, win.
## It is excluded from the Android export.

const SHOT_DIR := "res://docs/screenshots"
const GAMEPLAY_SHOTS := ["gameplay", "game", "midgame", "drag", "zoom", "pause", "win", "result", "victory"]

var _shot: String = "menu"
var _level_index: int = 4
var _scene: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--shot" and i + 1 < args.size():
			_shot = args[i + 1]
		elif args[i] == "--level" and i + 1 < args.size():
			_level_index = int(args[i + 1])
	if _shot == "game":
		_shot = "gameplay"
	elif _shot == "result" or _shot == "victory":
		_shot = "win"
	_level_index = clampi(_level_index, 0, 9)
	# Screenshots should look like a fresh install: no stars or best-move records
	# left over from earlier capture runs.
	SaveManager.reset_progress()
	SaveManager.selected_level = _level_index
	SaveManager.unlocked_count = 10
	get_window().size = Vector2i(1080, 1920)
	get_window().content_scale_size = Vector2i(1080, 1920)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	await get_tree().process_frame
	await get_tree().process_frame
	var scene_path := "res://scenes/main/main_menu.tscn"
	if GAMEPLAY_SHOTS.has(_shot):
		scene_path = "res://scenes/gameplay/gameplay.tscn"
	var packed: PackedScene = load(scene_path) as PackedScene
	_scene = packed.instantiate()
	add_child(_scene)
	for i in 18:
		await get_tree().process_frame

	match _shot:
		"midgame":
			_apply_moves(8)
			await get_tree().create_timer(0.35).timeout
		"drag":
			_apply_moves(5)
			await get_tree().create_timer(0.30).timeout
			_pose_drag()
			await get_tree().create_timer(0.30).timeout
		"zoom":
			var zoom_board: BeadBoardView = _scene.get("_board")
			if zoom_board != null:
				zoom_board.call("_zoom_about", 2.1, zoom_board.size * 0.5)
				await get_tree().create_timer(0.35).timeout
		"pause":
			_apply_moves(5)
			await get_tree().create_timer(0.30).timeout
			var pause := _scene.get("_pause_overlay") as PauseOverlay
			if pause != null:
				var game_state: BeadGameState = _scene.get("state")
				var game_level: Dictionary = _scene.get("level")
				pause.configure(String(game_level.get("title", "Pattern")), _level_index + 1, game_state.moves, game_state.progress_ratio())
				pause.open()
				await get_tree().create_timer(0.45).timeout
		"win":
			_apply_moves(16)
			_solve_board()
			await get_tree().create_timer(0.30).timeout
			var result := _scene.get("_result_overlay") as ResultOverlay
			if result != null:
				var game_state: BeadGameState = _scene.get("state")
				var game_level: Dictionary = _scene.get("level")
				var best := int(game_level.get("par_moves", 24))
				result.configure(
					true,
					String(game_level.get("title", "Pattern")),
					game_state.moves,
					best,
					3,
					90,
					_level_index + 1 < 10
				)
				result.open()
				await get_tree().create_timer(0.5).timeout

	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var output := "%s/%s.png" % [SHOT_DIR, _shot]
	var error := image.save_png(output)
	print("CAPTURE ", output, " ", image.get_width(), "x", image.get_height(), " err=", error)
	get_tree().quit(0 if error == OK else 1)


## Plays a few realistic moves: lift a connected group into the buffer, then
## pour the matching colour back into a free segment. Views are refreshed once so
## the screenshot is stable.
func _apply_moves(count: int) -> void:
	var game_state: BeadGameState = _scene.get("state")
	if game_state == null:
		return
	for step in count:
		var picked := _find_group(game_state)
		if picked.is_empty():
			break
		var segment := int(picked["segment"])
		var cell := int(picked["cell"])
		var color := int(game_state.get_cell(segment, cell)["color"])
		var extracted := game_state.extract_group(segment, cell)
		if not bool(extracted.get("ok", false)):
			break
		if step % 3 != 2:
			var target := _matching_segment(game_state, color, segment)
			if target >= 0:
				game_state.deposit_into_segment(target)
	_sync_views()


## Poses the board halfway through a drag so the screenshot shows the lifted
## cluster following the finger and the matching drop target highlighted.
func _pose_drag() -> void:
	var game_state: BeadGameState = _scene.get("state")
	var board: BeadBoardView = _scene.get("_board")
	if game_state == null or board == null:
		return
	var picked := _find_group(game_state)
	if picked.is_empty():
		return
	var segment := int(picked["segment"])
	var cell_index := int(picked["cell"])
	var cell: Dictionary = game_state.get_cell(segment, cell_index)
	var color := int(cell["color"])
	var start: Vector2 = board.call("_level_to_local", cell["pos"])
	board.call("_handle_touch_down", start)
	var lifted := start + Vector2(-30.0, -150.0)
	board.call("_handle_touch_move", lifted)
	var target := _matching_segment(game_state, color, segment)
	if target >= 0:
		var centers: Array = board.get("_segment_centers")
		if target < centers.size():
			board.set_drop_preview(color, board.get_global_transform() * (centers[target] as Vector2))
	board.queue_redraw()


func _solve_board() -> void:
	var game_state: BeadGameState = _scene.get("state")
	if game_state == null:
		return
	for segment_index in game_state.segments.size():
		var board_target := game_state.get_segment_target(segment_index)
		for cell: Dictionary in game_state.segments[segment_index]["cells"]:
			cell["color"] = board_target
			if int(cell.get("bead_id", -1)) < 0:
				cell["bead_id"] = game_state.next_bead_id
				game_state.next_bead_id += 1
	game_state.tray.clear()
	game_state._refresh()
	_sync_views()


func _sync_views() -> void:
	var board: BeadBoardView = _scene.get("_board")
	var tray: BeadTrayView = _scene.get("_tray")
	if board != null:
		board.sync_from_state(false)
	if tray != null:
		tray.queue_redraw()
	_scene.call("_update_hud")


func _find_group(game_state: BeadGameState) -> Dictionary:
	if game_state == null:
		return {}
	var best := {}
	var best_size := 0
	for segment_index in game_state.segments.size():
		var cells: Array = game_state.segments[segment_index]["cells"]
		for cell_index in cells.size():
			if int(cells[cell_index].get("bead_id", -1)) < 0:
				continue
			var group := game_state.get_group(segment_index, cell_index)
			if group.size() <= best_size or group.size() > game_state.free_tray_space():
				continue
			best_size = group.size()
			best = {"segment": segment_index, "cell": cell_index}
	return best


func _matching_segment(game_state: BeadGameState, color: int, except_segment: int) -> int:
	for segment_index in game_state.segments.size():
		if segment_index == except_segment:
			continue
		if game_state.get_segment_target(segment_index) == color and game_state.can_deposit(segment_index):
			return segment_index
	return -1
