extends "res://scripts/game.gd"
const GRAPH = preload("res://assets/survive/lab-poster-deal-graph.png")
const BOMB = preload("res://assets/survive/lab-poster-deal-bomb.png")
const TRUCK = preload("res://assets/survive/cybertruck-parked.png")
const INTRO := "Poor scientists… I need to put them out of their misery."
var money_dropped := 0
var money_collected := 0
var payout_done := false
var intro_panel: PanelContainer

func _ready() -> void:
	super._ready()
	var truck := Sprite2D.new()
	truck.name = "ParkedCybertruck"
	truck.texture = TRUCK
	truck.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	truck.scale = Vector2.ONE * (425.0 / TRUCK.get_width())
	truck.position = Vector2(5230, 550 - (745 - TRUCK.get_height() / 2.0) * truck.scale.y)
	truck.z_index = -5
	add_child(truck)
	intro_panel = francis_panel

func francis_lines() -> Array:
	return [INTRO] + FRANCIS_LINES[9]

func francis_hint() -> String:
	return "Clear the lab. The dropped money is collected at the exit."

func level_id():
	return 9

func level_width():
	return 5600.0

func level_exit_x():
	return 4920.0

func level_surfaces():
	return [Rect2(0, 550, 5600, 160), Rect2(900, 430, 200, 20), Rect2(1170, 330, 180, 20),
		Rect2(2170, 430, 200, 20), Rect2(2440, 330, 180, 20), Rect2(3450, 430, 200, 20), Rect2(3720, 330, 180, 20)]

func level_gaps():
	return []

func create_background() -> Node2D:
	return preload("res://scripts/lab_interior.gd").new()

func create_enemy() -> CharacterBody2D:
	return preload("res://scripts/scientist.gd").new()

func uses_ballistic_aim() -> bool:
	return false

func enemy_patrols():
	var result: Array[Vector3] = []
	for index in range(12):
		var x := 540.0 + index * 325
		result.append(Vector3(x, x - 110, x + 110))
	return result

func configure_enemy(enemy: Node, index: int) -> void:
	enemy.enemy_name = "Scientist"
	enemy.outfit = index % 3
	enemy.contact_damage = 0
	enemy.contact_knockback = 0
	enemy.max_health = 1
	enemy.body_size = Vector2(28, 58)
	enemy.show_combat_label = true
	enemy.aura_strength = 0

func tune_enemy_behavior(enemy: Node, _index: int) -> void:
	enemy.behavior = preload("res://config/wander.tres").duplicate()
	enemy.behavior.speed = 38
	enemy.behavior.defense_device = 0

func level_pickups() -> Array:
	return [{"kind": "shells", "position": Vector2(310, 526)},
		{"kind": "neuromorph", "position": Vector2(1000, 406)},
		{"kind": "shells", "position": Vector2(1260, 306)},
		{"kind": "shells", "position": Vector2(1650, 526)},
		{"kind": "neuromorph", "position": Vector2(2270, 406)},
		{"kind": "shells", "position": Vector2(2530, 306)},
		{"kind": "shells", "position": Vector2(3040, 526)},
		{"kind": "neuromorph", "position": Vector2(3550, 406)}]

func drop_cash(amount: int, at: Vector2) -> void:
	if ended or amount <= 0:
		return
	var cash := preload("res://scripts/lab_cash.gd").new()
	cash.value = amount
	cash.position = at
	cash.velocity.x = -25 if get_tree().get_nodes_in_group("lab_cash").size() % 2 == 0 else 25
	add_child(cash)
	money_dropped += amount
	update_hud(player.health)

func hud_objective() -> String:
	if payout_done:
		return "$%d COLLECTED" % money_collected
	return "%02d/%02d • $%d AT EXIT" % [kills, total, money_dropped]

func finish(won: bool) -> void:
	if ended:
		return
	if won and not payout_done:
		for cash in get_tree().get_nodes_in_group("lab_cash"):
			money_collected += cash.bank()
		payout_done = true
	if intro_panel:
		intro_panel.hide()
	super.finish(won)
	if won:
		overlay.position.y = maxf(350, message.position.y + message.size.y + 16)
	update_hud(player.health)

func victory_message() -> String:
	return "THE LAB IS SILENT\n$%d collected from the laboratory.\nFrancis reaches the Cybertruck in the loading bay." % money_collected

func damage_legend() -> String:
	return "SCIENTISTS: HARMLESS • No contact damage or attacks • $40 each, dropped over time or on defeat • Collected once at the exit"

func build_posters() -> void:
	for index in range(4):
		var poster := Sprite2D.new()
		poster.name = "LabPoster_%d" % index
		poster.texture = GRAPH if index % 2 == 0 else BOMB
		poster.position = Vector2(440 + index * 1270, 315)
		poster.scale = Vector2.ONE * (132.0 / poster.texture.get_width())
		poster.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		poster.z_index = -12
		add_child(poster)

func draw_level_features() -> void:
	pass

func draw_level_surfaces() -> void:
	# The laboratory has metal flooring, rather than outdoor soil and vegetation.
	for surface in level_surfaces():
		draw_rect(surface, Color("283c43"))
		draw_rect(Rect2(surface.position, Vector2(surface.size.x, 6)), Color("9aaba7"))
		for x in range(int(surface.position.x) + 8, int(surface.end.x), 24):
			draw_line(Vector2(x, surface.position.y + 9), Vector2(x + 10, surface.position.y + 9), Color("526b70"), 2)
		if surface.size.y > 32:
			for x in range(int(surface.position.x), int(surface.end.x), 120):
				draw_rect(Rect2(x + 2, surface.position.y + 20, 116, surface.size.y - 24), Color("354e55"), false, 2)

func draw_exit_gate() -> void:
	super.draw_exit_gate()
	var tint := Color("82dcc4") if kills == total else Color("e9bf7b")
	draw_rect(Rect2(4800, 416, 10, 134), Color("293f47"))
	draw_rect(Rect2(4730, 411, 170, 50), Color("11252e"))
	draw_rect(Rect2(4730, 411, 170, 50), tint, false, 2)
	draw_string(ThemeDB.fallback_font, Vector2(4742, 433), "COLLECTION POINT  →", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint)
	draw_string(ThemeDB.fallback_font, Vector2(4742, 451), "CLEAR THE LAB FIRST" if kills < total else "EXIT / COLLECT $%d" % money_dropped, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint)
