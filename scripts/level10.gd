extends "res://scripts/level7.gd"
## Level 10 — Home. Francis drives the Cybertruck back to his own street. Every kind of manager he has
## met is out there. Two Neuromorphs on the street can repair the patterns that radiation scrambled;
## the house stays shut until Francis has both and the street is clear. Inside, his wife and son have
## been changed like the managers. He cannot fight them: he must give each one a Neuromorph.
const FamilyMember = preload("res://scripts/family_member.gd")
const SENIOR_MANAGER = preload("res://assets/survive/senior-manager-walk-v3.tres")
const GUARD = preload("res://assets/survive/lab-guard-walk.png")
const KINDS := ["Manager", "Senior manager", "DeerMan", "Lab guard", "Radioactive deer"]
const DOOR_X := 4560.0
const HOUSE_START := 4640.0
const BACK_DOOR_X := 6270.0
const FAMILY_NEUROMORPHS_REQUIRED := 2
const CURE_RANGE := 120.0
const LINES := [
	"The house is still standing. Of course it is. The managers never wanted the suburbs.",
	"The lab's Neuromorphs can rebuild a damaged mind. I need two — one for each of them.",
]
var family_neuromorphs := 0
var family_neuromorphs_given := 0
var door_open_amount := 0.0
var door_collider: CollisionShape2D
var arena_started := false
var cure_started := false
var rescue_in_progress := false
var rescue_finished := false
var cured := false
var family: Array = []
var speech_panel: PanelContainer
var speech_label: Label
var speech_id := 0          # a newer exchange cancels an older one still running

func level_id():
	return 10

func level_width():
	return 6400.0

func level_exit_x():
	return DOOR_X

func uses_standard_exit_door() -> bool:
	return false

func exit_is_open() -> bool:
	return door_open_amount >= .99

func francis_lines() -> Array:
	return LINES

func francis_hint() -> String:
	return "Find two family Neuromorphs, clear the street, then go home."

func level_surfaces():
	return [Rect2(0, 550, 900, 160), Rect2(1030, 550, 1020, 160), Rect2(2180, 550, 1120, 160),
		Rect2(3430, 550, HOUSE_START - 3430, 160), Rect2(HOUSE_START, 550, 6400 - HOUSE_START, 160),
		Rect2(300, 420, 180, 20), Rect2(600, 320, 200, 20),
		Rect2(1250, 420, 180, 20), Rect2(1550, 320, 200, 20),
		Rect2(2400, 430, 180, 20), Rect2(2650, 330, 180, 20), Rect2(2900, 235, 170, 20),
		Rect2(3650, 420, 180, 20), Rect2(3950, 320, 200, 20)]

func level_gaps():
	return [Vector2(900, 1030), Vector2(2050, 2180), Vector2(3300, 3430)]

func enemy_patrols():
	return [Vector3(480, 380, 640), Vector3(760, 640, 870),
		Vector3(1180, 1070, 1330), Vector3(1450, 1330, 1600), Vector3(1750, 1600, 1900), Vector3(1980, 1880, 2020),
		Vector3(2330, 2220, 2480), Vector3(2600, 2480, 2760), Vector3(2880, 2760, 3020), Vector3(3180, 3040, 3270),
		Vector3(3580, 3470, 3720), Vector3(3820, 3700, 3960), Vector3(4060, 3940, 4200), Vector3(4290, 4180, 4420),
		Vector3(4480, 4400, 4530)]

func enemy_kind(index: int) -> String:
	return KINDS[index % KINDS.size()]

