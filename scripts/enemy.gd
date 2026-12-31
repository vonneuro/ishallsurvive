extends CharacterBody2D
const Config = preload("res://scripts/enemy_config.gd")
const BehaviourBrain = preload("res://scripts/behaviour_brain.gd")

signal defeated
var left := 0.0
var right := 0.0
var ground_bounds := Vector2.ZERO
var has_ground_bounds := false
var direction := -1.0
var dead := false
var body_size := Vector2(34, 52)
var visual_height := 60.0
var sprite_frame_fill := 1.0
var sprite_offset_y := 0.0
var sheet_columns := 2
var sheet_rows := 2
var smooth_sprite := false
# Optional per-frame torso X / planted-foot Y anchors, in source pixels.
var sprite_frame_anchors: Array[Vector2] = []
var walk_distance := 0.0
var walk_frame_order: Array[int] = []
var walk_frame_distance := 13.5
## Slow movers still step visibly: never fewer than this many walk frames per second.
const MIN_STEP_RATE := 6.0
var step_progress := 0.0
var idle_clock := 0.0
var base_sprite_scale := Vector2.ONE
var hold_walk_pose_when_stopped := false
var grounded_walk_only := false
var art_faces_right := true
var art_tint := Color.WHITE
var aura_strength := 0.0
var show_method_labels := false
var enemy_name := "Manager"
var contact_damage := 1
var contact_knockback := 310.0
var show_combat_label := false
var manager_texture: Texture2D = preload("res://assets/survive/radioactive-manager.png")
var max_health := 1
var health := 1
var hit_invulnerability := 0.0
var player: CharacterBody2D
@export var behavior: Resource = preload("res://config/wander.tres")
var default_behavior: Resource
var decisions: RefCounted
var behavior_label: Label
var combat_label: Label
## Small RC-factory readout above the head: channel, command and last-window current trace.
static var show_rc_readout := true
var rc_label: Label
var sprite: Sprite2D
var animation_clock := 0.0
var volt_client: Node
var defense: Node
var volt_pending := false
var volt_next_request := 0.0
var volt_generation := 0
var volt_error := ""
static var live_owner_id := 0
var live_token := ""
var live_key := ""
var live_pending := false
var live_next_request := 0.0
var live_blocked := false

var debug_id := 0
var inspected := false
var ranged_attack_kind := ""
var ranged_attack: Node2D
var telemetry := preload("res://scripts/emulation_telemetry.gd").new()
var live_telemetry := preload("res://scripts/emulation_telemetry.gd").new()

func _ready() -> void:
	var radioactive_manager := manager_texture.resource_path == "res://assets/survive/radioactive-manager.png"
	if radioactive_manager:
		# Source cells are 627 px square; the bottom row's soles sit 9 px higher.
		sprite_frame_anchors.assign([Vector2(350, 591), Vector2(350, 591), Vector2(350, 582), Vector2(350, 582)])
		# All four cells are mid-stride; the cycle is the arm swing (claw forward in 0 and 2, fist
		# forward in 1 and 3), so play them in order: the arms swap on every step.
		walk_frame_order.assign([0, 1, 2, 3])
		hold_walk_pose_when_stopped = true
		grounded_walk_only = true
	health = max_health
	volt_client = preload("res://scripts/volt_client.gd").new()
	volt_client.endpoint = behavior.pursuit_endpoint
	add_child(volt_client)
	defense = preload("res://scripts/defense_controller.gd").new()
	add_child(defense)
	defense.configure(behavior, behavior.defense_device)
	default_behavior = behavior
	decisions = preload("res://scripts/decision_provider.gd").new(behavior)
	behavior_label = Label.new()
	behavior_label.position = Vector2(-90, sprite_offset_y - visual_height / 2 - 23)
	behavior_label.size.x = 180
	behavior_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	behavior_label.add_theme_font_size_override("font_size", 12)
	add_child(behavior_label)
	behavior_label.visible = show_method_labels
	rc_label = Label.new()
	rc_label.size.x = 120
	rc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rc_label.add_theme_font_size_override("font_size", 10)
	rc_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, .8))
	rc_label.add_theme_constant_override("outline_size", 3)
	rc_label.visible = false
	add_child(rc_label)
	if show_combat_label:
		combat_label = Label.new()
		combat_label.position = Vector2(-115, sprite_offset_y - visual_height / 2 - 42)
		combat_label.size.x = 230
		combat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		combat_label.add_theme_font_size_override("font_size", 12)
		combat_label.modulate = Color("ffd293")
		combat_label.text = "%s • HIT %d HP" % [enemy_name.to_upper(), contact_damage]
		add_child(combat_label)
	sprite = Sprite2D.new()
	sprite.texture = manager_texture
	sprite.hframes = sheet_columns
	sprite.vframes = sheet_rows
	sprite.scale = Vector2.ONE * (visual_height / (sprite.texture.get_height() / float(sheet_rows) * sprite_frame_fill))
	sprite.modulate = art_tint
	sprite.position.y = sprite_offset_y
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if smooth_sprite else CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(sprite)
	base_sprite_scale = sprite.scale
	if radioactive_manager:
		# One frame per step: heel-to-heel is ~260 source px, so half of it per frame at this size
		# (12.4 px at the default 60 px height, ~20 px for the 94 px managers). A fixed 13.5 px made
		# the big ones slide their feet.
		walk_frame_distance = 130.0 * sprite.scale.x
	idle_clock = randf() * 3.0 # Neighbours do not breathe in lockstep.
	align_sprite_frame()
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = body_size
	shape.shape = rectangle
	add_child(shape)
	if not ranged_attack_kind.is_empty():
		ranged_attack = preload("res://scripts/enemy_ranged_attack.gd").new()
		ranged_attack.kind = ranged_attack_kind
		add_child(ranged_attack)

