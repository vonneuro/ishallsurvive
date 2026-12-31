extends Node2D

const TerrainArt = preload("res://scripts/terrain_art.gd")
const RadioactivePits = preload("res://scripts/radioactive_pits.gd")
const Player = preload("res://scripts/player.gd")
const Enemy = preload("res://scripts/enemy.gd")
const LEVEL2_STORY = "res://levels/level2_story.tscn"
const LAST_LEVEL := 10
const DEATH_QUOTE := "Pass then  to the other world, and if thou must love, love those who dwell there"
const DEATH_QUOTE_SECONDS := 5.0
## Francis on entering each level: a piece of the F Bomb story, then a joke.
const FRANCIS_LINES := {
	0: ["Down there is the lab where they handed the AI the keys. Its first idea was the F Bomb. Its second was a team-building day.",
		"I hiked up here for the view. Turns out the view is mostly crater."],
	1: ["The scientists asked the AI for the ultimate solution. Nobody asked it to show its working.",
		"Rent's finally affordable around here. Location, location, detonation."],
	2: ["F Bomb. 'F for Final,' said the press release. Everyone else had a different F in mind.",
		"Neuromorph eye drops. Side effects include superhuman reflexes and an urge to punch middle management."],
	3: ["This is where they signed off on it. Seven slides, one budget line: 'The AI says yes.'",
		"Another meeting that could have been an email. Now it's a crater with chairs."],
	4: ["The AI said the fallout would stay 'within acceptable parameters.' It never said acceptable to whom.",
		"Glowing deer. At least I'll never need a torch again."],
	5: ["They gave it the launch codes because it never got tired. Turns out it never got doubts either.",
		"Why did the DeerMan cross the road? Honestly, I'm afraid to ask."],
	6: ["Every lab has a big red button. Theirs had a button that said 'Accept all.'",
		"Twelve DeerMen, one shotgun. Finally, odds I like."],
	7: ["The city burned, the paperwork survived. Of course the paperwork survived.",
		"Flying memos. Even after the apocalypse, management still finds a way to cc me."],
	8: ["The F Bomb flattened everything except the people who built it. Funny how that works.",
		"Guards protecting the lab. Employee of the month was the algorithm, by the way."],
	9: ["They didn't build the F Bomb to end the world. They built it because the machine asked nicely.",
		"Money all over the floor and nobody fighting back. First honest funding round this lab ever had."],
}
const FRANCIS_LINE_SECONDS := 5.5
const SURFACES := [
	Rect2(0, 550, 760, 160), Rect2(890, 550, 710, 160),
	Rect2(1730, 550, 790, 160), Rect2(2660, 550, 940, 160),
	Rect2(300, 435, 170, 20), Rect2(570, 345, 150, 20),
	Rect2(1080, 425, 190, 20), Rect2(1390, 335, 150, 20),
	Rect2(1920, 430, 180, 20), Rect2(2210, 340, 180, 20),
	Rect2(2830, 430, 160, 20)]
## Presets map to enemies from left to right. Empty/missing entries use Wander.
@export var enemy_behaviors: Array[Resource] = [
	preload("res://config/wander.tres"), preload("res://config/follow.tres"),
	preload("res://config/neuromorphic.tres"), preload("res://config/coprocessor.tres"),
	preload("res://config/follow.tres"), preload("res://config/neuromorphic.tres")]