func configure_enemy(enemy: Node, index: int) -> void:
	var kind := enemy_kind(index)
	if kind in ["Manager", "DeerMan", "Radioactive deer"]:
		super.configure_enemy(enemy, index)              # level 4 looks, level 7 paper and spit
		if kind == "Radioactive deer":
			enemy.ranged_attack_kind = ""
		return
	enemy.enemy_name = kind
	enemy.show_combat_label = true
	enemy.ranged_attack_kind = ""
	if kind == "Senior manager":                          # as in level 3
		enemy.manager_texture = SENIOR_MANAGER
		enemy.visual_height = 90.0
		enemy.sheet_columns = 3
		enemy.sheet_rows = 2
		enemy.smooth_sprite = true
		enemy.sprite_frame_fill = 450.0 / 512.0
		enemy.sprite_offset_y = -8.0
		enemy.walk_frame_order.assign([0, 2, 1, 3, 5, 4])
		enemy.walk_frame_distance = 12.0
		enemy.hold_walk_pose_when_stopped = true
		enemy.grounded_walk_only = true
		enemy.sprite_frame_anchors.assign([Vector2(254, 493), Vector2(220, 496), Vector2(239, 494),
			Vector2(266, 459), Vector2(220, 465), Vector2(245, 461)])
		enemy.body_size = Vector2(42, 78)
		enemy.max_health = 2
	else:                                                 # armoured lab guard, as in level 8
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
	super.tune_enemy_behavior(enemy, index)
	match enemy_kind(index):
		"Senior manager":
			enemy.behavior.mode = 1
			enemy.behavior.speed = 112.0
			enemy.behavior.detection_range = 700.0
			enemy.behavior.stopping_distance = 16.0
		"Lab guard":
			enemy.behavior.mode = 1
			enemy.behavior.speed = 100.0
			enemy.behavior.detection_range = 480.0
			enemy.behavior.stopping_distance = 12.0

func level_pickups() -> Array:
	return [{"kind": "shells", "position": Vector2(250, 526)}, {"kind": "neuromorph", "position": Vector2(390, 396)},
		{"kind": "shells", "position": Vector2(700, 296)}, {"kind": "health", "position": Vector2(1340, 396)},
		{"kind": "shells", "position": Vector2(1650, 296)}, {"kind": "family_neuromorph", "position": Vector2(2490, 406)},
		{"kind": "shells", "position": Vector2(2740, 306)}, {"kind": "health", "position": Vector2(3500, 526)},
		{"kind": "shells", "position": Vector2(3740, 396)}, {"kind": "family_neuromorph", "position": Vector2(4050, 296)},
		{"kind": "shells", "position": Vector2(4300, 526)}]

func damage_legend() -> String:
	return "HOME   •   Every kind of manager: paper and spit 1 HP, guards 2 HP, DeerMen 3 HP   •   Bring two Neuromorphs home to save your family"

func _ready() -> void:
	super._ready()
	var door := StaticBody2D.new()
	door.name = "HouseDoor"
	door.position = Vector2(DOOR_X + 40, 455)
	door_collider = CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(80, 190)
	door_collider.shape = rectangle
	door.add_child(door_collider)
	add_child(door)
	for pickup in get_tree().get_nodes_in_group("pickups"):
		if pickup.kind == "family_neuromorph":
			pickup.collected_by_player.connect(on_family_neuromorph_found)
	for role in ["wife", "son"]:
		var member := FamilyMember.new()
		member.name = "Family_" + role
		member.role = role
		member.player = player
		member.position = Vector2(5640.0 if role == "wife" else 5790.0, 550)
		member.bounds = Vector2(HOUSE_START + 40, BACK_DOOR_X - 60)
		add_child(member)
		family.append(member)

func on_family_neuromorph_found(_kind: String) -> void:
	family_neuromorphs = mini(FAMILY_NEUROMORPHS_REQUIRED, family_neuromorphs + 1)
	update_hud(player.health)
	show_rescue_banner("FAMILY NEUROMORPH %d/%d SECURED" % [family_neuromorphs, FAMILY_NEUROMORPHS_REQUIRED])
	queue_redraw()

func hud_objective() -> String:
	var chips := "%d/%d NEUROMORPHS" % [family_neuromorphs, FAMILY_NEUROMORPHS_REQUIRED]
	if cured:
		return "HOME"
	if kills < total:
		return "%02d/%02d MANAGERS • %s" % [kills, total, chips]
	if family_neuromorphs < FAMILY_NEUROMORPHS_REQUIRED:
		return chips
	if not arena_started:
		return "GO HOME  →"
	return "PRESS E / Y: GIVE NEUROMORPH %d/%d" % [family_neuromorphs_given, FAMILY_NEUROMORPHS_REQUIRED]

