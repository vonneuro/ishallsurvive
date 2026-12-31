extends Node2D
## Francis's wife or son in the last level: changed by the radiation like the managers, and saved by
## the antidote. Not in the "enemies" group, so no punch or shell can hurt them; they can only be cured.
## `corruption` 1 is the monster, 0 is themselves.
##
## Art: a painted sprite sheet per person, assets/survive/family-<role>-walk.png (4 columns × 2 rows:
## top row changed, bottom row themselves; prompts beside it). Each frame's feet and torso centre are
## measured from its pixels, so any generated sheet in that layout lines up without hand anchors, and
## the cure cross-fades from the changed frames to the human ones. Until the sheets exist, a simple
## drawn figure stands in (draw_figure).
signal reached_exit

const SHEET_COLUMNS := 4
const SHEET_ROWS := 2
static var _measured := {}          # sheet path -> per-frame layout, measured once

enum State { WAITING, HUNTING, CURING, HUMAN, LEAVING, GONE }

var role := "wife"                 # "wife" or "son"
var player: CharacterBody2D
var state := State.WAITING
var corruption := 1.0
var facing := -1.0
var bounds := Vector2(0, 100000)   # x range inside the house
var exit_x := 0.0
var speed := 62.0
var contact_damage := 1
var contact_knockback := 380.0
var clock := 0.0
var stride := 0.0
var sheet: Texture2D               # loaded from sheet_path(), or set before _ready (tests)
var frames_info: Array = []        # per cell: {"region": Rect2, "anchor_x": float}
var sheet_scale := 1.0

func _ready() -> void:
	add_to_group("family")
	z_index = 2
	speed = 62.0 if role == "wife" else 84.0
	if sheet == null and ResourceLoader.exists(sheet_path()):
		sheet = load(sheet_path())
	if sheet != null and not measure_sheet():
		sheet = null
	if sheet != null:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR   # painted art, like the smooth enemy sprites

func sheet_path() -> String:
	return "res://assets/survive/family-%s-walk.png" % role

func height() -> float:
	return 92.0 if role == "wife" else 62.0

## Per frame: the opaque bounding box (feet = its bottom) and the torso's horizontal centre, from a
## band 35–60 % down the figure, so reaching arms or flying hair do not shift the anchor.
func measure_sheet() -> bool:
	var key := sheet.resource_path if not sheet.resource_path.is_empty() else str(sheet.get_instance_id())
	if not _measured.has(key):
		var image := sheet.get_image()
		if image == null:
			return false
		if image.is_compressed():
			image.decompress()
		var cell := Vector2i(int(image.get_width() / float(SHEET_COLUMNS)), int(image.get_height() / float(SHEET_ROWS)))
		var layout: Array = []
		for row in range(SHEET_ROWS):
			for column in range(SHEET_COLUMNS):
				var origin := Vector2i(column * cell.x, row * cell.y)
				var used := image.get_region(Rect2i(origin, cell)).get_used_rect()
				if used.size.y < 4:
					return false                                   # an empty cell: not this layout
				var sum := 0.0
				var count := 0
				for y in range(used.position.y + int(used.size.y * .35), used.position.y + int(used.size.y * .6), 3):
					for x in range(used.position.x, used.end.x, 3):
						if image.get_pixel(origin.x + x, origin.y + y).a > .5:
							sum += x
							count += 1
				var anchor := (sum / count) if count else used.position.x + used.size.x / 2.0
				layout.append({"region": Rect2(Vector2(origin + used.position), Vector2(used.size)), "anchor_x": float(origin.x) + anchor})
		_measured[key] = layout
	frames_info = _measured[key]
	# Scale so the human frames stand at this person's height in the game.
	var heights: Array = []
	for column in range(SHEET_COLUMNS):
		heights.append(frames_info[SHEET_COLUMNS + column].region.size.y)
	heights.sort()
	sheet_scale = height() / maxf(1.0, heights[int(heights.size() / 2.0)])
	return true

