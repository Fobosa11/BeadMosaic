class_name ResultOverlay
extends Control

signal replay_requested
signal next_requested
signal menu_requested

var _card: PanelContainer
var _badge: Control
var _title: Label
var _subtitle: Label
var _stars_box: HBoxContainer
var _stat_a_value: Label
var _stat_b_value: Label
var _stat_c_value: Label
var _reward_label: Label
var _primary: Button
var _replay: Button
var _menu: Button
var _won: bool = false
var _has_next: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 110
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.07, 0.10, 0.17, 0.58)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_card = BeadUI.panel(Color(1.0, 1.0, 1.0, 0.99), 42, Color(1.0, 1.0, 1.0, 0.75), 2, 30)
	_card.custom_minimum_size = Vector2(880.0, 0.0)
	center.add_child(_card)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 52)
	margin.add_theme_constant_override("margin_right", 52)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 38)
	_card.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	var badge_wrap := CenterContainer.new()
	column.add_child(badge_wrap)
	_badge = BeadBadge.new()
	_badge.custom_minimum_size = Vector2(154.0, 154.0)
	badge_wrap.add_child(_badge)
	_title = BeadUI.display_label("Pattern complete!", 46, BeadPalette.INK, 700)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_subtitle = BeadUI.label("", 21, BeadPalette.INK_FAINT, 500)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_subtitle)
	_stars_box = HBoxContainer.new()
	_stars_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_stars_box.add_theme_constant_override("separation", 8)
	column.add_child(_stars_box)
	_reward_label = BeadUI.display_label("", 25, BeadPalette.GOLD_DARK, 600)
	_reward_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_reward_label)

	var stats_panel := BeadUI.panel(Color(0.94, 0.97, 1.0, 0.86), 24)
	column.add_child(stats_panel)
	var stat_margin := MarginContainer.new()
	BeadUI.set_margins(stat_margin, 22, 16, 22, 16)
	stats_panel.add_child(stat_margin)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 10)
	stat_margin.add_child(stats)
	_stat_a_value = _add_stat(stats, "YOUR MOVES")
	_stat_b_value = _add_stat(stats, "BEST")
	_stat_c_value = _add_stat(stats, "MATCHED")

	_primary = BeadUI.button("Next pattern", 27, BeadPalette.CORAL, BeadPalette.PAPER, 24, Vector2(0.0, 78.0))
	_primary.pressed.connect(_on_primary)
	column.add_child(_primary)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	_replay = BeadUI.button("Replay", 22, Color(0.94, 0.97, 1.0), BeadPalette.INK, 20, Vector2(0.0, 64.0))
	_replay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_replay.pressed.connect(func() -> void:
		close()
		replay_requested.emit()
	)
	row.add_child(_replay)
	_menu = BeadUI.button("Main menu", 22, Color(0.94, 0.97, 1.0), BeadPalette.INK_FAINT, 20, Vector2(0.0, 64.0))
	_menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu.pressed.connect(func() -> void:
		close()
		menu_requested.emit()
	)
	row.add_child(_menu)


func configure(
		won: bool,
		level_title: String,
		moves: int,
		best_moves: int,
		stars: int,
		reward: int,
		has_next: bool,
		loss_reason: String = ""
	) -> void:
	if not is_node_ready():
		await ready
	_won = won
	_has_next = has_next
	_badge.set_mode("win" if won else "loss")
	_title.text = "Pattern complete!" if won else "Buffer jammed"
	_title.add_theme_color_override("font_color", BeadPalette.INK if won else BeadPalette.CORAL)
	_subtitle.text = (
		"%s is fully sorted. Every crystal is home." % level_title
		if won
		else (loss_reason if not loss_reason.is_empty() else "The buffer is full and no colour can move. Try a different order, or use the broom earlier.")
	)
	for child in _stars_box.get_children():
		_stars_box.remove_child(child)
		child.queue_free()
	if won:
		for i in 3:
			var star := BeadUI.display_label("★" if i < stars else "☆", 54, BeadPalette.GOLD if i < stars else Color(0.80, 0.83, 0.88), 600)
			_stars_box.add_child(star)
	_stars_box.visible = won
	_reward_label.visible = won
	_reward_label.text = "+%d coins" % reward if won else ""
	_stat_a_value.text = str(moves)
	_stat_b_value.text = str(best_moves) if best_moves > 0 else "—"
	_stat_c_value.text = "100%" if won else "—"
	_primary.text = "Next pattern" if won and has_next else ("Play again" if not won else "Back to gallery")
	_replay.visible = won
	_replay.text = "Replay"
	_menu.visible = not won or has_next
	_primary.disabled = false
	if won and not has_next:
		_primary.disabled = false


func open() -> void:
	visible = true
	modulate = Color(1.0, 1.0, 1.0, 0.0)
	_card.scale = Vector2(0.90, 0.90)
	await get_tree().process_frame
	_card.pivot_offset = _card.size * 0.5
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "modulate:a", 1.0, 0.20)
	tween.tween_property(_card, "scale", Vector2.ONE, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close() -> void:
	visible = false


func _on_primary() -> void:
	if _won and _has_next:
		close()
		next_requested.emit()
	elif _won and not _has_next:
		close()
		menu_requested.emit()
	else:
		close()
		replay_requested.emit()


func _add_stat(parent: HBoxContainer, caption: String) -> Label:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 0)
	parent.add_child(box)
	var label := BeadUI.label(caption, 15, BeadPalette.INK_FAINT, 700)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	var value := BeadUI.display_label("—", 30, BeadPalette.INK, 600)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(value)
	return value


class BeadBadge extends Control:
	var mode: String = "win"

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func set_mode(value: String) -> void:
		mode = value
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.46
		var accent := BeadPalette.GOLD if mode == "win" else BeadPalette.CORAL
		draw_circle(center + Vector2(0.0, 7.0), radius, Color(0.13, 0.18, 0.28, 0.14))
		draw_circle(center, radius, BeadPalette.alpha(accent, 0.16))
		draw_arc(center, radius, 0.0, TAU, 48, BeadPalette.alpha(accent, 0.40), 3.0, true)
		for i in 4:
			var angle := PI * 0.25 + PI * 0.5 * float(i)
			var dot := center + Vector2(cos(angle), sin(angle)) * radius * 1.12
			draw_circle(dot, radius * 0.055, BeadPalette.alpha(accent, 0.75))
		if mode == "win":
			IconPainter.draw_icon(self, "sparkle", center, radius * 0.94, accent)
		else:
			IconPainter.draw_icon(self, "vacuum", center - Vector2(0.0, 4.0), radius * 0.90, BeadPalette.CORAL)
			draw_arc(center + Vector2(0.0, radius * 0.55), radius * 0.24, PI, TAU, 12, BeadPalette.CORAL, 4.0, true)