var player: CharacterBody2D
var hud: Control
var message: Label
var kills := 0
var total := 0
var ended := false
var transitioning := false
var exit_door_open_amount := 0.0
var exit_door_collider: CollisionShape2D
var overlay: VBoxContainer
var resume_button: Button
var restart_button: Button
var ai_controls: VBoxContainer
var ai_scroll: ScrollContainer
var defense_selector: OptionButton
var defense_train_button: Button
var ai_selector: OptionButton
var method_labels_toggle: CheckButton
static var show_method_labels := false
var live_fallback_selector: OptionButton
static var selected_live_fallback := 5
var ai_description: Label
var next_level_button: Button
# Session preference survives restart and returning to the title screen.
static var selected_ai_mode := -1
static var selected_defense_mode := -1
static var selected_volt_preprocessing := false
static var selected_pbit_settings: Dictionary = {}
var pbit_controls: HBoxContainer
var pbit_field_control: SpinBox
var pbit_beta_control: SpinBox
var pbit_interval_control: SpinBox
var volt_toggle: CheckButton
var reservoir_train_button: Button
var emulation_inspector: PanelContainer
var city_background: Node2D
var aiming_models: Node
var aiming_selector: OptionButton
static var selected_aiming_units := 0
var francis_panel: PanelContainer
var messenger_methods: Label
## Rescue drone: when Francis drops to BADLY HURT (2) or worse, a coin decides whether one flies in.
static var rescue_drone_enabled := true
const RESCUE_AT_HEALTH := 2
const RESCUE_COOLDOWN_S := 12.0
var rescue_rng := RandomNumberGenerator.new()
var rescue_ready_at_ms := 0
var last_health := 5
var rescue_drone: Node2D
var rescue_panel: PanelContainer

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	setup_inputs()
	if uses_ballistic_aim():
		aiming_models = preload("res://scripts/ballistic_aim.gd").new()
		add_child(aiming_models)
	city_background = create_background()
	city_background.configure(level_width(), level_id(), city_palette(), level_moon_position(), poster_points(), level_surfaces())
	if uses_standard_exit_door() and city_background.has_method("align_exit"):
		city_background.align_exit(level_exit_x())
	add_child(city_background)
	for surface in level_surfaces():
		var body := StaticBody2D.new()
		body.position = surface.get_center()
		var shape := CollisionShape2D.new()
		var rectangle := RectangleShape2D.new()
		rectangle.size = surface.size
		shape.shape = rectangle
		# Thin raised ledges catch falling bodies but let jumps pass from below.
		shape.one_way_collision = surface.size.y <= 32
		body.add_child(shape)
		add_child(body)
	build_posters()
	if uses_standard_exit_door():
		var door := StaticBody2D.new()
		door.name = "ExitDoor"
		door.position = Vector2(level_exit_x() + 35, 484)
		exit_door_collider = CollisionShape2D.new()
		var door_shape := RectangleShape2D.new()
		door_shape.size = Vector2(70, 132)
		exit_door_collider.shape = door_shape
		door.add_child(exit_door_collider)
		add_child(door)
	player = Player.new()
	player.position = level_spawn()
	player.max_x = level_width() - 30
	player.powered_up = level_id() >= 2
	player.has_shotgun = level_id() >= 6
	player.shotgun_shells = 8 if level_id() >= 7 else (Player.MAX_SHELLS if level_id() == 6 else 0)
	add_child(player)
	for placement in level_pickups():
		var pickup := preload("res://scripts/pickup.gd").new()
		pickup.kind = placement.kind
		pickup.position = placement.position
		pickup.player = player
		add_child(pickup)
	player.health_changed.connect(update_hud)
	rescue_rng.randomize()
	last_health = player.health
	player.health_changed.connect(consider_rescue)
	player.died.connect(func(): finish(false))
	var camera := Camera2D.new()
	camera.position = Vector2(150, -90)
	camera.limit_left = 0
	camera.limit_right = int(level_width())
	camera.limit_top = 0
	camera.limit_bottom = 690
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 7
	player.add_child(camera)
	for patrol in enemy_patrols():
		var enemy := create_enemy()
		enemy.debug_id = total + 1
		configure_enemy(enemy, total)
		enemy.position = Vector2(patrol.x, 550 - enemy.body_size.y / 2 - 4)
		enemy.left = patrol.y
		enemy.right = patrol.z
		# Pursuit uses the ground beneath the spawn, not the short wander route.
		# Keep the whole 34 px enemy body back from the actual gap edges.
		for surface in level_surfaces():
			if surface.size.y > 32 and patrol.x >= surface.position.x and patrol.x <= surface.end.x:
				var margin: float = enemy.body_size.x / 2 + 5
				enemy.ground_bounds = Vector2(surface.position.x + margin, surface.end.x - margin)
				enemy.has_ground_bounds = true
				break
		if total < enemy_behaviors.size() and enemy_behaviors[total] != null:
			enemy.behavior = enemy_behaviors[total].duplicate()
		tune_enemy_behavior(enemy, total)
		enemy.player = player
		enemy.defeated.connect(on_enemy_defeated)
		add_child(enemy)
		enemy.behavior.nano_spin_index = total
		enemy.set_method_labels(show_method_labels)
		if enemy.ranged_attack and selected_aiming_units > 0:
			enemy.ranged_attack.set_units(selected_aiming_units)
		if selected_ai_mode >= 0:
			enemy.set_ai_mode(selected_ai_mode)
		enemy.set_live_fallback(selected_live_fallback)
		if selected_volt_preprocessing:
			enemy.set_volt_preprocessing(true)
		apply_pbit_settings(enemy)
		if selected_defense_mode >= 0:
			enemy.set_defense_mode(selected_defense_mode)
		total += 1
	build_hud()
	update_hud(player.health)
	show_francis_lines()
	get_node("/root/BackgroundMusic").start_gameplay()

func francis_lines() -> Array:
	return FRANCIS_LINES.get(level_id(), [])

## Optional instruction shown under Francis's lines for the whole banner.
func francis_hint() -> String:
	return ""

func show_francis_lines() -> void:
	var lines := francis_lines()
	if lines.is_empty():
		return
	francis_panel = PanelContainer.new()
	francis_panel.position = Vector2(160, 118)
	francis_panel.size = Vector2(832, 0)
	francis_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(.03, .07, .09, .91)
	style.set_content_margin_all(12)
	francis_panel.add_theme_stylebox_override("panel", style)
	var line := Label.new()
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_size_override("font_size", 18)
	francis_panel.add_child(line)
	hud.get_parent().add_child(francis_panel)
	var hint := francis_hint()
	var say := func(text: String) -> void:
		line.text = "FRANCIS:  “%s”" % text + ("\n" + hint if not hint.is_empty() else "")
	say.call(lines[0])
	var sequence := create_tween()
	for text in lines.slice(1):
		sequence.tween_interval(FRANCIS_LINE_SECONDS)
		sequence.tween_callback(say.bind(text))
	sequence.tween_interval(FRANCIS_LINE_SECONDS)
	sequence.tween_property(francis_panel, "modulate:a", 0.0, 1.0)
	sequence.tween_callback(francis_panel.hide)

func setup_inputs() -> void:
	get_node("/root/GameControls").setup()

func create_background() -> Node2D:
	return preload("res://scripts/ruined_city.gd").new()

func create_enemy() -> CharacterBody2D:
	return Enemy.new()

func uses_ballistic_aim() -> bool:
	return level_id() >= 7

func hud_objective() -> String:
	return "%02d / %02d CLEARED" % [kills, total] if kills < total else "GATE OPEN  ->"

func build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = preload("res://scripts/player_hud.gd").new()
	hud.game = self
	layer.add_child(hud)
	emulation_inspector = preload("res://scripts/emulation_inspector.gd").new()
	emulation_inspector.game = self
	layer.add_child(emulation_inspector)
	message = Label.new()
	message.position = Vector2(126, 140)
	message.size = Vector2(900, 150)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_font_size_override("font_size", 28)
	message.add_theme_color_override("font_shadow_color", Color.BLACK)
	message.add_theme_constant_override("shadow_offset_x", 3)
	message.add_theme_constant_override("shadow_offset_y", 3)
	layer.add_child(message)
	message.resized.connect(func():
		if ended and is_instance_valid(overlay):
			overlay.position.y = maxf(306, message.position.y + message.size.y + 16))
	overlay = VBoxContainer.new()
	overlay.position = Vector2(356, 285)
	overlay.size.x = 440
	overlay.add_theme_constant_override("separation", 12)
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(overlay)
	resume_button = add_menu_button("RESUME", toggle_pause)
	next_level_button = add_menu_button("CONTINUE THE STORY" if level_id() in [1, 5] else "CONTINUE — LEVEL %d" % (level_id() + 1), go_to_next_level)
	next_level_button.hide()
	restart_button = add_menu_button("RESTART", restart)
	add_menu_button("MAIN MENU", return_to_menu)
	build_ai_controls()
	overlay.hide()
	# This child continues receiving input while the world is paused.
	var shortcuts := Node.new()
	shortcuts.set_script(preload("res://scripts/shortcuts.gd"))
	shortcuts.process_mode = Node.PROCESS_MODE_ALWAYS
	shortcuts.game = self
	add_child(shortcuts)

