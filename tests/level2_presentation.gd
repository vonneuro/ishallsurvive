extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		failures += 1
		push_error(description)

func run() -> void:
	change_scene_to_file("res://levels/level2.tscn")
	for frame_index in range(8):
		await process_frame
	var level = current_scene
	var posters := 0
	for child in level.get_children():
		if child is Sprite2D and child.name.begins_with("FacadePoster_") and child.texture != null:
			posters += 1
	check(level.level_id() == 2, "Level 2 scene loads independently")
	check(posters >= 6, "Imported poster art is mounted across Level 2 facades")
	check(level.player.powered_up and level.total == 8, "Powered Francis and expanded enemy roster are active")
	print("Level 2 presentation checks complete: %d failures" % failures)
	quit(1 if failures else 0)