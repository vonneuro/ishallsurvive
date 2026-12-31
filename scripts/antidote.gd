extends Area2D
## The one dose of antidote the scientists left on the street: a glowing vial. Francis must find it
## before the house opens. Also drawn in flight when he throws it over his family.
signal collected

var player: CharacterBody2D
var taken := false
var clock := 0.0

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	z_index = 3
	var collider := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 18
	collider.shape = shape
	add_child(collider)
	var label := Label.new()
	label.text = "ANTIDOTE"
	label.position = Vector2(-55, -44)
	label.size.x = 110
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color("e6b8ff"))
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(label)

func _physics_process(delta: float) -> void:
	clock += delta
	queue_redraw()
	if taken or not is_instance_valid(player) or not player.active:
		return
	if overlaps_body(player):
		taken = true
		collected.emit()
		queue_free()

func _draw() -> void:
	draw_circle(Vector2.ZERO, 24 + sin(clock * 3) * 3, Color(0.85, 0.55, 1.0, 0.16))
	draw_vial(self, Vector2(0, sin(clock * 3) * 3), clock)

## A small stoppered flask with violet liquid; static so the thrown copy can use it too.
static func draw_vial(canvas: CanvasItem, at: Vector2, t: float) -> void:
	canvas.draw_rect(Rect2(at + Vector2(-4, -17), Vector2(8, 6)), Color("8a6a4a"))
	canvas.draw_rect(Rect2(at + Vector2(-3, -12), Vector2(6, 6)), Color("cfe3ea", 0.85))
	canvas.draw_circle(at + Vector2(0, 2), 10, Color("cfe3ea", 0.85))
	canvas.draw_circle(at + Vector2(0, 3), 8, Color("b46cff"))
	canvas.draw_circle(at + Vector2(-3, 0), 2.5, Color("f2dcff"))
	canvas.draw_circle(at + Vector2(3, 5 + sin(t * 5) * 1.5), 1.5, Color("f2dcff"))
