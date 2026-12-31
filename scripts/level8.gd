extends "res://scripts/level7.gd"
## The ruined city gives way to an intact, still-powered laboratory perimeter.
const GUARD = preload("res://assets/survive/lab-guard-walk.png")
var gate_open_amount := 0.0
var gate_collider: CollisionShape2D

func uses_standard_exit_door() -> bool:
	return false

func exit_is_open() -> bool:
	return gate_open_amount >= .99

func _ready() -> void:
	super._ready()
	var door := StaticBody2D.new()
	door.name = "SealedLabDoor"
	door.position = Vector2(level_exit_x() + 44, 455)
	gate_collider = CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(168, 190)
	gate_collider.shape = rectangle
	door.add_child(gate_collider)
	add_child(door)

func _physics_process(delta: float) -> void:
	if ended:
		return
	if kills == total:
		gate_open_amount = move_toward(gate_open_amount, 1.0, delta * .7)
		gate_collider.set_deferred("disabled", gate_open_amount >= .99)
		queue_redraw()
	if gate_open_amount >= .99:
		super._physics_process(delta)

func level_id():
	return 8

func level_width():
	return 4700.0

func level_exit_x():
	return 4520.0

func level_surfaces():
	return [Rect2(0, 550, 1000, 160), Rect2(1130, 550, 1000, 160), Rect2(2260, 550, 2440, 160),
		Rect2(300, 420, 180, 20), Rect2(600, 320, 200, 20),
		Rect2(1430, 420, 180, 20), Rect2(1730, 320, 200, 20),
		Rect2(2550, 420, 180, 20), Rect2(2850, 320, 200, 20),
		Rect2(3340, 420, 180, 20), Rect2(3650, 320, 200, 20), Rect2(4050, 420, 180, 20)]

func level_gaps():
	return [Vector2(1000, 1130), Vector2(2130, 2260)]

func enemy_patrols():
	return [Vector3(570, 450, 780), Vector3(870, 730, 950), Vector3(1680, 1480, 1960),
		Vector3(2440, 2320, 2700), Vector3(2810, 2670, 3000), Vector3(3230, 3080, 3410),
		Vector3(3590, 3460, 3750), Vector3(3910, 3790, 4080), Vector3(4240, 4100, 4390)]

func configure_enemy(enemy: Node, index: int) -> void:
	if index < 3:
		super.configure_enemy(enemy, index)
		return
	enemy.enemy_name = "Lab guard"
	enemy.show_combat_label = true
	enemy.manager_texture = GUARD
	enemy.smooth_sprite = true
	enemy.visual_height = 84.0
	enemy.sprite_frame_fill = 465.0 / 627.0
	enemy.sprite_offset_y = -7.0
	enemy.sprite_frame_anchors.assign([Vector2(337, 584), Vector2(288, 584), Vector2(333, 541), Vector2(279, 541)])
	enemy.body_size = Vector2(34, 70)
	enemy.max_health = 3
	enemy.contact_damage = 2
	enemy.contact_knockback = 360.0
	enemy.aura_strength = 0.0

func tune_enemy_behavior(enemy: Node, index: int) -> void:
	if index < 3:
		super.tune_enemy_behavior(enemy, index)
		return
	enemy.behavior = enemy.behavior.duplicate()
	enemy.behavior.mode = 1
	enemy.behavior.speed = 100.0
	enemy.behavior.detection_range = 480.0
	enemy.behavior.stopping_distance = 12.0

func level_pickups() -> Array:
	return [{"kind": "shells", "position": Vector2(250, 526)},
		{"kind": "shells", "position": Vector2(390, 396)},
		{"kind": "neuromorph", "position": Vector2(690, 296)},
		{"kind": "shells", "position": Vector2(1280, 526)},
		{"kind": "neuromorph", "position": Vector2(1520, 396)},
		{"kind": "shells", "position": Vector2(1830, 296)},
		{"kind": "shells", "position": Vector2(2360, 526)},
		{"kind": "neuromorph", "position": Vector2(2640, 396)},
		{"kind": "shells", "position": Vector2(2950, 296)},
		{"kind": "shells", "position": Vector2(3190, 526)},
		{"kind": "neuromorph", "position": Vector2(3430, 396)},
		{"kind": "shells", "position": Vector2(3750, 296)},
		{"kind": "shells", "position": Vector2(4140, 396)}]

