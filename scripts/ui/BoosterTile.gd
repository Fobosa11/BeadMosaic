class_name BoosterTile
extends BaseButton

## Large, tactile booster button with a crystal, label and coin price. Drawn in
## code so it stays crisp without nine-patch assets.

var kind: String = "broom"
var title: String = "Broom"
var price: int = 60
var accent: Color = BeadPalette.CORAL
var affordable: bool = true
var busy: bool = false
var locked: bool = false
var _hovered: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(292.0, 198.0)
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
	pressed.connect(func() -> void: queue_redraw())


func configure(icon_kind: String, caption: String, coin_price: int, tile_accent: Color) -> void:
	kind = icon_kind
	title = caption
	price = coin_price
	accent = tile_accent
	tooltip_text = "%s — %d coins" % [caption, coin_price]
	queue_redraw()


func refresh_state(can_afford: bool, is_busy: bool) -> void:
	affordable = can_afford
	busy = is_busy
	disabled = busy or locked
	modulate = Color(1.0, 1.0, 1.0, 0.56) if locked else (Color(1.0, 1.0, 1.0, 0.72) if not affordable else Color.WHITE)
	mouse_default_cursor_shape = Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND
	queue_redraw()


func _draw() -> void:
	var width := size.x
	var center := Vector2(width * 0.5, 64.0)
	var radius := 57.0
	if _hovered and not disabled:
		draw_circle(center + Vector2(0.0, 4.0), radius + 7.0, BeadPalette.alpha(accent, 0.16))
	var shadow_color := Color(0.12, 0.17, 0.28, 0.20 if not disabled else 0.09)
	draw_circle(center + Vector2(0.0, 8.0), radius + 2.0, shadow_color)
	draw_circle(center, radius + 4.0, BeadPalette.alpha(BeadPalette.PAPER, 0.70))
	draw_circle(center, radius, accent)
	draw_arc(center, radius - 2.0, 0.0, TAU, 48, BeadPalette.alpha(BeadPalette.INK, 0.22), 2.0, true)
	draw_circle(center + Vector2(-20.0, -23.0), 22.0, BeadPalette.alpha(BeadPalette.PAPER, 0.16))
	IconPainter.draw_icon(self, kind, center, radius * 0.78, BeadPalette.PAPER)
	if _hovered and not disabled:
		draw_arc(center, radius + 6.0, 0.0, TAU, 48, BeadPalette.alpha(accent, 0.62), 3.0, true)
	var caption_font := BeadUI.display_font(600)
	var caption_size := caption_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 25)
	draw_string(
		caption_font, Vector2(width * 0.5 - caption_size.x * 0.5, 154.0),
		title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 25, BeadPalette.INK
	)
	var pill_width := 112.0
	var pill_rect := Rect2(Vector2(width * 0.5 - pill_width * 0.5, 166.0), Vector2(pill_width, 30.0))
	var pill_style := BeadUI.panel_style(Color(1.0, 1.0, 1.0, 0.70), 15, BeadPalette.alpha(BeadPalette.INK, 0.06), 1, 0)
	draw_style_box(pill_style, pill_rect)
	IconPainter.draw_icon(self, "coin", pill_rect.position + Vector2(17.0, 15.0), 20.0, BeadPalette.GOLD)
	draw_string(
		BeadUI.body_font(700), Vector2(pill_rect.position.x + 31.0, pill_rect.position.y + 21.0),
		str(price), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 19, BeadPalette.INK
	)

