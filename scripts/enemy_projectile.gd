extends Node2D
## Swept collisions prevent fast shots tunnelling through Francis or cover.
var kind := "paper"
var player: CharacterBody2D
var velocity := Vector2.ZERO
var gravity := preload("res://scripts/ballistic_aim.gd").GRAVITY
var age := 0.0
var spent := false
var splash := 0.0

func _ready() -> void:
	add_to_group("enemy_projectiles")
	z_index = 4

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or not player.active:
		queue_free()
		return
	if spent:
		splash -= delta
		if splash <= 0:
			queue_free()
		queue_redraw()
		return
	age += delta
	if age > 3.0:
		queue_free()
		return
	var start := global_position
	var endpoint := start + velocity * delta + Vector2(0, .5 * gravity * delta * delta)
	velocity.y += gravity * delta
	var query := PhysicsRayQueryParameters2D.create(start, endpoint, 1 | 2)
	query.hit_from_inside = true
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position = endpoint
	else:
		global_position = hit.position
		spent = true
		splash = .18
		if hit.collider == player:
			player.hurt(start.x, 1, 220.0)
	queue_redraw()

func _draw() -> void:
	if spent:
		var fade := splash / .18
		for i in range(7):
			var offset := Vector2.from_angle(i * TAU / 7) * (1 - fade) * 18
			draw_circle(offset, 2.5, Color(.65, 1, .2, fade))
		return
	var trail := -velocity.normalized()
	for i in range(1, 4):
		draw_circle(trail * i * 7, 5.0 - i, Color(.6, 1, .2, .25 - i * .05))
	draw_circle(Vector2.ZERO, 13, Color(.65, 1, .1, .13))
	if kind == "paper":
		draw_set_transform(Vector2.ZERO, age * 9)
		draw_colored_polygon(PackedVector2Array([Vector2(-7, -9), Vector2(6, -8), Vector2(8, 5), Vector2(3, 4), Vector2(1, 9), Vector2(-7, 8)]), Color("d9e99b"))
		for y in [-5, -1, 3]:
			draw_line(Vector2(-4, y), Vector2(4, y), Color("557743"), 1)
		draw_set_transform(Vector2.ZERO)
	else:
		draw_circle(Vector2.ZERO, 7, Color("87cb31"))
		draw_circle(Vector2(-2, -2), 3, Color("d6ff84"))