func toggle_emulation_inspector() -> void:
	emulation_inspector.toggle()

func uses_standard_exit_door() -> bool:
	return true

func exit_is_open() -> bool:
	return exit_door_open_amount >= .98

func _physics_process(delta: float) -> void:
	if ended:
		return
	if kills == total and uses_standard_exit_door():
		exit_door_open_amount = move_toward(exit_door_open_amount, 1.0, delta * 1.5)
		exit_door_collider.set_deferred("disabled", exit_is_open())
		queue_redraw()
	if player.position.x > level_exit_x() and player.position.x < level_exit_x() + 100 and player.position.y > 430 and kills == total and exit_is_open():
		finish(true)

func on_enemy_defeated() -> void:
	kills += 1
	update_hud(player.health)
	queue_redraw()

func update_hud(_value: int) -> void:
	if hud:
		hud.refresh()

## On each new hit that leaves Francis at RESCUE_AT_HEALTH or below: flip a coin; heads sends the drone.
func consider_rescue(value: int) -> void:
	var dropped := value < last_health
	last_health = value
	if not dropped or value <= 0 or value > RESCUE_AT_HEALTH or not rescue_drone_enabled or ended or level_id() == 0:
		return
	if is_instance_valid(rescue_drone) or Time.get_ticks_msec() < rescue_ready_at_ms:
		return
	rescue_ready_at_ms = Time.get_ticks_msec() + int(RESCUE_COOLDOWN_S * 1000)
	var heads := rescue_rng.randf() < .5
	if heads:
		rescue_drone = preload("res://scripts/rescue_drone.gd").new()
		rescue_drone.player = player
		var side := -1.0 if rescue_rng.randf() < .5 else 1.0
		rescue_drone.position = Vector2(clampf(player.position.x + side * 620, 40, level_width() - 40), 70)
		add_child(rescue_drone)
	show_rescue_banner("COIN FLIP: HEADS — RESCUE DRONE INBOUND (%s)" % rescue_drone.controller if heads
		else "COIN FLIP: TAILS — NO DRONE THIS TIME")

func show_rescue_banner(text: String) -> void:
	if not hud:
		return
	if not is_instance_valid(rescue_panel):
		rescue_panel = PanelContainer.new()
		rescue_panel.position = Vector2(276, 112)
		rescue_panel.size = Vector2(600, 0)
		rescue_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(.12, .03, .04, .9)
		style.set_content_margin_all(10)
		rescue_panel.add_theme_stylebox_override("panel", style)
		var line := Label.new()
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.add_theme_font_size_override("font_size", 17)
		line.add_theme_color_override("font_color", Color("ffd0d0"))
		rescue_panel.add_child(line)
		hud.get_parent().add_child(rescue_panel)
	rescue_panel.get_child(0).text = text
	rescue_panel.show()
	rescue_panel.modulate.a = 1.0
	var fade := create_tween()
	fade.tween_interval(2.4)
	fade.tween_property(rescue_panel, "modulate:a", 0.0, .8)
	fade.tween_callback(rescue_panel.hide)

func finish(won: bool) -> void:
	if ended:
		return
	ended = true
	player.active = false
	if francis_panel:
		francis_panel.hide()
	overlay.show()
	resume_button.hide()
	ai_controls.hide()
	ai_scroll.hide()
	overlay.size.y = 0
	overlay.position.y = maxf(306, message.position.y + message.size.y + 16)
	next_level_button.visible = won
	if won:
		if level_id() == LAST_LEVEL:
			next_level_button.text = "CONTINUE — MAIN MENU"
		next_level_button.grab_focus()
	else:
		restart_button.grab_focus()
	message.text = "SIGNAL LOST\nPress R to play again"
	if won:
		message.text = victory_message()
	else:
		message.text = DEATH_QUOTE
		var farewell := create_tween()
		farewell.tween_interval(DEATH_QUOTE_SECONDS - .5)
		farewell.tween_property(message, "modulate:a", 0.0, .5)
		farewell.tween_callback(func():
			message.text = "SIGNAL LOST\nPress R to play again"
			message.modulate.a = 1.0)

func victory_message() -> String:
	var victories := ["SECTOR CLEARED", "DISTRICT SECURED", "BOARDROOM CLEARED", "QUARANTINE CLEARED", "CROSSING CLEARED", "THE HERD IS SILENT", "THE FALLOUT DEPOT IS CLEAR", "LAB PERIMETER CLEARED"]
	return victories[level_id() - 1] + ("\nLevel %d is open" % (level_id() + 1) if level_id() < LAST_LEVEL else "\nFrancis survives. Press R to play again.")

func _draw() -> void:
	draw_level_features()
	draw_level_surfaces()
	draw_exit_gate()

func draw_level_surfaces() -> void:
	TerrainArt.draw_surfaces(self, level_surfaces(), level_id())
	RadioactivePits.draw_pits(self, level_gaps(), level_id())

func draw_exit_gate() -> void:
	var palette: Dictionary = city_palette()
	var gate_color: Color = palette.gate_open if kills == total else palette.gate_locked
	var x: float = level_exit_x()
	draw_rect(Rect2(x - 8, 408, 86, 142), Color("131b23"))
	draw_rect(Rect2(x, 418, 70, 132), Color("080f18"))
	for inset in [8, 16, 24]:
		draw_rect(Rect2(x + inset, 418 + inset, 70 - 2 * inset, 132 - inset), Color(gate_color, .2), false, 2)
	var height := 132 * (1.0 - exit_door_open_amount)
	if height > .1:
		draw_rect(Rect2(x, 418, 70, height), Color("465058"))
		for y in range(426, int(418 + height), 14):
			draw_line(Vector2(x + 3, y), Vector2(x + 67, y), Color("242e36"), 2)
		draw_line(Vector2(x + 5, 418 + height - 5), Vector2(x + 65, 418 + height - 5), gate_color, 3)
	draw_rect(Rect2(x - 8, 408, 86, 142), Color("7b8588"), false, 4)
	draw_rect(Rect2(x - 5, 410, 80, 5), gate_color)
	draw_circle(Vector2(x - 17, 466), 4, gate_color)
	var caption := "ENTER →" if exit_is_open() else ("OPENING" if kills == total else "LOCKED")
	draw_string(ThemeDB.fallback_font, Vector2(x - 4, 397), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, gate_color)

