extends Control

const INTRO = preload("res://assets/survive/0429.ogv")
const POSTER = preload("res://assets/survive/poster1.png")
var menu: Control
var cinema: Control
var video: VideoStreamPlayer
var play_button: Button
var launch_after_intro := false
var transitioning := false

func _ready() -> void:
	get_node("/root/BackgroundMusic").stop_gameplay()
	var background := ColorRect.new()
	background.color = Color("101815")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(menu)
	var poster := TextureRect.new()
	poster.texture = POSTER
	poster.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# Landscape artwork in a portrait slot: crop to fill rather than letterbox.
	poster.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	poster.position = Vector2(650, 0)
	poster.size = Vector2(502, 648)
	menu.add_child(poster)
	var box := VBoxContainer.new()
	box.position = Vector2(64, 64)
	box.size = Vector2(520, 510)
	box.add_theme_constant_override("separation", 14)
	menu.add_child(box)
	var eyebrow := Label.new()
	eyebrow.text = "FRANCIS • AFTER THE FLASH"
	eyebrow.add_theme_font_size_override("font_size", 16)
	eyebrow.modulate = Color("a0b99d")
	box.add_child(eyebrow)
	var title := Label.new()
	title.text = "I SHALL\nSURVIVE"
	title.add_theme_font_size_override("font_size", 58)
	title.modulate = Color("eedaa2")
	box.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "The scientists gave the AI the keys. Together they built the F Bomb.\nFrancis lost his family in the blast.\nThe managers survived. The radiation changed them.\nNow he walks the ruins."
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 17)
	box.add_child(subtitle)
	play_button = make_button("START GAME", func(): show_intro(true), box)
	var bench_button := make_button("LEVEL 0 — WELCOME TO THE HILL", func(): get_tree().change_scene_to_file("res://levels/level0.tscn"), menu)
	bench_button.position = Vector2(680, 580)
	bench_button.size = Vector2(440, 46)
	make_button("VONNEURO MESSENGER", func(): get_node("/root/MessengerConnection").open_settings(), box)
	make_button("WATCH INTRO", func(): show_intro(false), box)
	make_button("QUIT", func(): get_tree().quit(), box)
	var controls := Label.new()
	controls.text = "Keyboard: A/D move • Space jump • J/X melee\nXbox: stick / D-pad move • A jump • X melee\nRT / RB shoot • Menu pause • A selects menus"
	controls.add_theme_font_size_override("font_size", 15)
	controls.modulate = Color("a0b99d")
	box.add_child(controls)
	cinema = Control.new()
	cinema.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cinema.visible = false
	add_child(cinema)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cinema.add_child(black)
	video = VideoStreamPlayer.new()
	video.stream = INTRO
	video.expand = true
	# The original clip is square. Preserve its aspect ratio with pillarboxing.
	video.position = Vector2(252, 0)
	video.size = Vector2(648, 648)
	video.finished.connect(finish_intro)
	cinema.add_child(video)
	var skip := make_button("SKIP  [Enter / Space / A / B]", finish_intro, cinema)
	skip.position = Vector2(810, 582)
	skip.size = Vector2(310, 42)
	play_button.grab_focus()

func make_button(text: String, callback: Callable, parent: Node) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 46)
	button.add_theme_font_size_override("font_size", 19)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func show_intro(start_game: bool) -> void:
	launch_after_intro = start_game
	menu.hide()
	cinema.show()
	video.play()
	# Keyboard skipping is handled directly, avoiding hidden menu focus.
	get_viewport().gui_release_focus()

func finish_intro() -> void:
	if not cinema.visible or transitioning:
		return
	video.stop()
	cinema.hide()
	if launch_after_intro:
		transitioning = true
		get_tree().change_scene_to_file("res://levels/level0.tscn")
	else:
		menu.show()
		play_button.grab_focus()

func _input(event: InputEvent) -> void:
	if cinema.visible and event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_START]:
		get_viewport().set_input_as_handled()
		finish_intro()
	if cinema.visible and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ENTER, KEY_SPACE, KEY_ESCAPE]:
			get_viewport().set_input_as_handled()
			finish_intro()