func _physics_process(delta: float) -> void:
	if dead or not player.active:
		return
	if behavior.mode == Config.Mode.LIVE_RESERVOIR:
		update_live_channel()
	if behavior.mode == Config.Mode.RC_FACTORY:
		request_rc_live()
	if behavior.mode == Config.Mode.MEMRISTOR22:
		update_mem22_channel()
		if mem22_owner_id == get_instance_id() and not mem22_pending and decisions.clock >= mem22_next_request:
			request_mem22()
	hit_invulnerability = maxf(0, hit_invulnerability - delta)
	var bounds := movement_bounds()
	if behavior.mode == Config.Mode.NANO_PBIT:
		var reading: Dictionary = get_node("/root/NanoSource").read_spin(behavior.nano_spin_index)
		decisions.nano_command = reading.command
		decisions.nano_status = reading.status
	decisions.hurt = health < max_health
	var command: float = decisions.decide(delta, position, player.position, bounds.x, bounds.y)
	if behavior.mode == Config.Mode.SNN_NANO_BRAIN:
		request_snn_brain()
	if behavior.mode == 1 and behavior.volt_preprocessing and not volt_pending and decisions.clock >= volt_next_request:
		request_processed_input()
	if behavior.mode == Config.Mode.PBIT and not volt_pending and decisions.clock >= volt_next_request:
		request_pbit()
	if uses_emulator(Config.Mode.RESERVOIR) and not volt_pending and decisions.clock >= volt_next_request:
		request_reservoir()
	if behavior.mode == Config.Mode.LIVE_RESERVOIR and live_owner_id == get_instance_id() and not live_pending and not live_blocked and decisions.clock >= live_next_request:
		request_live()

	if uses_emulator(Config.Mode.SPIKING) and not volt_pending and decisions.clock >= volt_next_request and not decisions.spiking.fitting and not decisions.spiking.blocked:
		request_spiking()
	command = defense.tick(delta, self, command, bounds)
	if ranged_attack and not ranged_attack.models.trained:
		# Aiming calibration also stays mobile, without changing the AI selection.
		command = decisions.training_wander(delta)
		if position.x <= bounds.x and command < 0:
			command = 1
		if position.x >= bounds.y and command > 0:
			command = -1
		decisions.wander_command = command
		decisions.status += " / AIM TRAINING — WANDER"
	if ranged_attack and ranged_attack.windup > 0:
		command = 0 # Plant feet while preparing the locked ballistic launch.
		direction = signf(ranged_attack.target_point.x - global_position.x)
	if absf(command) > 0.01:
		direction = signf(command)
	behavior_label.text = decisions.status
	behavior_label.tooltip_text = volt_error
	velocity.x = command * behavior.speed
	velocity.y += 1500 * delta
	move_and_slide()
	if behavior.mode == Config.Mode.PBIT:
		update_pbit_label(command)
	if defense.device != Config.DefenseDevice.OFF:
		behavior_label.text += "\n" + defense.status
		behavior_label.tooltip_text += "\n" + defense.error
	var extra_label_height := behavior_label.text.count("\n") * 16
	behavior_label.position.y = sprite_offset_y - visual_height / 2 - 23 - extra_label_height
	if combat_label:
		combat_label.position.y = behavior_label.position.y - 19 if show_method_labels else sprite_offset_y - visual_height / 2 - 23
	update_rc_readout()
	if absf(player.position.x - position.x) < body_size.x / 2 + 12 and absf(player.position.y - position.y) < body_size.y / 2 + 21:
		if player.velocity.y > 100 and player.position.y < position.y - body_size.y / 2 - 6:
			player.velocity.y = -380
			take_hit()
		else:
			player.hurt(position.x, contact_damage, contact_knockback)
	animation_clock += delta
	animate_walk(delta, absf(get_real_velocity().x), not grounded_walk_only or is_on_floor())
	sprite.modulate = Color("ffbca3") if hit_invulnerability > 0 else Color("9ccaff") if defense.guarding() else art_tint
	queue_redraw()

func movement_bounds() -> Vector2:
	if has_ground_bounds and behavior.mode not in [Config.Mode.WANDER, Config.Mode.PBIT]:
		return ground_bounds
	return Vector2(left, right)