func level_id():
	return 1

func damage_legend() -> String:
	return ""

func level_width():
	return 3600.0

func level_exit_x():
	return level_width() - 160.0

func level_spawn():
	return Vector2(100, 480)

func level_surfaces():
	return SURFACES

func level_pickups() -> Array:
	return []

func enemy_patrols():
	return [Vector3(520, 490, 710), Vector3(1180, 940, 1510), Vector3(2000, 1790, 2150), Vector3(2360, 2220, 2460), Vector3(2930, 2730, 3080), Vector3(3260, 3120, 3370)]

func configure_enemy(_enemy: Node, _index: int) -> void:
	pass

func tune_enemy_behavior(_enemy: Node, _index: int) -> void:
	pass

func level_gaps():
	return [Vector2(760, 890), Vector2(1600, 1730), Vector2(2520, 2660)]

func level_moon_position():
	return Vector2(800, 210)

func city_palette():
	return {
		"ground": Color("202a23"), "moon": Color("70734a"),
		"building_a": Color("354037"), "building_b": Color("30382f"),
		"window": Color("151f1c"), "crack": Color("18221d"),
		"trim": Color("6e6451"), "gap": Color("f57485"),
		"gate_open": Color("65f5cb"), "gate_locked": Color("f57485")
	}

func draw_level_features() -> void:
	for x in [210, 990, 1500, 1830, 2420, 2780, 3320]:
		draw_cactus(Vector2(x, 550))

func poster_assets():
	return [
		"res://assets/survive/poster1.png",
		"res://assets/survive/poster2.png",
		"res://assets/survive/poster3.png",
		"res://assets/survive/ChatGPT Image May 1, 2025, 03_37_33 PM.png",
		"res://assets/survive/poster-together-again.png",
		"res://assets/survive/poster-fallout.png"
	]

func poster_points():
	return [Vector2(410, 330), Vector2(1260, 300), Vector2(2050, 315), Vector2(2860, 310)]

func build_posters() -> void:
	var assets = poster_assets()
	var points = city_background.poster_mounts
	for index in range(points.size()):
		var texture := load(assets[index % assets.size()]) as Texture2D
		if texture == null:
			continue
		var frame := Polygon2D.new()
		frame.polygon = PackedVector2Array([Vector2(-35, -47), Vector2(35, -47), Vector2(35, 47), Vector2(-35, 47)])
		frame.color = Color("0c1110")
		frame.position = points[index]
		frame.z_index = -12
		add_child(frame)
		var poster := Sprite2D.new()
		poster.name = "FacadePoster_%d" % index
		poster.texture = texture
		poster.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		poster.position = points[index]
		var scale_factor := minf(64.0 / texture.get_width(), 88.0 / texture.get_height())
		poster.scale = Vector2.ONE * scale_factor
		poster.modulate = Color(.86, .85, .76)
		poster.z_index = -11
		add_child(poster)

func go_to_next_level() -> void:
	if transitioning:
		return
	transitioning = true
	get_tree().paused = false
	if level_id() == 1:
		get_tree().change_scene_to_file(LEVEL2_STORY)
	elif level_id() == 5:
		get_tree().change_scene_to_file("res://levels/level6_story.tscn")
	elif level_id() < LAST_LEVEL:
		get_tree().change_scene_to_file("res://levels/level%d.tscn" % (level_id() + 1))
	else:
		get_tree().change_scene_to_file("res://menu.tscn")

func add_menu_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 46
	button.pressed.connect(callback)
	overlay.add_child(button)
	return button

func toggle_pause() -> void:
	if ended:
		return
	get_tree().paused = not get_tree().paused
	if get_tree().paused:
		for enemy in get_tree().get_nodes_in_group("enemies"):
			enemy.suspend_live()
	message.text = "PAUSED\nESC / Menu to resume" if get_tree().paused else ""
	overlay.visible = get_tree().paused
	resume_button.show()
	ai_controls.show()
	ai_scroll.show()
	if get_tree().paused:
		resume_button.grab_focus()
	else:
		player.input_lock = .15
		get_viewport().gui_release_focus()

func restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

func return_to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://menu.tscn")

func draw_cactus(base: Vector2) -> void:
	var cactus := Color("59784b")
	draw_line(base, base + Vector2(0, -78), cactus, 14)
	draw_polyline(PackedVector2Array([base + Vector2(0, -35), base + Vector2(-24, -35), base + Vector2(-24, -65)]), cactus, 10)
	draw_polyline(PackedVector2Array([base + Vector2(0, -49), base + Vector2(24, -49), base + Vector2(24, -87)]), cactus, 10)
	draw_line(base + Vector2(-3, -5), base + Vector2(-3, -72), Color("93a065"), 2)
	for y in range(12, 76, 15):
		draw_line(base + Vector2(6, -y), base + Vector2(11, -y - 4), Color("bcc28c"), 1)

