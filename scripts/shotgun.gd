extends Node2D
## Five instantaneous pellets; the world and the first enemy stop each ray.
const RANGE := 360.0
const RECOVERY := .8
const FLASH_TIME := .09
const SPREAD := [-.12, -.06, 0.0, .06, .12]
var cooldown := 0.0
var flash := 0.0
var traces: Array[Vector2] = []
var shot_origin := Vector2.ZERO
var shot_facing := 1.0
var wielder: CharacterBody2D
var blast_audio: AudioStreamPlayer
var pump_audio: AudioStreamPlayer
var empty_audio: AudioStreamPlayer
var dry_time := 0.0
var shake := 0.0
var pump_played := true
var casings: Array = []
var melee_stow := 0.0

func hold_transform() -> Transform2D:
	var recoil := 5.0 * flash / FLASH_TIME
	var bob := sin(wielder.stride_distance / 112.0 * TAU * 2) * .45 if wielder.animation_state == "walk" else 0.0
	# Pull the stock to the rear hip and point the barrel down, clearing the fist.
	var origin := Vector2(2.0 - recoil - 18.0 * melee_stow, -11.0 + bob + 12.0 * melee_stow)
	return Transform2D(.65 * melee_stow - .08 * flash / FLASH_TIME, Vector2(wielder.facing, 1) * (1.0 - .25 * melee_stow), 0.0, Vector2(origin.x * wielder.facing, origin.y))

func _ready() -> void:
	wielder = get_parent()
	z_index = 2
	blast_audio = sound(preload("res://assets/audio/shotgun-blast.wav"), -7)
	pump_audio = sound(preload("res://assets/audio/shotgun-pump.wav"), -13)
	empty_audio = sound(preload("res://assets/audio/shotgun-empty.wav"), -12)

