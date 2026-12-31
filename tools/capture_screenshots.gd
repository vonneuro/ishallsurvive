extends SceneTree
## Screenshots of the title, every level, a story page and the pause menu, for the README.
##   godot --path . --script res://tools/capture_screenshots.gd -- --out <folder>
## Needs a window (not --headless). Francis is placed a little before the first enemy of each level.
var out := ""

func _initialize() -> void:
	ProjectSettings.set_setting("hardware/live/auto_start", false)
	var args := OS.get_cmdline_user_args()
	var at := args.find("--out")
	out = args[at + 1] if at >= 0 and at + 1 < args.size() else ProjectSettings.globalize_path("user://screenshots")
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	call_deferred("run")

func frames(count: int) -> void:
	for i in range(count):
		await process_frame

func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(out.path_join(name + ".png"))
	print("saved ", name)

func open(path: String) -> Node:
	change_scene_to_file(path)
	await frames(8)
	return current_scene

func run() -> void:
	root.get_node("BackgroundMusic").set_music_enabled(false)
	await open("res://menu.tscn")
	await frames(30)
	await shot("title")
	for level in range(0, 11):
		var path := "res://main.tscn" if level == 1 else "res://levels/level%d.tscn" % level
		var game := await open(path)
		var player = game.get("player")
		if player:
			player.invulnerable = 1000.0
			var ahead := []
			for enemy in get_nodes_in_group("enemies"):
				if enemy.position.x > player.position.x + 300:
					ahead.append(enemy)
			ahead.sort_custom(func(a, b): return a.position.x < b.position.x)
			if not ahead.is_empty():
				player.position = Vector2(ahead[0].position.x - 330, ahead[0].position.y - 40)
				player.velocity = Vector2.ZERO
		await frames(70)
		await shot("level%02d" % level)
		if level == 5 and game.has_method("toggle_pause"):
			game.toggle_pause()
			await frames(10)
			await shot("pause-menu")
			game.toggle_pause()
	await open("res://levels/level2_story.tscn")
	await frames(40)
	await shot("story")
	quit(0)
