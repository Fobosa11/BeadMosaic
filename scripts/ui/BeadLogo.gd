class_name BeadLogo
extends Control

## Four coloured beads arranged as a flower mark, used in the menu and overlays.

@export var bead_size: float = 17.0
@export var show_centre: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	custom_minimum_size = Vector2(bead_size * 3.4, bead_size * 3.4)


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.20
	var spread := r * 1.25
	var entries := [
		[Vector2(0.0, -spread), BeadPalette.CORAL],
		[Vector2(spread, 0.0), BeadPalette.SKY],
		[Vector2(0.0, spread), BeadPalette.VIOLET],
		[Vector2(-spread, 0.0), BeadPalette.MINT],
	]
	for entry in entries:
		_draw_bead(c + Vector2(entry[0]), r, entry[1])
	if show_centre:
		_draw_bead(c, r * 0.86, BeadPalette.AMBER)


func _draw_bead(center: Vector2, radius: float, color: Color) -> void:
	CrystalLibrary.draw_crystal(self, color, center, radius * 2.05, true)