func update_pbit_label(command: float) -> void:
	# Show measured motion, not just the last successful network reply.
	var motion := "WAITING"
	if command != 0:
		if behavior.speed <= 0:
			motion = "SPEED IS ZERO"
		elif absf(get_real_velocity().x) < 1:
			motion = "BLOCKED"
		else:
			motion = "%s %d px/s" % ["RIGHT" if get_real_velocity().x > 0 else "LEFT", roundi(absf(get_real_velocity().x))]
	behavior_label.text = "%s\n#%d | %s" % [decisions.status, decisions.pbit_samples, motion]
	behavior_label.tooltip_text = volt_error

## Shared walk/idle animation for every enemy and follower.
## Moving: frames follow distance (planted feet), but never slower than MIN_STEP_RATE.
## Standing: a gentle breath that keeps the feet planted.
func animate_walk(delta: float, speed: float, grounded: bool) -> void:
	if walk_frame_order.is_empty(): # Default: every cell of the sheet, in order.
		for index in range(sheet_columns * sheet_rows):
			walk_frame_order.append(index)
	var frames := walk_frame_order
	var breath := 0.0
	if speed > 1 and grounded:
		walk_distance += speed * delta
		step_progress += maxf(speed * delta / maxf(walk_frame_distance, .1), MIN_STEP_RATE * delta)
		sprite.frame = frames[int(step_progress) % frames.size()]
		idle_clock = 0.0
	else:
		idle_clock += delta
		if not hold_walk_pose_when_stopped:
			sprite.frame = frames[0]
		breath = .016 * sin(idle_clock * 2.6)
	sprite.flip_h = (direction < 0) if art_faces_right else (direction > 0)
	sprite.scale = base_sprite_scale * Vector2(1 - breath * .5, 1 + breath)
	if sprite_frame_anchors.size() == sheet_columns * sheet_rows:
		align_sprite_frame() # Anchored on the planted sole, so the breath keeps the feet down.
	else:
		var frame_height: float = sprite.texture.get_height() / float(sheet_rows) * base_sprite_scale.y
		sprite.position.y = sprite_offset_y - frame_height * breath / 2

func align_sprite_frame() -> void:
	if sprite_frame_anchors.size() != sheet_columns * sheet_rows:
		return
	var frame_size := sprite.texture.get_size() / Vector2(sheet_columns, sheet_rows)
	var offset := (frame_size / 2 - sprite_frame_anchors[sprite.frame]) * sprite.scale
	sprite.position = Vector2(offset.x * (-1 if sprite.flip_h else 1), body_size.y / 2 + offset.y)

func take_hit(damage: int = 1) -> void:
	if dead or hit_invulnerability > 0 or damage <= 0:
		return
	# Guard softens a heavy blast; melee and stomps always inflict at least one HP.
	if defense.guarding():
		damage = maxi(1, damage - 1)
	health = maxi(0, health - damage)
	hit_invulnerability = .24
	if health <= 0:
		defeat()
	queue_redraw()

func defeat() -> void:
	if dead:
		return
	dead = true
	release_live()
	remove_from_group("enemies")
	defeated.emit()
	queue_free()

func _draw() -> void:
	if inspected:
		draw_line(Vector2(-12, body_size.y / 2 + 3), Vector2(12, body_size.y / 2 + 3), Color("65f5cb"), 2)
	# Only radioactive deer have a persistent fallout aura.
	if enemy_name == "Radioactive deer" and aura_strength > 0:
		draw_circle(Vector2(0, 0), visual_height / 2, Color(0.55, 0.95, 0.2, aura_strength + 0.035 * sin(animation_clock * 4)))
	draw_line(Vector2(-13, body_size.y / 2 + 1), Vector2(13, body_size.y / 2 + 1), Color("b3d56b"), 2)
	if max_health > 1:
		for i in range(max_health):
			draw_rect(Rect2(-max_health * 5 + i * 10, sprite_offset_y - visual_height / 2 - 4, 8, 3), Color("ff9474") if i < health else Color("493e3d"))
	draw_rc_trace()

## Bottom edge of the RC readout: above the head, or above any method/combat label shown there.
var rc_trace_bottom := 0.0

func update_rc_readout() -> void:
	var readout = decisions.rc_factory if behavior.mode == Config.Mode.RC_FACTORY else null
	rc_label.visible = show_rc_readout and readout != null
	if not rc_label.visible:
		return
	rc_trace_bottom = sprite_offset_y - visual_height / 2 - 8
	if show_method_labels:
		rc_trace_bottom = behavior_label.position.y - 4
	if combat_label:
		rc_trace_bottom = minf(rc_trace_bottom, combat_label.position.y - 4)
	rc_label.position = Vector2(-60, rc_trace_bottom - 27)
	if readout.ready and readout.hardware_ok():
		var peak := 0.0
		for value in readout.last_features:
			peak = maxf(peak, absf(value))
		rc_label.text = "RC%02d %s %+.0f%%  %.2f mA" % [readout.channel, readout.source, readout.motor * 100, peak / preload("res://scripts/rc_factory_readout.gd").R_SENSE * 1000]
		rc_label.modulate = Color("ffd293") if readout.source == "LIVE" else Color("d8f7ec")
	else:
		rc_label.text = "RC%02d → TRACKER" % readout.channel
		rc_label.modulate = Color("c9c3b4")

