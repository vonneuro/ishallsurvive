extends "res://scripts/game.gd"

const ROOFTOPS := [
	Rect2(0, 550, 700, 160), Rect2(790, 550, 650, 160),
	Rect2(1530, 550, 760, 160), Rect2(2380, 550, 760, 160),
	Rect2(3230, 550, 1080, 160),
	Rect2(290, 438, 150, 20), Rect2(980, 425, 175, 20),
	Rect2(1290, 346, 155, 20), Rect2(1770, 432, 170, 20),
	Rect2(2110, 350, 165, 20), Rect2(2670, 428, 185, 20),
	Rect2(3500, 425, 180, 20), Rect2(3860, 340, 190, 20)
]

func level_id():
	return 2

func level_width():
	return 4310.0

func level_surfaces():
	return ROOFTOPS

func enemy_patrols():
	return [
		Vector3(510, 450, 650), Vector3(1010, 850, 1360),
		Vector3(1690, 1600, 2220), Vector3(1950, 1840, 2160),
		Vector3(2520, 2460, 2980), Vector3(2790, 2600, 3050),
		Vector3(3430, 3350, 3770), Vector3(3920, 3800, 4210)
	]

func level_gaps():
	return [Vector2(700, 790), Vector2(1440, 1530), Vector2(2290, 2380), Vector2(3140, 3230)]

func level_moon_position():
	return Vector2(3510, 180)

func city_palette():
	return {
		"ground": Color("17282b"), "moon": Color("e6a35f"),
		"building_a": Color("2d4143"), "building_b": Color("25373b"),
		"window": Color("101e22"), "crack": Color("17282a"),
		"trim": Color("b1784b"), "gap": Color("df7865"),
		"gate_open": Color("69f2cf"), "gate_locked": Color("ef816b")
	}

func poster_points():
	return [
		Vector2(350, 315), Vector2(930, 280), Vector2(1510, 315),
		Vector2(2110, 275), Vector2(2670, 320), Vector2(3280, 285),
		Vector2(3910, 305)
	]

func draw_level_features() -> void:
	for x in [620, 1160, 1830, 2500, 3060, 3700, 4170]:
		draw_line(Vector2(x, 550), Vector2(x, 395), Color("795743"), 8)
		draw_line(Vector2(x, 405), Vector2(x + 34, 405), Color("d68b54"), 5)
		draw_circle(Vector2(x + 34, 410), 12, Color(0.97, 0.59, 0.31, 0.7))