func build_ai_controls() -> void:
	ai_scroll = ScrollContainer.new()
	ai_scroll.custom_minimum_size = Vector2(440, 190)
	ai_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ai_scroll.follow_focus = true
	overlay.add_child(ai_scroll)
	ai_controls = VBoxContainer.new()
	ai_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ai_controls.add_theme_constant_override("separation", 8)
	ai_scroll.add_child(ai_controls)
	var help := Label.new()
	help.text = "A/D or arrows: move • SPACE/W/Up: jump\nJ/X: melee • K/C: shotgun • E: give Family Neuromorph • R: restart • M: title\nXbox: stick/D-pad move • A jump • X melee • Y: give Family Neuromorph\nRT/RB shoot • Menu pause • View devices\nMenus: D-pad/stick navigate • A select • B back\nShell packs: +6 • Neuromorph chips: +35% for 8 s."
	if not damage_legend().is_empty():
		help.text += "\n" + damage_legend()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_font_size_override("font_size", 13)
	ai_controls.add_child(help)
	var remote_button := Button.new()
	remote_button.text = "VONNEURO MESSENGER"
	remote_button.custom_minimum_size.y = 38
	remote_button.pressed.connect(func(): get_node("/root/MessengerConnection").open_settings())
	ai_controls.add_child(remote_button)
	method_labels_toggle = CheckButton.new()
	method_labels_toggle.text = "Show AI method labels during gameplay"
	method_labels_toggle.button_pressed = show_method_labels
	method_labels_toggle.toggled.connect(set_method_labels)
	ai_controls.add_child(method_labels_toggle)
	build_hardware_checks()
	var title := Label.new()
	title.text = "ENEMY AI — ALL LIVING ENEMIES" if level_id() >= 4 else "ENEMY AI — ALL LIVING MANAGERS"
	title.add_theme_font_size_override("font_size", 16)
	ai_controls.add_child(title)
	ai_selector = OptionButton.new()
	ai_selector.custom_minimum_size.y = 42
	for label in ["Level defaults (mixed)", "Wander", "Tracker", "Neuromorphic (simulation)", "Hardware (coprocessor)", "P-bit (emulated)", "Memristor reservoir (emulated)", "Spiking reservoir (Quickprop)", "Live black-box tracker (W1 / scope 1)", "Nano p-bit source (Messenger)", "RC factory (16 coprocessors)", "Memristor device 22 reservoir (Messenger)", "Your policy (Python, Play page)", "SNN Nano brain (spiking hardware)", "AKD1500 brain (Akida, emulated)"]:
		ai_selector.add_item(label)
	ai_selector.select(selected_ai_mode + 1)
	ai_selector.item_selected.connect(select_ai_mode)
	ai_controls.add_child(ai_selector)
	messenger_methods = Label.new()
	messenger_methods.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	messenger_methods.add_theme_font_size_override("font_size", 13)
	ai_controls.add_child(messenger_methods)
	var messenger := get_node_or_null("/root/MessengerConnection")
	if messenger:
		messenger.hardware_changed.connect(show_messenger_methods)
		show_messenger_methods(messenger.hardware)
		if messenger.connected: messenger.refresh_hardware()
	var nano_button := Button.new()
	nano_button.text = "CONFIGURE NANO P-BIT SOURCE"
	nano_button.pressed.connect(func(): get_node("/root/NanoSource").open_settings())
	ai_controls.add_child(nano_button)
	ai_description = Label.new()
	ai_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ai_description.custom_minimum_size.y = 48
	ai_description.add_theme_font_size_override("font_size", 15)
	ai_controls.add_child(ai_description)
	live_fallback_selector = OptionButton.new()
	live_fallback_selector.add_item("Live fallback: Memristor emulator", 5)
	live_fallback_selector.add_item("Live fallback: Spiking emulator", 6)
	live_fallback_selector.select(1 if selected_live_fallback == 6 else 0)
	live_fallback_selector.item_selected.connect(func(index):
		selected_live_fallback = live_fallback_selector.get_item_id(index)
		for enemy in get_tree().get_nodes_in_group("enemies"):
			enemy.set_live_fallback(selected_live_fallback))
	ai_controls.add_child(live_fallback_selector)
	volt_toggle = CheckButton.new()
	volt_toggle.text = "VOLT tracker input processing (software)"
	volt_toggle.button_pressed = selected_volt_preprocessing
	volt_toggle.toggled.connect(set_volt_preprocessing)
	ai_controls.add_child(volt_toggle)
	pbit_controls = HBoxContainer.new()
	pbit_controls.add_theme_constant_override("separation", 10)
	ai_controls.add_child(pbit_controls)
	var defaults := preload("res://config/pbit.tres")
	pbit_field_control = add_pbit_control("Field h (+ = right)", -4, 4, .05, selected_pbit_settings.get("field", defaults.pbit_field))
	pbit_beta_control = add_pbit_control("Inverse temp. β", 0, 5, .05, selected_pbit_settings.get("beta", defaults.pbit_beta))
	pbit_interval_control = add_pbit_control("Sample every (s)", .1, 10, .1, selected_pbit_settings.get("interval", defaults.pbit_interval))
	reservoir_train_button = Button.new()
	reservoir_train_button.text = "RETRAIN RESERVOIR READOUT"
	reservoir_train_button.pressed.connect(func():
		if selected_ai_mode == 9:
			start_rc_training()
			return
		for enemy in get_tree().get_nodes_in_group("enemies"):
			enemy.retrain_reservoir())
	ai_controls.add_child(reservoir_train_button)
	var rc_readout_toggle := CheckButton.new()
	rc_readout_toggle.text = "Show RC readout above enemies"
	rc_readout_toggle.button_pressed = preload("res://scripts/enemy.gd").show_rc_readout
	rc_readout_toggle.toggled.connect(func(enabled: bool):
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if enemy.has_method("set_rc_readout"):
				enemy.set_rc_readout(enabled))
	ai_controls.add_child(rc_readout_toggle)
	var defense_title := Label.new()
	defense_title.text = "SECOND DEVICE — DEFENSE (OPTIONAL)"
	defense_title.add_theme_font_size_override("font_size", 14)
	ai_controls.add_child(defense_title)
	defense_selector = OptionButton.new()
	for title_text in ["Level defaults", "Defense off", "Defense: SNN emulator / Quickprop", "Defense: memristor emulator / regression", "Defense: memristor array (MUX2 hardware)"]:
		defense_selector.add_item(title_text)
	defense_selector.select(selected_defense_mode + 1)
	defense_selector.item_selected.connect(select_defense_mode)
	ai_controls.add_child(defense_selector)
	defense_train_button = Button.new()
	defense_train_button.text = "RETRAIN DEFENSE READOUT"
	defense_train_button.pressed.connect(func():
		for enemy in get_tree().get_nodes_in_group("enemies"):
			enemy.set_defense_mode(enemy.defense.device))
	ai_controls.add_child(defense_train_button)
	if aiming_models:
		var aiming_title := Label.new()
		aiming_title.text = "BALLISTIC AIM — QUICKPROP SOFTWARE UNITS"
		aiming_title.add_theme_font_size_override("font_size", 13)
		ai_controls.add_child(aiming_title)
		aiming_selector = OptionButton.new()
		for choice in ["Level defaults: managers 2 / DeerMen 4", "1 unit: short arc", "2 units: two arcs", "4 units: four arcs"]:
			aiming_selector.add_item(choice)
		aiming_selector.select([0, 1, 2, 4].find(selected_aiming_units))
		aiming_selector.item_selected.connect(select_aiming_units)
		ai_controls.add_child(aiming_selector)
		var train_aim := Button.new()
		train_aim.text = "RETRAIN BALLISTIC AIM"
		train_aim.pressed.connect(aiming_models.retrain)
		ai_controls.add_child(train_aim)
	update_ai_description()
	sync_hardware_checks()

