class_name LevelCard
extends BaseButton

## Pattern card used on the menu. The solved crystal preview is generated from the
## exact level geometry, so every new JSON/SVG automatically gets a real thumbnail.

var level_data: Dictionary = {}
var level_index: int = 0
var unlocked: bool = true
var stars: int = 0
var selected: bool = false

var _preview: PatternPreview
var _title_label: Label
var _meta_label: Label
var _status_label: Label
var _hovered: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(480.0, 310.0)
	clip_contents = false
	mouse_entered.connect(func() -> void:
		_hovered = true
		queue_redraw()
	)
	mouse_exited.connect(func() -> void:
		_hovered = false
		queue_redraw()
	)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)
	_preview = PatternPreview.new()
	_preview.custom_minimum_size = Vector2(0.0, 190.0)
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_preview)
	_title_label = BeadUI.display_label("Pattern", 28, BeadPalette.INK, 700)
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_title_label)
	_meta_label = BeadUI.label("", 16, BeadPalette.INK_FAINT, 700)
	column.add_child(_meta_label)
	_status_label = BeadUI.display_label("", 20, BeadPalette.GOLD, 700)
	column.add_child(_status_label)


func configure(data: Dictionary, index: int, is_unlocked: bool, star_count: int, is_selected: bool) -> void:
	level_data = data
	level_index = index
	unlocked = is_unlocked
	stars = star_count
	selected = is_selected
	tooltip_text = "%s — %s" % [String(data.get("title", "Pattern")), "play" if unlocked else "locked"]
	if not is_node_ready():
		await ready
	_preview.locked = not unlocked
	_preview.set_level(data)
	_preview.queue_redraw()
	_title_label.text = String(data.get("title", "Pattern"))
	var difficulty := int(data.get("difficulty", 1))
	var dots := ""
	for i in 3:
		dots += "●" if i < difficulty else "○"
	_meta_label.text = "LV %02d   %s" % [index + 1, dots]
	if not unlocked:
		_status_label.text = "LOCKED"
		_status_label.add_theme_color_override("font_color", BeadPalette.INK_FAINT)
	elif stars > 0:
		var filled := ""
		for i in 3:
			filled += "★" if i < stars else "☆"
		_status_label.text = filled
		_status_label.add_theme_color_override("font_color", BeadPalette.GOLD)
	else:
		_status_label.text = "PLAY  →"
		_status_label.add_theme_color_override("font_color", BeadPalette.CORAL)
	queue_redraw()


func set_selected(value: bool) -> void:
	selected = value
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2(0.0, 4.0), size - Vector2(0.0, 8.0))
	var accent := BeadPalette.CORAL
	if not level_data.is_empty():
		var level_segments: Array = level_data.get("segments", [])
		if not level_segments.is_empty():
			accent = level_segments[0].get("target_color", BeadPalette.CORAL)
	var base := Color(1.0, 1.0, 1.0, 0.94 if unlocked else 0.70)
	var border := accent if selected else BeadPalette.alpha(BeadPalette.INK, 0.06)
	var border_width := 3 if selected else 2
	var style := BeadUI.panel_style(base, 24, border, border_width, 12 if (_hovered or selected) else 8)
	if _hovered and not selected and unlocked:
		style.bg_color = Color(1.0, 1.0, 1.0, 0.98)
	draw_style_box(style, rect)
	# Subtle accent wash behind the mini artwork.
	var wash := BeadUI.panel_style(BeadPalette.alpha(accent, 0.10), 18)
	draw_style_box(wash, Rect2(Vector2(9.0, 9.0), Vector2(size.x - 18.0, 206.0)))
	if not unlocked:
		draw_rect(Rect2(Vector2(1.0, 5.0), size - Vector2(2.0, 10.0)), Color(0.18, 0.24, 0.38, 0.10))

