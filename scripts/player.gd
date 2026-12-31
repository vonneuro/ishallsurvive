extends CharacterBody2D

signal health_changed(value: int)
signal died

const SPEED := 285.0
const GRAVITY := 1500.0
# Clear the 110–125 px first-tier ledges with room to land on top.
const JUMP := -690.0
const MAX_HEALTH := 5
var health := MAX_HEALTH
var facing := 1.0
var invulnerable := 0.0
var attack_time := 0.0
var cooldown := 0.0
var swing_hits: Array[int] = []
var coyote := 0.0
var jump_buffer := 0.0
var active := true
var input_lock := 0.0
var powered_up := false
var has_shotgun := false
const BOOST_SECONDS := 8.0
const BOOST_MULTIPLIER := 1.35
const MAX_SHELLS := 36
# -1 keeps the introductory shotgun in level 6 unlimited.
var shotgun_shells := -1
var boost_remaining := 0.0
var shotgun: Node2D
var max_x := 3570.0
const FRANCIS = preload("res://assets/survive/francis-survivor.png")
const WALK = preload("res://assets/survive/francis-walk-v2.png")
const ARMED = preload("res://assets/survive/francis-shotgun-v2.png")
# The generated sheet has uneven row gutters. Atlas regions retain every boot
# without including pixels from the neighbouring row.
const ARMED_REGIONS := [Rect2(0, 0, 421, 430), Rect2(421, 0, 420, 430), Rect2(841, 0, 421, 430),
	Rect2(0, 430, 421, 406), Rect2(421, 430, 420, 406), Rect2(841, 430, 421, 406),
	Rect2(0, 836, 421, 410), Rect2(421, 836, 420, 410), Rect2(841, 836, 421, 410)]
const ARMED_FEET := [417.0, 417.0, 418.0, 394.0, 398.0, 394.0, 374.0, 379.0, 326.0]
const ARMED_SCALE := [54.0 / 382, 54.0 / 382, 54.0 / 382, 54.0 / 380, 54.0 / 381,
	54.0 / 377, 54.0 / 365, 54.0 / 366, 54.0 / 382]
const ARMED_HIPS := [216.0, 215.0, 220.0, 214.0, 220.0, 221.0, 198.0, 204.0, 217.0]
const ARMED_EYES := [Vector2(271, 111), Vector2(251, 113), Vector2(266, 113),
	Vector2(268, 96), Vector2(269, 99), Vector2(270, 96), Vector2(244, 98), Vector2(250, 102), Vector2(275, 104)]
const ARMED_MUZZLES := [Vector2(402, 148), Vector2(374, 149), Vector2(398, 149),
	Vector2(407, 116), Vector2(402, 116), Vector2(402, 116), Vector2(383, 118), Vector2(386, 121), Vector2(387, 125)]
var armed_textures: Array[AtlasTexture] = []
var armed_frame := 0
const STRIDE_PX := 112.0
const WALK_FEET := [493.0, 493.0, 493.0, 465.0, 465.0, 465.0]
const WALK_SCALE := [54.0 / 458, 54.0 / 456, 54.0 / 456, 54.0 / 445, 54.0 / 444, 54.0 / 445]
const WALK_HIPS := [294.0, 290.0, 290.0, 292.0, 285.0, 284.0]
const WALK_EYES := [Vector2(371, 119), Vector2(350, 119), Vector2(351, 119),
	Vector2(366, 101), Vector2(350, 102), Vector2(354, 101)]
var sprite: Sprite2D
var animation_clock := 0.0
var animation_state := "idle"
var stride_distance := 0.0
var last_step_distance := 0.0
# Align the boots in the existing sheet; its second row sits higher in its cells.
const FRAME_Y := [-8.0, -8.0, -7.7, -4.3, -5.1, -3.8, -6.0, -6.0, -6.0]
var implant_eye: Polygon2D
# Eye position in each frame, normalized to that frame's rectangle.
const EYE_UV := [Vector2(.708, .234), Vector2(.678, .242), Vector2(.707, .245),
	Vector2(.697, .245), Vector2(.688, .246), Vector2(.715, .247),
	Vector2(.641, .213), Vector2(.486, .270), Vector2(.472, .278)]