## Several hardware methods at once: each box drives the matching selector below
## (pursuit = AI mode, defense = defense device), so RC pursuit, memristor defense and the
## drone can all run together on the one board service.
var hardware_rc_check: CheckBox
var hardware_mem_check: CheckBox
var hardware_drone_check: CheckBox
const RC_FACTORY_ITEM := 10       # ai_selector index of Mode.RC_FACTORY
const ARRAY_DEFENSE_ITEM := 4     # defense_selector index of DefenseDevice.MEMRISTOR_ARRAY

func build_hardware_checks() -> void:
	var title := Label.new()
	title.text = "HARDWARE — TICK ANY COMBINATION"
	title.add_theme_font_size_override("font_size", 16)
	ai_controls.add_child(title)
	hardware_rc_check = CheckBox.new()
	hardware_rc_check.text = "RC factory: enemies chase on the 16 RC coprocessors (W1 / scope 1)"
	hardware_rc_check.toggled.connect(func(on: bool): select_ai_mode(RC_FACTORY_ITEM if on else 0))
	ai_controls.add_child(hardware_rc_check)
	var rc_live_check := CheckBox.new()
	rc_live_check.text = "    … with live board measurements (off: calibrated emulators only)"
	rc_live_check.button_pressed = preload("res://scripts/enemy.gd").rc_live_enabled
	rc_live_check.toggled.connect(func(on: bool): preload("res://scripts/enemy.gd").rc_live_enabled = on)
	ai_controls.add_child(rc_live_check)
	hardware_mem_check = CheckBox.new()
	hardware_mem_check.text = "Memristor array: enemies guard with a real memristor (MUX2, W2 / scope 2)"
	hardware_mem_check.toggled.connect(func(on: bool): select_defense_mode(ARRAY_DEFENSE_ITEM if on else 0))
	ai_controls.add_child(hardware_mem_check)
	hardware_drone_check = CheckBox.new()
	hardware_drone_check.text = "Rescue drone: coin flip when badly hurt; flies on 2 RC coprocessors"
	hardware_drone_check.button_pressed = rescue_drone_enabled
	hardware_drone_check.toggled.connect(func(on: bool): rescue_drone_enabled = on)
	ai_controls.add_child(hardware_drone_check)

## Keep the boxes in step with the selectors (either can change the choice).
func sync_hardware_checks() -> void:
	if is_instance_valid(hardware_rc_check):
		hardware_rc_check.set_pressed_no_signal(selected_ai_mode == RC_FACTORY_ITEM - 1)
	if is_instance_valid(hardware_mem_check):
		hardware_mem_check.set_pressed_no_signal(selected_defense_mode == ARRAY_DEFENSE_ITEM - 1)

## Messenger hardware by id: what the game uses it for (falls back to the kind).
const MESSENGER_USES := {
	"mux16": "RC factory pursuit and the rescue drone — local board service",
	"memristor-array": "enemy defense on the best-trained memristor channel — local board service; guarded I–V jobs on the website",
	"memristor-d22": "retired: device 22 is now part of the memristor array (channels 8–15)",
}

## Which method uses each Messenger device, by device kind; devices without one are listed as such.
const MESSENGER_METHODS := {
	"pbit": "Nano p-bit source (Messenger)",
	"mux": "RC factory (16 coprocessors) — runs through the local RC service",
	"memristor": "Memristor device 22 reservoir (Messenger)",
}
const NANO_ITEM := 9
const MEM22_ITEM := 11

func show_messenger_methods(items: Array) -> void:
	var messenger := get_node_or_null("/root/MessengerConnection")
	sync_hardware_checks()
	if messenger == null or not messenger.connected:
		messenger_methods.text = "FROM VONNEURO MESSENGER: sign in (VONNEURO MESSENGER above) to see the bench hardware."
		ai_selector.set_item_disabled(NANO_ITEM, false)
		ai_selector.set_item_disabled(MEM22_ITEM, false)
		return
	# The operator's switches gate the hardware boxes (a box that is already on stays usable to switch off).
	for pair in [[hardware_rc_check, "mux16"], [hardware_mem_check, "memristor-array"]]:
		if is_instance_valid(pair[0]):
			pair[0].disabled = not pair[0].button_pressed and not messenger.hardware_available(pair[1])
	var lines := PackedStringArray(["FROM VONNEURO MESSENGER (● on, ○ off):"])
	var nano_on := false
	var mem22_on := false
	for item in items:
		var on: bool = item.get("enabled", false)
		if item.get("id") == "memristor-d22" and on: mem22_on = true
		var wiring := PackedStringArray()
		if item.get("scope_channel") != null: wiring.append("CH%d" % int(item.scope_channel))
		if item.get("wavegen_channel") != null: wiring.append("W%d" % int(item.wavegen_channel))
		if item.get("max_voltage_v") != null: wiring.append("max %s V" % str(item.max_voltage_v))
		if item.get("kind") == "pbit" and on: nano_on = true
		var use: String = MESSENGER_USES.get(item.get("id"), MESSENGER_METHODS.get(item.get("kind"), "no game method uses it yet"))
		lines.append("%s %s%s → %s" % ["●" if on else "○", item.get("name", item.get("id", "?")),
			" (%s)" % ", ".join(wiring) if not wiring.is_empty() else "", use])
	if items.is_empty(): lines.append("No hardware declared on this server.")
	messenger_methods.text = "\n".join(lines)
	# The Messenger refuses Nano model loading and sampling while pIsing is switched off.
	ai_selector.set_item_disabled(NANO_ITEM, not nano_on)
	ai_selector.set_item_disabled(MEM22_ITEM, not mem22_on)

