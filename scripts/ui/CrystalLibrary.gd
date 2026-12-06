class_name CrystalLibrary
extends RefCounted

## Cached crystal sprites. The ruby given by the art direction was keyed out and
## turned into a neutral facet map; here we tint that map to every level's exact
## target colour. Ten pre-tinted PNGs cover the core palette, and arbitrary SVG
## colours are generated once at runtime from the neutral base.

const BASE_TEXTURE: Texture2D = preload("res://assets/crystals/crystal_base.png")

const NAMED_TEXTURES := {
	"#ff6f7d": "coral", "#ffc857": "amber", "#3dd6b5": "mint",
	"#4db8ff": "sky", "#9a7bff": "violet", "#ff8fc7": "pink",
	"#2ebfc4": "teal", "#ffa45c": "orange", "#5b8cff": "blue",
	"#fff3d6": "cream",
}

const NAMED_COLORS := {
	"#ff6f7d": Color("#ff6f7d"), "#ffc857": Color("#ffc857"),
	"#3dd6b5": Color("#3dd6b5"), "#4db8ff": Color("#4db8ff"),
	"#9a7bff": Color("#9a7bff"), "#ff8fc7": Color("#ff8fc7"),
	"#2ebfc4": Color("#2ebfc4"), "#ffa45c": Color("#ffa45c"),
	"#5b8cff": Color("#5b8cff"), "#fff3d6": Color("#fff3d6"),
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
	for named_hex: String in NAMED_COLORS:
		var named_color: Color = NAMED_COLORS[named_hex]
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
			var shade := 0.38 + 0.88 * value
			var tint := Color(color.r * shade, color.g * shade, color.b * shade, alpha)
			var highlight := pow(value, 5.0) * 0.72
			tint = tint.lerp(Color(1.0, 1.0, 1.0, alpha), highlight)
			tint.a = alpha
			base_image.set_pixel(x, y, tint)
	var texture := ImageTexture.create_from_image(base_image)
	return texture


static func draw_crystal(canvas: CanvasItem, color: Color, center: Vector2, diameter: float, shadow: bool = true) -> void:
	var texture := get_texture(color)
	if texture == null:
		canvas.draw_circle(center, diameter * 0.42, color)
		return
	if shadow:
		canvas.draw_circle(center + Vector2(0.0, diameter * 0.09), diameter * 0.39, Color(0.12, 0.17, 0.28, 0.20))
	var rect := Rect2(center - Vector2(diameter, diameter) * 0.5, Vector2(diameter, diameter))
	canvas.draw_texture_rect(texture, rect, false)