## Last window's sense current (24 nodes) and how far the current window has run.
func draw_rc_trace() -> void:
	if rc_label == null or not rc_label.visible:
		return
	var readout = decisions.rc_factory
	if readout == null or not readout.ready or not readout.hardware_ok():
		return
	var box := Rect2(-22, rc_trace_bottom - 12, 44, 10)
	draw_rect(box, Color(0, 0, 0, .45))
	var mid := box.position.y + box.size.y / 2
	draw_line(Vector2(box.position.x, mid), Vector2(box.end.x, mid), Color(1, 1, 1, .18), 1)
	var features: Array[float] = readout.last_features
	if features.size() > 1:
		var scale := 0.0
		for value in features:
			scale = maxf(scale, absf(value))
		var points := PackedVector2Array()
		for index in range(features.size()):
			var x: float = box.position.x + box.size.x * index / (features.size() - 1)
			points.append(Vector2(x, mid - (features[index] / maxf(scale, 1e-9)) * (box.size.y / 2 - 1)))
		# Amber: measured on the board. Teal: emulated.
		draw_polyline(points, Color("ffb454") if readout.source == "LIVE" else Color("65f5cb"), 1.2, true)
	var progress := clampf(readout.window_clock / maxf(readout.params.window_s, 1e-3), 0, 1)
	draw_line(Vector2(box.position.x, box.end.y + 1), Vector2(box.position.x + box.size.x * progress, box.end.y + 1), Color(1, 1, 1, .55), 1.5)

func set_rc_readout(enabled: bool) -> void:
	show_rc_readout = enabled

func set_method_labels(enabled: bool) -> void:
	show_method_labels = enabled
	if behavior_label:
		behavior_label.visible = enabled
	if ranged_attack:
		ranged_attack.update_cue()

func set_ai_mode(mode: int) -> void:
	if mode < -1 or mode > Config.Mode.AKD1500_BRAIN or dead:
		return
	release_live()
	var spin_index: int = behavior.nano_spin_index
	behavior = default_behavior.duplicate()
	behavior.nano_spin_index = spin_index
	if mode >= 0:
		behavior.mode = mode
	volt_generation += 1
	telemetry.clear()
	volt_error = ""
	volt_next_request = 0
	decisions.set_config(behavior)
	velocity.x = 0
	behavior_label.text = decisions.status

func set_live_fallback(mode: int) -> void:
	if mode not in [Config.Mode.RESERVOIR, Config.Mode.SPIKING]:
		return
	behavior = behavior.duplicate()
	behavior.live_fallback_mode = mode
	decisions.config = behavior

func uses_emulator(mode: int) -> bool:
	return behavior.mode == mode or (behavior.mode == Config.Mode.LIVE_RESERVOIR and behavior.live_fallback_mode == mode and decisions.live_using_fallback)

func set_defense_mode(mode: int) -> void:
	if dead or mode < -1 or mode > Config.DefenseDevice.MEMRISTOR_ARRAY:
		return
	defense.configure(behavior, default_behavior.defense_device if mode == -1 else mode)

func set_volt_preprocessing(enabled: bool) -> void:
	release_live()
	behavior = behavior.duplicate()
	behavior.volt_preprocessing = enabled
	volt_generation += 1
	telemetry.clear()
	volt_error = ""
	volt_next_request = 0
	decisions.set_config(behavior)

func request_processed_input() -> void:
	volt_pending = true
	volt_next_request = decisions.clock + maxf(0.1, behavior.hardware_interval)
	var generation := volt_generation
	var requested_at: float = decisions.clock
	var reply: Dictionary = await volt_client.process_data(behavior.volt_program, {
		"player_offset": player.position.x - position.x,
		"detection_range": behavior.detection_range,
	})
	volt_pending = false
	if dead or generation != volt_generation or decisions.clock - requested_at >= behavior.hardware_timeout:
		return
	var result = reply.get("result", {})
	var value = result.get("value") if result is Dictionary else null
	if reply.get("ok", false) and result is Dictionary and result.get("kind", "") == "scalar" and (value is float or value is int) and is_finite(value) and absf(value) <= 1:
		decisions.accept_processed_offset(float(value))
		volt_error = ""
	else:
		decisions.processed_at = -INF
		decisions.volt_status = "VOLT UNAVAILABLE"
		volt_error = str(reply.get("error", "Expected normalized scalar input"))

