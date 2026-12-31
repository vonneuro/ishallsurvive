extends "res://scripts/level4.gd"

const CROSSING := [
	Rect2(0, 550, 850, 160), Rect2(980, 550, 850, 160),
	Rect2(1960, 550, 880, 160), Rect2(2970, 550, 930, 160),
	Rect2(4030, 550, 950, 160), Rect2(5110, 550, 990, 160),
	Rect2(300, 420, 170, 20), Rect2(610, 325, 170, 20),
	Rect2(1140, 415, 180, 20), Rect2(1500, 320, 190, 20),
	Rect2(2150, 420, 190, 20), Rect2(2510, 325, 180, 20),
	Rect2(3150, 415, 190, 20), Rect2(3500, 320, 180, 20),
	Rect2(4220, 420, 190, 20), Rect2(4580, 325, 180, 20),
	Rect2(5290, 415, 190, 20), Rect2(5650, 320, 190, 20),
]

func level_id():
	return 5

func level_width():
	return 6100.0

func level_surfaces():
	return CROSSING

func enemy_kind(index: int) -> String:
	return ["Deer", "DeerMan", "Manager"][index % 3]

func enemy_patrols():
	return [Vector3(530, 390, 770), Vector3(1190, 1040, 1440),
		Vector3(1600, 1400, 1750), Vector3(2180, 2020, 2520),
		Vector3(2590, 2410, 2760), Vector3(3200, 3030, 3510),
		Vector3(3650, 3470, 3820), Vector3(4260, 4090, 4590),
		Vector3(4690, 4500, 4900), Vector3(5360, 5170, 5590),
		Vector3(5760, 5590, 6010), Vector3(730, 590, 790)]

func damage_legend() -> String:
	return "CONTACT DAMAGE   Deer: 1 HP / strong push   •   Manager: 1 HP   •   DeerMan: 3 HP / heavy push"

func level_gaps():
	return [Vector2(850, 980), Vector2(1830, 1960), Vector2(2840, 2970), Vector2(3900, 4030), Vector2(4980, 5110)]

func level_moon_position():
	return Vector2(1030, 150)

func city_palette():
	var colors: Dictionary = super.city_palette()
	colors.building_a = Color("3d3c47")
	colors.moon = Color("c1a0a5")
	colors.gap = Color("d89d83")
	return colors

func poster_points():
	return [Vector2(350, 310), Vector2(1100, 310), Vector2(1650, 310),
		Vector2(2150, 310), Vector2(2670, 310), Vector2(3160, 310),
		Vector2(3680, 310), Vector2(4200, 310), Vector2(4720, 310), Vector2(5250, 310), Vector2(5730, 310)]
