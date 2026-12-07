class_name LevelLoader
extends RefCounted

## Loads puzzle silhouettes from two friendly formats:
##   * JSON  - array of closed polygons with a target_color per segment.
##   * SVG   - paths / polygons / basic primitives whose `fill` is the target.
##
## Every level is normalised into a 900 x 900 art space, fitted with a 40 px
## margin. That keeps bead radius, board framing and hit-testing dependable no
## matter what coordinate system the original artwork used.

const DESIGN_SIZE := 900.0
const ART_MARGIN := 40.0
const DEFAULT_BEAD_RADIUS := 23.0
const DEFAULT_TRAY_CAPACITY := 60
const DEFAULT_TRAY_COLUMNS := 15
const SVG_FALLBACK_COLORS: Array[Color] = [
	BeadPalette.CORAL, BeadPalette.AMBER, BeadPalette.MINT, BeadPalette.SKY,
	BeadPalette.VIOLET, BeadPalette.PINK, BeadPalette.TEAL, BeadPalette.ORANGE,
]

static var _levels_cache: Array[Dictionary] = []
static var _cache_dir: String = ""


static func list_levels(directory: String = "res://levels") -> Array[Dictionary]:
	if not _cache_dir.is_empty() and _cache_dir == directory and not _levels_cache.is_empty():
		return _levels_cache
	var result: Array[Dictionary] = []
	var files := DirAccess.get_files_at(directory)
	if files.is_empty():
		return result
	for file_name in files:
		var lower := String(file_name).to_lower()
		if not (lower.ends_with(".json") or lower.ends_with(".svg")):
			continue
		var loaded := load_level(directory.path_join(file_name))
		if not loaded.has("error"):
			result.append(loaded)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var order_a: int = int(a.get("order", 999))
		var order_b: int = int(b.get("order", 999))
		if order_a == order_b:
			return String(a.get("title", "")) < String(b.get("title", ""))
		return order_a < order_b
	)
	_levels_cache = result
	_cache_dir = directory
	return result


static func clear_cache() -> void:
	_levels_cache.clear()
	_cache_dir = ""


