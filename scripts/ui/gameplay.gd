extends Control

## Gameplay screen: owns the rules state, maps gestures to rules calls and
## orchestrates crystal flights. The model is instant and the animation layer is
## purely visual, so a dropped frame can never corrupt the puzzle.

const DESIGN_SIZE := Vector2(1080.0, 1920.0)
const DESIGN_RATIO := 1080.0 / 1920.0
const BOOSTER_PRICES := {"broom": 60, "wand": 160, "vacuum": 110}

var levels: Array[Dictionary] = []
var level_index: int = 0
var level: Dictionary = {}
var state: BeadGameState

var _content: Control
var _board: BeadBoardView
var _tray: BeadTrayView
var _level_label: Label
var _coin_label: Label
var _energy_label: Label
var _buffer_label: Label
var _stats_label: Label
var _toast: ToastBanner
var _pause_overlay: PauseOverlay
var _result_overlay: ResultOverlay
var _booster_tiles: Dictionary = {}
var _fade_layer: ColorRect
var _energy_timer: Timer
var _busy: bool = false
var _ending: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	levels = LevelLoader.list_levels("res://levels")
	if levels.is_empty():
		_build_error_screen("No patterns found in res://levels/.")
		return
	level_index = clampi(SaveManager.selected_level, 0, levels.size() - 1)
	level = levels[level_index]
	state = BeadGameState.new()
	if not state.setup(level):
		_build_error_screen("This pattern has no usable hex cells. Check its polygons.")
		return
	_build_ui()
	_board.motion_enabled = SaveManager.motion_enabled
	_board.set_state(state, false)
	_tray.set_state(state)
	_tray.set_bead_diameter_px(_board.get_bead_diameter_px())
	_update_hud()
	SaveManager.profile_changed.connect(_on_profile_changed)
	_energy_timer = Timer.new()
	_energy_timer.wait_time = 10.0
	_energy_timer.timeout.connect(_refresh_energy_label)
	add_child(_energy_timer)
	_energy_timer.start()
	modulate = Color(1.0, 1.0, 1.0, 0.0)
	var intro := create_tween()
	intro.tween_property(self, "modulate:a", 1.0, 0.28)


func _build_error_screen(message: String) -> void:
	var backdrop := BeadBackdrop.new()
	backdrop.z_index = -2
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var panel := BeadUI.panel(Color(1.0, 1.0, 1.0, 0.92), 32, Color(1.0, 1.0, 1.0, 0.8), 2, 16)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(760.0, 240.0)
	add_child(panel)
	var label := BeadUI.display_label(message, 28, BeadPalette.INK, 600)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(label)


func _build_ui() -> void:
	var backdrop := BeadBackdrop.new()
	backdrop.variant = "game"
	# The board draws its settled crystals on a CrystalFieldRenderer child that
	# sits one layer behind the board itself. Park the backdrop below that layer,
	# otherwise this opaque gradient would paint over every crystal.
	backdrop.z_index = -2
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var aspect := AspectRatioContainer.new()
	aspect.ratio = DESIGN_RATIO
	aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	aspect.alignment_horizontal = AspectRatioContainer.ALIGNMENT_CENTER
	aspect.alignment_vertical = AspectRatioContainer.ALIGNMENT_CENTER
	aspect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(aspect)
	_content = Control.new()
	_content.custom_minimum_size = DESIGN_SIZE
	_content.size = DESIGN_SIZE
	aspect.add_child(_content)

	_build_header()
	_build_board()
	_build_tray()
	_build_boosters()
	_build_overlays()
	_fade_layer = ColorRect.new()
	_fade_layer.color = BeadPalette.BG_TOP
	_fade_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.modulate.a = 0.0
	_content.add_child(_fade_layer)