func _physics_process(delta: float) -> void:
	if ended:
		return
	if kills == total and family_neuromorphs == FAMILY_NEUROMORPHS_REQUIRED and door_open_amount < 1.0:
		door_open_amount = move_toward(door_open_amount, 1.0, delta * .8)
		door_collider.set_deferred("disabled", door_open_amount >= .99)
		queue_redraw()
	if not arena_started and exit_is_open() and player.position.x > HOUSE_START + 60:
		start_arena()
	if arena_started and family_neuromorphs > 0 and not rescue_in_progress and not rescue_finished and Input.is_action_just_pressed("rescue"):
		for member in family:
			if member.state == FamilyMember.State.HUNTING and absf(member.position.x - player.position.x) < CURE_RANGE:
				start_cure(member)
				break

func start_arena() -> void:
	arena_started = true
	for member in family:
		member.start_hunting()
	update_hud(player.health)
	speak([["FRANCIS", "Oh God… no. Not you. Not both of you."],
		["FRANCIS", "They scrambled your minds. I can bring you back — one Neuromorph each. Just hold on."]])

## One line per entry, [speaker, text], shown in turn on the HUD layer.
func speak(entries: Array, seconds: float = 3.6) -> void:
	if not is_instance_valid(speech_panel):
		speech_panel = PanelContainer.new()
		speech_panel.position = Vector2(176, 118)
		speech_panel.size = Vector2(800, 0)
		speech_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(.05, .03, .08, .92)
		style.set_content_margin_all(12)
		speech_panel.add_theme_stylebox_override("panel", style)
		speech_label = Label.new()
		speech_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		speech_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		speech_label.add_theme_font_size_override("font_size", 18)
		speech_panel.add_child(speech_label)
		hud.get_parent().add_child(speech_panel)
	if francis_panel:
		francis_panel.hide()
	speech_id += 1
	var mine := speech_id
	speech_panel.show()
	speech_panel.modulate.a = 1.0
	for entry in entries:
		speech_label.text = "%s:  “%s”" % entry
		await get_tree().create_timer(seconds, false).timeout
		if not is_inside_tree() or speech_id != mine:
			return
	speech_panel.hide()

## Francis gives a Neuromorph to each of them. It repairs their scrambled pattern one person at a time.
func start_cure(member: Node) -> void:
	cure_started = true
	rescue_in_progress = true
	family_neuromorphs -= 1
	family_neuromorphs_given += 1
	member.state = FamilyMember.State.CURING
	var target: Vector2 = member.position + Vector2(0, -60)
	# Stop all damage before the short handoff sequence; he may have been mid-knockback.
	player.active = false
	# Land first, then stand still and offer the chip.
	for i in range(90):
		if player.is_on_floor():
			break
		await get_tree().physics_frame
	player.velocity = Vector2.ZERO
	player.facing = 1.0 if target.x >= player.position.x else -1.0
	player.queue_redraw()
	var chip := ThrownNeuromorph.new()
	chip.position = player.position + Vector2(0, -40)
	add_child(chip)
	var flight := create_tween()
	flight.tween_method(chip.place.bind(chip.position, target), 0.0, 1.0, .55)
	await flight.finished
	chip.queue_free()
	var splash := Splash.new()
	splash.position = target
	add_child(splash)
	member.cure(1.8)
	await get_tree().create_timer(2.1, false).timeout
	rescue_in_progress = false
	update_hud(player.health)
	if family_neuromorphs_given < FAMILY_NEUROMORPHS_REQUIRED:
		player.active = true
		show_rescue_banner("ONE OF THEM IS BACK. FIND THE OTHER AND GIVE THEM THE LAST NEUROMORPH.")
		return
	rescue_finished = true
	cured = true
	await speak([["HIS WIFE", "Francis…? You came back for us."],
		["HIS SON", "Dad! Everything went green, and then… I don't remember."],
		["FRANCIS", "You don't have to. You're both home. Let's go — the managers can keep the world."]], 3.8)
	for relative in family:
		relative.leave(BACK_DOOR_X + (0.0 if relative.role == "son" else 30.0))
	for relative in family:
		if relative.state != FamilyMember.State.GONE:
			await relative.reached_exit
	for relative in family:
		var fade := create_tween()
		fade.tween_property(relative, "modulate:a", 0.0, .8)
	await get_tree().create_timer(1.0, false).timeout
	finish(true)

