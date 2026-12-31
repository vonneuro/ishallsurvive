extends "res://scripts/enemy.gd"
## Non-aggressive characters: local wandering, no pursuit or hardware requests.
const PEOPLE = preload("res://assets/survive/scientists-walk.png")
const HATS = preload("res://assets/survive/scientist-maga-walk.tres")
var outfit := 0 # lab coat, shirt/glasses, red MAGA cap
var cash_remaining := 40
var drop_timer := 2.0
var rest_timer := 0.0
var stroll_timer := 3.0

func _ready() -> void:
	manager_texture = HATS if outfit == 2 else PEOPLE
	sheet_columns = 2 if outfit == 2 else 4
	sheet_rows = 2
	visual_height = 76
	smooth_sprite = true
	# Whole source cells; planted sole anchors remove empty-margin jitter.
	sprite_frame_fill = 430.0 / (manager_texture.get_height() / 2.0)
	sprite_frame_anchors.assign([Vector2(287, 431), Vector2(254, 432), Vector2(232, 431), Vector2(197, 432),
		Vector2(276, 434), Vector2(251, 433), Vector2(225, 436), Vector2(202, 433)])
	if outfit == 2:
		sprite_frame_anchors.assign([Vector2(580, 449), Vector2(250, 449), Vector2(580, 431), Vector2(265, 431)])
	# Lab coat uses the top row, shirt/glasses the bottom row of the shared sheet.
	walk_frame_order.assign([4, 5, 6, 7] if outfit == 1 else [0, 1, 2, 3])
	walk_frame_distance = 10.0
	drop_timer += (debug_id % 4) * .6
	stroll_timer += (debug_id % 3) * .5
	direction = -1 if debug_id % 2 == 0 else 1
	super._ready()
	add_to_group("scientists")
	combat_label.text = "SCIENTIST • HARMLESS"
	combat_label.modulate = Color("b9d4c9")
	update_pose()

func _physics_process(delta: float) -> void:
	if dead or not player.active:
		return
	hit_invulnerability = maxf(0, hit_invulnerability - delta)
	drop_timer -= delta
	if drop_timer <= 0 and cash_remaining > 0:
		drop_cash(10)
		drop_timer = 4.0 + (debug_id % 3) * .7
	stroll_timer -= delta
	if stroll_timer <= 0:
		rest_timer = 1.1
		stroll_timer = 3.2 + (debug_id % 3) * .4
	rest_timer = maxf(0, rest_timer - delta)
	if position.x <= left:
		direction = 1
	elif position.x >= right:
		direction = -1
	velocity.x = direction * 38 if rest_timer == 0 else 0
	velocity.y += 1500 * delta
	move_and_slide()
	# Stomping is available, but ordinary overlap never hurts Francis.
	if absf(player.position.x - position.x) < body_size.x / 2 + 12 and absf(player.position.y - position.y) < body_size.y / 2 + 21:
		if player.velocity.y > 100 and player.position.y < position.y - body_size.y / 2 - 6:
			player.velocity.y = -380
			take_hit()
	animate_walk(delta, absf(get_real_velocity().x), is_on_floor())
	behavior_label.text = "WANDERING • NO ATTACK"
	queue_redraw()

func update_pose() -> void:
	animate_walk(0.0, 0.0, true)

func drop_cash(amount: int) -> void:
	var payment := mini(amount, cash_remaining)
	if payment <= 0:
		return
	cash_remaining -= payment
	get_parent().drop_cash(payment, position + Vector2(direction * 18, 4))

func defeat() -> void:
	if dead:
		return
	drop_cash(cash_remaining)
	super.defeat()

# Session AI and defense settings never turn these civilians into attackers.
func set_ai_mode(_mode: int) -> void:
	pass

func set_defense_mode(_mode: int) -> void:
	pass

func set_volt_preprocessing(_enabled: bool) -> void:
	pass

func retrain_reservoir() -> void:
	pass