func set_method_labels(enabled: bool) -> void:
	show_method_labels = enabled
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.set_method_labels(enabled)

func select_aiming_units(index: int) -> void:
	if index < 0 or index > 3 or ended:
		return
	selected_aiming_units = [0, 1, 2, 4][index]
	aiming_selector.select(index)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.ranged_attack:
			enemy.ranged_attack.set_units(selected_aiming_units if selected_aiming_units > 0 else enemy.default_behavior.aiming_units)

func select_defense_mode(index: int) -> void:
	if index < 0 or index > 4 or ended:
		return
	selected_defense_mode = index - 1
	defense_selector.select(index)
	sync_hardware_checks()
	if selected_defense_mode == 3:
		ensure_rc_live_service()  # The board service also serves the memristor-array defense.
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.set_defense_mode(selected_defense_mode)

func select_ai_mode(index: int) -> void:
	if index < 0 or index > ai_selector.item_count - 1 or ended:
		return
	selected_ai_mode = index - 1
	ai_selector.select(index)
	sync_hardware_checks()
	if selected_ai_mode == 4 and selected_pbit_settings.is_empty():
		selected_pbit_settings = {"field": pbit_field_control.value, "beta": pbit_beta_control.value, "interval": pbit_interval_control.value}
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.set_ai_mode(selected_ai_mode)
		enemy.set_live_fallback(selected_live_fallback)
		enemy.set_volt_preprocessing(selected_volt_preprocessing)
		apply_pbit_settings(enemy)
	update_ai_description()

func add_pbit_control(title: String, minimum: float, maximum: float, step: float, value: float) -> SpinBox:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pbit_controls.add_child(column)
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 13)
	column.add_child(label)
	var control := SpinBox.new()
	control.min_value = minimum
	control.max_value = maximum
	control.step = step
	control.value = value
	column.add_child(control)
	control.value_changed.connect(func(_value: float): update_pbit_settings())
	return control

func update_pbit_settings() -> void:
	selected_pbit_settings = {"field": pbit_field_control.value, "beta": pbit_beta_control.value, "interval": pbit_interval_control.value}
	for enemy in get_tree().get_nodes_in_group("enemies"):
		apply_pbit_settings(enemy)
	update_ai_description()

func apply_pbit_settings(enemy: Node) -> void:
	if selected_ai_mode == 4 and not selected_pbit_settings.is_empty() and enemy.behavior.mode == 4:
		enemy.set_pbit_parameters(selected_pbit_settings.field, selected_pbit_settings.beta, selected_pbit_settings.interval)

func update_ai_description() -> void:
	live_fallback_selector.visible = selected_ai_mode == 7
	volt_toggle.visible = selected_ai_mode not in [4, 5, 6, 7, 8, 9, 10, 11, 12, 13]
	pbit_controls.visible = selected_ai_mode == 4
	overlay.position.y = 255
	reservoir_train_button.visible = selected_ai_mode in [5, 6, 7, 9]
	reservoir_train_button.text = "RETRAIN SPIKING READOUT" if selected_ai_mode == 6 else "RETRAIN LIVE READOUT" if selected_ai_mode == 7 else "RETRAIN MEMRISTOR READOUT"
	if selected_ai_mode == 9:
		reservoir_train_button.text = rc_training_label()
		# A level restart during training: pick the running process up again.
		if rc_training_pid > 0 and not rc_watching:
			watch_rc_training()
		ensure_rc_live_service()
	ai_description.text = [
		"Each manager uses its original level preset.",
		"Random left/right movement and pauses within platform bounds.",
		"Follows Francis within detection range; wanders outside it.",
		"Simulated spiking neurons control left/right movement.",
		"Uses hardware when connected. Offline or late results fall back to tracking.",
		"Single Ising spin: +1 right, -1 left. F3 shows probabilities and samples. Starts automatically.",
		"Trains a resistance readout, then follows Francis using a simulated memristor. Starts automatically.",
		"Software only: starts the local simulator, trains with Quickprop, then tracks Francis. No hardware needed.",
		"One enemy uses live pulses and scope readings. If unavailable, uses the chosen emulator; wanders while neither readout is ready. F3 shows physical voltage.",
		"Shared Nano spin vector through Messenger: one spin per enemy, +1 right / -1 left. Connect, load a model and enable game sampling in Nano settings. Missing or stale spins stop movement.",
		"Each enemy runs one of the 16 mux RC channels, emulated from its hardware calibration with a readout trained on the real board. Slow RCs decide slowly. Unqualified or drifted channels use the tracker. Start vn_hal.rc_accel_service for live hardware checks.",
		"The nearest enemy in range steers from memristor device 22 (W2 / scope 2) through vonNeuro Messenger: one 60 ms burst per decision encodes Francis's offset, a readout trained on the real device turns 24 measured features into motion. Other enemies track. Needs Messenger sign-in and vn_hal.device22_bench running.",
		"Every enemy follows the Python policy you write next to the game on the Play page: policy(obs) gets its offset to Francis, distance, health and patrol bounds about ten times a second and returns a move in [-1, 1]. Until a policy runs, or if it fails, enemies track Francis. Browser game only.",
		"Each enemy senses four things (Francis near, Francis above, hurt, tired) and a spiking network picks retreat, hold, flank or chase. Each new situation runs on the SNN Nano through vonNeuro Messenger (LIVE); until the Nano answers, or without sign-in, its float64 reference decides (REF), which the Nano matched on all 16 situations.",
		"The same four senses and four behaviours, decided by a four-neuron, one-bit Akida network trained for the AKD1500. It runs here exactly as the official Akida software backend computes it (EMU); the chip itself is not used yet."
	][selected_ai_mode + 1] + " Applies now; kept on restart."