func _build_header() -> void:
	var pause := BeadUI.round_button("pause", 96.0, Color(1.0, 1.0, 1.0, 0.90), BeadPalette.INK)
	pause.position = Vector2(24.0, 32.0)
	pause.tooltip_text = "Pause and options"
	pause.pressed.connect(_open_pause)
	_content.add_child(pause)
	var restart := BeadUI.round_button("restart", 96.0, Color(1.0, 1.0, 1.0, 0.90), BeadPalette.INK)
	restart.position = Vector2(132.0, 32.0)
	restart.tooltip_text = "Restart pattern"
	restart.pressed.connect(_reload_level)
	_content.add_child(restart)

	var level_pill := BeadUI.panel(Color(0.35, 0.65, 0.99, 1.0), 31, Color(1.0, 1.0, 1.0, 0.50), 2, 9)
	level_pill.position = Vector2(240.0, 38.0)
	level_pill.size = Vector2(250.0, 84.0)
	_content.add_child(level_pill)
	_level_label = BeadUI.display_label("LEVEL %02d" % (level_index + 1), 32, BeadPalette.PAPER, 700)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_pill.add_child(_level_label)

	var energy_pill := _make_stat_pill("bolt", BeadPalette.SKY, "100/100", 250.0)
	energy_pill.position = Vector2(506.0, 38.0)
	_content.add_child(energy_pill)
	_energy_label = energy_pill.get_meta("value_label") as Label

	var coin_pill := _make_stat_pill("coin", BeadPalette.GOLD, "1 225", 278.0)
	coin_pill.position = Vector2(770.0, 38.0)
	_content.add_child(coin_pill)
	_coin_label = coin_pill.get_meta("value_label") as Label


func _make_stat_pill(icon: String, icon_color: Color, text: String, width: float) -> PanelContainer:
	var pill := BeadUI.panel(Color(1.0, 1.0, 1.0, 0.92), 30, Color(1.0, 1.0, 1.0, 0.85), 2, 8)
	pill.custom_minimum_size = Vector2(width, 84.0)
	pill.size = Vector2(width, 84.0)
	var margin := MarginContainer.new()
	BeadUI.set_margins(margin, 14, 10, 14, 10)
	pill.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	margin.add_child(row)
	var icon_view := IconView.new()
	icon_view.custom_minimum_size = Vector2(42.0, 42.0)
	icon_view.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon_view)
	icon_view.configure(icon, icon_color, 0.88)
	var value := BeadUI.display_label(text, 32, BeadPalette.INK, 700)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(value)
	pill.set_meta("value_label", value)
	return pill


func _build_board() -> void:
	_board = BeadBoardView.new()
	_board.position = Vector2(54.0, 138.0)
	_board.size = Vector2(972.0, 1022.0)
	_board.group_drag_started.connect(_on_group_drag_started)
	_board.group_drag_moved.connect(_on_group_drag_moved)
	_board.group_drag_ended.connect(_on_group_drag_ended)
	_board.resized.connect(_sync_tray_bead_size)
	_content.add_child(_board)


func _build_tray() -> void:
	var tray_panel := BeadUI.panel(Color(1.0, 1.0, 1.0, 0.94), 30, Color(1.0, 1.0, 1.0, 0.85), 2, 16)
	tray_panel.name = "TrayPanel"
	tray_panel.position = Vector2(32.0, 1178.0)
	tray_panel.size = Vector2(1016.0, 360.0)
	_content.add_child(tray_panel)
	var margin := MarginContainer.new()
	BeadUI.set_margins(margin, 18, 12, 18, 14)
	tray_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	margin.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	column.add_child(header)
	var caption := BeadUI.label("BUFFER", 24, BeadPalette.INK_FAINT, 700, true)
	header.add_child(caption)
	var expand := Control.new()
	expand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	expand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(expand)
	_stats_label = BeadUI.label("MOVES 00  ·  SORTED 25%", 20, BeadPalette.alpha(BeadPalette.INK_FAINT, 0.90), 700)
	_stats_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_stats_label)
	var buffer_gap := Control.new()
	buffer_gap.custom_minimum_size = Vector2(24.0, 0.0)
	buffer_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(buffer_gap)
	_buffer_label = BeadUI.display_label("0 / 60", 24, BeadPalette.INK, 700)
	header.add_child(_buffer_label)
	_tray = BeadTrayView.new()
	_tray.set_board_view(_board)
	_tray.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tray.custom_minimum_size = Vector2(0.0, 282.0)
	_tray.tray_drag_started.connect(_on_tray_drag_started)
	_tray.tray_drag_moved.connect(_on_tray_drag_moved)
	_tray.tray_drag_ended.connect(_on_tray_drag_ended)
	column.add_child(_tray)


func _build_boosters() -> void:
	var row := HBoxContainer.new()
	row.position = Vector2(32.0, 1550.0)
	row.size = Vector2(1016.0, 244.0)
	row.add_theme_constant_override("separation", 10)
	_content.add_child(row)
	var config := [
		["broom", "Broom", 60, BeadPalette.CORAL],
		["wand", "Wand", 160, BeadPalette.VIOLET],
		["vacuum", "Vacuum", 110, BeadPalette.SKY],
	]
	for entry in config:
		var tile := BoosterTile.new()
		tile.custom_minimum_size = Vector2(330.0, 240.0)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.configure(String(entry[0]), String(entry[1]), int(entry[2]), entry[3])
		tile.pressed.connect(_use_booster.bind(String(entry[0])))
		row.add_child(tile)
		_booster_tiles[String(entry[0])] = tile


