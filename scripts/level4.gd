extends "res://scripts/game.gd"

const DEER = preload("res://assets/survive/Deer.png")
const DEERMAN = preload("res://assets/survive/deerman-animated.png")
const QUARANTINE := [
	Rect2(0, 550, 780, 160), Rect2(910, 550, 810, 160),
	Rect2(1850, 550, 900, 160), Rect2(2880, 550, 860, 160),
	Rect2(3870, 550, 990, 160),
	Rect2(300, 420, 170, 20), Rect2(580, 325, 160, 20),
	Rect2(1080, 415, 170, 20), Rect2(1410, 320, 180, 20),
	Rect2(2070, 420, 190, 20), Rect2(2430, 325, 170, 20),
	Rect2(3090, 415, 180, 20), Rect2(3440, 320, 170, 20),
	Rect2(4080, 420, 190, 20), Rect2(4430, 325, 180, 20),
]

func level_id():
	return 4

func level_width():
	return 4860.0

func level_surfaces():
	return QUARANTINE

func enemy_patrols():
	return [Vector3(550, 390, 715), Vector3(1160, 970, 1460),
		Vector3(1520, 1360, 1650), Vector3(2150, 1910, 2430),
		Vector3(2530, 2340, 2680), Vector3(3220, 2940, 3640),
		Vector3(4180, 3930, 4400), Vector3(4550, 4370, 4780)]

func enemy_kind(_index: int) -> String:
	return "Radioactive deer"

func configure_enemy(enemy: Node, index: int) -> void:
	enemy.enemy_name = enemy_kind(index)
	enemy.show_combat_label = true
	match enemy.enemy_name:
		"Radioactive deer", "Deer":
			var radioactive: bool = enemy.enemy_name == "Radioactive deer"
			enemy.manager_texture = DEER
			enemy.sheet_columns = 1
			enemy.sheet_rows = 2
			enemy.art_faces_right = false
			enemy.visual_height = 80.0 if radioactive else 68.0
			enemy.sprite_frame_fill = 44.0 / 48.0
			enemy.sprite_offset_y = -17.0
			enemy.body_size = Vector2(42, 54) if radioactive else Vector2(36, 42)
			enemy.art_tint = Color(.65, 1.0, .55) if radioactive else Color.WHITE
			enemy.aura_strength = .16 if radioactive else 0.0
			enemy.max_health = 2 if radioactive else 1
			enemy.contact_damage = 2 if radioactive else 1
			enemy.contact_knockback = 460.0 if radioactive else 380.0
		"DeerMan":
			enemy.manager_texture = DEERMAN
			enemy.sheet_columns = 2
			enemy.sheet_rows = 2
			enemy.smooth_sprite = true
			enemy.sprite_frame_anchors.assign([Vector2(342, 616), Vector2(380, 621), Vector2(351, 586), Vector2(385, 596)])
			enemy.art_faces_right = true
			enemy.visual_height = 94.0
			enemy.sprite_frame_fill = 616.0 / 627.0
			enemy.sprite_offset_y = -9.0
			enemy.body_size = Vector2(38, 76)
			enemy.max_health = 3
			enemy.contact_damage = 3
			enemy.contact_knockback = 420.0

func tune_enemy_behavior(enemy: Node, _index: int) -> void:
	enemy.behavior = enemy.behavior.duplicate()
	enemy.behavior.mode = 0 if enemy.enemy_name == "Deer" else 1
	enemy.behavior.speed = {"Radioactive deer": 140.0, "Deer": 125.0, "DeerMan": 95.0, "Manager": 85.0}.get(enemy.enemy_name, 95.0)
	enemy.behavior.detection_range = 650.0
	enemy.behavior.stopping_distance = 12.0

func damage_legend() -> String:
	return "CONTACT DAMAGE   Radioactive deer: 2 HP + heavy knockback   •   Green glow = radioactive"

func level_gaps():
	return [Vector2(780, 910), Vector2(1720, 1850), Vector2(2750, 2880), Vector2(3740, 3870)]

func level_moon_position():
	return Vector2(990, 145)

func city_palette():
	return {"ground": Color("1c3026"), "moon": Color("a8bc77"),
		"building_a": Color("314b40"), "building_b": Color("253d36"),
		"window": Color("122b29"), "crack": Color("182c23"),
		"trim": Color("7b8256"), "gap": Color("b8d56b"),
		"gate_open": Color("adea8d"), "gate_locked": Color("df9873")}

func poster_points():
	return [Vector2(350, 310), Vector2(1050, 310), Vector2(1510, 310),
		Vector2(2110, 310), Vector2(2560, 310), Vector2(3100, 310), Vector2(3540, 310), Vector2(4180, 310), Vector2(4570, 310)]

func draw_level_features() -> void:
	# Dead trees and contaminated growth along the abandoned city boundary.
	for x in range(180, int(level_width()), 510):
		draw_line(Vector2(x, 550), Vector2(x - 7, 315), Color("343e34"), 12)
		draw_polyline(PackedVector2Array([Vector2(x - 3, 406), Vector2(x - 48, 369), Vector2(x - 65, 330)]), Color("343e34"), 6)
		draw_polyline(PackedVector2Array([Vector2(x - 5, 372), Vector2(x + 38, 332), Vector2(x + 50, 294)]), Color("343e34"), 5)
		draw_line(Vector2(x + 54, 550), Vector2(x + 54, 516), Color("536347"), 8)
		draw_arc(Vector2(x + 54, 524), 22, PI, TAU, 16, Color("879c4c"), 10)
		draw_circle(Vector2(x + 46, 511), 3, Color("bbd56c"))
