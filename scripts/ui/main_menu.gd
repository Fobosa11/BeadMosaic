extends Control

## Main menu and pattern gallery. Everything is composed in the 1080 x 1920
## design space, then the AspectRatioContainer keeps the composition intact on
## taller phones while the pastel backdrop fills the extra space.

const DESIGN_SIZE := Vector2(1080.0, 1920.0)
const DESIGN_RATIO := 1080.0 / 1920.0

var levels: Array[Dictionary] = []
var selected_index: int = 0

var _content: Control
var _hero_stage: PanelContainer
var _hero_preview: PatternPreview
var _hero_chip: PanelContainer
var _hero_chip_label: Label
var _hero_title: Label
var _hero_subtitle: Label
var _hero_meta: Label
var _hero_best: Label
var _play_button: Button
var _coin_label: Label
var _energy_label: Label
var _cards: Array[LevelCard] = []
var _toast: ToastBanner
var _energy_timer: Timer
var _fading: ColorRect


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	SaveManager.refresh_energy()
	levels = LevelLoader.list_levels("res://levels")
	SaveManager.total_levels = maxi(1, levels.size())
	if levels.is_empty():
		_build_empty_state()
		return
	selected_index = clampi(SaveManager.selected_level, 0, levels.size() - 1)
	if not SaveManager.is_level_unlocked(selected_index):
		selected_index = clampi(SaveManager.unlocked_count - 1, 0, levels.size() - 1)
	_build_ui()
	_refresh_hero()
	_refresh_stats()
	SaveManager.profile_changed.connect(_refresh_stats)


func _build_empty_state() -> void:
	var backdrop := BeadBackdrop.new()
	backdrop.variant = "menu"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var label := BeadUI.display_label("No level files found.\nAdd a JSON or SVG to res://levels/ and restart.", 30, BeadPalette.INK, 600)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	add_child(label)


func _build_ui() -> void:
	var backdrop := BeadBackdrop.new()
	backdrop.variant = "menu"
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
	_build_hero()
	_build_gallery()
	_build_tips()
	_build_footer()

	_toast = ToastBanner.new()
	_content.add_child(_toast)
	_toast.place_center(DESIGN_SIZE.x, 1684.0, 760.0)

	_fading = ColorRect.new()
	_fading.color = BeadPalette.BG_TOP
	_fading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fading.modulate.a = 0.0
	_content.add_child(_fading)

	modulate = Color(1.0, 1.0, 1.0, 0.0)
	var intro := create_tween()
	intro.tween_property(self, "modulate:a", 1.0, 0.35)

	_energy_timer = Timer.new()
	_energy_timer.wait_time = 10.0
	_energy_timer.timeout.connect(_refresh_stats)
	add_child(_energy_timer)
	_energy_timer.start()


func _build_header() -> void:
	var header := HBoxContainer.new()
	header.position = Vector2(48.0, 48.0)
	header.size = Vector2(984.0, 92.0)
	header.add_theme_constant_override("separation", 14)
	_content.add_child(header)

	var logo := BeadLogo.new()
	logo.custom_minimum_size = Vector2(80.0, 80.0)
	logo.bead_size = 15.5
	header.add_child(logo)

	var brand := VBoxContainer.new()
	brand.add_theme_constant_override("separation", -3)
	brand.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(brand)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 0)
	brand.add_child(title_row)
	var title_a := BeadUI.display_label("Bead", 47, BeadPalette.INK, 700)
	title_row.add_child(title_a)
	var title_b := BeadUI.display_label("Mosaic", 47, BeadPalette.CORAL, 700)
	title_row.add_child(title_b)
	var tagline := BeadUI.label("A calm crystal-sorting puzzle", 18, BeadPalette.INK_FAINT, 500)
	brand.add_child(tagline)

	var expand := Control.new()
	expand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	expand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(expand)

	var coin_pill := _make_stat_pill("coin", BeadPalette.GOLD, "1 225", 196.0)
	header.add_child(coin_pill)
	_coin_label = coin_pill.get_meta("value_label")

	var energy_pill := _make_stat_pill("bolt", BeadPalette.SKY, "100/100", 208.0)
	header.add_child(energy_pill)
	_energy_label = energy_pill.get_meta("value_label")


func _make_stat_pill(icon: String, icon_color: Color, text: String, width: float) -> PanelContainer:
	var pill := BeadUI.panel(Color(1.0, 1.0, 1.0, 0.90), 31, Color(1.0, 1.0, 1.0, 0.85), 2, 8)
	pill.custom_minimum_size = Vector2(width, 62.0)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var margin := MarginContainer.new()
	BeadUI.set_margins(margin, 16, 8, 18, 8)
	pill.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)
	var icon_view := IconView.new()
	icon_view.custom_minimum_size = Vector2(34.0, 34.0)
	icon_view.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon_view)
	icon_view.configure(icon, icon_color, 0.84)
	var value := BeadUI.display_label(text, 24, BeadPalette.INK, 600)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(value)
	pill.set_meta("value_label", value)
	return pill


