extends Control
## Animated supply-cache discovery using the game's existing Francis artwork.
const NEXT_SCENE := "res://levels/level6.tscn"
const PlayerArt = preload("res://scripts/player.gd")
const TITLES := ["THE FORGOTTEN CACHE", "SOMETHING TO FIGHT BACK WITH", "A FRESH CHARGE"]
const CAPTIONS := [
	"Beyond the grove, Francis finds an abandoned field station.\nUnder the dust: a shotgun and a sealed Neuromorph supply.",
	"He checks the chamber and shoulders the shotgun.\nThe creatures ahead will take more than a punch.",
	"His implant is already alive. The fresh Neuromorphs sharpen its glow.\nLevel 6: K / C or RT / RB to shoot. J / X still punches."]
var page := 0
var elapsed := 0.0
var transitioning := false
var actor: Sprite2D
var armed_texture: AtlasTexture
var title: Label
var caption: Label
var next_button: Button
var autoplay: CheckButton
var back_button: Button

func _ready() -> void:
	get_tree().paused = false
	get_node("/root/BackgroundMusic").start_gameplay()
	actor = Sprite2D.new()
	actor.texture = preload("res://assets/survive/francis-survivor.png")
	actor.hframes = 3
	actor.vframes = 3
	actor.scale = Vector2.ONE * .38
	add_child(actor)
	armed_texture = AtlasTexture.new()
	armed_texture.atlas = PlayerArt.ARMED
	armed_texture.region = PlayerArt.ARMED_REGIONS[0]
	var props := Node2D.new()
	props.set_script(preload("res://scripts/level6_story_props.gd"))
	props.story = self
	add_child(props)
	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.offset_left = 32
	layout.offset_right = -32
	layout.offset_top = 24
	layout.offset_bottom = -24
	add_child(layout)
	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.modulate = Color("eedaa2")
	layout.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(spacer)
	caption = Label.new()
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 18)
	layout.add_child(caption)
	var footer := HBoxContainer.new()
	layout.add_child(footer)
	back_button = button("BACK", func(): show_page(page - 1), footer)
	autoplay = CheckButton.new()
	autoplay.text = "Auto-advance"
	autoplay.button_pressed = true
	footer.add_child(autoplay)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(gap)
	button("SKIP STORY", finish_story, footer)
	next_button = button("NEXT", advance, footer)
	show_page(0)

func button(text: String, callback: Callable, parent: Node) -> Button:
	var control := Button.new()
	control.text = text
	control.custom_minimum_size.y = 42
	control.pressed.connect(callback)
	parent.add_child(control)
	return control

func show_page(index: int) -> void:
	if transitioning or index < 0 or index > 2:
		return
	page = index
	elapsed = 0
	title.text = TITLES[page]
	caption.text = CAPTIONS[page]
	back_button.disabled = page == 0
	next_button.text = "ENTER LEVEL 6" if page == 2 else "NEXT"
	next_button.grab_focus()

func _process(delta: float) -> void:
	if transitioning:
		return
	if autoplay.button_pressed:
		elapsed += delta
	var approach := minf(elapsed / 4.0, 1.0) if page == 0 else 1.0
	var ratio := size / Vector2(1152, 648)
	var walking := page == 0 and approach < 1
	var texture: Texture2D = armed_texture if page > 0 else (PlayerArt.WALK if walking else PlayerArt.FRANCIS)
	if actor.texture != texture:
		actor.frame = 0
		actor.texture = texture
		actor.hframes = 1 if page > 0 else 3
		actor.vframes = 1 if page > 0 else (2 if walking else 3)
	actor.frame = int(elapsed * 5) % 6 if walking else 0
	if page > 0:
		actor.scale = Vector2.ONE * PlayerArt.ARMED_SCALE[0] * (144.0 / 54.0) * minf(ratio.x, ratio.y)
		var center: Vector2 = PlayerArt.ARMED_REGIONS[0].size / 2
		actor.position = Vector2(550 * ratio.x + (center.x - PlayerArt.ARMED_HIPS[0]) * actor.scale.x,
			456 * ratio.y - (PlayerArt.ARMED_FEET[0] - center.y) * actor.scale.y)
	elif walking:
		actor.scale = Vector2.ONE * PlayerArt.WALK_SCALE[actor.frame] * (144.0 / 54.0) * minf(ratio.x, ratio.y)
		actor.position = Vector2(lerpf(220, 550, approach) * ratio.x + (256 - PlayerArt.WALK_HIPS[actor.frame]) * actor.scale.x,
			456 * ratio.y - (PlayerArt.WALK_FEET[actor.frame] - 256) * actor.scale.y)
	else:
		actor.scale = Vector2.ONE * .38 * minf(ratio.x, ratio.y)
		actor.position = Vector2(550, 380) * ratio
	if page == 2:
		actor.modulate = Color.WHITE.lerp(Color("c4b1ee"), .15 + .1 * sin(elapsed * 3))
	else:
		actor.modulate = Color.WHITE
	queue_redraw()
	if elapsed >= 8:
		advance()

func advance() -> void:
	if page < 2:
		show_page(page + 1)
	else:
		finish_story()

func finish_story() -> void:
	if transitioning:
		return
	transitioning = true
	get_tree().change_scene_to_file(NEXT_SCENE)

func _input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo():
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
			finish_story()
		elif event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_right"):
			get_viewport().set_input_as_handled()
			advance()
		elif event.is_action_pressed("ui_left"):
			get_viewport().set_input_as_handled()
			show_page(page - 1)

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, size / Vector2(1152, 648))
	draw_rect(Rect2(0, 0, 1152, 648), Color("0b1019"))
	draw_circle(Vector2(865, 170), 85, Color("192c32"))
	for i in range(9):
		draw_rect(Rect2(i * 150 - 30, 170 + (i % 3) * 25, 125, 270), Color("121e24"))
	draw_rect(Rect2(0, 456, 1152, 36), Color("30383a"))
	draw_rect(Rect2(620, 330, 240, 126), Color("3b3931"))
	draw_rect(Rect2(610, 325, 260, 12), Color("6d6550"))
	draw_set_transform(Vector2.ZERO)