func _build_overlays() -> void:
	_toast = ToastBanner.new()
	_content.add_child(_toast)
	_toast.place_center(DESIGN_SIZE.x, 1110.0, 760.0)
	_pause_overlay = PauseOverlay.new()
	_content.add_child(_pause_overlay)
	_pause_overlay.resume_requested.connect(_on_pause_resume)
	_pause_overlay.restart_requested.connect(_reload_level)
	_pause_overlay.menu_requested.connect(_go_to_menu)
	_result_overlay = ResultOverlay.new()
	_content.add_child(_result_overlay)
	_result_overlay.replay_requested.connect(_reload_level)
	_result_overlay.next_requested.connect(_play_next_level)
	_result_overlay.menu_requested.connect(_go_to_menu)


func _update_hud() -> void:
	if state == null:
		return
	_buffer_label.text = "%d / %d" % [state.tray.size(), state.tray_capacity]
	_coin_label.text = _format_number(SaveManager.coins)
	_energy_label.text = "%d/%d" % [SaveManager.refresh_energy(), SaveManager.ENERGY_MAX]
	_level_label.text = "LEVEL %02d" % (level_index + 1)
	var matched := int(round(state.progress_ratio() * 100.0))
	_stats_label.text = "MOVES %02d  ·  SORTED %d%%" % [state.moves, matched]
	for kind: String in _booster_tiles:
		var tile: BoosterTile = _booster_tiles[kind]
		tile.refresh_state(SaveManager.coins >= int(BOOSTER_PRICES[kind]), _busy)


func _refresh_energy_label() -> void:
	if is_instance_valid(_energy_label):
		_energy_label.text = "%d/%d" % [SaveManager.refresh_energy(), SaveManager.ENERGY_MAX]


func _on_profile_changed() -> void:
	_update_hud()


func _on_group_drag_started(segment_index: int, cell_index: int, group_cells: Array[int]) -> void:
	if _busy or _ending or state == null:
		return
	_busy = true
	_tray.set_interactive(false)
	_refresh_booster_states()


func _on_group_drag_moved(global_position: Vector2) -> void:
	# Visual feedback handled by board view
	pass


func _on_group_drag_ended(global_position: Vector2, target_segment: int) -> void:
	if _ending or state == null:
		_finish_drag()
		return
	var drag: Dictionary = _board._drag_group
	var was_dragged := _board._drag_activated
	if not was_dragged:
		_finish_drag()
		return

	var source_segment := int(drag["segment"])
	var source_cell := int(drag["source_cell"])
	var color := int(drag["color"])
	if target_segment < 0 and _tray.get_global_rect().has_point(global_position):
		var extract_result := state.extract_group(source_segment, source_cell)
		if bool(extract_result.get("ok", false)):
			SaveManager.haptic(12)
			var extract_exit_positions := {}
			var tray_center := _tray_center_local()
			for bead_id: int in drag["bead_ids"]:
				extract_exit_positions[bead_id] = tray_center
			_board.sync_from_state(true, {}, extract_exit_positions)
			_tray.queue_redraw()
		else:
			_board._return_group_to_origin()
			if String(extract_result.get("reason", "")) == "buffer_full":
				_toast.show_message("The buffer has no room for this group.", 2.0, BeadPalette.AMBER)
	elif target_segment >= 0 and target_segment != source_segment and state.get_segment_target(target_segment) == color:
		var move_result := state.move_group_into_segment(source_segment, source_cell, target_segment)
		if bool(move_result.get("ok", false)):
			SaveManager.haptic(12)
			var move_exit_positions := {}
			var tray_center := _tray_center_local()
			for bead_id: int in move_result.get("overflow_bead_ids", []):
				move_exit_positions[int(bead_id)] = tray_center
			_board.sync_from_state(true, {}, move_exit_positions)
			_tray.queue_redraw()
			if int(move_result.get("overflow", 0)) > 0:
				_toast.show_message("%d placed; %d extra moved to the buffer." % [
					int(move_result.get("placed", 0)),
					int(move_result.get("overflow", 0)),
				], 1.8, BeadPalette.PAPER)
		else:
			_board._return_group_to_origin()
			if String(move_result.get("reason", "")) == "buffer_full":
				_toast.show_message("No room in the buffer for the extra crystals.", 2.0, BeadPalette.AMBER)
	else:
		_board._return_group_to_origin()

	_finish_drag()
	_check_end()