func _physics_process(delta: float) -> void:
	clock += delta
	match state:
		State.HUNTING:
			var dx: float = player.position.x - position.x
			facing = signf(dx) if absf(dx) > 4 else facing
			if absf(dx) > 26:
				var step := signf(dx) * speed * delta
				position.x = clampf(position.x + step, bounds.x, bounds.y)
				stride += absf(step)
			# Contact: they lash out, but Francis cannot hurt them back.
			if player.active and absf(dx) < 30 and absf(player.position.y - (position.y - height() / 2)) < height() / 2 + 24:
				player.hurt(position.x, contact_damage, contact_knockback)
		State.LEAVING:
			facing = signf(exit_x - position.x)
			position.x = move_toward(position.x, exit_x, 70.0 * delta)
			stride += 70.0 * delta
			if absf(position.x - exit_x) < 2:
				state = State.GONE
				reached_exit.emit()
	queue_redraw()

func start_hunting() -> void:
	if state == State.WAITING:
		state = State.HUNTING

## The antidote splashed over them: the change runs backwards over `seconds`.
func cure(seconds: float = 2.4) -> void:
	state = State.CURING
	var tween := create_tween()
	tween.tween_property(self, "corruption", 0.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func(): state = State.HUMAN)

func leave(to_x: float) -> void:
	exit_x = to_x
	state = State.LEAVING

func _draw() -> void:
	if sheet != null:
		draw_sheet()
	else:
		draw_figure()

func draw_sheet() -> void:
	var k := corruption
	if state == State.CURING:
		k = clampf(k + (sin(clock * 38.0) * 0.5 + 0.5) * corruption * 0.25, 0.0, 1.0)
	if k > 0.02:
		draw_circle(Vector2(0, -height() * 0.5), height() * 0.62, Color(0.45, 1.0, 0.45, (0.10 + 0.05 * sin(clock * 4.0)) * k))
	var walking := state in [State.HUNTING, State.LEAVING]
	var column := int(stride / (26.0 if role == "wife" else 20.0)) % SHEET_COLUMNS if walking else 0
	if k > 0.01:
		draw_frame(0, column, k)
	if k < 0.99:
		draw_frame(1, column, 1.0 - k)
	if state == State.CURING and corruption > 0.02:
		for i in range(8):
			var a := clock * 2.0 + i * TAU / 8
			draw_circle(Vector2(cos(a) * 34, -height() * 0.5 + sin(a) * height() * 0.42), 3, Color(0.85, 1.0, 0.95, 0.8 * corruption))

## One cell, feet on y = 0 and torso centred on x = 0, mirrored when walking left (art faces right).
func draw_frame(row: int, column: int, alpha: float) -> void:
	var info: Dictionary = frames_info[row * SHEET_COLUMNS + column]
	var region: Rect2 = info.region
	var size := region.size * sheet_scale
	var dest := Rect2(Vector2(-(info.anchor_x - region.position.x) * sheet_scale, -size.y), size)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(signf(facing) if facing != 0 else 1.0, 1.0))
	draw_texture_rect_region(sheet, dest, region, Color(1, 1, 1, alpha))
	draw_set_transform(Vector2.ZERO)

