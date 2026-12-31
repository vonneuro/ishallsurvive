extends "res://scripts/game.gd"

const SENIOR_MANAGER = preload("res://assets/survive/senior-manager-walk-v3.tres")
const COURTYARDS := [
	Rect2(0, 550, 820, 160), Rect2(950, 550, 780, 160),
	Rect2(1860, 550, 790, 160), Rect2(2780, 550, 850, 160),
	Rect2(3760, 550, 860, 160), Rect2(4750, 550, 770, 160),
	Rect2(310, 435, 160, 20), Rect2(590, 340, 165, 20),
	Rect2(1130, 430, 180, 20), Rect2(1450, 335, 160, 20),
	Rect2(2060, 435, 190, 20), Rect2(2390, 340, 170, 20),
	Rect2(2960, 430, 180, 20), Rect2(3290, 335, 170, 20),
	Rect2(3940, 435, 180, 20), Rect2(4280, 340, 180, 20),
	Rect2(4890, 435, 160, 20), Rect2(5140, 340, 150, 20),
]

func level_id():
	return 3

func level_width():
	return 5520.0

func level_surfaces():
	return COURTYARDS

func enemy_patrols():
	return [Vector3(570, 420, 760), Vector3(1180, 1010, 1410),
		Vector3(1560, 1420, 1670), Vector3(2120, 1920, 2380),
		Vector3(2490, 2350, 2580), Vector3(3050, 2840, 3240),
		Vector3(3440, 3240, 3570), Vector3(4100, 3820, 4510),
		Vector3(4900, 4810, 5110), Vector3(5260, 5110, 5430)]

func configure_enemy(enemy: Node, _index: int) -> void:
	enemy.manager_texture = SENIOR_MANAGER
	enemy.visual_height = 90.0
	enemy.sheet_columns = 3
	enemy.sheet_rows = 2
	enemy.smooth_sprite = true
	enemy.sprite_frame_fill = 450.0 / 512.0
	enemy.sprite_offset_y = -8.0
	# Contact -> narrower stance -> passing, for each half of the stride.
	enemy.walk_frame_order.assign([0, 2, 1, 3, 5, 4])
	enemy.walk_frame_distance = 12.0 # One 72 px stride at any movement speed.
	enemy.hold_walk_pose_when_stopped = true
	enemy.grounded_walk_only = true
	# Hip X and planted sole Y within the shifted atlas cells.
	enemy.sprite_frame_anchors.assign([Vector2(254, 493), Vector2(220, 496), Vector2(239, 494),
		Vector2(266, 459), Vector2(220, 465), Vector2(245, 461)])
	enemy.body_size = Vector2(42, 78)
	enemy.max_health = 2

func tune_enemy_behavior(enemy: Node, _index: int) -> void:
	# A private preset keeps these stats when the player changes AI modes.
	enemy.behavior = enemy.behavior.duplicate()
	enemy.behavior.mode = 1
	enemy.behavior.speed = 112.0
	enemy.behavior.detection_range = 700.0
	enemy.behavior.stopping_distance = 16.0

func level_gaps():
	return [Vector2(820, 950), Vector2(1730, 1860), Vector2(2650, 2780), Vector2(3630, 3760), Vector2(4620, 4750)]

func level_moon_position():
	return Vector2(1000, 135)

func city_palette():
	return {"ground": Color("28212d"), "moon": Color("b08075"),
		"building_a": Color("3e343e"), "building_b": Color("282331"),
		"window": Color("171620"), "crack": Color("211b26"),
		"trim": Color("8e655b"), "gap": Color("ed765f"),
		"gate_open": Color("e7b16c"), "gate_locked": Color("c44f62")}

func poster_points():
	return [Vector2(350, 315), Vector2(1100, 315), Vector2(1600, 315),
		Vector2(2000, 315), Vector2(2500, 315), Vector2(2900, 315),
		Vector2(3400, 315), Vector2(3900, 315), Vector2(4400, 315), Vector2(4950, 315), Vector2(5300, 315)]

func draw_level_features() -> void:
	for x in [190, 1040, 1930, 2860, 3830, 4780]:
		draw_cactus(Vector2(x, 550))
		# Cracked corporate pylons and failed warning lights behind the action.
		draw_rect(Rect2(x + 46, 463, 38, 87), Color("40383c"))
		draw_rect(Rect2(x + 42, 458, 46, 8), Color("74625d"))
		draw_line(Vector2(x + 57, 471), Vector2(x + 69, 530), Color("221d24"), 3)
		draw_circle(Vector2(x + 65, 478), 4, Color("cf705e"))
