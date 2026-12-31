extends Area2D
## Small, readable world icons. Collection happens once, by Francis only.
signal collected_by_player(kind: String)

var kind := "neuromorph"
var player: CharacterBody2D
var collected := false
var clock := 0.0

func _ready() -> void:
	add_to_group("pickups")
	collision_layer = 0
	collision_mask = 2
	z_index = 3
	var collider := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = 17
	collider.shape = shape
	add_child(collider)
	var label := Label.new()
	label.text = {"neuromorph": "NEUROMORPH", "family_neuromorph": "FAMILY NEUROMORPH", "health": "+2 HEALTH"}.get(kind, "+6 SHELLS")
	var label_width := 154.0 if kind == "family_neuromorph" else 110.0
	label.position = Vector2(-label_width / 2.0, -35)
	label.size.x = label_width
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", {"neuromorph": Color("95fff0"), "family_neuromorph": Color("e7c2ff"), "health": Color("ffb3b3")}.get(kind, Color("ffd293")))
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(label)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(player) or not player.active or collected:
		return
	clock += delta
	# Poll overlaps so a full ammo pack can be collected after firing nearby.
	if overlaps_body(player) and player.collect_pickup(kind):
		collected = true
		collected_by_player.emit(kind)
		queue_free()
	queue_redraw()

func _draw() -> void:
	var tint: Color = {"neuromorph": Color("66ffda"), "family_neuromorph": Color("dba6ff"), "health": Color("ff6f6f")}.get(kind, Color("ffc778"))
	draw_circle(Vector2.ZERO, 20 + sin(clock * 3) * 2, Color(tint, .12))
	draw_set_transform(Vector2(0, sin(clock * 3) * 3))
	if kind == "health":
		draw_health_kit(Vector2.ZERO)
	elif kind in ["neuromorph", "family_neuromorph"]:
		draw_rect(Rect2(-10, -10, 20, 20), Color("173f49"))
		draw_rect(Rect2(-10, -10, 20, 20), tint, false, 2)
		for pin in [-6, 0, 6]:
			for side in [-1, 1]:
				draw_line(Vector2(side * 10, pin), Vector2(side * 15, pin), tint, 2)
				draw_line(Vector2(pin, side * 10), Vector2(pin, side * 15), tint, 2)
		draw_polyline(PackedVector2Array([Vector2(-6, 2), Vector2(-2, 2), Vector2(0, -5), Vector2(3, 5), Vector2(6, -1)]), Color("ddfff5"), 2, true)
	else:
		for x in [-9, 0, 9]:
			draw_rect(Rect2(x - 3, -10, 7, 17), Color("a63d36"))
			draw_rect(Rect2(x - 3, 5, 7, 5), tint)
			draw_line(Vector2(x - 1, -8), Vector2(x - 1, 3), Color("ed8b64"), 1)
	draw_set_transform(Vector2.ZERO)

## A white case with a red cross; also drawn by the rescue drone while it carries one.
func draw_health_kit(at: Vector2) -> void:
	draw_rect(Rect2(at + Vector2(-11, -9), Vector2(22, 18)), Color("eef2f0"))
	draw_rect(Rect2(at + Vector2(-11, -9), Vector2(22, 18)), Color("7d8a86"), false, 1.5)
	draw_rect(Rect2(at + Vector2(-3, -6), Vector2(6, 12)), Color("d63b3b"))
	draw_rect(Rect2(at + Vector2(-6, -3), Vector2(12, 6)), Color("d63b3b"))
	draw_rect(Rect2(at + Vector2(-4, -12), Vector2(8, 3)), Color("7d8a86"))
