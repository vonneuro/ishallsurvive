extends "res://scripts/level4.gd"
## Salvage route: reachable supply ledges above managers and spitting DeerMen.
func level_id():
	return 7

func level_width():
	return 4390.0

func level_surfaces():
	var surfaces: Array[Rect2] = []
	for block in range(4):
		var x := block * 1130.0
		surfaces.append(Rect2(x, 550, 1000, 160))
		surfaces.append(Rect2(x + 300, 420, 180, 20))
		surfaces.append(Rect2(x + 600, 320, 200, 20))
	return surfaces

func level_pickups() -> Array:
	var placements: Array = []
	for block in range(4):
		var x := block * 1130.0
		placements.append({"kind": "neuromorph", "position": Vector2(x + 210, 526)})
		placements.append({"kind": "shells", "position": Vector2(x + 290, 526)})
		placements.append({"kind": "shells", "position": Vector2(x + 390, 396)})
		placements.append({"kind": "neuromorph", "position": Vector2(x + 690, 296)})
		placements.append({"kind": "shells", "position": Vector2(x + 885, 526)})
	return placements

func enemy_kind(index: int) -> String:
	return "DeerMan" if index % 3 == 1 else "Manager"

func configure_enemy(enemy: Node, index: int) -> void:
	super.configure_enemy(enemy, index)
	enemy.ranged_attack_kind = "spit" if enemy.enemy_name == "DeerMan" else "paper"

func tune_enemy_behavior(enemy: Node, index: int) -> void:
	super.tune_enemy_behavior(enemy, index)
	enemy.behavior.aiming_units = 4 if enemy.enemy_name == "DeerMan" else 2

func enemy_patrols():
	var patrols: Array[Vector3] = []
	for block in range(4):
		var x := block * 1130.0
		patrols.append(Vector3(x + 530, x + 420, x + 740))
		patrols.append(Vector3(x + 740, x + 560, x + 950))
		patrols.append(Vector3(x + 910, x + 780, x + 965))
	return patrols

func level_gaps():
	return [Vector2(1000, 1130), Vector2(2130, 2260), Vector2(3260, 3390)]

func damage_legend() -> String:
	return "FALLOUT DEPOT   •   Manager contact: 1 HP / DeerMan: 3 HP   •   Flying paper or spit: 1 HP   •   Jump to dodge"

func city_palette():
	var colors: Dictionary = super.city_palette()
	colors.building_a = Color("364b4e")
	colors.building_b = Color("293a42")
	colors.moon = Color("90decb")
	return colors

func poster_points():
	return [Vector2(170, 310), Vector2(850, 310), Vector2(1300, 310), Vector2(1980, 310), Vector2(2430, 310), Vector2(3110, 310), Vector2(3560, 310), Vector2(4240, 310)]