func damage_legend() -> String:
	return "LAB PERIMETER   •   Armored guard: 3 HP / baton contact: 2 HP   •   Manager: 1 HP contact / DeerMan: 3 HP   •   Paper or spit: 1 HP"

func victory_message() -> String:
	return "BEYOND THE PERIMETER\nThe city is dead. The laboratory is still alive.\nLevel 9 — Inside the lab is open"

func finish(won: bool) -> void:
	super.finish(won)
	if won:
		# Leave space for the three-line chapter ending above controller buttons.
		overlay.position.y = maxf(350, message.position.y + message.size.y + 16)

func city_palette():
	var colors: Dictionary = super.city_palette()
	colors.building_a = Color("303c46")
	colors.building_b = Color("24313a")
	colors.moon = Color("adbcbe")
	return colors

func poster_points():
	return [Vector2(260, 305), Vector2(880, 305), Vector2(1370, 305), Vector2(1990, 305)]

func draw_level_features() -> void:
	# Background fortifications never add invisible obstacles to jump routes.
	for x in [1180.0, 2350.0, 3170.0]:
		draw_watchtower(x)
	for span in [Vector2(1130, 2130), Vector2(2260, 3540)]:
		draw_fence(span.x, span.y)
	draw_lab()
	draw_sign(Vector2(1300, 458), "RESTRICTED", "PERIMETER  /  08")
	draw_sign(Vector2(3010, 458), "NO ENTRY", "AUTHORIZED STAFF ONLY")

func draw_fence(start: float, end: float) -> void:
	draw_rect(Rect2(start, 385, end - start, 165), Color(.04, .09, .10, .35))
	for x in range(int(start), int(end) - 28, 28):
		for y in range(390, 535, 24):
			draw_polyline(PackedVector2Array([Vector2(x, y + 12), Vector2(x + 14, y), Vector2(x + 28, y + 12), Vector2(x + 14, y + 24), Vector2(x, y + 12)]), Color("46565a"), 1)
	for x in range(int(start), int(end), 160):
		draw_line(Vector2(x, 550), Vector2(x, 372), Color("192831"), 6)
		draw_line(Vector2(x, 375), Vector2(x + 14, 357), Color("728080"), 3)
	draw_line(Vector2(start, 366), Vector2(end, 366), Color("6c7976"), 1)
	draw_line(Vector2(start, 377), Vector2(end, 377), Color("6c7976"), 1)

func draw_watchtower(x: float) -> void:
	for dx in [-38, 38]:
		draw_line(Vector2(x + dx, 550), Vector2(x + dx * .7, 285), Color("273439"), 12)
	draw_line(Vector2(x - 38, 545), Vector2(x + 28, 290), Color("3e5055"), 4)
	draw_line(Vector2(x + 38, 545), Vector2(x - 28, 290), Color("3e5055"), 4)
	draw_rect(Rect2(x - 62, 235, 124, 65), Color("18282f"))
	draw_rect(Rect2(x - 68, 227, 136, 10), Color("4f6266"))
	draw_rect(Rect2(x - 45, 247, 90, 28), Color("63898a"))
	for dx in [-15, 15]:
		draw_line(Vector2(x + dx, 246), Vector2(x + dx, 278), Color("263d44"), 5)
	draw_colored_polygon(PackedVector2Array([Vector2(x + 45, 290), Vector2(x + 115, 550), Vector2(x + 285, 550)]), Color(.72, .84, .75, .07))
	draw_rect(Rect2(x + 35, 284, 24, 8), Color("c8dbbf"))

func draw_sign(at: Vector2, heading: String, caption: String) -> void:
	draw_rect(Rect2(at + Vector2(73, 0), Vector2(6, 92)), Color("26373c"))
	draw_rect(Rect2(at, Vector2(155, 53)), Color("17262c"))
	draw_rect(Rect2(at, Vector2(155, 53)), Color("a29769"), false, 2)
	draw_string(ThemeDB.fallback_font, at + Vector2(10, 23), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("e4d6a1"))
	draw_string(ThemeDB.fallback_font, at + Vector2(8, 41), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("95ada9"))

