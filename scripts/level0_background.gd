extends Node2D
var world_width := 2600.0

func configure(width: float, _level: int, _palette: Dictionary, _moon: Vector2, _posters: Array, _surfaces: Array) -> void:
	world_width = width
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0, 0, world_width, 710), Color("18272e"))
	var mountain := PackedVector2Array([Vector2(0, 355), Vector2(0, 220), Vector2(170, 130), Vector2(310, 190), Vector2(530, 95), Vector2(760, 200), Vector2(930, 130), Vector2(1200, 250), Vector2(1600, 150), Vector2(world_width, 250), Vector2(world_width, 355)])
	draw_colored_polygon(mountain, Color("314340"))
	draw_rect(Rect2(0, 335, world_width, 220), Color("202e30"))
	for x in range(560, int(world_width), 270):
		draw_rect(Rect2(x, 270, 238, 280), Color("28383c"))
		draw_rect(Rect2(x + 18, 298, 198, 86), Color("12262d"))
		for pane in range(4):
			draw_line(Vector2(x + 18 + pane * 50, 298), Vector2(x + 18 + pane * 50, 384), Color("53645e"), 3)
		draw_line(Vector2(x + 45, 304), Vector2(x + 125, 378), Color("82938c"), 2)
		draw_rect(Rect2(x + 86, 427, 66, 123), Color("101f24"))
	draw_string(ThemeDB.fallback_font, Vector2(42, 326), "VALLES CALDERA  ←", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("aebfb2"))
	# Broken wooden roadside sign; physical identity belongs in the test panel.
	draw_line(Vector2(357, 548), Vector2(343, 355), Color("53473a"), 11)
	draw_line(Vector2(515, 548), Vector2(487, 399), Color("53473a"), 9)
	draw_colored_polygon(PackedVector2Array([Vector2(270, 350), Vector2(540, 358), Vector2(529, 391), Vector2(514, 389), Vector2(506, 410), Vector2(265, 401)]), Color("756c54"))
	draw_line(Vector2(463, 358), Vector2(444, 401), Color("24302c"), 5)
	draw_string(ThemeDB.fallback_font, Vector2(278, 381), "Welcome to The Hill", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color("efe0b1"))
	draw_string(ThemeDB.fallback_font, Vector2(740, 412), "LAB ANNEX / ABANDONED", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("849790"))
	draw_string(ThemeDB.fallback_font, Vector2(2285, 414), "ROAD TO TOWN  →", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("d5cda9"))
