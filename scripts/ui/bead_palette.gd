class_name BeadPalette
extends RefCounted

## Shared colour language for the whole game. Everything is mixed from a small
## set of warm/cool bead colours so procedural art, UI and levels stay coherent.

const INK := Color(0.149, 0.196, 0.294, 1.0)
const INK_SOFT := Color(0.278, 0.345, 0.482, 1.0)
const INK_FAINT := Color(0.416, 0.478, 0.604, 1.0)
const PAPER := Color(1.0, 1.0, 1.0, 1.0)
const CREAM := Color(1.0, 0.976, 0.941, 1.0)
const BG_TOP := Color(0.929, 0.961, 1.0, 1.0)
const BG_BOTTOM := Color(0.847, 0.914, 1.0, 1.0)
const MIST := Color(0.957, 0.976, 1.0, 1.0)
const CORAL := Color(1.0, 0.435, 0.490, 1.0)
const ORANGE := Color(1.0, 0.643, 0.361, 1.0)
const AMBER := Color(1.0, 0.784, 0.341, 1.0)
const MINT := Color(0.239, 0.839, 0.710, 1.0)
const TEAL := Color(0.180, 0.749, 0.769, 1.0)
const SKY := Color(0.302, 0.722, 1.0, 1.0)
const BLUE := Color(0.357, 0.549, 1.0, 1.0)
const VIOLET := Color(0.604, 0.482, 1.0, 1.0)
const LILAC := Color(0.827, 0.769, 1.0, 1.0)
const PINK := Color(1.0, 0.561, 0.780, 1.0)
const GOLD := Color(1.0, 0.674, 0.208, 1.0)
const GOLD_DARK := Color(0.843, 0.486, 0.094, 1.0)
const CRYSTAL_COLORS: Array[Color] = [
	Color("#FFD600"),
	Color("#FF1E7A"),
	Color("#00B4FF"),
	Color("#FF6D00"),
	Color("#00C853"),
	Color("#8E24AA"),
]

const BEAD_RAINBOW: Array[Color] = [
	CORAL, AMBER, MINT, SKY, VIOLET, PINK, TEAL, ORANGE, BLUE,
]


static func white_mix(color: Color, amount: float) -> Color:
	return color.lerp(PAPER, clampf(amount, 0.0, 1.0))


static func ink_mix(color: Color, amount: float) -> Color:
	return color.lerp(INK, clampf(amount, 0.0, 1.0))


static func alpha(color: Color, value: float) -> Color:
	return Color(color.r, color.g, color.b, value)


static func from_hex(value: String, fallback: Color = CORAL) -> Color:
	var clean := value.strip_edges()
	if clean.is_empty():
		return fallback
	if not clean.begins_with("#") and clean.length() == 6:
		clean = "#" + clean
	return Color.from_string(clean, fallback)


static func vibrant_crystal_color(color: Color) -> Color:
	var nearest := CRYSTAL_COLORS[0]
	var nearest_distance := INF
	for candidate in CRYSTAL_COLORS:
		var distance := absf(color.r - candidate.r) + absf(color.g - candidate.g) + absf(color.b - candidate.b)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = candidate
	return nearest


static func human_name(color: Color) -> String:
	var best := "Bead"
	var best_distance := 2.0
	var names := {
		"Coral": CORAL,
		"Sun": AMBER,
		"Mint": MINT,
		"Sky": SKY,
		"Violet": VIOLET,
		"Rose": PINK,
		"Teal": TEAL,
		"Tangerine": ORANGE,
	}
	for key: String in names:
		var d: float = absf(color.r - names[key].r) + absf(color.g - names[key].g) + absf(color.b - names[key].b)
		if d < best_distance:
			best_distance = d
			best = key
	return best


static func gradient_texture(colors: PackedColorArray, vertical: bool = true) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = colors
	var offsets := PackedFloat32Array()
	for i in colors.size():
		offsets.append(float(i) / float(maxi(1, colors.size() - 1)))
	gradient.offsets = offsets
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0) if vertical else Vector2(1.0, 0.0)
	texture.width = 128
	texture.height = 256 if vertical else 128
	return texture