## Hardware training of the 16 RC coprocessors, run by Hardware/train_rc_factory.py (~15 min).
## Enemies keep the current model meanwhile; the new one loads when the process exits.
static var rc_training_pid := -1
static var rc_training_result := ""
const RC_TRAINING_LOG := "res://../.local-tools/rc-factory-training.log"

func rc_training_label() -> String:
	if rc_training_pid > 0 and OS.is_process_running(rc_training_pid):
		var step := ""
		var log_path := ProjectSettings.globalize_path(RC_TRAINING_LOG)
		if FileAccess.file_exists(log_path):
			for line in FileAccess.get_file_as_string(log_path).split("\n"):
				if line.begins_with("step "):
					step = line.get_slice(" ", 1)
		return "RC TRAINING ON BOARD… " + (("step " + step) if not step.is_empty() else "starting")
	if not rc_training_result.is_empty():
		return rc_training_result + " — RETRAIN AGAIN"
	return "RETRAIN RC COPROCESSORS ON BOARD (~15 MIN)"

## The board needs pyserial; the messenger venv has it. VOLT_PYTHON overrides.
func rc_python_launch(script_name: String) -> int:
	if OS.has_feature("web"):
		return -1  # No local processes in the browser.
	var script := ProjectSettings.globalize_path("res://../Hardware/" + script_name)
	if not FileAccess.file_exists(script):
		return -1
	var candidates: Array[String] = []
	if not OS.get_environment("VOLT_PYTHON").is_empty():
		candidates.append(OS.get_environment("VOLT_PYTHON"))
	candidates.append(ProjectSettings.globalize_path("res://../.local-tools/messenger-venv/Scripts/python.exe"))
	candidates.append("python")
	for python in candidates:
		if python.is_absolute_path() and not FileAccess.file_exists(python):
			continue
		var pid := OS.create_process(python, PackedStringArray(["-B", script]), false)
		if pid > 0:
			return pid
	return -1

## Live board measurements for RC factory enemies (Hardware/rc_live_service.py, port 8771).
## The service exits by itself two minutes after the last enemy input.
static var rc_live_launched_ms := -100000
const RC_LIVE_STATUS := "http://127.0.0.1:8771/status"

func rc_live_request(url: String, body: String = "") -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 1.0
	add_child(http)
	var error := http.request(url, PackedStringArray(["Content-Type: application/json"]),
		HTTPClient.METHOD_POST if not body.is_empty() else HTTPClient.METHOD_GET, body)
	if error != OK:
		http.queue_free()
		return {}
	var response: Array = await http.request_completed
	http.queue_free()
	var data = JSON.parse_string(response[3].get_string_from_utf8()) if response[0] == HTTPRequest.RESULT_SUCCESS else null
	return data if data is Dictionary else {}

func ensure_rc_live_service() -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("web"):
		return  # Automated tests never drive the board; the browser cannot reach it.
	if rc_training_pid > 0 and OS.is_process_running(rc_training_pid):
		return  # Training owns the board.
	if Time.get_ticks_msec() - rc_live_launched_ms < 15000:
		return  # Starting up (opening USB and COM3 takes a few seconds).
	var status := await rc_live_request(RC_LIVE_STATUS)
	if status.get("profile") == "mux_rc_accelerator":
		return
	rc_live_launched_ms = Time.get_ticks_msec()
	if rc_python_launch("rc_live_service.py") <= 0:
		push_warning("Could not start the MUX-RC live service; enemies stay on their emulators.")

func stop_rc_live_service() -> void:
	if (await rc_live_request(RC_LIVE_STATUS)).get("profile") != "mux_rc_accelerator":
		return
	await rc_live_request("http://127.0.0.1:8771/live", JSON.stringify({"request_id": 1, "action": "shutdown"}))
	# Wait until the service has released COM3 and W1.
	for attempt in range(40):
		await get_tree().create_timer(.25, true).timeout
		if (await rc_live_request(RC_LIVE_STATUS)).is_empty():
			return

func start_rc_training() -> void:
	if rc_training_pid > 0 and OS.is_process_running(rc_training_pid):
		return
	rc_training_result = ""
	reservoir_train_button.text = "RC TRAINING ON BOARD… stopping live measurements"
	await stop_rc_live_service()
	rc_training_pid = rc_python_launch("train_rc_factory.py")
	if rc_training_pid <= 0:
		rc_training_result = "COULD NOT START PYTHON"
		update_ai_description()
		return
	watch_rc_training()

var rc_watching := false

func watch_rc_training() -> void:
	rc_watching = true
	while rc_training_pid > 0 and OS.is_process_running(rc_training_pid):
		if is_instance_valid(reservoir_train_button) and selected_ai_mode == 9:
			reservoir_train_button.text = rc_training_label()
		await get_tree().create_timer(1.0, true).timeout
		if not is_inside_tree():
			return
	rc_watching = false
	rc_training_pid = -1
	var log_text := ""
	var log_path := ProjectSettings.globalize_path(RC_TRAINING_LOG)
	if FileAccess.file_exists(log_path):
		log_text = FileAccess.get_file_as_string(log_path)
	if "TRAINING COMPLETE" in log_text:
		var RCFactory = preload("res://scripts/rc_factory_readout.gd")
		RCFactory.use_model(JSON.parse_string(FileAccess.get_file_as_string(RCFactory.MODEL_PATH)))
		var qualified := 0
		for entry in RCFactory.model().get("channels", []):
			if entry is Dictionary and entry.get("qualified", false):
				qualified += 1
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if enemy.decisions != null and "rc_factory" in enemy.decisions:
				enemy.decisions.rc_factory = null  # Rebuilt from the new model on the next frame.
		rc_training_result = "TRAINED: %d/16 QUALIFIED" % qualified
	else:
		rc_training_result = "TRAINING FAILED (see .local-tools/rc-factory-training.log)"
	rc_live_launched_ms = -100000  # Board is free again: restart live measurements with the new model.
	update_ai_description()

func set_volt_preprocessing(enabled: bool) -> void:
	selected_volt_preprocessing = enabled
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.set_volt_preprocessing(enabled)