func _finish_drag() -> void:
	_busy = false
	_board.set_interactive(not _ending)
	_tray.set_interactive(not _ending)
	_refresh_booster_states()
	_update_hud()


func _on_tray_drag_started(color_index: int, count: int, slot_indices: Array[int]) -> void:
	if _busy or _ending or state == null:
		return
	_busy = true
	_board.set_interactive(false)
	_refresh_booster_states()


func _on_tray_drag_moved(global_position: Vector2) -> void:
	if _tray._drag_activated:
		_board.set_drop_preview(_tray._drag_color, global_position)


func _on_tray_drag_ended(global_position: Vector2, target_segment: int) -> void:
	_board.clear_drop_preview()
	if _ending or state == null or not _tray._drag_activated:
		_finish_drag()
		return
	var color := _tray._drag_color
	if target_segment >= 0 and state.get_segment_target(target_segment) == color and state.can_deposit(target_segment):
		var source_local := _board.get_global_transform().affine_inverse() * global_position
		var result := state.deposit_into_segment(target_segment)
		if bool(result.get("ok", false)):
			SaveManager.haptic(12)
			var spawn_positions := {}
			for entry: Dictionary in result.get("added", []):
				spawn_positions[int(entry["bead_id"])] = source_local
			_board.sync_from_state(true, spawn_positions, {})
			_tray.queue_redraw()
			var remaining := state.tray_count_of(color)
			if remaining > 0:
				_toast.show_message("%d placed; %d extra remain in the buffer." % [int(result.get("count", 0)), remaining], 1.8, BeadPalette.PAPER)
	else:
		_toast.show_message("Drop on an empty segment with the matching color.", 1.8, BeadPalette.PAPER)

	_finish_drag()
	_check_end()


func _use_booster(kind: String) -> void:
	if _busy or _ending or state == null:
		return
	var price := int(BOOSTER_PRICES.get(kind, 0))
	if SaveManager.coins < price:
		_toast.show_message("Not enough coins for the %s." % kind.capitalize(), 2.0, BeadPalette.AMBER)
		return
	_busy = true
	_board.set_interactive(false)
	_tray.set_interactive(false)
	_refresh_booster_states()
	var before_ids := _board_bead_ids()
	var before_center := _tray_center_local()
	var result: Dictionary
	match kind:
		"broom":
			result = state.booster_shuffle()
		"wand":
			result = state.booster_wand()
		"vacuum":
			result = state.booster_vacuum()
		_:
			result = {"ok": false, "reason": "unknown"}
	if not bool(result.get("ok", false)):
		_busy = false
		_board.set_interactive(true)
		_tray.set_interactive(true)
		_refresh_booster_states()
		var reason := String(result.get("reason", ""))
		if reason == "no_target":
			_toast.show_message("The wand needs an empty shape with available colour.", 2.2, BeadPalette.PAPER)
		elif reason == "nothing_to_collect":
			_toast.show_message("Nothing to vacuum right now.", 1.9, BeadPalette.PAPER)
		elif reason == "no_space":
			_toast.show_message("The buffer is full — pour something back first.", 2.2, BeadPalette.AMBER)
		else:
			_toast.show_message("The booster cannot help right now.", 1.9, BeadPalette.PAPER)
		return
	SaveManager.spend_coins(price)
	SaveManager.haptic(18)
	var after_ids := _board_bead_ids()
	var spawn_positions := {}
	var spawn_index := 0
	for id: int in after_ids:
		if before_ids.has(id):
			continue
		spawn_positions[id] = before_center + Vector2(float(spawn_index % 3) * 12.0 - 12.0, float(spawn_index / 3) * 10.0)
		spawn_index += 1
	var exit_positions := {}
	var vacuum_collect := kind == "vacuum" and String(result.get("mode", "")) == "collect"
	if vacuum_collect:
		for i in int(result.get("collected", 0)):
			var item: Dictionary = result["items"][i]
			exit_positions[int(item["bead_id"])] = before_center + Vector2(float(i % 3) * 12.0, float(i / 3) * 8.0)
	_board.sync_from_state(true, spawn_positions, exit_positions)
	var tray_changed_immediately := not vacuum_collect
	if tray_changed_immediately:
		_tray.queue_redraw()
	await get_tree().create_timer(0.55).timeout
	if not is_inside_tree():
		return
	_tray.queue_redraw()
	_busy = false
	_board.set_interactive(true)
	_tray.set_interactive(true)
	_update_hud()
	_check_end()
	if not _ending and kind == "broom":
		_toast.show_message("Broom: field and buffer reshuffled.", 1.8, BeadPalette.PAPER)
	elif not _ending and kind == "wand":
		var color: Color = state.palette[int(result.get("color", 0))]
		_toast.show_message("Wand filled %d %s crystals." % [int(result.get("filled", 0)), BeadPalette.human_name(color).to_lower()], 1.9, BeadPalette.PAPER)


