@tool
extends Control

var urgent := false:
	set(value):
		urgent = value
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.39
	var ink := Color("#AB343B") if urgent else Color("#5C403B")
	var shell := Color("#FF9C92") if urgent else Color("#FFC15C")
	for side in [-1.0, 1.0]:
		var bell := c + Vector2(side * r * 0.75, -r * 0.76)
		draw_circle(bell, r * 0.39, ink, true, -1, true)
		draw_circle(bell, r * 0.26, shell, true, -1, true)
	draw_circle(c, r + 1.5, ink, true, -1, true)
	draw_circle(c, r - 1.2, shell, true, -1, true)
	draw_circle(c, r - 4.0, Color("#FFFDF7"), true, -1, true)
	draw_line(c, c + Vector2(0, -r * 0.58), ink, 2.6, true)
	draw_line(c, c + Vector2(r * 0.43, r * 0.14), ink, 2.6, true)
	draw_circle(c, 2, ink, true, -1, true)
