extends Node2D
## Decorative architecture. Poster mounts are derived from actual wall bays.
var city_width := 3600.0
var district := 1
var palette: Dictionary = {}
var moon := Vector2(800, 210)
var facades: Array[Rect2] = []
var poster_mounts: Array[Vector2] = []
var exit_facade := -1

func align_exit(exit_x: float) -> void:
	# Place the final building's shop entrance exactly behind the playable gate.
	var wall_x := exit_x - 177.0
	while not facades.is_empty() and facades.back().end.x > wall_x:
		facades.pop_back()
	exit_facade = facades.size()
	var roof := float(174 + (exit_facade * 47 + district * 13) % 90)
	facades.append(Rect2(wall_x, roof, 296, 550 - roof))
	queue_redraw()

func configure(width: float, level: int, colors: Dictionary, moon_position: Vector2, hints: Array, surfaces: Array) -> void:
	city_width = width
	district = level
	palette = colors
	moon = moon_position
	z_index = -20
	for i in range(int(ceil(width / 320.0))):
		var roof := float(174 + (i * 47 + level * 13) % 90)
		facades.append(Rect2(i * 320, roof, 296, 550 - roof))
	for hint in hints:
		var nearest := Vector2.ZERO
		var distance := INF
		for wall in facades:
			# Reserve a masonry bay beside the doorway, clear of gameplay ledges.
			var mount := Vector2(wall.position.x + 73, 454)
			if poster_mounts.has(mount):
				continue
			var board := Rect2(mount - Vector2(46, 58), Vector2(92, 118))
			var grounded := false
			var covered := false
			for surface in surfaces:
				if surface.size.y > 32 and board.position.x >= surface.position.x and board.end.x <= surface.end.x:
					grounded = true
				if surface.size.y <= 32 and board.intersects(surface):
					covered = true
			if grounded and not covered and absf(mount.x - hint.x) < distance:
				nearest = mount
				distance = absf(mount.x - hint.x)
		if distance < INF:
			poster_mounts.append(nearest)

func _draw() -> void:
	var sky_top := Color("101a21") if district == 1 else Color("131c27")
	var horizon := Color("5a6154") if district == 1 else Color("736352")
	if district >= 3:
		sky_top = Color("201923")
		horizon = Color("79534f")
	if district == 4:
		sky_top = Color("102c2a")
		horizon = Color("536b4c")
	elif district == 5:
		sky_top = Color("242635")
		horizon = Color("706167")
	elif district == 6:
		sky_top = Color("242d2b")
		horizon = Color("947050")
	elif district >= 7:
		sky_top = Color("132c32")
		horizon = Color("53776a")
	for y in range(-300, 600, 8):
		var amount := clampf((y + 100.0) / 690.0, 0, 1)
		draw_rect(Rect2(-100, y, city_width + 200, 8), sky_top.lerp(horizon, amount))
	for radius in range(130, 52, -6):
		draw_circle(moon, radius, Color(palette.moon, .013))
	draw_circle(moon, 50, palette.moon.lightened(.08))
	draw_circle(moon + Vector2(-13, 10), 16, Color(sky_top, .14))
	draw_circle(moon + Vector2(19, -17), 9, Color(sky_top, .12))
	# Distant buildings: smaller details, softer edges and less contrast.
	for i in range(int(ceil(city_width / 113.0)) + 1):
		var x := float(i * 113 - 40)
		var roof := float(230 + (i * 37 % 95))
		var distant := horizon.lerp(sky_top, .43)
		draw_rect(Rect2(x, roof, 86, 550 - roof), distant)
		draw_rect(Rect2(x + 13, roof - 16, 42, 16), distant)
		for row in range(4):
			for column in range(4):
				draw_rect(Rect2(x + 9 + column * 18, roof + 16 + row * 28, 5, 12), Color(sky_top, .18))
		if i % 5 == 0:
			draw_line(Vector2(x + 45, roof - 16), Vector2(x + 45, roof - 47), distant, 2)
	# Low haze separates the city layers without washing out the foreground.
	draw_rect(Rect2(0, 365, city_width, 190), Color(horizon, .12))
	if district >= 2:
		for i in range(int(ceil(city_width / 480.0))):
			var x := float(170 + i * 480)
			draw_colored_polygon(PackedVector2Array([Vector2(x, 340), Vector2(x - 16, 270), Vector2(x + 18, 218), Vector2(x - 24, 150), Vector2(x - 68, 76), Vector2(x - 35, 38), Vector2(x + 14, 95), Vector2(x + 42, 156), Vector2(x + 61, 230), Vector2(x + 30, 340)]), Color(.09, .10, .11, .42))
	for i in range(facades.size()):
		draw_facade(facades[i], i)
	# Hanging utility cables cross the narrow alleys between buildings.
	for i in range(facades.size() - 1):
		var a := Vector2(facades[i].end.x - 12, 355)
		var b := Vector2(facades[i + 1].position.x + 14, 333)
		draw_polyline(PackedVector2Array([a, a.lerp(b, .5) + Vector2(0, 18), b]), Color("171e20"), 2)
	for mount in poster_mounts:
		draw_noticeboard(mount)