func set_pbit_parameters(field: float, beta: float, interval: float) -> void:
	if not is_finite(field) or not is_finite(beta) or not is_finite(interval):
		return
	behavior = behavior.duplicate()
	behavior.pbit_field = clampf(field, -4, 4)
	behavior.pbit_beta = clampf(beta, 0, 5)
	behavior.pbit_interval = clampf(interval, .1, 10)
	if behavior.mode == Config.Mode.PBIT:
		volt_generation += 1
		telemetry.clear()
		volt_error = ""
		volt_next_request = 0
		decisions.set_config(behavior)

func request_pbit() -> void:
	volt_pending = true
	var generation := volt_generation
	var startup: Dictionary = await volt_client.prepare_emulator()
	if dead or generation != volt_generation or behavior.mode != Config.Mode.PBIT:
		volt_pending = false
		return
	volt_next_request = decisions.clock + maxf(0.1, behavior.pbit_interval)
	if not startup.get("ok", false):
		volt_pending = false
		decisions.reject_pbit()
		volt_error = str(startup.get("error", "P-bit simulator failed to start"))
		return
	var requested_at: float = decisions.clock
	# Fresh seed per measurement; a seeded enemy reproduces its sequence of draws.
	var measurement_seed: int = decisions.rng.randi()
	var reply: Dictionary = await volt_client.execute_pipeline(
		{"program": "pbit_sample", "inputs": {"h": behavior.pbit_field, "beta": behavior.pbit_beta}},
		{"platform": "pbit", "execution": "emulated", "model": "independent_bits", "seed": measurement_seed,
			"parameters": {"gain_per_v": 5.0, "bias": 0.0, "output_voltage_v": 1.0}},
		{"program": "decode_pbit", "inputs": {}}, 2)
	volt_pending = false
	if dead or generation != volt_generation or behavior.mode != Config.Mode.PBIT:
		return
	if decisions.clock - requested_at >= behavior.hardware_timeout:
		decisions.reject_pbit()
		volt_error = "P-bit response expired"
		return
	var result = reply.get("result", {})
	var value = result.get("value") if result is Dictionary else null
	if reply.get("ok", false) and reply.get("execution") == "emulated" and result is Dictionary and result.get("kind") == "scalar" and (value is float or value is int) and decisions.accept_pbit(float(value)):
		telemetry.record(reply, behavior.pbit_field, decisions.clock)
		volt_error = ""
	else:
		decisions.reject_pbit()
		volt_error = str(reply.get("error", "Expected a p-bit measurement of -1 or +1"))

func retrain_reservoir() -> void:
	if dead or behavior.mode not in [Config.Mode.RESERVOIR, Config.Mode.SPIKING, Config.Mode.LIVE_RESERVOIR]:
		return
	release_live()
	live_blocked = false
	behavior = behavior.duplicate()
	behavior.reservoir_use_weights = false
	behavior.spiking_use_weights = false
	volt_generation += 1
	telemetry.clear()
	volt_error = ""
	volt_next_request = 0
	decisions.set_config(behavior)
	if behavior.mode == Config.Mode.LIVE_RESERVOIR:
		preload("res://scripts/live_readout.gd").clear_calibration()
		preload("res://scripts/rc_readout.gd").clear_rc_calibration()
		decisions.live_readout = decisions.live_readout.get_script().new(false)
	velocity.x = 0
	behavior_label.text = decisions.status

func request_reservoir() -> void:
	volt_pending = true
	var interval: float = clampf(behavior.reservoir_interval, 0.05, 0.5)
	volt_next_request = decisions.clock + interval
	var generation := volt_generation
	var requested_at: float = decisions.clock
	var reservoir = decisions.reservoir
	var input_sign: float = reservoir.stimulus(player.position.x - position.x, behavior)
	var reply: Dictionary = await volt_client.execute_pipeline(
		{"program": "memristor_stimulus", "inputs": {"input_sign": input_sign, "duration_s": interval}},
		{"platform": "memristor", "execution": "emulated", "model": "leaky_current", "seed": 42},
		{"program": "memristor_readout", "inputs": {}}, 16, reservoir.state)
	volt_pending = false
	if dead or generation != volt_generation or not uses_emulator(Config.Mode.RESERVOIR):
		return
	if decisions.clock - requested_at >= behavior.hardware_timeout:
		reservoir.fail("Memristor response expired")
	elif reservoir.accept(reply, input_sign):
		decisions.reservoir_measured_at = requested_at
		telemetry.record(reply, input_sign, decisions.clock)
	volt_error = reservoir.error

func live_eligible() -> bool:
	return not dead and not live_blocked and behavior.mode == Config.Mode.LIVE_RESERVOIR and player.active and position.distance_to(player.position) <= behavior.detection_range and absf(player.position.x - position.x) > behavior.stopping_distance

func live_can_hold() -> bool:
	if dead or live_blocked or behavior.mode != Config.Mode.LIVE_RESERVOIR or not player.active:
		return false
	# Calibration does not depend on the moving player's tracking eligibility.
	return not decisions.live_readout.ready or live_eligible()

