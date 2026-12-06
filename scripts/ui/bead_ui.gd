class_name BeadUI
extends RefCounted

## Shared look-and-feel helpers. Fonts are bundled OFL files, so the game never
## reaches out to the network and looks identical on Android and desktop.

const DISPLAY_MEDIUM: Font = preload("res://assets/fonts/Fredoka-Medium.ttf")
const DISPLAY_SEMIBOLD: Font = preload("res://assets/fonts/Fredoka-SemiBold.ttf")
const DISPLAY_BOLD: Font = preload("res://assets/fonts/Fredoka-Bold.ttf")
const BODY_REGULAR: Font = preload("res://assets/fonts/Nunito-Regular.ttf")
const BODY_SEMIBOLD: Font = preload("res://assets/fonts/Nunito-SemiBold.ttf")
const BODY_BOLD: Font = preload("res://assets/fonts/Nunito-Bold.ttf")


static func display_font(weight: int = 600) -> Font:
	if weight >= 680:
		return DISPLAY_BOLD
	if weight >= 560:
		return DISPLAY_SEMIBOLD
	return DISPLAY_MEDIUM


static func body_font(weight: int = 500) -> Font:
	if weight >= 680:
		return BODY_BOLD
	if weight >= 540:
		return BODY_SEMIBOLD
	return BODY_REGULAR


static func label(text: String, size: int, color: Color = BeadPalette.INK, weight: int = 500, display: bool = false) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_override("font", display_font(weight) if display else body_font(weight))
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return node


static func display_label(text: String, size: int, color: Color = BeadPalette.INK, weight: int = 600) -> Label:
	return label(text, size, color, weight, true)


static func outline_label(text: String, size: int, color: Color, outline: Color, weight: int = 700, outline_size: int = 10) -> Label:
	var node := display_label(text, size, color, weight)
	node.add_theme_color_override("font_outline_color", outline)
	node.add_theme_constant_override("outline_size", outline_size)
	return node


static func panel_style(
		bg: Color,
		radius: int,
		border_color: Color = Color.TRANSPARENT,
		border_width: int = 0,
		shadow_size: int = 0,
		shadow_color: Color = Color(0.15, 0.22, 0.36, 0.13),
		shadow_offset: Vector2 = Vector2(0.0, 8.0)
	) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.anti_aliasing = true
	style.anti_aliasing_size = 1.25
	if border_width > 0:
		style.border_width_left = border_width
		style.border_width_right = border_width
		style.border_width_top = border_width
		style.border_width_bottom = border_width
		style.border_color = border_color
	if shadow_size > 0:
		style.shadow_size = shadow_size
		style.shadow_color = shadow_color
		style.shadow_offset = shadow_offset
	return style


static func panel(bg: Color, radius: int, border_color: Color = Color.TRANSPARENT, border_width: int = 0, shadow_size: int = 0) -> PanelContainer:
	var node := PanelContainer.new()
	node.add_theme_stylebox_override("panel", panel_style(bg, radius, border_color, border_width, shadow_size))
	node.mouse_filter = Control.MOUSE_FILTER_PASS
	return node


static func button(
		text: String,
		font_size: int = 30,
		bg: Color = BeadPalette.CORAL,
		fg: Color = BeadPalette.PAPER,
		radius: int = 24,
		min_size: Vector2 = Vector2.ZERO
	) -> Button:
	var node := Button.new()
	node.text = text
	node.add_theme_font_override("font", display_font(600))
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", fg)
	node.add_theme_color_override("font_hover_color", fg)
	node.add_theme_color_override("font_pressed_color", fg)
	node.add_theme_color_override("font_disabled_color", BeadPalette.alpha(fg, 0.5))
	node.add_theme_stylebox_override("normal", panel_style(bg, radius, BeadPalette.alpha(BeadPalette.INK, 0.08), 2, 10))
	node.add_theme_stylebox_override("hover", panel_style(bg.lightened(0.06), radius, BeadPalette.alpha(BeadPalette.INK, 0.12), 2, 13))
	node.add_theme_stylebox_override("pressed", panel_style(bg.darkened(0.08), radius, BeadPalette.alpha(BeadPalette.INK, 0.16), 2, 4))
	node.add_theme_stylebox_override("disabled", panel_style(BeadPalette.alpha(bg, 0.4), radius, Color.TRANSPARENT, 0, 0))
	var focus_style := panel_style(Color.TRANSPARENT, radius, BeadPalette.alpha(BeadPalette.PAPER, 0.6), 3, 0)
	focus_style.bg_color = Color.TRANSPARENT
	node.add_theme_stylebox_override("focus", focus_style)
	node.custom_minimum_size = min_size
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return node


static func round_button(icon: String, diameter: float, bg: Color, fg: Color) -> Button:
	var node := Button.new()
	node.custom_minimum_size = Vector2(diameter, diameter)
	node.size = Vector2(diameter, diameter)
	node.add_theme_stylebox_override("normal", panel_style(bg, int(diameter * 0.5), BeadPalette.alpha(BeadPalette.INK, 0.08), 2, 8))
	node.add_theme_stylebox_override("hover", panel_style(bg.lightened(0.04), int(diameter * 0.5), BeadPalette.alpha(BeadPalette.INK, 0.12), 2, 11))
	node.add_theme_stylebox_override("pressed", panel_style(bg.darkened(0.06), int(diameter * 0.5), BeadPalette.alpha(BeadPalette.INK, 0.15), 2, 3))
	node.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	node.set_meta("icon_kind", icon)
	node.set_meta("icon_color", fg)
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.draw.connect(func() -> void:
		IconPainter.draw_icon(node, icon, node.size * 0.5, diameter * 0.40, fg)
	)
	return node


static func pill(bg: Color, radius: int = 28, border: Color = Color.TRANSPARENT, border_width: int = 0) -> PanelContainer:
	var node := panel(bg, radius, border, border_width, 0)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func spacer(height: float, width: float = 0.0) -> Control:
	var node := Control.new()
	node.custom_minimum_size = Vector2(width, height)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func hspacer(width: float) -> Control:
	var node := Control.new()
	node.custom_minimum_size = Vector2(width, 0.0)
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


static func set_margins(container: MarginContainer, left: int, top: int, right: int, bottom: int) -> void:
	container.add_theme_constant_override("margin_left", left)
	container.add_theme_constant_override("margin_top", top)
	container.add_theme_constant_override("margin_right", right)
	container.add_theme_constant_override("margin_bottom", bottom)

