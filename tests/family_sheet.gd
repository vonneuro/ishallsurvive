extends SceneTree
## The family's sprite-sheet path, with a synthetic 4×2 sheet: frames are measured from their pixels
## (feet, torso centre, height), scaled to the person's height, mirrored and cross-faded in the cure.
## With no sheet on disk the drawn stand-in is used.
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func synthetic_sheet() -> ImageTexture:
	# 2048x1024, eight figures: a body column (torso centred at cell x 256) plus an arm reaching right.
	var image := Image.create(2048, 1024, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for row in range(2):
		for column in range(4):
			var origin := Vector2i(column * 512, row * 512)
			var top := 80 if row == 1 else 120                # changed (top row) is hunched: shorter
			image.fill_rect(Rect2i(origin + Vector2i(226, top), Vector2i(60, 450 - top)), Color(0.4, 0.8, 0.4) if row == 0 else Color(0.8, 0.5, 0.4))
			image.fill_rect(Rect2i(origin + Vector2i(286, 150), Vector2i(120 if row == 0 else 30, 18)), Color.WHITE)  # arm
	return ImageTexture.create_from_image(image)

func run() -> void:
	var Member = load("res://scripts/family_member.gd")
	var wife = Member.new()
	wife.role = "wife"
	wife.sheet = synthetic_sheet()
	root.add_child(wife)
	await process_frame
	check(wife.sheet != null and wife.frames_info.size() == 8, "A 4×2 sheet is measured into eight frames")
	var human: Dictionary = wife.frames_info[4]
	check(absf(human.region.size.y - 370) < 1 and absf(human.region.end.y - 1024 + 62) < 1, "Each frame's opaque box is found (feet at its bottom)")
	check(absf(human.anchor_x - (2048 * 0 + 256)) < 4, "The torso centre is the anchor, not the reaching arm (%.1f)" % human.anchor_x)
	var changed: Dictionary = wife.frames_info[0]
	check(absf(changed.anchor_x - 256) < 4 and changed.region.size.x > human.region.size.x, "The changed frames' longer claws do not shift the anchor")
	check(absf(wife.sheet_scale * 370 - wife.height()) < 0.5, "Scaled so she stands %d px tall" % wife.height())
	wife.player = CharacterBody2D.new()
	wife.player.set_meta("test", true)
	wife.state = wife.State.LEAVING
	wife.exit_x = wife.position.x - 500
	for i in range(30):
		await physics_frame
	check(wife.facing < 0 and wife.stride > 0, "Walking left mirrors the art and advances the walk frames")
	wife.state = wife.State.HUMAN
	wife.cure(0.2)
	for i in range(30):
		await process_frame
	check(wife.corruption == 0.0, "The cure cross-fades to the human row")
	var son = Member.new()
	son.role = "son"
	root.add_child(son)
	await process_frame
	check(son.sheet != null and son.frames_info.size() == 8, "The son's shipped 4×2 sheet loads into eight frames")
	var shipped_wife = Member.new()
	shipped_wife.role = "wife"
	root.add_child(shipped_wife)
	await process_frame
	check(shipped_wife.sheet != null and shipped_wife.frames_info.size() == 8, "The wife's shipped 4×2 sheet loads into eight frames")
	print("Family sheet checks: %d failures" % failures)
	quit(1 if failures else 0)