func draw_lab() -> void:
	# Heavy intact walls distinguish the functioning lab from the ruined city.
	draw_rect(Rect2(3520, 196, 1180, 354), Color("1c2a34"))
	draw_rect(Rect2(3560, 154, 1140, 396), Color("344650"))
	draw_rect(Rect2(3544, 148, 1156, 18), Color("536772"))
	for y in range(180, 550, 44):
		draw_line(Vector2(3560, y), Vector2(4700, y), Color("293c46"), 2)
	for x in range(3590, 4700, 150):
		draw_rect(Rect2(x, 184, 106, 58), Color("101f2a"))
		draw_rect(Rect2(x + 5, 190, 96, 46), Color("314f5c"))
		draw_rect(Rect2(x + 6, 219, 93, 4), Color("7ca7a3"))
		draw_line(Vector2(x + 53, 189), Vector2(x + 53, 238), Color("0e222e"), 5)
		draw_rect(Rect2(x - 19, 173, 10, 377), Color("263944"))
	# Exposed ducts, service bay and warning lights.
	draw_polyline(PackedVector2Array([Vector2(3590, 544), Vector2(3590, 280), Vector2(4430, 280), Vector2(4430, 355)]), Color("15252c"), 16)
	draw_polyline(PackedVector2Array([Vector2(3587, 544), Vector2(3587, 277), Vector2(4427, 277), Vector2(4427, 355)]), Color("637877"), 5)
	draw_rect(Rect2(3610, 457, 290, 93), Color("1e3038"))
	for y in range(465, 548, 9):
		draw_line(Vector2(3620, y), Vector2(3880, y), Color("485b63"), 3)
	draw_rect(Rect2(4010, 337, 690, 12), Color("647b7d"))
	draw_rect(Rect2(4010, 350, 690, 7), Color("182931"))
	draw_string(ThemeDB.fallback_font, Vector2(4060, 320), "RESEARCH  /  SECTOR 09", HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color("b9d2ce"))
	for x in [3990, 4360, 4670]:
		draw_circle(Vector2(x, 366), 13, Color(.83, .60, .27, .10))
		draw_rect(Rect2(x - 7, 361, 14, 5), Color("e4be79"))

func draw_exit_gate() -> void:
	var x: float = level_exit_x() - 40
	var light := Color("88edcb") if kills == total else Color("e69b64")
	# A recessed corridor becomes visible behind the retracting steel leaves.
	draw_rect(Rect2(x - 16, 348, 208, 202), Color("101c25"))
	draw_rect(Rect2(x, 360, 176, 190), Color("091c27"))
	for inset in [16, 31, 45]:
		draw_rect(Rect2(x + inset, 360 + inset, 176 - inset * 2, 190 - inset), Color("234550"), false, 3)
	draw_rect(Rect2(x + 67, 412, 42, 138), Color("477b80"))
	draw_rect(Rect2(x + 76, 416, 24, 134), Color("abcfc5"))
	var leaf_width: float = 88 * (1.0 - gate_open_amount)
	if leaf_width > .1:
		for leaf in [Rect2(x, 360, leaf_width, 190), Rect2(x + 176 - leaf_width, 360, leaf_width, 190)]:
			draw_rect(leaf, Color("455761"))
			draw_rect(leaf.grow(-3), Color("253945"), false, 3)
			draw_line(leaf.position + Vector2(6, 140), leaf.position + Vector2(leaf_width - 6, 140), Color("bcac6c"), 5)
	draw_rect(Rect2(x - 13, 345, 202, 8), light)
	draw_rect(Rect2(x - 42, 468, 20, 30), Color("11222b"))
	draw_rect(Rect2(x - 39, 472, 14, 12), light)
	var status := "LOCKED  /  %d HOSTILES" % (total - kills)
	if kills == total:
		status = "ENTER LAB →" if exit_is_open() else "OPENING LAB DOOR…"
	draw_string(ThemeDB.fallback_font, Vector2(x - 12, 337), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, light)
	if exit_is_open():
		draw_line(Vector2(x + 12, 546), Vector2(x + 164, 546), light, 4)
