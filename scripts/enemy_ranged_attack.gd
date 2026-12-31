extends Node2D
## Local combat is independent of the selected pursuit / emulation device.
const WINDUP := .65
const MIN_RANGE := 120.0
const MAX_RANGE := 520.0
var kind := "paper"
var cooldown := 0.0
var windup := 0.0
var target_point := Vector2.ZERO
var enemy: CharacterBody2D
var cue: Label
const Aim = preload("res://scripts/ballistic_aim.gd")
var models: Node
var unit_count := 2
var plan: Dictionary = {}
var last_launch: Dictionary = {}
var status := "AIM TRAINING"
var model_generation := 0

func _ready() -> void:
	enemy = get_parent()
	models = enemy.get_parent().aiming_models
	unit_count = enemy.behavior.aiming_units
	model_generation = models.generation
	cooldown = 1.0 + (enemy.debug_id % 4) * .45
	z_index = 4
	cue = Label.new()
	cue.text = "PAPER!" if kind == "paper" else "SPIT!"
	cue.position = Vector2(-45, enemy.body_size.y / 2 + 4)
	cue.size.x = 90
	cue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cue.add_theme_font_size_override("font_size", 13)
	cue.add_theme_color_override("font_color", Color("dfff72"))
	cue.add_theme_color_override("font_shadow_color", Color.BLACK)
	cue.add_theme_constant_override("shadow_offset_x", 1)
	cue.add_theme_constant_override("shadow_offset_y", 1)
	cue.hide()
	add_child(cue)

func launch_origin() -> Vector2:
	return enemy.global_position + Vector2(0, -enemy.body_size.y * .28)

func set_units(count: int) -> void:
	unit_count = clampi(count, 1, 4)
	windup = 0
	plan.clear()
	status = "AIM RECONFIGURED"
	cue.hide()
	queue_redraw()

func choose_plan(offset: Vector2, motion: Vector2) -> Dictionary:
	for candidate in models.candidates(offset, motion, unit_count):
		if Aim.arc_clear(get_world_2d().direct_space_state, launch_origin(), candidate.velocity, candidate.time):
			return candidate
	return {}

func _physics_process(delta: float) -> void:
	if enemy.dead or not is_instance_valid(enemy.player) or not enemy.player.active:
		windup = 0
		cue.hide()
		queue_redraw()
		return
	if model_generation != models.generation:
		model_generation = models.generation
		set_units(unit_count)
	if not models.trained:
		status = models.status
		update_cue()
		return
	cooldown = maxf(0, cooldown - delta)
	if enemy.hit_invulnerability > 0:
		windup = 0
		plan.clear()
		cooldown = maxf(cooldown, 1.0)
		status = "AIM INTERRUPTED"
	elif windup > 0:
		windup = maxf(0, windup - delta)
		if windup == 0:
			if not plan.is_empty() and Aim.arc_clear(get_world_2d().direct_space_state, launch_origin(), plan.velocity, plan.time):
				var projectile := preload("res://scripts/enemy_projectile.gd").new()
				projectile.kind = kind
				projectile.player = enemy.player
				projectile.position = enemy.get_parent().to_local(launch_origin())
				projectile.velocity = plan.velocity
				enemy.get_parent().add_child(projectile)
				last_launch = plan.duplicate()
				status = "AIM FIRED / UNIT %d" % plan.unit
			else:
				status = "AIM BLOCKED"
			plan.clear()
			cooldown = 3.2 if kind == "paper" else 3.8
	elif cooldown == 0:
		var offset: Vector2 = enemy.player.global_position - launch_origin()
		if absf(offset.x) >= MIN_RANGE and offset.length() <= MAX_RANGE and absf(offset.y) <= 220:
			var motion: Vector2 = enemy.player.velocity
			if enemy.player.is_on_floor():
				motion.y = 0
			# Predict through the warning, then lock the sampled motion and launch.
			target_point = enemy.player.global_position + motion * WINDUP
			plan = choose_plan(target_point - launch_origin(), motion)
			if not plan.is_empty():
				windup = WINDUP
				status = "AIM LOCK / UNIT %d OF %d" % [plan.unit, unit_count]
			else:
				status = "AIM NO CLEAR ARC"
				cooldown = .25 # Bound terrain probes when a target remains in cover.
		else:
			status = "AIM OUT OF RANGE"
	update_cue()
	queue_redraw()

func update_cue() -> void:
	if cue == null:
		return
	if not models.trained:
		cue.text = status
		cue.visible = enemy.show_method_labels and enemy.global_position.distance_to(enemy.player.global_position) < MAX_RANGE
	else:
		cue.text = "PAPER!" if kind == "paper" else "SPIT!"
		if enemy.show_method_labels:
			cue.text += " U%d" % plan.get("unit", 0)
		cue.visible = windup > 0

func _draw() -> void:
	if windup <= 0 or not is_instance_valid(enemy):
		return
	var facing := signf(target_point.x - enemy.global_position.x)
	var hand := Vector2(facing * 19, -enemy.body_size.y * .28)
	var progress := 1.0 - windup / WINDUP
	if kind == "paper":
		draw_rect(Rect2(hand - Vector2(6, 8), Vector2(12, 16)), Color("dae6a1"))
		for line in range(3):
			draw_line(hand + Vector2(-3, -4 + line * 4), hand + Vector2(3, -4 + line * 4), Color("50713b"), 1)
	else:
		draw_circle(hand, 5 + progress * 3, Color("9eea3c"))
		draw_circle(hand + Vector2(-2, -2), 2, Color("eaff9c"))
