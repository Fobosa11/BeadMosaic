extends Node

## Development helper: launches a screen at 1080 x 1920, waits for layout and
## fonts, then saves a real viewport PNG. Run it with the regular (non-headless)
## executable:
##
##   godot --path . res://tools/capture_runner.tscn --resolution 1080x1920 \
##         -- --shot menu
##
## It is excluded from the Android export.

var _shot: String = "menu"
var _level_index: int = 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--shot" and i + 1 < args.size():
			_shot = args[i + 1]
		elif args[i] == "--level" and i + 1 < args.size():
			_level_index = int(args[i + 1])
	SaveManager.selected_level = clampi(_level_index, 0, 11)
	get_window().size = Vector2i(1080, 1920)
	get_window().content_scale_size = Vector2i(1080, 1920)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	await get_tree().process_frame
	await get_tree().process_frame
	var scene_path := "res://scenes/main/main_menu.tscn"
	if _shot == "game" or _shot == "midgame" or _shot == "pause" or _shot == "result" or _shot == "victory":
		scene_path = "res://scenes/gameplay/gameplay.tscn"
	var packed: PackedScene = load(scene_path) as PackedScene
	var scene: Node = packed.instantiate()
	add_child(scene)
	for i in 18:
		await get_tree().process_frame
	if _shot == "victory":
		var game_state: BeadGameState = scene.get("state")
		for segment_index in game_state.segments.size():
			var board_target := game_state.get_segment_target(segment_index)
			for cell: Dictionary in game_state.segments[segment_index]["cells"]:
				cell["color"] = board_target
				if int(cell.get("bead_id", -1)) < 0:
					cell["bead_id"] = game_state.next_bead_id
					game_state.next_bead_id += 1
		game_state.tray.clear()
		game_state._refresh()
		var board_view: BeadBoardView = scene.get("_board")
		board_view.sync_from_state(false)
		board_view.play_victory_settle()
		await get_tree().create_timer(0.32).timeout
	elif _shot == "midgame":
		var state: BeadGameState = scene.get("state")
		for step in 7:
			var picked := _find_group(state)
			if picked.is_empty():
				break
			scene.call("_on_group_pressed", int(picked["segment"]), int(picked["cell"]))
			await get_tree().create_timer(0.72).timeout
		await get_tree().create_timer(0.25).timeout
	elif _shot == "pause":
		var pause := scene.get("_pause_overlay") as PauseOverlay
		if pause != null:
			var game_level: Dictionary = scene.get("level")
			pause.configure(String(game_level.get("title", "Pattern")), _level_index + 1, 12, 0.46)
			pause.open()
			await get_tree().create_timer(0.4).timeout
	elif _shot == "result":
		var result := scene.get("_result_overlay") as ResultOverlay
		if result != null:
			var game_level: Dictionary = scene.get("level")
			result.configure(
				true,
				String(game_level.get("title", "Pattern")),
				24,
				int(game_level.get("par_moves", 24)),
				3,
				90,
				true
			)
			result.open()
			await get_tree().create_timer(0.45).timeout
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var output := "res://docs/screenshot_%s.png" % _shot
	var error := image.save_png(output)
	print("CAPTURE ", output, " ", image.get_width(), "x", image.get_height(), " err=", error)
	get_tree().quit(0 if error == OK else 1)


func _find_group(state: BeadGameState) -> Dictionary:
	if state == null:
		return {}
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
	if state == null:
		return -1
	for segment_index in state.segments.size():
		if state.can_deposit(segment_index):
			return segment_index
	return -1