## Stand-in until the painted sheets exist.
func draw_figure() -> void:
	var c := corruption
	var s := 1.0 if role == "wife" else 0.68
	var f := facing
	var walking := state in [State.HUNTING, State.LEAVING]
	var swing := sin(stride * 0.09) * (7.0 if walking else 0.0)
	var flicker := 0.0
	if state == State.CURING:
		flicker = (sin(clock * 38.0) * 0.5 + 0.5) * c          # the change fights back while it fades
	var k := clampf(c + flicker * 0.25, 0.0, 1.0)
	var hunch := 12.0 * k
	var skin := Color("d9a37a").lerp(Color("86c46f"), k)
	var outline := Color("1c1411")
	var p := func(x: float, y: float) -> Vector2:   # local point: x forward along facing, feet at y = 0
		return Vector2(x * f * s, y * s)
	# Glow of the radiation around them.
	if k > 0.02:
		var pulse := 0.10 + 0.05 * sin(clock * 4.0)
		draw_circle(p.call(0, -46), 54 * s, Color(0.45, 1.0, 0.45, pulse * k))
	if state == State.CURING and c > 0.02:
		for i in range(8):
			var a := clock * 2.0 + i * TAU / 8
			draw_circle(p.call(cos(a) * 30, -46 + sin(a) * 34), 3 * s, Color(0.85, 1.0, 0.95, 0.8 * c))
	# Legs.
	var leg := Color("3a2a2a").lerp(Color("566a4c"), k)
	for side in [-1.0, 1.0]:
		var foot: Vector2 = p.call(side * 5 + swing * side, 0)
		var hip: Vector2 = p.call(side * 4 + hunch * 0.3, -30)
		draw_line(hip, foot, outline, 9 * s)
		draw_line(hip, foot, leg, 6 * s)
	# Body: a dress for the wife, shirt and shorts for the son.
	var top := -62.0 + hunch * 0.5
	if role == "wife":
		var dress := Color("8a3d4c").lerp(Color("4a2a35"), k)
		var hem := PackedVector2Array()
		hem.append(p.call(-11 + hunch, top))
		hem.append(p.call(11 + hunch, top))
		hem.append(p.call(17, -24))
		var teeth := 6
		for i in range(teeth + 1):           # the hem is torn while they are changed
			var x := 17.0 - 34.0 * i / teeth
			hem.append(p.call(x, -24 + (5.0 * k if i % 2 == 1 else 0.0)))
		draw_colored_polygon(hem, dress)
		draw_polyline(hem + PackedVector2Array([hem[0]]), outline, 2 * s)
	else:
		var shirt := Color("3d6f8f").lerp(Color("2f4a3c"), k)
		var shorts := Color("4b3a2a").lerp(Color("37352b"), k)
		var torso := PackedVector2Array([p.call(-10 + hunch, top), p.call(10 + hunch, top), p.call(12, -34), p.call(-12, -34)])
		draw_colored_polygon(torso, shirt)
		draw_colored_polygon(PackedVector2Array([p.call(-12, -34), p.call(12, -34), p.call(11, -24), p.call(-11, -24)]), shorts)
		draw_polyline(torso + PackedVector2Array([torso[0]]), outline, 2 * s)
	# Arms: hanging when human, reaching out with claws when changed.
	var shoulder: Vector2 = p.call(4 + hunch, top + 4)
	var reach := Vector2(lerpf(4, 26, k), lerpf(-32, -50, k) + hunch * 0.4)
	var hand: Vector2 = p.call(reach.x + hunch * 0.6 - swing * 0.4 * (1 - k), reach.y)
	draw_line(shoulder, hand, outline, 7 * s)
	draw_line(shoulder, hand, skin, 4.5 * s)
	var back_shoulder: Vector2 = p.call(-6 + hunch, top + 5)
	var back_hand: Vector2 = p.call(-6 + swing * 0.4, -34)
	draw_line(back_shoulder, back_hand, outline, 7 * s)
	draw_line(back_shoulder, back_hand, skin, 4.5 * s)
	if k > 0.15:
		for i in range(3):
			draw_line(hand, hand + Vector2(f * (5 + i * 1.5) * s, (i - 1) * 3 * s), Color("d8e6c2", k), 1.6 * s)
	# Head and hair.
	var head: Vector2 = p.call(hunch * 1.2, -72 + hunch * 0.7)
	var hair := Color("5b3a26").lerp(Color("4a5a40"), k)
	if role == "wife":
		var back := PackedVector2Array([head + p.call(-12, -6), head + p.call(6, -13), head + p.call(12, -4),
			head + p.call(-4, 24 + 6 * k), head + p.call(-16, 26 - 4 * k)])
		draw_colored_polygon(back, hair)
	draw_circle(head, 10.5 * s, outline)
	draw_circle(head, 9 * s, skin)
	var fringe := PackedVector2Array([head + p.call(-10, -2), head + p.call(-8, -10), head + p.call(4, -12), head + p.call(10, -6), head + p.call(2, -6)])
	if k > 0.3:                                      # wild, spiky hair while changed
		fringe = PackedVector2Array([head + p.call(-11, -1), head + p.call(-13, -13), head + p.call(-4, -9), head + p.call(-2, -18),
			head + p.call(4, -10), head + p.call(12, -15), head + p.call(10, -4)])
	draw_colored_polygon(fringe, hair)
	# Eyes: dark when human, red and glowing when changed.
	var eye := Color("2a1e18").lerp(Color("ff5a4a"), k)
	var eye_offset: Vector2 = p.call(5, -1)
	var eye_at := head + eye_offset
	if k > 0.2:
		draw_circle(eye_at, 5 * s, Color(1.0, 0.35, 0.3, 0.25 * k))
	draw_rect(Rect2(eye_at - Vector2(1.5, 1.5) * s, Vector2(3, 3) * s), eye)
	if k < 0.2 and state in [State.HUMAN, State.LEAVING]:
		draw_line(head + p.call(2, 5), head + p.call(6, 4), Color("8a4b3a"), 1.4 * s)   # a smile