func finish(won: bool) -> void:
	if ended:
		return
	if is_instance_valid(speech_panel):
		speech_panel.hide()
	super.finish(won)
	if won:
		overlay.position.y = maxf(350, message.position.y + message.size.y + 16)

func victory_message() -> String:
	return "HOME\nThe managers kept the world. Francis kept his family.\nTHE END"

func city_palette():
	var colors: Dictionary = super.city_palette()
	colors.building_a = Color("3b3a4a")
	colors.building_b = Color("2b2b39")
	colors.moon = Color("e8c98f")
	colors.gap = Color("f0a07a")
	return colors

func level_moon_position():
	return Vector2(1500, 140)

func poster_points():
	return [Vector2(200, 310), Vector2(1150, 310), Vector2(1900, 310), Vector2(3550, 310), Vector2(4150, 310)]

func draw_level_features() -> void:
	for x in [520.0, 1480.0, 2420.0, 3700.0, 4300.0]:
		draw_street_lamp(x)
	for span in [Vector2(40, 880), Vector2(1060, 2030), Vector2(3450, 4380)]:
		draw_picket_fence(span.x, span.y)
	draw_pharmacy()
	draw_house()

func draw_level_surfaces() -> void:
	# The street keeps the overgrown ground; the house has a wooden floor.
	var street: Array = level_surfaces().filter(func(r: Rect2): return r.position.x < HOUSE_START)
	TerrainArt.draw_surfaces(self, street, level_id())
	RadioactivePits.draw_pits(self, level_gaps(), level_id())
	var floor := Rect2(HOUSE_START, 550, level_width() - HOUSE_START, 160)
	draw_rect(floor, Color("4a3426"))
	draw_rect(Rect2(floor.position, Vector2(floor.size.x, 8)), Color("7a5a40"))
	for y in range(564, 700, 22):
		draw_line(Vector2(floor.position.x, y), Vector2(floor.end.x, y), Color("3a281d"), 2)
		var shift := 60 if (y / 22) % 2 == 0 else 0
		for x in range(int(floor.position.x) + shift, int(floor.end.x), 120):
			draw_line(Vector2(x, y), Vector2(x, y + 22), Color("3a281d"), 2)

func draw_street_lamp(x: float) -> void:
	draw_line(Vector2(x, 550), Vector2(x, 360), Color("2c3138"), 6)
	draw_line(Vector2(x, 362), Vector2(x + 30, 362), Color("2c3138"), 5)
	draw_circle(Vector2(x + 30, 370), 16, Color(1.0, .82, .5, .12))
	draw_rect(Rect2(x + 22, 364, 16, 8), Color("f2d38e"))

func draw_picket_fence(start: float, end: float) -> void:
	for x in range(int(start), int(end), 22):
		var broken := (x / 22) % 7 == 3
		var top := 505.0 if not broken else 528.0
		draw_rect(Rect2(x, top, 12, 550 - top), Color("b8b1a0") if not broken else Color("7c776b"))
		draw_colored_polygon(PackedVector2Array([Vector2(x, top), Vector2(x + 6, top - 7), Vector2(x + 12, top)]), Color("b8b1a0") if not broken else Color("7c776b"))
	draw_rect(Rect2(start, 518, end - start, 5), Color("958e7f"))