func _build_hero() -> void:
	var card := BeadUI.panel(Color(1.0, 1.0, 1.0, 0.90), 42, Color(1.0, 1.0, 1.0, 0.80), 2, 22)
	card.position = Vector2(48.0, 184.0)
	card.size = Vector2(984.0, 884.0)
	_content.add_child(card)
	var margin := MarginContainer.new()
	BeadUI.set_margins(margin, 24, 24, 30, 24)
	card.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	margin.add_child(row)

	_hero_stage = BeadUI.panel(Color(0.80, 0.90, 1.0, 0.62), 32)
	_hero_stage.custom_minimum_size = Vector2(560.0, 0.0)
	_hero_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(_hero_stage)
	var stage_margin := MarginContainer.new()
	BeadUI.set_margins(stage_margin, 16, 16, 16, 14)
	_hero_stage.add_child(stage_margin)
	var stage_column := VBoxContainer.new()
	stage_column.add_theme_constant_override("separation", 0)
	stage_margin.add_child(stage_column)
	_hero_preview = PatternPreview.new()
	_hero_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hero_preview.custom_minimum_size = Vector2(0.0, 710.0)
	_hero_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_column.add_child(_hero_preview)
	var solved_caption := BeadUI.label("SOLVED PREVIEW  ·  EVERY CRYSTAL IN PLACE", 14, BeadPalette.INK_FAINT, 700)
	solved_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage_column.add_child(solved_caption)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override("separation", 12)
	row.add_child(info)
	_hero_chip = BeadUI.panel(BeadPalette.alpha(BeadPalette.CORAL, 0.15), 18)
	_hero_chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	info.add_child(_hero_chip)
	var chip_margin := MarginContainer.new()
	BeadUI.set_margins(chip_margin, 16, 7, 16, 7)
	_hero_chip.add_child(chip_margin)
	_hero_chip_label = BeadUI.label("FEATURED PATTERN", 14, BeadPalette.CORAL, 700, true)
	chip_margin.add_child(_hero_chip_label)
	_hero_title = BeadUI.display_label("Flutter", 64, BeadPalette.INK, 700)
	_hero_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_hero_title)
	_hero_subtitle = BeadUI.label("", 21, BeadPalette.INK_FAINT, 500)
	_hero_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hero_subtitle.custom_minimum_size = Vector2(0.0, 94.0)
	info.add_child(_hero_subtitle)
	_hero_meta = BeadUI.label("", 18, BeadPalette.INK_SOFT, 700)
	info.add_child(_hero_meta)
	_hero_best = BeadUI.label("", 17, BeadPalette.INK_FAINT, 500)
	info.add_child(_hero_best)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_child(spacer)
	_play_button = BeadUI.button("Play  →", 31, BeadPalette.CORAL, BeadPalette.PAPER, 25, Vector2(0.0, 92.0))
	_play_button.pressed.connect(_on_play_pressed)
	info.add_child(_play_button)
	var offline := BeadUI.label("No ads  ·  No internet  ·  Just crystals", 16, BeadPalette.INK_FAINT, 500)
	offline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_child(offline)


func _build_gallery() -> void:
	var section := HBoxContainer.new()
	section.position = Vector2(48.0, 1104.0)
	section.size = Vector2(984.0, 44.0)
	_content.add_child(section)
	var section_title := BeadUI.display_label("All patterns", 30, BeadPalette.INK, 600)
	section.add_child(section_title)
	var expand := Control.new()
	expand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	expand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	section.add_child(expand)
	var count := BeadUI.label("%d LEVELS" % levels.size(), 15, BeadPalette.INK_FAINT, 700)
	section.add_child(count)

	var gallery := HBoxContainer.new()
	gallery.position = Vector2(48.0, 1152.0)
	gallery.size = Vector2(984.0, 372.0)
	gallery.add_theme_constant_override("separation", 24)
	_content.add_child(gallery)
	for index in levels.size():
		var card := LevelCard.new()
		card.custom_minimum_size = Vector2(312.0, 372.0)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gallery.add_child(card)
		var level_id := String(levels[index].get("id", ""))
		card.configure(
			levels[index],
			index,
			SaveManager.is_level_unlocked(index),
			SaveManager.get_best_stars(level_id),
			index == selected_index
		)
		card.pressed.connect(_on_level_card_pressed.bind(index))
		_cards.append(card)


func _build_tips() -> void:
	var panel := BeadUI.panel(Color(1.0, 1.0, 1.0, 0.60), 28)
	panel.position = Vector2(48.0, 1552.0)
	panel.size = Vector2(984.0, 156.0)
	_content.add_child(panel)
	var margin := MarginContainer.new()
	BeadUI.set_margins(margin, 28, 20, 28, 20)
	panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	margin.add_child(row)
	_tip_step(row, "1", "Pick a cluster", "Tap any touching colour group.", BeadPalette.CORAL)
	_tip_step(row, "2", "Fill the pattern", "Tap a rimmed shape to pour back.", BeadPalette.SKY)
	_tip_step(row, "3", "Empty the buffer", "A clear tray and full art wins.", BeadPalette.MINT)