static func load_level(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error": "Level file not found: %s" % path}
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {"error": "Level file is empty: %s" % path}
	var extension := path.get_extension().to_lower()
	if extension == "svg":
		return _load_svg(text, path)
	return _load_json(text, path)


static func _load_json(text: String, path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return {"error": "Invalid JSON in %s" % path}
	var raw: Dictionary = parsed
	if raw.has("level") and raw["level"] is Dictionary:
		raw = raw["level"]
	var raw_segments: Variant = raw.get("segments", [])
	if not raw_segments is Array or (raw_segments as Array).is_empty():
		return {"error": "JSON level needs a non-empty segments array: %s" % path}
	var segments: Array[Dictionary] = []
	var index := 0
	for item: Variant in raw_segments:
		if not item is Dictionary:
			continue
		var segment: Dictionary = item
		var polygon := _polygon_from_variant(segment.get("polygon", segment.get("points", [])))
		# Sub-pixel "dot" contours are authored artwork (seeds, highlights, tiny
		# accents). They never receive cells, but they must survive loading so
		# their colour stays part of the level palette instead of silently
		# vanishing during normalisation.
		if polygon.size() < 3 or absf(_polygon_area(polygon)) < 0.01:
			continue
		var fill := String(segment.get("target_color", segment.get("fill", "")))
		var color := _parse_color(fill, SVG_FALLBACK_COLORS[index % SVG_FALLBACK_COLORS.size()])
		var seg_id := String(segment.get("id", "segment_%d" % index))
		var holes: Array[PackedVector2Array] = []
		var raw_holes: Variant = segment.get("holes", [])
		if raw_holes is Array:
			for hole_value: Variant in raw_holes:
				var hole := _polygon_from_variant(hole_value)
				if hole.size() >= 3 and absf(_polygon_area(hole)) >= 0.4:
					holes.append(hole)
		segments.append({
			"id": seg_id,
			"name": String(segment.get("name", "")),
			"target_color": color,
			"target_hex": color.to_html(false),
			"polygon": polygon,
			"holes": holes,
		})
		index += 1
	if segments.is_empty():
		return {"error": "JSON level has no valid polygons: %s" % path}
	var fallback_title := _pretty_name(path.get_file().get_basename())
	return _normalise_level(raw, segments, path, "json", fallback_title)


static func _load_svg(text: String, path: String) -> Dictionary:
	var metadata := _parse_svg_metadata(text)
	var title := String(metadata.get("title", ""))
	if title.is_empty():
		var title_match := RegEx.create_from_string("(?is)<title[^>]*>(.*?)</title>").search(text)
		if title_match != null:
			title = _strip_xml(title_match.get_string(1))
	if title.is_empty():
		title = _pretty_name(path.get_file().get_basename())

	var shape_regex := RegEx.create_from_string("(?is)<(path|polygon|polyline|rect|circle|ellipse)\\b([^>]*)>")
	var attr_regex := RegEx.create_from_string("([A-Za-z_:][-A-Za-z0-9_:.]*)\\s*=\\s*[\"']([^\"']*)[\"']")
	var style_fill_regex := RegEx.create_from_string("(?i)fill\\s*:\\s*([^;\"']+)")
	var d_regex := RegEx.create_from_string("(?is)\\bd\\s*=\\s*[\"']([^\"']*)[\"']")
	var points_regex := RegEx.create_from_string("(?is)\\bpoints\\s*=\\s*[\"']([^\"']*)[\"']")
	var number_regex := RegEx.create_from_string("-?(?:\\d+\\.?\\d*|\\.\\d+)(?:[eE][-+]?\\d+)?")

	var segments: Array[Dictionary] = []
	var index := 0
	for found in shape_regex.search_all(text):
		var tag := found.get_string(1).to_lower()
		var attr_text := found.get_string(2)
		var attrs: Dictionary = {}
		for attr in attr_regex.search_all(attr_text):
			attrs[attr.get_string(1).to_lower()] = attr.get_string(2)
		var style_text := String(attrs.get("style", ""))
		var fill := String(attrs.get("fill", ""))
		if fill.is_empty():
			var style_match := style_fill_regex.search(style_text)
			if style_match != null:
				fill = style_match.get_string(1).strip_edges()
		if fill.is_empty():
			fill = String(metadata.get("fill", ""))
		if fill.to_lower() == "none" or fill.to_lower() == "transparent":
			continue
		if fill.is_empty():
			fill = SVG_FALLBACK_COLORS[index % SVG_FALLBACK_COLORS.size()].to_html(false)
		var color := _parse_color(fill, SVG_FALLBACK_COLORS[index % SVG_FALLBACK_COLORS.size()])

		var polygons: Array[PackedVector2Array] = []
		match tag:
			"path":
				var d := ""
				var dm := d_regex.search(attr_text)
				if dm != null:
					d = dm.get_string(1)
				if not d.is_empty():
					polygons = _parse_path_data(d)
			"polygon", "polyline":
				var pm := points_regex.search(attr_text)
				if pm != null:
					var polygon := _polygon_from_numbers(pm.get_string(1), number_regex)
					if polygon.size() >= 3:
						polygons.append(polygon)
			"rect":
				var rx := _number_attr(attrs, "x", 0.0)
				var ry := _number_attr(attrs, "y", 0.0)
				var rw := _number_attr(attrs, "width", 0.0)
				var rh := _number_attr(attrs, "height", 0.0)
				if rw > 0.0 and rh > 0.0:
					polygons.append(PackedVector2Array([
						Vector2(rx, ry), Vector2(rx + rw, ry),
						Vector2(rx + rw, ry + rh), Vector2(rx, ry + rh),
					]))
			"circle":
				var cx := _number_attr(attrs, "cx", 0.0)
				var cy := _number_attr(attrs, "cy", 0.0)
				var radius := _number_attr(attrs, "r", 0.0)
				if radius > 0.0:
					polygons.append(_ellipse_polygon(Vector2(cx, cy), radius, radius))
			"ellipse":
				var ecx := _number_attr(attrs, "cx", 0.0)
				var ecy := _number_attr(attrs, "cy", 0.0)
				var erx := _number_attr(attrs, "rx", 0.0)
				var ery := _number_attr(attrs, "ry", 0.0)
				if erx > 0.0 and ery > 0.0:
					polygons.append(_ellipse_polygon(Vector2(ecx, ecy), erx, ery))

		for polygon in polygons:
			if polygon.size() < 3 or absf(_polygon_area(polygon)) < 0.01:
				continue
			segments.append({
				"id": "segment_%d" % index,
				"name": "",
				"target_color": color,
				"target_hex": color.to_html(false),
				"polygon": polygon,
			})
			index += 1

	if segments.is_empty():
		return {"error": "SVG has no filled paths or polygons: %s" % path}
	# SVG-specific metadata can override designer defaults.
	var svg_meta := metadata.duplicate(true)
	svg_meta["title"] = title
	return _normalise_level(svg_meta, segments, path, "svg", title)


static func _normalise_level(raw: Dictionary, segments: Array[Dictionary], path: String, source: String, fallback_title: String) -> Dictionary:
	var bounds := Rect2(segments[0]["polygon"][0], Vector2.ZERO)
	for segment in segments:
		var polygon: PackedVector2Array = segment["polygon"]
		for point in polygon:
			bounds = bounds.expand(point)
	if bounds.size.x <= 0.01 or bounds.size.y <= 0.01:
		return {"error": "Level geometry has zero size: %s" % path}

	var target_span := DESIGN_SIZE - ART_MARGIN * 2.0
	var scale := minf(target_span / bounds.size.x, target_span / bounds.size.y)
	var fitted_size := bounds.size * scale
	var offset := Vector2(
		(DESIGN_SIZE - fitted_size.x) * 0.5,
		(DESIGN_SIZE - fitted_size.y) * 0.5
	) - bounds.position * scale
	for segment in segments:
		var source_polygon: PackedVector2Array = segment["polygon"]
		var polygon := PackedVector2Array()
		for point in source_polygon:
			polygon.append(point * scale + offset)
		var smoothed := PolygonTools.smooth_closed(polygon, 2.2, 2)
		segment["polygon"] = smoothed if not Geometry2D.triangulate_polygon(smoothed).is_empty() else polygon
		var source_holes: Array = segment.get("holes", [])
		var fitted_holes: Array[PackedVector2Array] = []
		for source_hole: PackedVector2Array in source_holes:
			var hole := PackedVector2Array()
			for point in source_hole:
				hole.append(point * scale + offset)
			var smooth_hole := PolygonTools.smooth_closed(hole, 1.6, 1)
			if smooth_hole.size() >= 3:
				fitted_holes.append(smooth_hole)
		segment["holes"] = fitted_holes

	var normalized_bounds := Rect2(bounds.position * scale + offset, fitted_size)
	var fitted_ink: Array[PackedVector2Array] = []
	var raw_ink: Variant = raw.get("ink", [])
	if raw_ink is Array:
		for ink_value: Variant in raw_ink:
			var ink_polygon := _polygon_from_variant(ink_value)
			if ink_polygon.size() < 3 or absf(_polygon_area(ink_polygon)) < 0.15:
				continue
			var fitted := PackedVector2Array()
			for point in ink_polygon:
				fitted.append(point * scale + offset)
			var smooth_ink := PolygonTools.smooth_closed(fitted, 1.4, 1)
			if smooth_ink.size() >= 3:
				fitted_ink.append(smooth_ink)
	var title := String(raw.get("title", fallback_title)).strip_edges()
	if title.is_empty():
		title = fallback_title
	var id := String(raw.get("id", _slugify(title)))
	if id.is_empty():
		id = _slugify(path.get_file().get_basename())
	var bead_radius := clampf(float(raw.get("bead_radius", DEFAULT_BEAD_RADIUS)), 8.0, 45.0)
	var columns := clampi(int(raw.get("tray_columns", DEFAULT_TRAY_COLUMNS)), 4, 16)
	var capacity := clampi(int(raw.get("tray_capacity", DEFAULT_TRAY_CAPACITY)), 8, 60)
	capacity = mini(capacity, columns * 4)
	var seed_value := int(raw.get("seed", absi(path.hash()) + 17))
	if seed_value == 0:
		seed_value = 202604
	var normalized := {
		"id": id,
		"title": title,
		"subtitle": String(raw.get("subtitle", "")),
		"order": int(raw.get("order", 900)),
		"difficulty": clampi(int(raw.get("difficulty", 1)), 1, 5),
		"bead_radius": bead_radius,
		"tray_capacity": capacity,
		"tray_columns": columns,
		"seed": seed_value,
		"motif": String(raw.get("motif", "none")),
		"par_moves": maxi(6, int(raw.get("par_moves", 24))),
		"segments": segments,
		"bounds": normalized_bounds,
		"ink": fitted_ink,
		"ink_color": _parse_color(String(raw.get("ink_color", "#1e2029")), BeadPalette.INK),
		"source": source,
		"path": path,
	}
	return normalized


static func _parse_svg_metadata(text: String) -> Dictionary:
	var match := RegEx.create_from_string("(?is)<metadata[^>]*>(.*?)</metadata>").search(text)
	if match == null:
		return {}
	var payload := _strip_xml(match.get_string(1))
	if payload.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(payload)
	if parsed is Dictionary:
		return parsed
	return {}


static func _strip_xml(value: String) -> String:
	var result := value
	result = result.replace("<![CDATA[", "").replace("]]>", "")
	result = result.replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">")
	return result.strip_edges()


static func _pretty_name(value: String) -> String:
	var cleaned := value.replace("_", " ").replace("-", " ").strip_edges()
	var words := cleaned.split(" ", false)
	var output := ""
	for word in words:
		if output.length() > 0:
			output += " "
		output += String(word).substr(0, 1).to_upper() + String(word).substr(1)
	return output if not output.is_empty() else "Untitled Pattern"


static func _slugify(value: String) -> String:
	var slug := value.to_lower().strip_edges()
	var result := ""
	for i in slug.length():
		var ch := slug.substr(i, 1)
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			result += ch
		elif result.length() > 0 and not result.ends_with("_"):
			result += "_"
	return result.trim_suffix("_")


static func _parse_color(value: String, fallback: Color) -> Color:
	var clean := value.strip_edges()
	if clean.begins_with("url("):
		return fallback
	if clean.begins_with("#"):
		return Color.from_string(clean, fallback)
	var lower := clean.to_lower()
	if lower.begins_with("rgb"):
		var number_regex := RegEx.create_from_string("\\d+(?:\\.\\d+)?")
		var numbers := number_regex.search_all(clean)
		if numbers.size() >= 3:
			return Color(
				clampf(float(numbers[0].get_string()) / 255.0, 0.0, 1.0),
				clampf(float(numbers[1].get_string()) / 255.0, 0.0, 1.0),
				clampf(float(numbers[2].get_string()) / 255.0, 0.0, 1.0)
			)
	var named := {
		"white": BeadPalette.PAPER, "black": BeadPalette.INK,
		"red": BeadPalette.CORAL, "orange": BeadPalette.ORANGE,
		"yellow": BeadPalette.AMBER, "green": BeadPalette.MINT,
		"teal": BeadPalette.TEAL, "blue": BeadPalette.SKY,
		"purple": BeadPalette.VIOLET, "pink": BeadPalette.PINK,
		"gold": BeadPalette.GOLD,
	}
	if named.has(lower):
		return named[lower]
	return Color.from_string(clean, fallback)


static func _polygon_from_variant(value: Variant) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	if not value is Array:
		return polygon
	for point_value: Variant in value:
		if point_value is Array and (point_value as Array).size() >= 2:
			polygon.append(Vector2(float(point_value[0]), float(point_value[1])))
		elif point_value is Dictionary:
			var p: Dictionary = point_value
			if p.has("x") and p.has("y"):
				polygon.append(Vector2(float(p["x"]), float(p["y"])))
	return polygon


static func _polygon_from_numbers(text: String, number_regex: RegEx) -> PackedVector2Array:
	var numbers := number_regex.search_all(text)
	var polygon := PackedVector2Array()
	var i := 0
	while i + 1 < numbers.size():
		polygon.append(Vector2(float(numbers[i].get_string()), float(numbers[i + 1].get_string())))
		i += 2
	return polygon


static func _ellipse_polygon(center: Vector2, rx: float, ry: float, steps: int = 48) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for i in steps:
		var angle := TAU * float(i) / float(steps)
		polygon.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return polygon


static func _number_attr(attrs: Dictionary, key: String, fallback: float) -> float:
	if not attrs.has(key):
		return fallback
	return float(String(attrs[key]).to_float())


static func _polygon_area(polygon: PackedVector2Array) -> float:
	var area := 0.0
	for i in polygon.size():
		var p1 := polygon[i]
		var p2 := polygon[(i + 1) % polygon.size()]
		area += p1.x * p2.y - p2.x * p1.y
	return area * 0.5


# --------------------------------------------------------------------------
# Minimal but practical SVG path parser (M/L/H/V/C/S/Q/T/Z). Arcs are gently
# flattened to a chord/short polyline so hand-drawn Illustrator contours still
# load predictably. Each closed subpath becomes one puzzle segment.
# --------------------------------------------------------------------------

static func _parse_path_data(d: String) -> Array[PackedVector2Array]:
	var tokens: PackedStringArray = PackedStringArray()
	var token_regex := RegEx.create_from_string("-?(?:\\d+\\.?\\d*|\\.\\d+)(?:[eE][-+]?\\d+)?|[MmZzLlHhVvCcSsQqTtAa]")
	for match in token_regex.search_all(d):
		tokens.append(match.get_string())
	var subpaths: Array[PackedVector2Array] = []
	var current := PackedVector2Array()
	var pos := Vector2.ZERO
	var start := Vector2.ZERO
	var last_control := Vector2.ZERO
	var last_cubic := false
	var last_quadratic := false
	var command := ""
	var i := 0

	while i < tokens.size():
		var token := tokens[i]
		if not token.is_valid_float():
			command = token
			i += 1
			if command.to_upper() == "Z":
				if current.size() >= 3:
					subpaths.append(current)
				current = PackedVector2Array()
				pos = start
				last_control = pos
				last_cubic = false
				last_quadratic = false
				command = ""
			continue
		if command.is_empty():
			i += 1
			continue
		var upper := command.to_upper()
		var relative := command == command.to_lower()
		match upper:
			"M":
				if i + 1 >= tokens.size():
					break
				var point := Vector2(float(tokens[i]), float(tokens[i + 1]))
				i += 2
				if relative:
					point += pos
				if current.size() >= 3:
					subpaths.append(current)
				current = PackedVector2Array([point])
				pos = point
				start = point
				last_control = pos
				last_cubic = false
				last_quadratic = false
				command = "l" if relative else "L"
			"L":
				if i + 1 >= tokens.size():
					break
				var point := Vector2(float(tokens[i]), float(tokens[i + 1]))
				i += 2
				if relative:
					point += pos
				current.append(point)
				pos = point
				last_control = pos
				last_cubic = false
				last_quadratic = false
			"H":
				if i >= tokens.size():
					break
				var x := float(tokens[i])
				i += 1
				pos = Vector2(pos.x + x if relative else x, pos.y)
				current.append(pos)
				last_control = pos
				last_cubic = false
				last_quadratic = false
			"V":
				if i >= tokens.size():
					break
				var y := float(tokens[i])
				i += 1
				pos = Vector2(pos.x, pos.y + y if relative else y)
				current.append(pos)
				last_control = pos
				last_cubic = false
				last_quadratic = false
			"C":
				if i + 5 >= tokens.size():
					break
				var c1 := Vector2(float(tokens[i]), float(tokens[i + 1]))
				var c2 := Vector2(float(tokens[i + 2]), float(tokens[i + 3]))
				var end := Vector2(float(tokens[i + 4]), float(tokens[i + 5]))
				i += 6
				if relative:
					c1 += pos
					c2 += pos
					end += pos
				_append_cubic(current, pos, c1, c2, end)
				last_control = c2
				pos = end
				last_cubic = true
				last_quadratic = false
			"S":
				if i + 3 >= tokens.size():
					break
				var c2 := Vector2(float(tokens[i]), float(tokens[i + 1]))
				var end := Vector2(float(tokens[i + 2]), float(tokens[i + 3]))
				i += 4
				if relative:
					c2 += pos
					end += pos
				var c1 := pos * 2.0 - last_control if last_cubic else pos
				_append_cubic(current, pos, c1, c2, end)
				last_control = c2
				pos = end
				last_cubic = true
				last_quadratic = false
			"Q":
				if i + 3 >= tokens.size():
					break
				var control := Vector2(float(tokens[i]), float(tokens[i + 1]))
				var end := Vector2(float(tokens[i + 2]), float(tokens[i + 3]))
				i += 4
				if relative:
					control += pos
					end += pos
				_append_quadratic(current, pos, control, end)
				last_control = control
				pos = end
				last_cubic = false
				last_quadratic = true
			"T":
				if i + 1 >= tokens.size():
					break
				var end := Vector2(float(tokens[i]), float(tokens[i + 1]))
				i += 2
				if relative:
					end += pos
				var control := pos * 2.0 - last_control if last_quadratic else pos
				_append_quadratic(current, pos, control, end)
				last_control = control
				pos = end
				last_cubic = false
				last_quadratic = true
			"A":
				# rx ry rotation large-arc sweep x y - approximated with a smooth
				# quadratic through the chord midpoint rather than a full arc.
				if i + 6 >= tokens.size():
					break
				var end := Vector2(float(tokens[i + 5]), float(tokens[i + 6]))
				i += 7
				if relative:
					end += pos
				var mid := (pos + end) * 0.5
				var normal := (end - pos).orthogonal().normalized() * pos.distance_to(end) * 0.18
				_append_quadratic(current, pos, mid + normal, end)
				pos = end
				last_control = mid + normal
				last_cubic = false
				last_quadratic = true
			_:
				i += 1
				command = ""
	if current.size() >= 3:
		subpaths.append(current)
	return subpaths


static func _append_cubic(out_points: PackedVector2Array, p0: Vector2, c1: Vector2, c2: Vector2, p1: Vector2) -> void:
	var distance := p0.distance_to(c1) + c1.distance_to(c2) + c2.distance_to(p1)
	var steps := clampi(int(distance / 18.0), 6, 28)
	for step in range(1, steps + 1):
		var t := float(step) / float(steps)
		var omt := 1.0 - t
		out_points.append(
			p0 * omt * omt * omt
			+ c1 * 3.0 * omt * omt * t
			+ c2 * 3.0 * omt * t * t
			+ p1 * t * t * t
		)


static func _append_quadratic(out_points: PackedVector2Array, p0: Vector2, control: Vector2, p1: Vector2) -> void:
	var distance := p0.distance_to(control) + control.distance_to(p1)
	var steps := clampi(int(distance / 20.0), 5, 22)
	for step in range(1, steps + 1):
		var t := float(step) / float(steps)
		var omt := 1.0 - t
		out_points.append(p0 * omt * omt + control * 2.0 * omt * t + p1 * t * t)