func _ready() -> void:
	for region in ARMED_REGIONS:
		var atlas := AtlasTexture.new()
		atlas.atlas = ARMED
		atlas.region = region
		armed_textures.append(atlas)
	sprite = Sprite2D.new()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.texture = FRANCIS
	sprite.hframes = 3
	sprite.vframes = 3
	sprite.scale = Vector2.ONE * (60.0 / (FRANCIS.get_height() / 3.0))
	sprite.position.y = -6
	add_child(sprite)
	if powered_up:
		implant_eye = Polygon2D.new()
		implant_eye.polygon = PackedVector2Array([Vector2(-1, -.6), Vector2(1, -.6), Vector2(1, .6), Vector2(-1, .6)])
		implant_eye.color = Color("e2a2ff")
		implant_eye.z_index = 1
		add_child(implant_eye)
		update_implant_eye()
	collision_layer = 2
	collision_mask = 1
	var shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(26, 42)
	shape.shape = rectangle
	add_child(shape)
	if has_shotgun:
		shotgun = preload("res://scripts/shotgun.gd").new()
		add_child(shotgun)

func _physics_process(delta: float) -> void:
	if not active:
		return
	invulnerable = maxf(0, invulnerable - delta)
	attack_time = maxf(0, attack_time - delta)
	cooldown = maxf(0, cooldown - delta)
	boost_remaining = maxf(0, boost_remaining - delta)
	input_lock = maxf(0, input_lock - delta)
	coyote = 0.12 if is_on_floor() else maxf(0, coyote - delta)
	jump_buffer = maxf(0, jump_buffer - delta)
	if input_lock == 0 and Input.is_action_just_pressed("jump"):
		jump_buffer = 0.12
	var direction := Input.get_axis("left", "right")
	var movement_speed := current_speed()
	velocity.x = move_toward(velocity.x, direction * movement_speed, 2100 * delta)
	if direction != 0:
		facing = signf(direction)
	velocity.y += GRAVITY * delta
	if jump_buffer > 0 and coyote > 0:
		velocity.y = JUMP
		jump_buffer = 0
		coyote = 0
	if Input.is_action_just_released("jump") and velocity.y < -220:
		velocity.y = -220
	if input_lock == 0 and Input.is_action_just_pressed("attack") and cooldown <= 0:
		attack_time = 0.16
		cooldown = 0.32
		swing_hits.clear()
	var previous_position := position
	move_and_slide()
	position.x = clampf(position.x, 16, max_x)
	last_step_distance = absf(position.x - previous_position.x)
	if input_lock == 0 and attack_time <= 0 and has_shotgun and Input.is_action_just_pressed("shoot"):
		shotgun.fire()
	if attack_time > 0:
		for enemy in get_tree().get_nodes_in_group("enemies"):
			var offset: Vector2 = enemy.global_position - global_position
			var reach := 108.0 if powered_up else 82.0
			if absf(offset.y) < enemy.body_size.y / 2 + 20 and offset.x * facing > -8 and offset.x * facing < reach and not swing_hits.has(enemy.get_instance_id()):
				swing_hits.append(enemy.get_instance_id())
				enemy.take_hit()
	if position.y > 820:
		health = 0
		health_changed.emit(health)
		active = false
		died.emit()
	update_animation(delta)
	queue_redraw()

func current_speed() -> float:
	return SPEED * (1.12 if powered_up else 1.0) * (BOOST_MULTIPLIER if boost_remaining > 0 else 1.0)

func collect_pickup(kind: String) -> bool:
	if not active or get_tree().paused:
		return false
	if kind == "neuromorph":
		boost_remaining = BOOST_SECONDS
		return true
	if kind == "family_neuromorph":
		return true
	if kind == "shells" and has_shotgun and shotgun_shells >= 0 and shotgun_shells < MAX_SHELLS:
		shotgun_shells = mini(MAX_SHELLS, shotgun_shells + 6)
		return true
	if kind == "health" and health < MAX_HEALTH:
		health = mini(MAX_HEALTH, health + 2)
		health_changed.emit(health)
		return true
	return false