func _board_bead_ids() -> Dictionary:
	var ids: Dictionary = {}
	if state == null:
		return ids
	for segment in state.segments:
		for cell: Dictionary in segment["cells"]:
			var id := int(cell.get("bead_id", -1))
			if id >= 0:
				ids[id] = true
	return ids


func _tray_center_local() -> Vector2:
	if not is_instance_valid(_tray):
		return Vector2(504.0, 760.0)
	var global_center := _tray.get_global_rect().get_center()
	return _board.get_global_transform().affine_inverse() * global_center


func _refresh_booster_states() -> void:
	for kind: String in _booster_tiles:
		var tile: BoosterTile = _booster_tiles[kind]
		tile.refresh_state(SaveManager.coins >= int(BOOSTER_PRICES[kind]), _busy)


func _sync_tray_bead_size() -> void:
	if is_instance_valid(_tray) and is_instance_valid(_board):
		_tray.set_bead_diameter_px(_board.get_bead_diameter_px())


func _check_end() -> void:
	if _ending:
		return
	if state.won:
		_ending = true
		_board.set_interactive(false)
		_tray.set_interactive(false)
		_refresh_booster_states()
		_show_win()
	elif state.lost:
		_ending = true
		_board.set_interactive(false)
		_tray.set_interactive(false)
		_refresh_booster_states()
		_show_loss()


func _show_win() -> void:
	var settle_time := _board.play_victory_settle()
	await get_tree().create_timer(maxf(0.2, settle_time + 0.08)).timeout
	if not is_inside_tree():
		return
	var stars := state.get_stars()
	var reward := 45 + stars * 15
	var level_id := String(level.get("id", ""))
	SaveManager.complete_level(level_index, level_id, state.moves, stars, reward)
	var best := SaveManager.get_best_moves(level_id)
	_result_overlay.configure(true, String(level.get("title", "Pattern")), state.moves, best, stars, reward, level_index + 1 < levels.size())
	_result_overlay.open()


func _show_loss() -> void:
	var level_id := String(level.get("id", ""))
	var best := SaveManager.get_best_moves(level_id)
	_result_overlay.configure(false, String(level.get("title", "Pattern")), state.moves, best, 0, 0, false)
	await get_tree().create_timer(0.2).timeout
	if not is_inside_tree():
		return
	_result_overlay.open()


func _open_pause() -> void:
	if _busy or _ending:
		return
	if _pause_overlay == null or _pause_overlay.visible:
		return
	_pause_overlay.configure(String(level.get("title", "Pattern")), level_index + 1, state.moves, state.progress_ratio())
	_pause_overlay.open()


func _on_pause_resume() -> void:
	if _board != null:
		_board.motion_enabled = SaveManager.motion_enabled
	_board.set_interactive(not _busy and not _ending)
	_tray.set_interactive(not _busy and not _ending)


func _reload_level() -> void:
	if not is_inside_tree():
		return
	_fade_out_and(func() -> void:
		get_tree().reload_current_scene()
	)


func _play_next_level() -> void:
	if level_index + 1 >= levels.size():
		_go_to_menu()
		return
	SaveManager.set_selected_level(level_index + 1)
	_fade_out_and(func() -> void:
		get_tree().reload_current_scene()
	)


func _go_to_menu() -> void:
	if not is_inside_tree():
		return
	_fade_out_and(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")
	)


func _fade_out_and(callback: Callable) -> void:
	_busy = true
	_board.set_interactive(false)
	_tray.set_interactive(false)
	var tween := create_tween()
	tween.tween_property(_fade_layer, "modulate:a", 1.0, 0.20)
	tween.tween_callback(callback)


func _format_number(value: int) -> String:
	var raw := str(absi(value))
	var pieces: Array[String] = []
	while raw.length() > 3:
		pieces.push_front(raw.substr(raw.length() - 3, 3))
		raw = raw.substr(0, raw.length() - 3)
	pieces.push_front(raw)
	return ("-" if value < 0 else "") + " ".join(pieces)