extends RefCounted
## Decorative pit hazards; falling is still handled by Francis's fall limit.
const TREE = preload("res://assets/survive/radioactive-pit-tree.png")
# Occupied sprite plus a little transparent padding, in source pixels.
const TREE_REGION := Rect2(248, 20, 677, 1462)

static func draw_pits(canvas: CanvasItem, gaps: Array, level: int) -> void:
	for index in range(gaps.size()):
		var gap: Vector2 = gaps[index]
		var width := gap.y - gap.x
		# Shade the full opening so the pit reads as depth, not an empty sky patch.
		for row in range(25):
			var shade := Color("15251b").lerp(Color("040908"), row / 24.0)
			canvas.draw_rect(Rect2(gap.x, 550 + row * 12, width, 12), shade)
		# A shorter rear tree and a taller foreground tree reach toward the rim.
		draw_tree(canvas, gap, .25, 748, 151 + index % 3 * 4, true, Color(.62, .79, .65))
		draw_tree(canvas, gap, .64, 736, 174 - (index + level) % 3 * 5,
			(index + level) % 2 == 0, Color(1.22, 1.32, 1.08))

static func draw_tree(canvas: CanvasItem, gap: Vector2, fraction: float, base: float, requested_height: float, mirrored: bool, tint: Color) -> void:
	var aspect := TREE_REGION.size.x / TREE_REGION.size.y
	# Even the narrow level-2 pits keep all branches clear of walkable ground.
	var height := minf(requested_height, (gap.y - gap.x - 12) / aspect)
	var width := height * aspect
	var center := clampf(lerpf(gap.x, gap.y, fraction), gap.x + width / 2 + 4, gap.y - width / 2 - 4)
	canvas.draw_set_transform(Vector2(center, base - height), 0, Vector2(-1 if mirrored else 1, 1))
	canvas.draw_texture_rect_region(TREE, Rect2(-width / 2, 0, width, height), TREE_REGION, tint, false, true)
	canvas.draw_set_transform(Vector2.ZERO)
