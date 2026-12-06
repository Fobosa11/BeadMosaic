class_name PauseOverlay
extends Control

signal resume_requested
signal restart_requested
signal menu_requested

var _title: Label
var _subtitle: Label
var _level_value: Label
var _moves_value: Label
var _progress_value: Label
var _motion_button: Button
var _haptics_button: Button
var _card: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 100
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.11, 0.18, 0.52)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_card = BeadUI.panel(Color(1.0, 1.0, 1.0, 0.98), 40, Color(1.0, 1.0, 1.0, 0.70), 2, 28)
	_card.custom_minimum_size = Vector2(836.0, 0.0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_card)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 46)
	margin.add_theme_constant_override("margin_right", 46)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 38)
	_card.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	column.add_child(header)
	var logo := BeadLogo.new()
	logo.custom_minimum_size = Vector2(82.0, 82.0)
	logo.bead_size = 15.0
	header.add_child(logo)
	var heading := VBoxContainer.new()
	heading.add_theme_constant_override("separation", 0)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	_title = BeadUI.display_label("Paused", 48, BeadPalette.INK, 700)
	heading.add_child(_title)
	_subtitle = BeadUI.label("Take a breath. Your crystals are not going anywhere.", 20, BeadPalette.INK_FAINT, 500)
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(_subtitle)

	var stat_panel := BeadUI.panel(Color(0.94, 0.97, 1.0, 0.86), 24)
	column.add_child(stat_panel)
	var stat_margin := MarginContainer.new()
	BeadUI.set_margins(stat_margin, 24, 18, 24, 18)
	stat_panel.add_child(stat_margin)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 12)
	stat_margin.add_child(stats)
	_level_value = _add_stat(stats, "PATTERN")
	_moves_value = _add_stat(stats, "MOVES")
	_progress_value = _add_stat(stats, "MATCHED")

	var comfort := HBoxContainer.new()
	comfort.add_theme_constant_override("separation", 12)
	column.add_child(comfort)
	_motion_button = BeadUI.button("Motion: ON", 20, Color(0.92, 0.96, 1.0), BeadPalette.INK, 18)
	_motion_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_motion_button.pressed.connect(_toggle_motion)
	comfort.add_child(_motion_button)
	_haptics_button = BeadUI.button("Haptics: ON", 20, Color(0.92, 0.96, 1.0), BeadPalette.INK, 18)
	_haptics_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_haptics_button.pressed.connect(_toggle_haptics)
	comfort.add_child(_haptics_button)

	var resume := BeadUI.button("Keep sorting", 28, BeadPalette.CORAL, BeadPalette.PAPER, 24, Vector2(0.0, 78.0))
	resume.pressed.connect(func() -> void:
		close()
		resume_requested.emit()
	)
	column.add_child(resume)
	var secondary := HBoxContainer.new()
	secondary.add_theme_constant_override("separation", 12)
	column.add_child(secondary)
	var restart := BeadUI.button("Restart", 22, Color(0.94, 0.97, 1.0), BeadPalette.INK, 20, Vector2(0.0, 66.0))
	restart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	restart.pressed.connect(func() -> void:
		close()
		restart_requested.emit()
	)
	secondary.add_child(restart)
	var menu := BeadUI.button("Main menu", 22, Color(0.94, 0.97, 1.0), BeadPalette.INK_FAINT, 20, Vector2(0.0, 66.0))
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.pressed.connect(func() -> void:
		close()
		menu_requested.emit()
	)
	secondary.add_child(menu)
	_update_toggle_labels()


func configure(level_title: String, level_number: int, moves: int, progress: float) -> void:
	if not is_node_ready():
		await ready
	_level_value.text = "%02d · %s" % [level_number, level_title]
	_moves_value.text = str(moves)
	_progress_value.text = "%d%%" % int(round(progress * 100.0))
	_update_toggle_labels()


func open() -> void:
	visible = true
	modulate = Color(1.0, 1.0, 1.0, 0.0)
	_card.scale = Vector2(0.92, 0.92)
	await get_tree().process_frame
	_card.pivot_offset = _card.size * 0.5
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "modulate:a", 1.0, 0.18)
	tween.tween_property(_card, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close() -> void:
	visible = false


func _add_stat(parent: HBoxContainer, caption: String) -> Label:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 0)
	parent.add_child(box)
	var caption_label := BeadUI.label(caption, 15, BeadPalette.INK_FAINT, 700)
	caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(caption_label)
	var value := BeadUI.display_label("—", 30, BeadPalette.INK, 600)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(value)
	return value


func _toggle_motion() -> void:
	SaveManager.set_motion(not SaveManager.motion_enabled)
	_update_toggle_labels()


func _toggle_haptics() -> void:
	SaveManager.set_haptics(not SaveManager.haptics_enabled)
	_update_toggle_labels()


func _update_toggle_labels() -> void:
	if not is_instance_valid(_motion_button):
		return
	_motion_button.text = "Motion: %s" % ("ON" if SaveManager.motion_enabled else "OFF")
	_haptics_button.text = "Haptics: %s" % ("ON" if SaveManager.haptics_enabled else "OFF")