func draw_pharmacy() -> void:
	# The scientists' cache: two Neuromorphs are waiting on the reachable roof ledges.
	draw_rect(Rect2(2620, 255, 520, 295), Color("2c3540"))
	draw_rect(Rect2(2600, 245, 560, 14), Color("4b5866"))
	draw_rect(Rect2(2700, 470, 120, 80), Color("1a2229"))
	draw_rect(Rect2(2860, 380, 230, 60), Color("172129"))
	draw_rect(Rect2(2860, 380, 230, 60), Color("8fd4b0"), false, 2)
	draw_string(ThemeDB.fallback_font, Vector2(2878, 408), "PHARMACY", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("a7f0c9"))
	draw_string(ThemeDB.fallback_font, Vector2(2878, 428), "+  open 24h (it says)", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("8fb7a3"))
	draw_rect(Rect2(2630, 300, 22, 22), Color("3b8f6a"))
	draw_rect(Rect2(2637, 293, 8, 36), Color("3b8f6a"))
	if family_neuromorphs < FAMILY_NEUROMORPHS_REQUIRED:
		draw_string(ThemeDB.fallback_font, Vector2(2884, 186), "↓ FAMILY NEUROMORPH", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("e6b8ff"))

func draw_house() -> void:
	# Facade on the street side.
	draw_rect(Rect2(4380, 300, 260, 250), Color("4d4250"))
	draw_colored_polygon(PackedVector2Array([Vector2(4360, 300), Vector2(4510, 205), Vector2(4660, 300)]), Color("3a2f3c"))
	draw_rect(Rect2(4410, 350, 80, 60), Color("efc97b") if not cured else Color("ffe4a8"))
	draw_line(Vector2(4450, 350), Vector2(4450, 410), Color("4d4250"), 4)
	draw_line(Vector2(4410, 380), Vector2(4490, 380), Color("4d4250"), 4)
	draw_rect(Rect2(4400, 488, 18, 38), Color("5f6b77"))
	draw_rect(Rect2(4394, 478, 30, 14), Color("8b9aa8"))
	draw_string(ThemeDB.fallback_font, Vector2(4386, 470), "FRANCIS", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("d8d0c0"))
	# Interior: wall, window, the family photograph, a couch, and the back door into daylight.
	draw_rect(Rect2(HOUSE_START, 0, level_width() - HOUSE_START, 170), Color("231d29"))       # ceiling
	for x in range(int(HOUSE_START) + 60, int(level_width()), 240):
		draw_rect(Rect2(x, 0, 26, 170), Color("2c2433"))                                       # beams
	draw_rect(Rect2(HOUSE_START, 170, level_width() - HOUSE_START, 380), Color("3e3540"))
	for x in range(int(HOUSE_START), int(level_width()), 36):
		draw_line(Vector2(x, 170), Vector2(x, 550), Color("463c49"), 2)
	draw_rect(Rect2(HOUSE_START, 162, level_width() - HOUSE_START, 12), Color("2a2230"))
	draw_rect(Rect2(HOUSE_START, 520, level_width() - HOUSE_START, 30), Color("2d2531"))
	draw_rect(Rect2(4900, 260, 150, 110), Color("1e2c3a"))
	draw_circle(Vector2(4990, 300), 18, Color("e8c98f"))
	draw_rect(Rect2(4900, 260, 150, 110), Color("6a5b62"), false, 6)
	draw_photo(Vector2(5330, 290))
	draw_rect(Rect2(5470, 470, 230, 50), Color("5c3b3f"))
	draw_rect(Rect2(5460, 440, 30, 80), Color("4f3236"))
	draw_rect(Rect2(5680, 440, 30, 80), Color("4f3236"))
	draw_rect(Rect2(5490, 448, 190, 30), Color("6d4549"))
	var light := 0.55 if not cured else 0.9
	draw_rect(Rect2(BACK_DOOR_X - 20, 330, 90, 220), Color(1.0, .93, .72, light))
	draw_colored_polygon(PackedVector2Array([Vector2(BACK_DOOR_X - 20, 550), Vector2(BACK_DOOR_X - 220, 550), Vector2(BACK_DOOR_X - 20, 330)]), Color(1.0, .9, .65, .12 if not cured else .22))
	draw_rect(Rect2(BACK_DOOR_X - 28, 322, 106, 228), Color("2a2230"), false, 8)

