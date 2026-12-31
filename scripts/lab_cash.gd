extends Node2D
## Dropped notes stay in the world. Only the completed exit banks their value.
var value := 10
var velocity := Vector2(20, -100)
var settled := false
var collected := false

func _ready() -> void:
	add_to_group("lab_cash")
	z_index = 2

func _physics_process(delta: float) -> void:
	if settled or collected or not get_parent().player.active:
		return
	velocity.y += 480 * delta
	position += velocity * delta
	rotation += delta * 2
	if position.y >= 543:
		position.y = 543
		rotation = -.12
		settled = true

func bank() -> int:
	if collected:
		return 0
	collected = true
	queue_free()
	return value

func _draw() -> void:
	draw_rect(Rect2(-13, -6, 26, 12), Color("395941"))
	draw_rect(Rect2(-12, -5, 24, 10), Color("b9d899"), false, 1)
	draw_circle(Vector2.ZERO, 3, Color("7eaa72"))
	draw_line(Vector2(-8, -2), Vector2(-5, -2), Color("e0e6b9"), 1)
	draw_line(Vector2(5, 2), Vector2(8, 2), Color("e0e6b9"), 1)