func update_live_channel() -> void:
	if live_owner_id != 0:
		var owner = instance_from_id(live_owner_id)
		if not is_instance_valid(owner) or not owner.live_can_hold():
			if is_instance_valid(owner):
				owner.release_live()
			live_owner_id = 0
	if live_owner_id == 0:
		var nearest: Node = null
		var distance := INF
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if enemy.live_eligible():
				var candidate_distance: float = enemy.position.distance_to(player.position)
				if candidate_distance < distance:
					nearest = enemy
					distance = candidate_distance
		if nearest != null:
			live_owner_id = nearest.get_instance_id()
	decisions.live_owned = live_owner_id == get_instance_id() and not live_token.is_empty()
	decisions.live_status = "W1/CH1 OCCUPIED / WANDER" if live_owner_id != 0 and live_owner_id != get_instance_id() else "W1/CH1 FREE / WANDER"
	if live_owner_id == get_instance_id() and live_token.is_empty():
		decisions.live_status = "W1/CH1 WAIT / WANDER" if volt_error.is_empty() else "W1/CH1 RETRY / " + volt_error
	if live_blocked:
		decisions.live_status = "LIVE CHECK FAILED / WANDER"

func release_live() -> void:
	release_mem22()
	if live_owner_id == get_instance_id():
		live_owner_id = 0
	var previous_token := live_token
	var previous_key := live_key
	live_token = ""
	if decisions != null:
		decisions.live_owned = false
		# Keep calibration, but require a fresh measurement after reacquiring W1.
		decisions.live_readout.healthy = false
	if not previous_token.is_empty() and is_instance_valid(volt_client):
		volt_client.live_request("release", previous_key, previous_token)

func suspend_live() -> void:
	if behavior.mode in [Config.Mode.LIVE_RESERVOIR, Config.Mode.MEMRISTOR22]:
		volt_generation += 1
		release_live()

func request_live() -> void:
	live_pending = true
	live_next_request = decisions.clock + .15
	var generation := volt_generation
	if live_token.is_empty():
		live_key = "enemy-%d-generation-%d" % [get_instance_id(), generation]
		var claim: Dictionary = await volt_client.live_request("claim", live_key)
		if generation != volt_generation or behavior.mode != Config.Mode.LIVE_RESERVOIR or live_owner_id != get_instance_id():
			if claim.get("ok", false):
				volt_client.live_request("release", live_key, str(claim.get("token", "")))
			live_pending = false
			return
		if not claim.get("ok", false):
			volt_error = str(claim.get("error", "Channel occupied"))
			decisions.live_status = "W1/CH1 RETRY / " + volt_error
			live_next_request = decisions.clock + 1.0
			live_pending = false
			return
		live_token = str(claim["token"])
		volt_error = ""
		var wants_rc: bool = claim.get("profile", "pulse") == "led_rc"
		var is_rc: bool = decisions.live_readout.get_script() == preload("res://scripts/rc_readout.gd")
		if wants_rc != is_rc:
			decisions.live_readout = preload("res://scripts/rc_readout.gd").new() if wants_rc else preload("res://scripts/live_readout.gd").new()
		# Another enemy may have calibrated this same circuit since we spawned.
		if not decisions.live_readout.ready:
			decisions.live_readout.load_calibration()
	decisions.live_owned = true
	var readout = decisions.live_readout
	var feature: float = readout.stimulus(player.position.x - position.x, behavior)
	var requested_at: float = decisions.clock
	var reply: Dictionary = await volt_client.live_request("step", live_key, live_token, feature)
	live_pending = false
	if generation != volt_generation or behavior.mode != Config.Mode.LIVE_RESERVOIR or live_owner_id != get_instance_id():
		return
	if decisions.clock - requested_at >= behavior.live_request_timeout:
		readout.fail("Live request exceeded %.1f seconds" % behavior.live_request_timeout)
		release_live()
	elif not reply.get("ok", false):
		readout.fail(str(reply.get("error", "Live measurement unavailable")))
		release_live()
	elif not readout.accept(reply, feature, decisions.clock):
		live_blocked = true
		release_live()
	else:
		live_telemetry.record(reply, feature, decisions.clock)
	volt_error = readout.error
	behavior_label.tooltip_text = volt_error

const RC_LIVE_URL := "http://127.0.0.1:8771/live"
## Off: RC factory enemies run only on their calibrated emulators (EMU), never asking the board.
static var rc_live_enabled := true
var rc_live_pending := false
var rc_live_next_ms := 0
var rc_live_request_id := 0

## Post this enemy's live input to the MUX-RC live service and take any new real measurement.
## Without the service (not started, board busy) requests back off and the emulator keeps playing.
## SNN Nano brain: send this enemy's sense state to the Nano when no fresh hardware answer exists for it.
## One job at a time for all enemies (behaviour_brain.gd keeps the shared answers); needs Messenger sign-in.
func request_snn_brain() -> void:
	var brain = decisions.brain
	if brain == null or not brain.ready or brain.kind != "snn" or not BehaviourBrain.needs_live(brain.state):
		return
	var messenger := get_node_or_null("/root/MessengerConnection")
	if messenger == null or not messenger.connected:
		BehaviourBrain.live_status = "SIGN IN FOR LIVE"
		return
	BehaviourBrain.measure(messenger, brain.state)

