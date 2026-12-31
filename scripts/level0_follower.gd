extends "res://scripts/enemy.gd"
## Dedicated bench followers: host direction, optional measured-response speed.
var role := "memristor"
var feedback_enabled := false
var feedback_fresh := false
var feedback_level := 0.0
var reservoir_enabled := false
var reservoir_motor := 0.0
var response_text := "SOFTWARE FOLLOW"
var speech: Label

func _ready() -> void:
	contact_damage = 0
	contact_knockback = 0
	if role == "memristor":
		manager_texture = preload("res://assets/survive/scientists-walk.png")
		sheet_columns = 4
		sheet_rows = 2
		visual_height = 76
		sprite_frame_fill = 430.0 / (manager_texture.get_height() / 2.0)
		sprite_frame_anchors.assign([Vector2(287, 431), Vector2(254, 432), Vector2(232, 431), Vector2(197, 432),
			Vector2(276, 434), Vector2(251, 433), Vector2(225, 436), Vector2(202, 433)])
		walk_frame_order.assign([0, 1, 2, 3])
		smooth_sprite = true
		add_to_group("escaped_scientists")
	super._ready()
	behavior_label.visible = true
	speech = Label.new()
	speech.position = Vector2(-150, -145 if role == "memristor" else -108)
	speech.size = Vector2(300, 65)
	speech.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speech.add_theme_font_size_override("font_size", 15)
	speech.add_theme_color_override("font_color", Color("f1debc"))
	speech.add_theme_color_override("font_shadow_color", Color("13232c"))
	speech.add_theme_constant_override("shadow_outline_size", 5)
	speech.text = "Overhead is so high..\nso high so high." if role == "memristor" else "RC MANAGER"
	add_child(speech)

func _physics_process(delta: float) -> void:
	if not player.active:
		return
	var offset: float = player.position.x - position.x
	var command: float = signf(offset) if absf(offset) > behavior.stopping_distance else 0.0
	var speed_factor := 1.0
	var bounds := movement_bounds()
	if behavior.mode == Config.Mode.RC_FACTORY:
		# Board test: an RC coprocessor on the MUX-RC board steers (live measurements, emulator between them).
		request_rc_live()
		var motor: float = decisions.decide(delta, position, player.position, bounds.x, bounds.y)
		command = motor if absf(offset) > behavior.stopping_distance else 0.0
		response_text = decisions.status
	elif feedback_enabled:
		if reservoir_enabled:
			command = reservoir_motor if feedback_fresh and absf(offset) > behavior.stopping_distance else 0.0
		else:
			speed_factor = 0.35 + 0.65 * clampf(feedback_level, 0, 1) if feedback_fresh else 0.0
	if behavior.mode == Config.Mode.NANO_PBIT:
		var reading: Dictionary = get_node("/root/NanoSource").read_spin(behavior.nano_spin_index)
		command = reading.command
		speed_factor = 1.0
		response_text = reading.status + " / spin %d" % behavior.nano_spin_index
	if (position.x <= bounds.x and command < 0) or (position.x >= bounds.y and command > 0):
		command = 0
	if command != 0:
		direction = signf(command)
	velocity.x = command * behavior.speed * speed_factor
	velocity.y += 1500 * delta
	move_and_slide()
	animate_walk(delta, absf(get_real_velocity().x), is_on_floor())
	behavior_label.position = Vector2(-145, -97 if role == "memristor" else -66)
	behavior_label.size.x = 290
	behavior_label.text = ("ESCAPED SCIENTIST" if role == "memristor" else "MANAGER") + "\n" + response_text
	queue_redraw()

# This level is a movement experiment, not a combat or legacy-W1 training level.
func take_hit(_damage: int = 1) -> void:
	pass

func set_ai_mode(_mode: int) -> void:
	pass

func set_defense_mode(_mode: int) -> void:
	pass

func set_volt_preprocessing(_enabled: bool) -> void:
	pass

func retrain_reservoir() -> void:
	pass
