extends Node2D
## Rescue drone: flies a health kit to Francis on two RC coprocessors, one per axis.
## Each axis is an RC factory channel (rc_factory_readout.gd) with the drone model's readout, trained
## on recorded hardware features for the "arrive" task: full speed when far, braking as sqrt(distance)
## near the target, zero on it (Hardware/examples/drone_rc.py). The readouts give velocity commands;
## the airframe adds a little inertia. Without a qualified drone model it flies a software P-controller.
const RCFactory = preload("res://scripts/rc_factory_readout.gd")
const Config = preload("res://scripts/enemy_config.gd")
const MAX_SPEED := Vector2(270, 180)
const HOVER := Vector2(0, -125)       # hover point relative to Francis
# Offsets that map to a full-scale input. Small on purpose: far away just saturates (full speed),
# and the final approach then spans enough of the input range to beat the readout's ~0.1 error.
const RANGE := Vector2(240, 150)
const DROP_TOLERANCE := Vector2(36, 40)
const GIVE_UP_S := 14.0
var player: CharacterBody2D
var axes := {}                         # "x"/"y" -> RCFactory readout
var configs := {}
var velocity := Vector2.ZERO
var state := "inbound"
var clock := 0.0
var rotor := 0.0
var controller := "SOFTWARE"
var label: Label

func _ready() -> void:
	z_index = 5
	var model := RCFactory.drone_model()
	var chosen = model.get("axes")
	if chosen is Dictionary and chosen.has("x") and chosen.has("y"):
		for axis in ["x", "y"]:
			var readout = RCFactory.new(int(chosen[axis]), model)
			if not readout.ready:
				axes.clear()
				break
			axes[axis] = readout
			var config := Config.new()
			config.detection_range = RANGE.x if axis == "x" else RANGE.y
			configs[axis] = config
	if axes.size() == 2:
		controller = "RC%02d / RC%02d" % [axes.x.channel, axes.y.channel]
	label = Label.new()
	label.position = Vector2(-90, -48)
	label.size.x = 180
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", Color("ffd0d0"))
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(label)

func _physics_process(delta: float) -> void:
	clock += delta
	rotor += delta * 40
	if not is_instance_valid(player):
		queue_free()
		return
	var wanted := Vector2.ZERO
	if state == "leaving":
		wanted = Vector2(signf(position.x - player.position.x) * .5, -1) * MAX_SPEED
		if clock > 4.0:
			queue_free()
	else:
		var offset := player.position + HOVER - position
		wanted = command(offset, delta) * MAX_SPEED
		if absf(offset.x) < DROP_TOLERANCE.x and absf(offset.y) < DROP_TOLERANCE.y or clock > GIVE_UP_S:
			drop_kit()
	# Velocity commands through a short airframe lag.
	velocity = velocity.lerp(wanted, 1 - exp(-6 * delta))
	position += velocity * delta
	label.text = "RESCUE DRONE • %s%s" % [controller, "" if axes.is_empty() else " • " + axes.x.hardware_label()]
	queue_redraw()

## Per-axis velocity command in [-1, 1].
func command(offset: Vector2, delta: float) -> Vector2:
	if axes.size() == 2:
		return Vector2(axes.x.command(offset.x, configs.x, delta), axes.y.command(offset.y, configs.y, delta))
	return Vector2(clampf(offset.x / 160, -1, 1), clampf(offset.y / 110, -1, 1))

func drop_kit() -> void:
	state = "leaving"
	clock = 0.0
	var kit := preload("res://scripts/pickup.gd").new()
	kit.kind = "health"
	kit.player = player
	kit.position = position + Vector2(0, 20)
	get_parent().add_child(kit)
	# Fall to the first surface below (terrain is on collision layer 1).
	var space := get_world_2d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0, 900), 1))
	var floor_y: float = (hit.position.y - 18) if not hit.is_empty() else player.position.y
	var fall := kit.create_tween()
	fall.tween_property(kit, "position:y", get_parent().to_local(Vector2(0, floor_y)).y, .5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _draw() -> void:
	var body := Color("2b3a40")
	var accent := Color("ff6f6f")
	for side in [-1, 1]:
		var hub := Vector2(side * 24, -6)
		draw_line(Vector2(side * 8, 0), hub, body, 3)
		var blade := 14 * absf(cos(rotor + side))
		draw_line(hub - Vector2(blade, 0), hub + Vector2(blade, 0), Color("cfe3e8", .8), 2)
		draw_circle(hub, 3, body)
	draw_rect(Rect2(-12, -6, 24, 12), body)
	draw_rect(Rect2(-12, -6, 24, 12), accent, false, 1.5)
	draw_circle(Vector2(0, 0), 2.5, Color("9cffef") if int(clock * 4) % 2 == 0 else accent)
	if state != "leaving":
		draw_line(Vector2(-6, 6), Vector2(-6, 13), body, 1.5)
		draw_line(Vector2(6, 6), Vector2(6, 13), body, 1.5)
		draw_rect(Rect2(-9, 13, 18, 14), Color("eef2f0"))
		draw_rect(Rect2(-2, 15, 4, 10), Color("d63b3b"))
		draw_rect(Rect2(-6, 18, 12, 4), Color("d63b3b"))