func request_rc_live() -> void:
	var readout = decisions.rc_factory
	if not rc_live_enabled or rc_live_pending or readout == null or not readout.ready or Time.get_ticks_msec() < rc_live_next_ms:
		return
	var messenger := get_node_or_null("/root/MessengerConnection")
	var via_messenger := OS.has_feature("web")  # the browser cannot reach 127.0.0.1 of the bench PC
	if via_messenger and (messenger == null or not messenger.connected):
		return  # Not signed in: the emulators play.
	rc_live_pending = true
	rc_live_next_ms = Time.get_ticks_msec() + 150
	rc_live_request_id += 1
	var feature := clampf((player.position.x - position.x) / maxf(1, behavior.detection_range), -1, 1)
	var request := {"request_id": rc_live_request_id, "action": "input", "channel": readout.channel, "feature": feature}
	var data = null
	if via_messenger:
		# Batched: leave the newest input, take the newest board reply (no request per enemy).
		messenger.rc_live_input(readout.channel, feature)
		data = messenger.rc_live_reply(readout.channel)
		if data == null and not messenger.rc_status.is_empty():
			data = {"ok": false, "profile": "mux_rc_accelerator", "error": messenger.rc_status}
		elif data == null:
			rc_live_pending = false
			return  # First batch still on its way.
	else:
		var http := HTTPRequest.new()
		http.timeout = 1.0
		add_child(http)
		if http.request(RC_LIVE_URL, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, JSON.stringify(request)) != OK:
			http.queue_free()
			rc_live_pending = false
			return
		var response: Array = await http.request_completed
		http.queue_free()
		data = JSON.parse_string(response[3].get_string_from_utf8()) if response[0] == HTTPRequest.RESULT_SUCCESS else null
	rc_live_pending = false
	if dead or behavior.mode != Config.Mode.RC_FACTORY or decisions.rc_factory != readout:
		return
	if not data is Dictionary or data.get("profile") != "mux_rc_accelerator" or not data.get("ok", false):
		# Service starting, board busy or refused (another player, no bench time): emulator only for now.
		rc_live_next_ms = Time.get_ticks_msec() + (1000 if via_messenger else 2000)
		if data is Dictionary and data.has("error"):
			behavior_label.tooltip_text = str(data.error)
		var scene := get_tree().current_scene
		if data == null and not via_messenger and scene != null and scene.has_method("ensure_rc_live_service"):
			scene.ensure_rc_live_service()  # e.g. it exited while the game sat paused.
		return
	var measurement = data.get("measurement")
	if measurement is Dictionary:
		var RCFactory = preload("res://scripts/rc_factory_readout.gd")
		RCFactory.hardware_health[readout.channel] = {"healthy": measurement.get("ok", false)}
		# Older than one hold period: the board is too far behind to steer this enemy.
		if measurement.get("ok", false) and float(measurement.get("age_s", INF)) < readout.LIVE_HOLD_S:
			readout.accept_live(measurement.get("features_v"), int(measurement.get("seq", 0)))

## Memristor device 22 on W2 / scope 2, measured through the vonNeuro Messenger.
## One physical reservoir: the nearest enemy in range owns it; the others track Francis.
static var mem22_owner_id := 0
static var mem22_request_id := int(Time.get_unix_time_from_system() * 1000) * 1000
var mem22_token := ""
var mem22_key := ""
var mem22_pending := false
var mem22_next_request := 0.0

func mem22_eligible() -> bool:
	return not dead and behavior.mode == Config.Mode.MEMRISTOR22 and player.active and position.distance_to(player.position) <= behavior.detection_range

func update_mem22_channel() -> void:
	if mem22_owner_id != 0:
		var owner = instance_from_id(mem22_owner_id)
		if not is_instance_valid(owner) or not owner.mem22_eligible():
			if is_instance_valid(owner):
				owner.release_mem22()
			mem22_owner_id = 0
	if mem22_owner_id == 0:
		var nearest: Node = null
		var distance := INF
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if enemy.has_method("mem22_eligible") and enemy.mem22_eligible():
				var candidate: float = enemy.position.distance_to(player.position)
				if candidate < distance:
					nearest = enemy
					distance = candidate
		if nearest != null:
			mem22_owner_id = nearest.get_instance_id()
	decisions.mem22_owned = mem22_owner_id == get_instance_id() and not mem22_token.is_empty()
	if mem22_owner_id != get_instance_id():
		decisions.mem22_status = "MEM22 IN USE" if mem22_owner_id != 0 else "MEM22 OUT OF RANGE"

func mem22_pins() -> Array:
	var messenger := get_node_or_null("/root/MessengerConnection")
	if messenger:
		for item in messenger.hardware:
			if item.get("id") == "memristor-d22" and item.get("pins") is Array:
				return item.pins
	return [2, 10]

func next_mem22_id() -> int:
	mem22_request_id += 1
	return mem22_request_id

