extends Control

@export var sheet: Texture2D
@export_range(0, 4) var full_frame := 4
var current := 1
var maximum := 1

func set_health(value: int, limit: int) -> void:
	maximum = maxi(1, limit)
	current = clampi(value, 0, maximum)
	queue_redraw()

func _draw() -> void:
	var empty_frame := 4 - full_frame
	var base := full_frame if current == maximum else empty_frame
	draw_texture_rect_region(sheet, Rect2(0, 0, 96, 16), Rect2(base * 96, 0, 96, 16))
	if current > 0 and current < maximum:
		var width := clampi(roundi(79.0 * current / maximum), 1, 78)
		draw_texture_rect_region(sheet, Rect2(15, 0, width, 16), Rect2(full_frame * 96 + 15, 0, width, 16))
