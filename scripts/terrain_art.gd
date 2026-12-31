extends RefCounted
## Interior atlas regions from the supplied sheet, excluding its opaque backdrop.
## Every destination stays inside its collision rectangle, including gap edges.
const SHEET = preload("res://assets/survive/terrains-gpt.png")
const EARTH := Rect2(319, 104, 196, 128)
const STONE := Rect2(25, 855, 146, 144)
const MOSS := Rect2(231, 900, 130, 98)
const BRICK := Rect2(718, 616, 126, 184)
const TIMBER := Rect2(879, 711, 110, 142)
const GRASS_CAP := Rect2(315, 32, 200, 44)
const STONE_CAP := Rect2(28, 33, 220, 34)
const BEAM := Rect2(825, 163, 178, 14)
const MOSS_BEAM := Rect2(827, 88, 174, 18)
const MATERIALS := [EARTH, STONE, BRICK, EARTH, MOSS, BRICK, STONE, STONE, STONE]
const TINTS := [Color(1.30, 1.28, 1.14), Color(1.32, 1.35, 1.32),
	Color(1.43, 1.28, 1.17), Color(1.23, 1.40, 1.16),
	Color(1.33, 1.30, 1.33), Color(1.47, 1.33, 1.13), Color(1.17, 1.46, 1.36), Color(1.13, 1.29, 1.38), Color(1.32, 1.40, 1.38)]

static func draw_surfaces(canvas: CanvasItem, surfaces: Array, level: int) -> void:
	var district := clampi(level - 1, 0, MATERIALS.size() - 1)
	var tint: Color = TINTS[district]
	for index in range(surfaces.size()):
		var surface: Rect2 = surfaces[index]
		if surface.size.y <= 32:
			draw_ledge(canvas, surface, level, index, tint)
		else:
			var material: Rect2 = MATERIALS[district]
			# Occasional timber foundations break up the industrial districts.
			if level in [2, 3, 6] and index % 3 == 1:
				material = TIMBER
			tile(canvas, surface, material, .65, tint)
			var cap := STONE_CAP if level in [2, 3, 8, 9] else GRASS_CAP
			var cap_height := 17.0 if level in [2, 3, 8, 9] else 22.0
			strip(canvas, Rect2(surface.position, Vector2(surface.size.x, cap_height)), cap, tint)
			# Dark cut faces mark the exact collision/gap boundaries.
			canvas.draw_rect(Rect2(surface.position, Vector2(2, surface.size.y)), Color(0, 0, 0, .3))
			canvas.draw_rect(Rect2(surface.end.x - 2, surface.position.y, 2, surface.size.y), Color(0, 0, 0, .5))

static func draw_ledge(canvas: CanvasItem, surface: Rect2, level: int, index: int, tint: Color) -> void:
	var beam := MOSS_BEAM if (level + index) % 2 == 0 else BEAM
	strip(canvas, surface, beam, tint)
	# A small moss/stone rim keeps the top readable at the one-way landing height.
	var rim := Rect2(315, 32, 200, 10) if level in [1, 4, 5, 6, 7] else Rect2(28, 33, 220, 10)
	strip(canvas, Rect2(surface.position, Vector2(surface.size.x, 5)), rim, tint)

static func strip(canvas: CanvasItem, destination: Rect2, source: Rect2, tint: Color) -> void:
	# Preserve the source's aspect ratio, repeating and clipping the final piece.
	tile(canvas, destination, source, destination.size.y / source.size.y, tint)

static func tile(canvas: CanvasItem, destination: Rect2, source: Rect2, scale: float, tint: Color) -> void:
	var cell := source.size * scale
	for row in range(ceili(destination.size.y / cell.y)):
		for column in range(ceili(destination.size.x / cell.x)):
			var offset := Vector2(column, row) * cell
			var size := (destination.size - offset).min(cell)
			canvas.draw_texture_rect_region(SHEET, Rect2(destination.position + offset, size),
				Rect2(source.position, size / scale), tint, false, true)
