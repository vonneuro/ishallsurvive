extends AudioStreamPlayer
## One player across level reloads; load the long playlist off the main thread.
const TRACK := "res://assets/music/darksynth-detonate.mp3"
var gameplay_active := false
var loading := false
var music_enabled := true
var music_button: Button
var volume_percent := 60
var volume_down: Button
var volume_up: Button
var volume_label: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	volume_db = -16.0
	set_process(false)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	music_button = Button.new()
	music_button.name = "MusicToggle"
	music_button.focus_mode = Control.FOCUS_NONE
	music_button.add_theme_font_size_override("font_size", 14)
	layer.add_child(music_button)
	music_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	music_button.offset_left = -142
	music_button.offset_right = -16
	music_button.offset_top = 12
	music_button.offset_bottom = 44
	music_button.pressed.connect(func():
		set_music_enabled(not music_enabled)
		get_viewport().gui_release_focus())
	var volume_controls := HBoxContainer.new()
	layer.add_child(volume_controls)
	volume_controls.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	volume_controls.offset_left = -142
	volume_controls.offset_right = -16
	volume_controls.offset_top = 48
	volume_controls.offset_bottom = 72
	volume_controls.add_theme_constant_override("separation", 4)
	volume_down = volume_step_button(volume_controls, "−", -10)
	volume_label = Label.new()
	volume_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	volume_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	volume_label.add_theme_font_size_override("font_size", 13)
	volume_label.add_theme_color_override("font_color", Color("d4e8df"))
	volume_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	volume_controls.add_child(volume_label)
	volume_up = volume_step_button(volume_controls, "+", 10)
	set_music_volume(volume_percent)
	update_music_button()

func volume_step_button(parent: Control, caption: String, step: int) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(28, 24)
	button.add_theme_font_size_override("font_size", 14)
	button.focus_mode = Control.FOCUS_NONE
	button.tooltip_text = "Lower music volume" if step < 0 else "Raise music volume"
	button.pressed.connect(func(): set_music_volume(volume_percent + step))
	parent.add_child(button)
	return button

func set_music_volume(percent: int) -> void:
	volume_percent = clampi(percent, 0, 100)
	# Even perceived steps; 60% preserves the original -16 dB starting level.
	volume_db = -80.0 if volume_percent == 0 else lerpf(-40.0, 0.0, volume_percent / 100.0)
	volume_label.text = "%d%%" % volume_percent
	volume_down.disabled = volume_percent == 0
	volume_up.disabled = volume_percent == 100

func set_music_enabled(enabled: bool) -> void:
	music_enabled = enabled
	stream_paused = not enabled
	if enabled and gameplay_active:
		start_gameplay()
	update_music_button()

func update_music_button() -> void:
	music_button.text = "MUSIC: ON" if music_enabled else "MUSIC: OFF"
	music_button.tooltip_text = "Turn background music off" if music_enabled else "Turn background music on"

func start_gameplay() -> void:
	gameplay_active = true
	if not music_enabled:
		return
	if stream != null:
		if not playing:
			play()
		return
	if loading:
		return
	var error := ResourceLoader.load_threaded_request(TRACK, "AudioStreamMP3")
	if error != OK:
		push_warning("Could not load background music: %s" % error_string(error))
		return
	loading = true
	set_process(true)

func stop_gameplay() -> void:
	gameplay_active = false
	stop()

func _process(_delta: float) -> void:
	var status := ResourceLoader.load_threaded_get_status(TRACK)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	loading = false
	set_process(false)
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		push_warning("Background music failed to load")
		return
	var track := ResourceLoader.load_threaded_get(TRACK) as AudioStreamMP3
	if track == null:
		push_warning("Background music is not an MP3 stream")
		return
	track.loop = true
	stream = track
	if gameplay_active and music_enabled:
		play()
