extends Control
## Compact combat instruments; detailed controls live in the pause menu.
const FACES = preload("res://assets/survive/francis-hud-faces.png")
const EYES := [Vector2(.625, .419), Vector2(.625, .421), Vector2(.628, .429), Vector2(.63, .437), Vector2(.64, .45), Vector2(.644, .481)]
var game: Node2D
var face: TextureRect
var atlas: AtlasTexture
var face_index := 0
var health_bar: ProgressBar
var ammo_bar: ProgressBar
var neuro_bar: ProgressBar
var recovery_bar: ProgressBar
var health_value: Label
var ammo_value: Label
var neuro_value: Label
var health_note: Label
var ammo_note: Label
var neuro_note: Label
var sector: Label
var objective: Label
var controls_hint: Label
var eye: Control
var hit_flash := 0.0
var last_health := 5
var eye_charge := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(1152, 100)
	var frame := Panel.new()
	frame.position = Vector2(16, 6)
	frame.size = Vector2(88, 88)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("192226")
	style.border_color = Color("536365")
	style.set_border_width_all(1)
	frame.add_theme_stylebox_override("panel", style)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	face = TextureRect.new()
	face.position = Vector2(17, 7)
	face.size = Vector2(86, 86)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	atlas = AtlasTexture.new()
	atlas.atlas = FACES
	face.texture = atlas
	add_child(face)
	eye = Control.new()
	eye.mouse_filter = Control.MOUSE_FILTER_IGNORE
	eye.draw.connect(draw_eye)
	add_child(eye)
	label_at("FRANCIS / HEALTH", Vector2(124, 12), 12, Color("afbdbb"))
	health_value = label_at("", Vector2(266, 9), 18, Color("f6ece1"))
	health_bar = meter(Vector2(124, 38), 200, 5, Color("77dbb0"))
	health_note = label_at("", Vector2(124, 66), 11, Color("afbdbb"))
	label_at("SHOTGUN", Vector2(352, 12), 12, Color("afbdbb"))
	ammo_value = label_at("", Vector2(465, 9), 18, Color("ffd59a"))
	ammo_bar = meter(Vector2(352, 38), 200, 36, Color("efbd75"))
	recovery_bar = meter(Vector2(352, 60), 200, 1, Color("fbe2b9"))
	recovery_bar.size.y = 3
	ammo_note = label_at("", Vector2(352, 70), 11, Color("afbdbb"))
	label_at("NEUROMORPHS", Vector2(580, 12), 12, Color("afbdbb"))
	neuro_value = label_at("", Vector2(714, 9), 18, Color("83ffe1"))
	neuro_bar = meter(Vector2(580, 38), 212, 8, Color("52dbc8"))
	neuro_note = label_at("", Vector2(580, 66), 11, Color("afbdbb"))
	sector = label_at("", Vector2(824, 12), 18, Color("ede8d7"))
	objective = label_at("", Vector2(824, 40), 13, Color("b6c9bf"))
	controls_hint = label_at("ESC  MENU / HELP     F3  DEVICES", Vector2(824, 72), 11, Color("7d9994"))
	refresh()

func label_at(text: String, pos: Vector2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = pos
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label

func meter(pos: Vector2, width: float, maximum: float, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.position = pos
	bar.size = Vector2(width, 18)
	bar.max_value = maximum
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var background := StyleBoxFlat.new()
	background.bg_color = Color("202d30")
	background.border_color = Color("3a5050")
	background.set_border_width_all(1)
	bar.add_theme_stylebox_override("background", background)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_content_margin_all(0)
	bar.add_theme_stylebox_override("fill", fill)
	add_child(bar)
	return bar

func _process(delta: float) -> void:
	hit_flash = maxf(0, hit_flash - delta)
	refresh()

func refresh() -> void:
	if not is_instance_valid(game.player) or not health_bar:
		return
	var player = game.player
	if player.health < last_health:
		hit_flash = .35
	last_health = player.health
	face_index = clampi(5 - player.health, 0, 5)
	var cell := FACES.get_size() / Vector2(3, 2)
	atlas.region = Rect2(Vector2(face_index % 3, face_index / 3) * cell, cell)
	face.modulate = Color.WHITE.lerp(Color("ff8e78"), hit_flash * 1.8)
	health_bar.value = player.health
	health_bar.get_theme_stylebox("fill").bg_color = Color("f27765") if player.health <= 2 else Color("77dbb0")
	health_value.text = "%d / 5" % player.health
	health_note.text = ["SIGNAL LOST", "CRITICAL", "BADLY HURT", "WOUNDED", "SCRATCHED", "STABLE"][clampi(player.health, 0, 5)]
	ammo_bar.value = 36 if player.has_shotgun and player.shotgun_shells < 0 else (player.shotgun_shells if player.has_shotgun else 0)
	ammo_value.text = ("∞" if player.shotgun_shells < 0 else "%d / 36" % player.shotgun_shells) if player.has_shotgun else "—"
	recovery_bar.value = 1.0 - player.shotgun.cooldown / player.shotgun.RECOVERY if player.has_shotgun else 0
	ammo_note.text = "J/X  MELEE" if not player.has_shotgun else ("EMPTY • J/X MELEE" if player.shotgun_shells == 0 else ("CYCLING…" if player.shotgun.cooldown > 0 else "K/C  FIRE • READY"))
	neuro_bar.value = player.boost_remaining if game.level_id() >= 7 else (8 if player.powered_up else 0)
	neuro_value.text = "%.1f s" % player.boost_remaining if player.boost_remaining > 0 else ("BASE" if player.powered_up else "OFF")
	neuro_note.text = "+35% SPEED BOOST" if player.boost_remaining > 0 else ("BASE +12% • FIND CHIPS" if game.level_id() >= 7 else ("IMPLANT ACTIVE • +12%" if player.powered_up else "IMPLANT NOT INSTALLED"))
	eye_charge = player.neuromorph_charge()
	eye.position = face.position + EYES[face_index] * face.size
	eye.visible = player.powered_up and player.health > 0
	eye.queue_redraw()
	sector.text = "LEVEL %02d" % game.level_id()
	objective.text = game.hud_objective()
	if get_node("/root/GameControls").using_controller:
		controls_hint.text = "MENU  PAUSE     VIEW  DEVICES"
		ammo_note.text = ammo_note.text.replace("J/X", "X").replace("K/C", "RT/RB")
	else:
		controls_hint.text = "ESC  MENU / HELP     F3  DEVICES"
	queue_redraw()

func draw_eye() -> void:
	var color := Color("b991f2").lerp(Color("bdfff2"), eye_charge)
	eye.draw_circle(Vector2.ZERO, 3.0 + eye_charge * 4, Color(color, .14 + eye_charge * .16))
	eye.draw_circle(Vector2.ZERO, 1.2 + eye_charge * 1.2, color)
	if eye_charge > 0:
		eye.draw_arc(Vector2.ZERO, 5, -PI / 2, -PI / 2 + TAU * eye_charge, 24, Color("79ffe5"), 1, true)

func _draw() -> void:
	draw_rect(Rect2(0, 0, 1152, 100), Color("0b151b"))
	draw_line(Vector2(0, 99), Vector2(1152, 99), Color("476158"), 1)
	for x in [338, 566, 808]:
		draw_line(Vector2(x, 15), Vector2(x, 84), Color("263e3d"), 1)
