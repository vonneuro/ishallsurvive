extends "res://scripts/level4.gd"

## The Antler District: six combat blocks, each with two DeerMen and one deer.
func level_id():
	return 6

func level_width():
	return 6650.0

func level_surfaces():
	var surfaces: Array[Rect2] = []
	for block in range(6):
		var x := block * 1130.0
		surfaces.append(Rect2(x, 550, 1000, 160))
		surfaces.append(Rect2(x + 300, 420, 180, 20))
		surfaces.append(Rect2(x + 640, 320, 180, 20))
	return surfaces

func enemy_kind(index: int) -> String:
	return "Deer" if index % 3 == 2 else "DeerMan"

func enemy_patrols():
	var patrols: Array[Vector3] = []
	for block in range(6):
		var x := block * 1130.0
		patrols.append(Vector3(x + 490, x + 360, x + 730))
		patrols.append(Vector3(x + 740, x + 530, x + 950))
		patrols.append(Vector3(x + 900, x + 760, x + 955))
	return patrols

func level_gaps():
	var gaps: Array[Vector2] = []
	for block in range(5):
		gaps.append(Vector2(block * 1130 + 1000, (block + 1) * 1130))
	return gaps

func damage_legend() -> String:
	return "THE ANTLER DISTRICT   •   12 DeerMen: 3 HP contact / 3 health   •   6 deer: 1 HP contact / 1 health"

func city_palette():
	var colors: Dictionary = super.city_palette()
	colors.building_a = Color("45423e")
	colors.building_b = Color("343c38")
	colors.moon = Color("d2ac7c")
	colors.gap = Color("f2aa6c")
	return colors

func poster_points():
	var points: Array[Vector2] = []
	for block in range(6):
		points.append(Vector2(block * 1130 + 170, 310))
		points.append(Vector2(block * 1130 + 850, 310))
	return points
