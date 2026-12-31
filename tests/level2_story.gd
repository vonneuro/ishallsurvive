extends SceneTree
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func settle() -> void:
	for i in range(5):
		await process_frame

func key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func capture(name: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await create_timer(.7).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/survive-" + name + ".png")

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await settle()
	current_scene.select_ai_mode(2)
	current_scene.finish(true)
	check(current_scene.next_level_button.text == "CONTINUE THE STORY", "Victory offers the story transition")
	current_scene.next_level_button.pressed.emit()
	await settle()
	var story = current_scene
	story.autoplay.button_pressed = false
	check(story.page == 0 and not paused and get_nodes_in_group("enemies").is_empty(), "Chapter starts on the family photograph with combat unloaded")
	check(story.artwork.texture.resource_path.ends_with("level2_1.png") and story.back_button.disabled, "First image is the photograph")
	var before: float = story.elapsed
	story._process(20)
	check(story.page == 0 and story.elapsed == before, "Auto-advance can be disabled to read at your own pace")
	await capture("story-1")
	key(KEY_SPACE)
	check(story.page == 1 and story.artwork.texture.resource_path.ends_with("level2_2.png"), "Space advances once to the family message")
	await capture("story-2")
	key(KEY_LEFT)
	check(story.page == 0, "Left arrow revisits the preceding panel")
	story.next_button.pressed.emit()
	key(KEY_ENTER)
	check(story.page == 2 and story.artwork.texture.resource_path.ends_with("level2_3.png") and story.next_button.text.contains("ENTER LEVEL 2"), "Neuromorph eye sequence is last, with the level entry button")
	await capture("story-3")
	check(story.next_button.get_global_rect().end.y <= root.get_visible_rect().size.y and story.artwork.size.y > 300, "Story images and navigation fit the game viewport")
	story.autoplay.button_pressed = true
	story._process(11)
	story.finish_story() # Double completion must not load two scenes.
	await create_timer(.6).timeout
	check(current_scene.level_id() == 2 and current_scene.player.powered_up and get_nodes_in_group("enemies").size() == 8, "Automatic completion enters powered-up Level 2 exactly once")
	check(current_scene.ai_selector.selected == 2 and get_nodes_in_group("enemies")[0].behavior.mode == 1, "Enemy AI preference survives the chapter break")
	check(current_scene.city_background.district == 2 and current_scene.player.implant_eye != null, "Level 2 uses the damaged district and visible eye upgrade")
	await capture("story-level2")
	current_scene.restart()
	await settle()
	check(current_scene.level_id() == 2 and current_scene.player.powered_up, "Restarting Level 2 keeps the upgrade without replaying the chapter")
	change_scene_to_file("res://levels/level2_story.tscn")
	await settle()
	story = current_scene
	story._process(8.1)
	check(story.page == 1, "Timed playback advances the first panel")
	story._process(9.1)
	check(story.page == 2, "Timed playback advances the second panel")
	story.show_page(0)
	key(KEY_ESCAPE)
	await create_timer(.6).timeout
	check(current_scene.level_id() == 2 and not paused and current_scene.player.powered_up, "Escape skips the whole story and grants the same upgrade")
	print("Level 2 story checks: %d failures" % failures)
	quit(1 if failures else 0)
