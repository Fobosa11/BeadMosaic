@tool
extends EditorExportPlugin

## Godot normally exports an imported texture for every SVG and drops the raw
## source. BeadMosaic's LevelLoader reads SVG contours as text at runtime, so we
## explicitly add raw levels/*.svg files to the PCK and skip the unusable
## imported texture. Editor-only; enabled by the parent EditorPlugin.

const LEVEL_PREFIX := "res://levels/"


func _get_name() -> String:
	return "BeadMosaic Raw SVG Levels"


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if not path.begins_with(LEVEL_PREFIX):
		return
	if path.get_extension().to_lower() != "svg":
		return
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		push_warning("Raw SVG export skipped empty file: %s" % path)
		return
	add_file(path, bytes, false)
	skip()