func sound(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var audio := AudioStreamPlayer.new()
	audio.stream = stream
	audio.volume_db = volume
	add_child(audio)
	return audio

func _physics_process(delta: float) -> void:
	z_index = -1 if wielder.attack_time > 0 else 2
	melee_stow = move_toward(melee_stow, 1.0 if wielder.attack_time > 0 else 0.0, delta * 30.0)
	if not wielder.active:
		flash = 0
		traces.clear()
		shake = 0
		casings.clear()
	else:
		dry_time = maxf(0, dry_time - delta)
		shake = maxf(0, shake - delta)
		cooldown = maxf(0, cooldown - delta)
		if not pump_played and cooldown <= RECOVERY - .16:
			pump_played = true
			pump_audio.play()
			casings.append({"pos": wielder.global_position + Vector2(8 * shot_facing, -7), "velocity": Vector2(-shot_facing * 85, -130), "age": 0.0})
		for casing in casings:
			casing.age += delta
			casing.velocity.y += 520 * delta
			casing.pos += casing.velocity * delta
		casings = casings.filter(func(casing): return casing.age < .65)
		flash = maxf(0, flash - delta)
		if flash == 0:
			traces.clear()
	var camera := get_viewport().get_camera_2d()
	if camera and camera.get_parent() == wielder:
		camera.offset = Vector2(sin(shake * 180), cos(shake * 130)) * 3.0 * shake / .16
	queue_redraw()

func fire() -> bool:
	if not wielder.active or not wielder.has_shotgun or get_tree().paused or cooldown > 0 or wielder.attack_time > 0:
		return false
	if wielder.shotgun_shells == 0:
		if dry_time <= 0:
			empty_audio.play()
			dry_time = .2
		return false
	if wielder.shotgun_shells > 0:
		wielder.shotgun_shells -= 1
	cooldown = RECOVERY
	flash = FLASH_TIME
	shake = .16
	pump_played = false
	blast_audio.play()
	shot_facing = wielder.facing
	# Start inside Francis, not at the barrel tip: a nearby wall must still block.
	shot_origin = wielder.global_position + Vector2(0, -4)
	traces.clear()
	var hits := {}
	for angle in SPREAD:
		var aim := Vector2(shot_facing * cos(angle), sin(angle))
		var endpoint := shot_origin + aim * RANGE
		var query := PhysicsRayQueryParameters2D.create(shot_origin, endpoint, 1 | 4, [wielder.get_rid()])
		query.hit_from_inside = true
		var result := get_world_2d().direct_space_state.intersect_ray(query)
		if not result.is_empty():
			endpoint = result.position
			var target: Node = result.collider
			if target.is_in_group("enemies"):
				var id := target.get_instance_id()
				if not hits.has(id):
					hits[id] = {"target": target, "pellets": 0, "distance": shot_origin.distance_to(endpoint)}
				hits[id].pellets += 1
		traces.append(endpoint)
	# Apply once per enemy, so its invulnerability does not discard later pellets.
	for hit in hits.values():
		var range_cap := 3 if hit.distance <= 140 else (2 if hit.distance <= 260 else 1)
		var damage := mini(range_cap, ceili(hit.pellets * .6))
		hit.target.take_hit(damage)
	queue_redraw()
	return true

func _draw() -> void:
	if not is_instance_valid(wielder):
		return
	for casing in casings:
		draw_set_transform(to_local(casing.pos), casing.age * 15)
		draw_rect(Rect2(-3, -1.5, 6, 3), Color("c58a48"))
		draw_rect(Rect2(1, -1.5, 2, 3), Color("ffe0a0"))
	draw_set_transform(Vector2.ZERO)
	if flash > 0:
		var alpha := flash / FLASH_TIME
		for endpoint in traces:
			draw_line(to_local(shot_origin), to_local(endpoint), Color(1, .77, .35, alpha * .7), 1.5, true)
			draw_circle(to_local(endpoint), 2, Color(1, .9, .6, alpha))
	if wielder.using_armed_art():
		if flash > 0:
			draw_set_transform(wielder.muzzle_local(), 0, Vector2(wielder.facing, 1))
			draw_circle(Vector2.ZERO, 16, Color(1, .6, .2, .14))
			draw_colored_polygon(PackedVector2Array([Vector2(0, -3), Vector2(13, -9), Vector2(9, -2), Vector2(20, 0), Vector2(9, 3), Vector2(14, 9), Vector2(0, 3)]), Color("ffcb69"))
			draw_circle(Vector2.ZERO, 3, Color("fff6d1"))
		draw_set_transform(Vector2.ZERO)
		return
	# Shotgun stock, receiver, barrel, hand and a moving pump; mirror with Francis.
	draw_set_transform_matrix(hold_transform())
	# Sleeves and two grips connect the weapon to the shoulders instead of floating.
	draw_line(Vector2(-9, -8), Vector2(3, 1), Color("352439"), 7, true)
	if melee_stow < .25:
		draw_line(Vector2(-2, -10), Vector2(22, 0), Color("49334b"), 6, true)
	draw_colored_polygon(PackedVector2Array([Vector2(-12, -7), Vector2(4, -5), Vector2(5, 0), Vector2(-13, 3)]), Color("5a362b"))
	draw_rect(Rect2(1, -8, 18, 7), Color("252b30"))
	draw_rect(Rect2(3, -7, 13, 2), Color("aab5b2"))
	draw_rect(Rect2(8, -4, 7, 3), Color("0b1013"))
	draw_arc(Vector2(3, 1), 4, 0, PI, 10, Color("737c78"), 2, true)
	draw_rect(Rect2(17, -8, 23, 4), Color("69747c"))
	draw_rect(Rect2(36, -10, 3, 2), Color("171b1d"))
	draw_line(Vector2(18, -8), Vector2(39, -8), Color("c0c9c9"), 1)
	var pump := sin(clampf((RECOVERY - cooldown - .12) / .5, 0, 1) * PI) * 5
	draw_rect(Rect2(19 - pump, -3, 10, 4), Color("926443"))
	for groove in range(4):
		draw_line(Vector2(20 + groove * 2 - pump, -3), Vector2(20 + groove * 2 - pump, 1), Color("48372b"), 1)
	if melee_stow < .25:
		draw_circle(Vector2(22 - pump, 1), 2.5, Color("d2aa82"))
	draw_circle(Vector2(4, 1), 2.5, Color("c59b78"))
	if flash > 0:
		draw_circle(Vector2(43, -5), 20 * flash / FLASH_TIME, Color(1, .6, .2, .14))
		draw_colored_polygon(PackedVector2Array([Vector2(40, -7), Vector2(53, -13), Vector2(49, -6), Vector2(60, -5), Vector2(49, -2), Vector2(54, 4), Vector2(40, -3)]), Color("ffcb69"))
		draw_circle(Vector2(43, -5), 3, Color("fff6d1"))
	draw_set_transform(Vector2.ZERO)
