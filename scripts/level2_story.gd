extends Control
## A playable chapter break; the artwork stays intact and keeps its aspect ratio.
const NEXT_SCENE := "res://levels/level2.tscn"
const PAGES := [
	{
		"image": preload("res://assets/story/level2_1.png"),
		"title": "WHAT THE FLASH LEFT BEHIND",
		"caption": "In the ruins, Francis unfolds the photograph.\nThe F Bomb took his family. He still carries them with him.",
		"seconds": 8.0,
	},
	{
		"image": preload("res://assets/story/level2_2.png"),
		"title": "WE LOVE YOU",
		"caption": "Their last message was meant for an ordinary journey.\nHe reads it once more, then turns toward the ruined district.",
		"seconds": 9.0,
	},
	{
		"image": preload("res://assets/story/level2_3.png"),
		"title": "NEUROMORPHS",
		"caption": "A drop in his eye. The Neuromorphs take hold.\nHis reflexes sharpen. His strikes reach farther. Beyond him, the city lies in pieces.",
		"seconds": 10.0,
	},
]
var page := 0
var elapsed := 0.0
var transitioning := false
var artwork: TextureRect
var heading: Label
var caption: Label
var chapter: Label
var progress: ProgressBar
var back_button: Button
var next_button: Button
var skip_button: Button
var autoplay: CheckButton
var fade: ColorRect
var page_tween: Tween

func _ready() -> void:
	get_tree().paused = false
	get_node("/root/BackgroundMusic").start_gameplay()
	var background := ColorRect.new()
	background.color = Color("090e11")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	margin.add_child(layout)
	chapter = Label.new()
	chapter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chapter.add_theme_font_size_override("font_size", 13)
	chapter.modulate = Color("a9b29a")
	layout.add_child(chapter)
	heading = Label.new()
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 24)
	heading.modulate = Color("eedaa2")
	layout.add_child(heading)
	artwork = TextureRect.new()
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	artwork.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	artwork.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(artwork)
	caption = Label.new()
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size.y = 52
	caption.add_theme_font_size_override("font_size", 18)
	layout.add_child(caption)
	progress = ProgressBar.new()
	progress.custom_minimum_size.y = 3
	progress.show_percentage = false
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(progress)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	layout.add_child(footer)
	back_button = make_button("BACK  [<- / LB]", func(): show_page(page - 1), footer)
	autoplay = CheckButton.new()
	autoplay.text = "Auto-advance"
	autoplay.button_pressed = true
	footer.add_child(autoplay)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	skip_button = make_button("SKIP STORY  [Esc / B]", finish_story, footer)
	next_button = make_button("", advance, footer)
	fade = ColorRect.new()
	fade.color = Color.BLACK
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.modulate.a = 0
	add_child(fade)
	show_page(0)

func make_button(text: String, callback: Callable, parent: Node) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 40
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func show_page(index: int) -> void:
	if transitioning or index < 0 or index >= PAGES.size():
		return
	page = index
	elapsed = 0
	progress.value = 0
	artwork.texture = PAGES[page].image
	heading.text = PAGES[page].title
	caption.text = PAGES[page].caption
	chapter.text = "BETWEEN THE SECTORS   •   %d / %d" % [page + 1, PAGES.size()]
	back_button.disabled = page == 0
	next_button.text = "ENTER LEVEL 2  [Enter / A]" if page == PAGES.size() - 1 else "NEXT  [Enter / A]"
	if page_tween:
		page_tween.kill()
	artwork.modulate.a = 0
	caption.modulate.a = 0
	page_tween = create_tween().set_parallel(true)
	page_tween.tween_property(artwork, "modulate:a", 1.0, .6)
	page_tween.tween_property(caption, "modulate:a", 1.0, .6)

func _process(delta: float) -> void:
	if transitioning or not autoplay.button_pressed:
		return
	elapsed += delta
	progress.value = minf(100, 100 * elapsed / PAGES[page].seconds)
	if elapsed >= PAGES[page].seconds:
		advance()

func advance() -> void:
	if transitioning:
		return
	if page + 1 < PAGES.size():
		show_page(page + 1)
	else:
		finish_story()

func finish_story() -> void:
	if transitioning:
		return
	transitioning = true
	back_button.disabled = true
	next_button.disabled = true
	skip_button.disabled = true
	autoplay.disabled = true
	var exit_tween := create_tween()
	exit_tween.tween_property(fade, "modulate:a", 1.0, .4)
	exit_tween.tween_callback(func(): get_tree().change_scene_to_file(NEXT_SCENE))

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index in [JOY_BUTTON_A, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_B, JOY_BUTTON_START]:
			get_viewport().set_input_as_handled()
			match event.button_index:
				JOY_BUTTON_B, JOY_BUTTON_START: finish_story()
				JOY_BUTTON_LEFT_SHOULDER: show_page(page - 1)
				_: advance()
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.keycode if event.keycode != 0 else event.physical_keycode
		if key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_RIGHT, KEY_LEFT, KEY_ESCAPE]:
			get_viewport().set_input_as_handled()
			match key:
				KEY_ESCAPE: finish_story()
				KEY_LEFT: show_page(page - 1)
				_: advance()