func draw_facade(wall: Rect2, index: int) -> void:
	var x := wall.position.x
	var roof := wall.position.y
	var masonry: Color = palette.building_a.lerp(Color("7a7060"), .26 + .045 * (index % 3))
	var edge := masonry.lightened(.14)
	var shade := masonry.darkened(.28)
	var recess := Color("182021")
	# Narrow side face and wall shadow make each block read as a volume.
	draw_rect(Rect2(x + 12, roof + 15, wall.size.x + 18, wall.size.y - 15), Color("20292a"))
	draw_colored_polygon(PackedVector2Array([Vector2(wall.end.x, roof), Vector2(wall.end.x + 18, roof + 14), Vector2(wall.end.x + 18, 550), wall.end]), shade.darkened(.2))
	draw_rect(wall, masonry)
	draw_rect(Rect2(x, roof, 10, wall.size.y), shade)
	draw_rect(Rect2(wall.end.x - 9, roof, 9, wall.size.y), shade)
	# Quiet horizontal masonry courses and rain streaks.
	for y in range(int(roof) + 18, 534, 19):
		draw_line(Vector2(x + 11, y), Vector2(wall.end.x - 10, y), Color(recess, .16), 1)
		for column in range(6):
			var joint_x := x + 20 + column * 45 + (9 if y % 2 else 0)
			draw_line(Vector2(joint_x, y), Vector2(joint_x, y + 8), Color(recess, .10), 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1100 + district * 100 + index
	for i in range(70):
		var p := Vector2(rng.randf_range(x + 13, wall.end.x - 14), rng.randf_range(roof + 10, 528))
		draw_rect(Rect2(p, Vector2(rng.randi_range(1, 4), rng.randi_range(2, 14))), Color(recess if i % 2 else edge, .10))
	# Floor-aligned windows with recesses, lintels, sills and broken panes.
	var row_y := roof + 32
	var row := 0
	while row_y + 42 < 389:
		for column in range(5):
			draw_window(Rect2(x + 23 + column * 51, row_y, 28, 38), index + column + row * 3, edge, shade)
		draw_rect(Rect2(x + 10, row_y + 48, wall.size.x - 20, 3), shade)
		row_y += 65
		row += 1
	# Ground floor has a shuttered shop, lintel, pavement and exposed foundation.
	draw_rect(Rect2(x + 9, 395, wall.size.x - 18, 10), shade.darkened(.15))
	draw_line(Vector2(x + 9, 395), Vector2(wall.end.x - 9, 395), edge, 2)
	if index == exit_facade:
		# The animated shutter is drawn by the game, inside this masonry reveal.
		draw_rect(Rect2(x + 162, 405, 101, 145), recess)
		draw_rect(Rect2(x + 158, 405, 9, 145), edge)
		draw_rect(Rect2(x + 259, 405, 9, 145), shade)
	else:
		draw_rect(Rect2(x + 162, 423, 101, 111), recess)
		draw_rect(Rect2(x + 168, 429, 88, 102), shade)
		for y in range(432, 533, 7):
			draw_line(Vector2(x + 168, y), Vector2(x + 256, y), recess.lightened(.04), 2)
		draw_rect(Rect2(x + 204, 484, 17, 3), edge.darkened(.2))
	draw_rect(Rect2(x + 152, 411, 121, 10), edge.darkened(.16))
	# Faded shop name on a surviving fascia.
	var shop_names := ["CIVIC WORKS", "GENERAL SUPPLY", "TRANSIT OFFICE", "RADIO REPAIR"]
	if index != exit_facade:
		draw_string(ThemeDB.fallback_font, Vector2(x + 159, 419), shop_names[index % shop_names.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, masonry.lightened(.25))
	draw_rect(Rect2(x, 534, wall.size.x + 18, 16), shade.darkened(.10))
	draw_line(Vector2(x, 535), Vector2(wall.end.x + 18, 535), edge, 2)
	for joint in range(6):
		draw_line(Vector2(x + joint * 53, 536), Vector2(x + joint * 53 - 6, 550), shade.darkened(.35), 1)
	# Parapet and occasional damaged roof expose brick rather than zigzag towers.
	draw_rect(Rect2(x - 3, roof - 7, wall.size.x + 6, 9), shade)
	draw_line(Vector2(x - 3, roof - 7), Vector2(wall.end.x + 3, roof - 7), edge, 2)
	if index % 3 == 1:
		var hole := PackedVector2Array([Vector2(x + 185, roof - 8), Vector2(x + 194, roof + 8), Vector2(x + 212, roof + 6), Vector2(x + 218, roof + 21), Vector2(x + 236, roof - 8)])
		draw_colored_polygon(hole, Color("303c3b"))
		draw_polyline(PackedVector2Array([Vector2(x + 194, roof + 8), Vector2(x + 202, roof + 46), Vector2(x + 192, roof + 66), Vector2(x + 205, roof + 97)]), shade.darkened(.25), 2)
	else:
		draw_rect(Rect2(x + 198, roof - 31, 42, 23), shade.darkened(.1))
		for vent in range(4):
			draw_line(Vector2(x + 205, roof - 26 + vent * 4), Vector2(x + 234, roof - 26 + vent * 4), recess, 1)
	# Exposed brick patch away from the poster bay.
	for row_index in range(3):
		for column in range(3 - row_index):
			draw_rect(Rect2(x + 116 + column * 17 + row_index * 5, 468 + row_index * 9, 15, 7), Color("615447"))
	# Drainpipe follows the wall down to the sidewalk.
	draw_line(Vector2(wall.end.x - 18, roof + 5), Vector2(wall.end.x - 18, 521), shade.darkened(.35), 5)
	draw_line(Vector2(wall.end.x - 19, roof + 5), Vector2(wall.end.x - 19, 521), edge.darkened(.18), 1)
	for y in range(int(roof) + 24, 521, 61):
		draw_line(Vector2(wall.end.x - 22, y), Vector2(wall.end.x - 14, y), shade, 2)
	if district >= 2:
		draw_blast_damage(wall, index)

func draw_blast_damage(wall: Rect2, index: int) -> void:
	var x := wall.position.x
	var y := wall.position.y
	# Torn-open upper storeys reveal slabs and bent reinforcing steel.
	# Keep ground-floor poster bays and all gameplay geometry intact.
	var start := Vector2(x + (25 if index % 2 == 0 else 133), y + 20)
	var depth := minf(154, 379 - start.y)
	var breach := PackedVector2Array([start, start + Vector2(46, 8), start + Vector2(76, -12), start + Vector2(112, 6), start + Vector2(100, 41), start + Vector2(122, 67), start + Vector2(100, depth), start + Vector2(68, depth - 8), start + Vector2(36, depth + 5), start + Vector2(8, depth - 19), start + Vector2(18, 56), start + Vector2(-9, 33), start])
	draw_colored_polygon(breach, Color("10191c"))
	draw_polyline(breach, Color("665c50"), 5)
	for floor_y in range(int(start.y) + 45, int(start.y + depth) - 12, 43):
		draw_line(Vector2(start.x + 18, floor_y), Vector2(start.x + 103, floor_y + 7), Color("3f4140"), 7)
		draw_line(Vector2(start.x + 21, floor_y - 3), Vector2(start.x + 97, floor_y + 3), Color("746a5a"), 2)
	for column in range(3):
		var beam := start + Vector2(27 + column * 30, 17)
		draw_polyline(PackedVector2Array([beam, beam + Vector2(-4, depth * .45), beam + Vector2(8, depth - 30)]), Color("49423b"), 3)
	draw_polyline(PackedVector2Array([Vector2(x + 272, y + 64), Vector2(x + 250, y + 103), Vector2(x + 262, 363), Vector2(x + 237, 390)]), Color("182223"), 3)
	# Rubble piles sit on the background pavement; they are not solid obstacles.
	for i in range(8):
		if index == exit_facade and i >= 2:
			continue
		var base := Vector2(x + 124 + i * 20, 548)
		var height := float(8 + (index * 7 + i * 13) % 22)
		draw_colored_polygon(PackedVector2Array([base - Vector2(13, 0), base + Vector2(-9, -height), base + Vector2(5, -height + 4), base + Vector2(16, 0)]), Color("545348") if i % 2 else Color("6a6151"))

func draw_window(rect: Rect2, seed_value: int, edge: Color, shade: Color) -> void:
	draw_rect(Rect2(rect.position - Vector2(3, 4), rect.size + Vector2(6, 9)), shade)
	draw_rect(rect, Color("121c20"))
	if seed_value % 7 == 0:
		draw_rect(Rect2(rect.position + Vector2(3, 3), rect.size - Vector2(6, 5)), Color("6a6550"))
	else:
		var pane := PackedVector2Array([rect.position + Vector2(3, 2), rect.position + Vector2(12, 2), rect.position + Vector2(8, 16), rect.position + Vector2(3, 12)])
		draw_colored_polygon(pane, Color("465858"))
	draw_line(Vector2(rect.get_center().x, rect.position.y), Vector2(rect.get_center().x, rect.end.y), shade.lightened(.08), 2)
	draw_line(Vector2(rect.position.x, rect.position.y + 17), Vector2(rect.end.x, rect.position.y + 17), shade, 2)
	draw_line(Vector2(rect.position.x - 3, rect.end.y + 2), Vector2(rect.end.x + 3, rect.end.y + 2), edge, 2)
	if seed_value % 5 == 1:
		draw_line(rect.position + Vector2(-2, 9), rect.end - Vector2(-2, 8), Color("655e4e"), 5)

func draw_noticeboard(center: Vector2) -> void:
	# Bolted backing, weather stains and a projecting drip cap attach the artwork.
	draw_rect(Rect2(center + Vector2(-40, -49), Vector2(86, 108)), Color("1c2523"))
	draw_rect(Rect2(center + Vector2(-41, -53), Vector2(82, 106)), Color("756e5a"))
	draw_rect(Rect2(center + Vector2(-38, -50), Vector2(76, 100)), Color("30362d"))
	draw_rect(Rect2(center + Vector2(-45, -57), Vector2(90, 5)), Color("797965"))
	for offset in [Vector2(-38, -50), Vector2(37, -50), Vector2(-38, 50), Vector2(37, 50)]:
		draw_circle(center + offset, 1.5, Color("a4a08c"))
	for offset_x in [-35, 31]:
		draw_line(center + Vector2(offset_x, 54), center + Vector2(offset_x - 1, 70), Color(.1, .14, .12, .3), 2)
