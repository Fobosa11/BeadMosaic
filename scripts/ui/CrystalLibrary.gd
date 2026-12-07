class_name CrystalLibrary
extends RefCounted

## Cached crystal sprites. The ruby given by the art direction was keyed out and
## turned into a neutral facet map; here we tint that map to every level's exact
## target colour. Ten pre-tinted PNGs cover the core palette, and arbitrary SVG
## colours are generated once at runtime from the neutral base.

const BASE_TEXTURE: Texture2D = preload("res://assets/crystals/crystal_base.png")

# Vibrant, saturated palette for crystal colors
const VIBRANT_COLORS := {
	"#ff6f7d": Color("#ff6f7d"),  # Coral/Red
	"#ffc857": Color("#ffc857"),  # Amber/Yellow
	"#3dd6b5": Color("#3dd6b5"),  # Mint/Teal
	"#4db8ff": Color("#4db8ff"),  # Sky/Blue
	"#9a7bff": Color("#9a7bff"),  # Violet/Purple
	"#ff8fc7": Color("#ff8fc7"),  # Pink/Magenta
	"#2ebfc4": Color("#2ebfc4"),  # Teal/Cyan
	"#ffa45c": Color("#ffa45c"),  # Orange
	"#5b8cff": Color("#5b8cff"),  # Blue
	"#fff3d6": Color("#fff3d6"),  # Cream
	"#ff3366": Color("#ff3366"),  # Bright Red
	"#ffcc00": Color("#ffcc00"),  # Bright Yellow
	"#00e676": Color("#00e676"),  # Bright Green
	"#00bcd4": Color("#00bcd4"),  # Bright Cyan
	"#aa00ff": Color("#aa00ff"),  # Bright Purple
	"#ff6600": Color("#ff6600"),  # Bright Orange
	"#ff00ff": Color("#ff00ff"),  # Bright Magenta
}

const NAMED_TEXTURES := {
	"#ff6f7d": "coral", "#ffc857": "amber", "#3dd6b5": "mint",
	"#4db8ff": "sky", "#9a7bff": "violet", "#ff8fc7": "pink",
	"#2ebfc4": "teal", "#ffa45c": "orange", "#5b8cff": "blue",
	"#fff3d6": "cream",
}

static var _cache: Dictionary = {}
static var _named_loaded: bool = false
static var _named_textures: Dictionary = {}


static func get_texture(color: Color) -> Texture2D:
	var key := color.to_html(false)
	if _cache.has(key):
		return _cache[key]
	_ensure_named_loaded()
	var nearest_key := ""
	var nearest_distance := 999.0
	for named_hex: String in VIBRANT_COLORS:
		var named_color: Color = VIBRANT_COLORS[named_hex]
		var distance := absf(color.r - named_color.r) + absf(color.g - named_color.g) + absf(color.b - named_color.b)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_key = named_hex
	var texture: Texture2D
	if nearest_distance <= 0.075 and _named_textures.has(nearest_key):
		texture = _named_textures[nearest_key]
	else:
		texture = _tint_base(color)
	_cache[key] = texture
	return texture


static func prepare(palette: Array[Color]) -> void:
	for color in palette:
		get_texture(color)


static func _ensure_named_loaded() -> void:
	if _named_loaded:
		return
	_named_loaded = true
	for hex: String in NAMED_TEXTURES:
		var path := "res://assets/crystals/%s.png" % NAMED_TEXTURES[hex]
		if ResourceLoader.exists(path):
			_named_textures[hex] = load(path) as Texture2D


static func _tint_base(color: Color) -> Texture2D:
	var base_image := BASE_TEXTURE.get_image()
	if base_image == null:
		return BASE_TEXTURE
	if base_image.is_compressed():
		base_image.decompress()
	base_image = base_image.duplicate() as Image
	base_image.convert(Image.FORMAT_RGBA8)
	var width := base_image.get_width()
	var height := base_image.get_height()
	for y in height:
		for x in width:
			var source := base_image.get_pixel(x, y)
			var value := source.r
			var alpha := source.a
			if alpha <= 0.001:
				continue
			# Create vibrant, faceted look with dark outline, facets, and bright highlight
			var shade := 0.45 + 0.95 * value
			var tint := Color(color.r * shade, color.g * shade, color.b * shade, alpha)
			var highlight := pow(value, 4.0) * 0.85
			tint = tint.lerp(Color(1.0, 1.0, 1.0, alpha), highlight)
			tint.a = alpha
			base_image.set_pixel(x, y, tint)
	var texture := ImageTexture.create_from_image(base_image)
	return texture


static func draw_crystal(canvas: CanvasItem, color: Color, center: Vector2, diameter: float, shadow: bool = true) -> void:
	if shadow:
		canvas.draw_circle(center + Vector2(0.0, diameter * 0.08), diameter * 0.34, Color(0.08, 0.12, 0.22, 0.22))
	_draw_procedural_crystal(canvas, color, center, diameter)


static func _draw_procedural_crystal(canvas: CanvasItem, color: Color, center: Vector2, diameter: float) -> void:
	var radius := diameter * 0.5
	var outline_color := Color("#1A1A2E")
	var outline_points := _hex_points(center, radius)
	var closed_outline := outline_points.duplicate()
	closed_outline.append(closed_outline[0])
	canvas.draw_colored_polygon(outline_points, color)

	var facet_points := _hex_points(center, radius * 0.69)
	canvas.draw_colored_polygon(facet_points, color.lightened(0.24))
	for i in 6:
		canvas.draw_colored_polygon(PackedVector2Array([
			center,
			outline_points[i],
			outline_points[(i + 1) % 6],
		]), color.darkened(0.10))

	var highlight := PackedVector2Array([
		center + Vector2(-radius * 0.56, -radius * 0.24),
		center + Vector2(-radius * 0.30, -radius * 0.58),
		center + Vector2(-radius * 0.06, -radius * 0.45),
		center + Vector2(-radius * 0.28, -radius * 0.12),
	])
	canvas.draw_colored_polygon(highlight, Color(1.0, 1.0, 1.0, 0.88))
	canvas.draw_polyline(closed_outline, outline_color, 2.5, true)


static func _hex_points(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 6:
		var angle := PI / 6.0 + float(i) * PI / 3.0
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return points