## The photograph from the start of the story, framed on the wall.
func draw_photo(at: Vector2) -> void:
	draw_rect(Rect2(at - Vector2(46, 38), Vector2(92, 76)), Color("6a5b62"))
	draw_rect(Rect2(at - Vector2(38, 30), Vector2(76, 60)), Color("c8a77a"))
	for figure in [[Vector2(-18, 4), 10.0], [Vector2(2, -2), 12.0], [Vector2(20, 8), 8.0]]:
		var p: Vector2 = at + figure[0]
		draw_circle(p, figure[1] * .55, Color("7a5032"))
		draw_rect(Rect2(p + Vector2(-figure[1] * .5, figure[1] * .5), Vector2(figure[1], figure[1] * 1.2)), Color("8a5a3a"))

func draw_exit_gate() -> void:
	# The front door of the house: shut until the two Neuromorphs are found and the street is clear.
	var x := DOOR_X
	var light := Color("ffd98a") if exit_is_open() else (Color("e6b8ff") if family_neuromorphs < FAMILY_NEUROMORPHS_REQUIRED else Color("e69b64"))
	draw_rect(Rect2(x, 360, 80, 190), Color("201a24"))
	var leaf := 80.0 * (1.0 - door_open_amount)
	if leaf > .5:
		draw_rect(Rect2(x, 360, leaf, 190), Color("6b4a3a"))
		draw_rect(Rect2(x + 6, 372, maxf(0, leaf - 12), 70), Color("5a3e31"))
		draw_rect(Rect2(x + 6, 452, maxf(0, leaf - 12), 86), Color("5a3e31"))
		if leaf > 20:
			draw_circle(Vector2(x + leaf - 12, 460), 4, Color("d7b46a"))
	draw_rect(Rect2(x - 6, 352, 92, 10), light)
	var status := "FIND %d NEUROMORPHS" % FAMILY_NEUROMORPHS_REQUIRED if family_neuromorphs < FAMILY_NEUROMORPHS_REQUIRED else ("%d MANAGERS LEFT" % (total - kills) if kills < total else ("HOME →" if exit_is_open() else "UNLOCKING…"))
	draw_string(ThemeDB.fallback_font, Vector2(x - 30, 340), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, light)


class ThrownNeuromorph extends Node2D:
	func place(t: float, from: Vector2, to: Vector2) -> void:
		position = from.lerp(to, t) + Vector2(0, -sin(t * PI) * 120)
		rotation = t * TAU * 1.5
		queue_redraw()
	func _draw() -> void:
		var glow := Color("dba6ff", .32)
		draw_circle(Vector2.ZERO, 23, glow)
		draw_rect(Rect2(-11, -11, 22, 22), Color("173f49"))
		draw_rect(Rect2(-11, -11, 22, 22), Color("dba6ff"), false, 2)
		for pin in [-6, 0, 6]:
			for side in [-1, 1]:
				draw_line(Vector2(side * 11, pin), Vector2(side * 16, pin), Color("dba6ff"), 2)
				draw_line(Vector2(pin, side * 11), Vector2(pin, side * 16), Color("dba6ff"), 2)
		draw_polyline(PackedVector2Array([Vector2(-6, 2), Vector2(-2, 2), Vector2(0, -5), Vector2(3, 5), Vector2(6, -1)]), Color("f2dcff"), 2, true)


class Splash extends Node2D:
	var radius := 0.0
	func _ready() -> void:
		z_index = 4
		var tween := create_tween()
		tween.tween_property(self, "radius", 1.0, 1.1)
		tween.tween_callback(queue_free)
	func _process(_delta: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var a := 1.0 - radius
		draw_circle(Vector2.ZERO, 30 + radius * 140, Color(.8, .55, 1.0, .25 * a))
		draw_arc(Vector2.ZERO, 20 + radius * 160, 0, TAU, 48, Color(.95, .85, 1.0, .9 * a), 4)
		for i in range(14):
			var angle := i * TAU / 14
			draw_circle(Vector2(cos(angle), sin(angle)) * (24 + radius * 120), 4 * a + 1, Color("f2dcff", a))