func update_animation(delta: float) -> void:
	var state := "idle"
	if attack_time > 0:
		state = "attack"
	elif not is_on_floor():
		state = "jump"
	elif last_step_distance > 0.05:
		state = "walk"
	if state != animation_state:
		animation_clock = 0
		animation_state = state
	else:
		animation_clock += delta
	sprite.flip_h = facing < 0
	sprite.modulate.a = 0.35 if invulnerable > 0 and int(invulnerable * 14) % 2 == 0 else 1.0
	if has_shotgun and state != "attack":
		update_armed_pose(state)
		update_implant_eye()
		return
	var texture: Texture2D = WALK if state == "walk" else FRANCIS
	if sprite.texture != texture:
		sprite.frame = 0
		sprite.texture = texture
		sprite.hframes = 3
		sprite.vframes = 2 if state == "walk" else 3
	match state:
		"attack":
			sprite.frame = 7 if attack_time > 0.08 else 8
		"jump":
			sprite.frame = 6
		"walk":
			stride_distance = fmod(stride_distance + last_step_distance, STRIDE_PX)
			sprite.frame = int(stride_distance / (STRIDE_PX / 6))
		_:
			sprite.frame = int(animation_clock * 3) % 2
	if state == "walk":
		sprite.scale = Vector2.ONE * WALK_SCALE[sprite.frame]
		sprite.position = Vector2((256 - WALK_HIPS[sprite.frame]) * sprite.scale.x * facing,
			21 - (WALK_FEET[sprite.frame] - 256) * sprite.scale.y)
	else:
		sprite.scale = Vector2.ONE * (60.0 / (FRANCIS.get_height() / 3.0))
		sprite.position = Vector2(0, FRAME_Y[sprite.frame])
	update_implant_eye()

func update_armed_pose(state: String) -> void:
	if state == "walk":
		stride_distance = fmod(stride_distance + last_step_distance, STRIDE_PX)
		armed_frame = 2 + int(stride_distance / (STRIDE_PX / 6))
	elif state == "jump":
		armed_frame = 8
	else:
		armed_frame = int(animation_clock * 3) % 2
	sprite.frame = 0
	sprite.hframes = 1
	sprite.vframes = 1
	sprite.texture = armed_textures[armed_frame]
	sprite.scale = Vector2.ONE * ARMED_SCALE[armed_frame]
	var center: Vector2 = ARMED_REGIONS[armed_frame].size / 2
	var recoil: float = 5.0 * shotgun.flash / shotgun.FLASH_TIME if shotgun else 0.0
	sprite.position = Vector2((center.x - ARMED_HIPS[armed_frame]) * sprite.scale.x * facing - facing * recoil,
		21 - (ARMED_FEET[armed_frame] - center.y) * sprite.scale.y)

func using_armed_art() -> bool:
	return sprite.texture is AtlasTexture and has_shotgun

func muzzle_local() -> Vector2:
	var offset: Vector2 = (ARMED_MUZZLES[armed_frame] - ARMED_REGIONS[armed_frame].size / 2) * sprite.scale
	offset.x *= facing
	return sprite.position + offset

func update_implant_eye() -> void:
	if implant_eye:
		var offset: Vector2
		if using_armed_art():
			offset = (ARMED_EYES[armed_frame] - ARMED_REGIONS[armed_frame].size / 2) * sprite.scale
		elif animation_state == "walk":
			offset = (WALK_EYES[sprite.frame] - Vector2(256, 256)) * sprite.scale
		else:
			offset = (EYE_UV[sprite.frame] - Vector2(.5, .5)) * (FRANCIS.get_size() / 3.0) * sprite.scale
		offset.x *= facing
		implant_eye.position = sprite.position + offset
		implant_eye.modulate.a = sprite.modulate.a
		implant_eye.color = Color("aa82e5").lerp(Color("c9fff2"), neuromorph_charge())
		implant_eye.scale = Vector2.ONE * (1.0 + neuromorph_charge() * .9)
		implant_eye.visible = health > 0

func neuromorph_charge() -> float:
	return clampf(boost_remaining / BOOST_SECONDS, 0, 1) if powered_up and health > 0 else 0.0

func hurt(source_x: float, damage: int = 1, knockback: float = 310.0) -> void:
	if invulnerable > 0 or not active or damage <= 0:
		return
	health = maxi(0, health - damage)
	invulnerable = 1.1
	velocity = Vector2(knockback if position.x > source_x else -knockback, -240)
	health_changed.emit(health)
	if health <= 0:
		active = false
		died.emit()

func _draw() -> void:
	if boost_remaining > 0:
		for i in range(3):
			var trail_x := -facing * (20 + i * 9)
			draw_line(Vector2(trail_x, -12 + i * 9), Vector2(trail_x - facing * 12, -12 + i * 9), Color(.3, 1, .95, .65 - i * .15), 2, true)
	if powered_up and boost_remaining > 0 and attack_time > 0:
		draw_arc(Vector2(facing * 22, 0), 62, -1.2 if facing > 0 else PI - 1.2, 1.2 if facing > 0 else PI + 1.2, 18, Color("9affed"), 5, true)
	if powered_up and boost_remaining > 0:
		draw_arc(Vector2.ZERO, 39 + sin(Time.get_ticks_msec() * 0.004) * 2, 0, TAU, 32, Color(0.25, 1.0, 0.86, 0.2), 2, true)
