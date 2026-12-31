extends Node2D
var story: Control

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var ratio: Vector2 = story.size / Vector2(1152, 648)
	draw_set_transform(Vector2.ZERO, 0, ratio)
	if story.page < 2:
		draw_rect(Rect2(770, 292, 14, 32), Color("ae7fe4"))
		draw_rect(Rect2(769, 286, 16, 7), Color("d5dee0"))
	if story.page == 0:
		draw_set_transform(Vector2(680, 312) * ratio, 0, ratio)
		draw_colored_polygon(PackedVector2Array([Vector2(-32, -8), Vector2(0, -4), Vector2(0, 8), Vector2(-38, 13)]), Color("886044"))
		draw_rect(Rect2(0, -9, 32, 15), Color("434c55"))
		draw_rect(Rect2(32, -9, 62, 6), Color("a1abae"))
		draw_rect(Rect2(35, 0, 26, 8), Color("886044"))
	draw_set_transform(Vector2.ZERO, 0, ratio)
	if story.page == 2:
		var glow := .5 + .2 * sin(story.elapsed * 3)
		draw_circle(Vector2(571, 341), 18, Color(.6, .3, 1, glow * .2))
		draw_circle(Vector2(571, 341), 3, Color("e4b5ff"))
		for i in range(12):
			var angle: float = story.elapsed + i * TAU / 12
			draw_circle(Vector2(550, 380) + Vector2.from_angle(angle) * (55 + i % 3 * 10), 2, Color(.6, .8, 1, glow))
	draw_set_transform(Vector2.ZERO)
