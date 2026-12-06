class_name ToastBanner
extends PanelContainer

var _label: Label
var _tween: Tween
var _base_y: float = 0.0


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 90
	var style := BeadUI.panel_style(Color(0.10, 0.14, 0.23, 0.94), 26, Color(1.0, 1.0, 1.0, 0.08), 1, 12)
	add_theme_stylebox_override("panel", style)
	_label = BeadUI.label("", 25, BeadPalette.PAPER, 600, true)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var margins := MarginContainer.new()
	margins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margins)
	margins.add_child(_label)
	margins.add_theme_constant_override("margin_left", 24)
	margins.add_theme_constant_override("margin_right", 24)
	margins.add_theme_constant_override("margin_top", 12)
	margins.add_theme_constant_override("margin_bottom", 12)


func place_center(container_width: float, y: float, width: float = 720.0) -> void:
	_base_y = y
	size = Vector2(width, 58)
	position = Vector2((container_width - width) * 0.5, y)
	pivot_offset = size * 0.5


func show_message(text: String, duration: float = 2.1, accent: Color = BeadPalette.PAPER) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_label.text = text
	_label.add_theme_color_override("font_color", accent)
	visible = true
	modulate = Color(1.0, 1.0, 1.0, 0.0)
	position.y = _base_y + 14.0
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.14)
	_tween.tween_property(self, "position:y", _base_y, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.set_parallel(false)
	_tween.tween_interval(duration)
	_tween.tween_property(self, "modulate:a", 0.0, 0.25)
	_tween.tween_callback(func() -> void:
		visible = false
	)


func show_text(text: String, duration: float = 2.0) -> void:
	show_message(text, duration)
