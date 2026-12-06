@tool
extends EditorPlugin

## Registers the raw-SVG export hook. EditorExportPlugin instances must be added
## by an EditorPlugin; enabling this addon is enough for normal editor exports.

var _raw_svg_export: EditorExportPlugin


func _enter_tree() -> void:
	if _raw_svg_export == null:
		_raw_svg_export = preload("res://addons/beadmosaic_export/raw_svg_export_plugin.gd").new()
	add_export_plugin(_raw_svg_export)


func _exit_tree() -> void:
	if _raw_svg_export != null:
		remove_export_plugin(_raw_svg_export)
		_raw_svg_export = null