func release_mem22() -> void:
	if mem22_owner_id == get_instance_id():
		mem22_owner_id = 0
	if decisions != null:
		decisions.mem22_owned = false
	var token := mem22_token
	mem22_token = ""
	var messenger := get_node_or_null("/root/MessengerConnection")
	if not token.is_empty() and messenger and messenger.connected:
		messenger.live_request("memristor22", {"request_id": next_mem22_id(), "owner": mem22_key, "token": token,
			"action": "release", "pins": mem22_pins()})

func request_mem22() -> void:
	var messenger := get_node_or_null("/root/MessengerConnection")
	if messenger == null or not messenger.connected:
		decisions.mem22_status = "MEM22 SIGN IN TO MESSENGER"
		mem22_next_request = decisions.clock + 1.0
		return
	if not decisions.mem22_readout.ready:
		decisions.mem22_status = "MEM22 NO TRAINED MODEL"
		mem22_next_request = decisions.clock + 5.0
		return
	mem22_pending = true
	mem22_next_request = decisions.clock + .25
	var generation := volt_generation
	var pins := mem22_pins()
	if mem22_token.is_empty():
		mem22_key = "enemy-%d-generation-%d" % [get_instance_id(), generation]
		var claim: Dictionary = await messenger.live_request("memristor22", {"request_id": next_mem22_id(),
			"owner": mem22_key, "action": "claim", "pins": pins})
		if generation != volt_generation or behavior.mode != Config.Mode.MEMRISTOR22 or mem22_owner_id != get_instance_id():
			if claim.get("ok", false):
				messenger.live_request("memristor22", {"request_id": next_mem22_id(), "owner": mem22_key,
					"token": str(claim.get("token", "")), "action": "release", "pins": pins})
			mem22_pending = false
			return
		if not claim.get("ok", false):
			decisions.mem22_status = "MEM22 " + str(claim.get("error", "unavailable")).left(60)
			mem22_next_request = decisions.clock + 2.0
			mem22_pending = false
			return
		mem22_token = str(claim.get("token", ""))
	# Same scaling as the training run: Francis 600 px away is a full-scale input.
	var feature := clampf((player.position.x - position.x) / 600.0, -1, 1)
	var reply: Dictionary = await messenger.live_request("memristor22", {"request_id": next_mem22_id(), "owner": mem22_key,
		"token": mem22_token, "action": "step", "pins": pins, "rc_feature": 0.0, "mem_feature": feature, "reservoir": true})
	mem22_pending = false
	if generation != volt_generation or behavior.mode != Config.Mode.MEMRISTOR22 or mem22_owner_id != get_instance_id():
		return
	if reply.get("ok", false) and decisions.mem22_readout.accept(reply):
		decisions.mem22_measured_at = decisions.clock
		decisions.mem22_status = "MEM22 LIVE"
	elif reply.get("retry", false):
		# Another job holds the shared Studio; keep our session and try again shortly.
		decisions.mem22_status = "MEM22 QUEUED"
		mem22_next_request = decisions.clock + .2
	else:
		decisions.mem22_status = "MEM22 " + str(reply.get("error", "measurement rejected")).left(60)
		mem22_next_request = decisions.clock + 2.0
		release_mem22()

func _exit_tree() -> void:
	# The server lease also recovers the channel if a client vanishes mid-request.
	if live_owner_id == get_instance_id():
		live_owner_id = 0
	if mem22_owner_id == get_instance_id():
		mem22_owner_id = 0

func request_spiking() -> void:
	volt_pending = true
	volt_next_request = decisions.clock + 0.1
	var generation := volt_generation
	var readout = decisions.spiking
	if not readout.healthy:
		readout.status = "SNN STARTING SIMULATOR"
	var startup: Dictionary = await volt_client.prepare_emulator()
	if dead or generation != volt_generation or not uses_emulator(Config.Mode.SPIKING):
		volt_pending = false
		return
	if not startup.get("ok", false):
		volt_pending = false
		readout.fail(str(startup.get("error", "Local simulator could not start")))
		readout.status = "SNN SIMULATOR NOT RUNNING"
		volt_error = readout.error
		return
	var requested_at: float = decisions.clock
	var drive: float = readout.stimulus(player.position.x - position.x, behavior)
	var reply: Dictionary = await volt_client.execute_pipeline(
		{"program": "spiking_stimulus", "inputs": {"input_sign": drive, "duration_s": 0.1}},
		{"platform": "spiking", "execution": "emulated", "model": "lif_reservoir", "seed": behavior.spiking_seed},
		{"program": "spiking_readout", "inputs": {}}, 100, readout.state)
	volt_pending = false
	if dead or generation != volt_generation or not uses_emulator(Config.Mode.SPIKING):
		return
	if decisions.clock - requested_at >= behavior.hardware_timeout:
		readout.fail("SNN response expired")
	elif readout.accept(reply, drive):
		decisions.spiking_measured_at = requested_at
		telemetry.record(reply, drive, decisions.clock)
	volt_error = readout.error