func _tip_step(parent: HBoxContainer, number: String, title: String, text: String, accent: Color) -> void:
	var box := HBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	var badge := BeadUI.panel(BeadPalette.alpha(accent, 0.18), 22)
	badge.custom_minimum_size = Vector2(44.0, 44.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.add_child(badge)
	var number_label := BeadUI.display_label(number, 20, accent, 700)
	number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_child(number_label)
	var labels := VBoxContainer.new()
	labels.add_theme_constant_override("separation", -1)
	box.add_child(labels)
	var title_label := BeadUI.display_label(title, 20, BeadPalette.INK, 600)
	labels.add_child(title_label)
	var detail := BeadUI.label(text, 15, BeadPalette.INK_FAINT, 500)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	labels.add_child(detail)


func _build_footer() -> void:
	var footer := BeadUI.label("BEADMOSAIC  ·  OFFLINE BY DESIGN  ·  v1.0", 14, BeadPalette.alpha(BeadPalette.INK_FAINT, 0.80), 700)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.position = Vector2(48.0, 1818.0)
	footer.size = Vector2(984.0, 28.0)
	_content.add_child(footer)


func _refresh_hero() -> void:
	if levels.is_empty():
		return
	var level := levels[selected_index]
	var accent: Color = level["segments"][0]["target_color"]
	_hero_stage.add_theme_stylebox_override("panel", BeadUI.panel_style(BeadPalette.alpha(BeadPalette.white_mix(accent, 0.56), 0.84), 32))
	_hero_chip.add_theme_stylebox_override("panel", BeadUI.panel_style(BeadPalette.alpha(accent, 0.15), 18))
	_hero_chip_label.add_theme_color_override("font_color", accent)
	_hero_chip_label.text = "FEATURED PATTERN  ·  LEVEL %02d" % (selected_index + 1)
	_hero_title.text = String(level.get("title", "Pattern"))
	_hero_subtitle.text = String(level.get("subtitle", "A little mosaic waiting to be sorted."))
	_hero_preview.set_level(level, SaveManager.motion_enabled)
	var segment_count := (level["segments"] as Array).size()
	_hero_meta.text = "%d colours   ·   %d buffer slots   ·   %s" % [
		segment_count,
		int(level.get("tray_capacity", 36)),
		"difficulty %d/4" % int(level.get("difficulty", 1)),
	]
	var level_id := String(level.get("id", ""))
	var best_moves := SaveManager.get_best_moves(level_id)
	var stars := SaveManager.get_best_stars(level_id)
	if best_moves > 0:
		var star_text := ""
		for i in 3:
			star_text += "★" if i < stars else "☆"
		_hero_best.text = "Best: %d moves  %s" % [best_moves, star_text]
	else:
		_hero_best.text = "Not solved yet — the buffer is your friend."
	var unlocked := SaveManager.is_level_unlocked(selected_index)
	_play_button.disabled = not unlocked
	_play_button.text = "Play level %02d  →" % (selected_index + 1) if unlocked else "Locked"
	for card in _cards:
		card.set_selected(card.level_index == selected_index)


func _refresh_stats() -> void:
	if not is_instance_valid(_coin_label):
		return
	_coin_label.text = _format_number(SaveManager.coins)
	var energy := SaveManager.refresh_energy()
	_energy_label.text = "%d/%d" % [energy, SaveManager.ENERGY_MAX]
	if _play_button != null:
		_play_button.disabled = not SaveManager.is_level_unlocked(selected_index)


func _on_level_card_pressed(index: int) -> void:
	if index >= levels.size():
		return
	if not SaveManager.is_level_unlocked(index):
		_toast.show_message("Finish the previous pattern to unlock this one.", 2.2, BeadPalette.AMBER)
		return
	selected_index = index
	SaveManager.set_selected_level(index)
	_refresh_hero()


func _on_play_pressed() -> void:
	if levels.is_empty():
		return
	if not SaveManager.is_level_unlocked(selected_index):
		_toast.show_message("This pattern is still locked.", 2.0, BeadPalette.AMBER)
		return
	if not SaveManager.consume_energy(1):
		_toast.show_message("Energy is recharging. Next spark in %ds." % SaveManager.seconds_to_next_energy(), 2.3, BeadPalette.SKY)
		return
	SaveManager.set_selected_level(selected_index)
	SaveManager.haptic(16)
	_play_button.disabled = true
	var tween := create_tween()
	tween.tween_property(_fading, "modulate:a", 1.0, 0.22)
	tween.tween_callback(func() -> void:
		get_tree().change_scene_to_file("res://scenes/gameplay/gameplay.tscn")
	)


func _format_number(value: int) -> String:
	var raw := str(absi(value))
	var pieces: Array[String] = []
	while raw.length() > 3:
		pieces.push_front(raw.substr(raw.length() - 3, 3))
		raw = raw.substr(0, raw.length() - 3)
	pieces.push_front(raw)
	return ("-" if value < 0 else "") + " ".join(pieces)



