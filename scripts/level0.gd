extends "res://scripts/game.gd"
const INTRO := "This place… after all the good memories, only the bad ones remain."
const MANAGER_LINE := "You… leeches you were, leeches you became."
const SCIENTIST_LINE := "I used to be like you."
const ENDPOINT := "http://127.0.0.1:8768"
const PANEL_WIDTH := 620.0
var hardware_line: Label
var scientist: CharacterBody2D
var nano_toggle: CheckButton
var manager: CharacterBody2D
var pins := [6, 14]
var feedback_on := false
var pending := false
var generation := 0
var token := ""
var session_owner := ""
var request_id := 0
var clock_s := 0.0
var last_sample := -INF
var next_sample := 0.0
var bench_status: Label
var response_label: Label
var test_button: Button
var pin_selector: OptionButton
var response_plot: Control
var bench_panel: PanelContainer
var plot_button: Button
var dialogue: Label
var dialogue_queue: Array[String] = []
var dialogue_time := 0.0
var met_manager := false
var met_scientist := false
var physical_readout := preload("res://scripts/device23_readout.gd").new()
## Device 22 on W2 / scope 2, reached only through vonNeuro Messenger.
var device22_readout = preload("res://scripts/device23_readout.gd").device22()
const MEM22_FIXTURE := 3
## The bench as wired now: the MUX-RC board through the live board service (port 8771), the same one
## the other levels' RC-factory enemies use (in the browser: through vonNeuro Messenger).
## The older fixtures (8768/8769/8770, device 23/22 on fixed pins) belong to the previous wiring.
const BOARD_FIXTURE := 4
const RCFactory = preload("res://scripts/rc_factory_readout.gd")
const EnemyConfig = preload("res://scripts/enemy_config.gd")
var board_on := false
var board_status_at := 0.0
var fixture_chosen := false
var reservoir_toggle: CheckButton
var use_reservoir := false
var rc_enabled := true
var fixture := "memristor"
var bench_endpoint := ENDPOINT
var rc_readout := preload("res://scripts/rc_vector_readout.gd").new()
var session_via_messenger := false
var session_node_id := -1
var stream_job_id := -1
var last_mem_sample := -INF
var last_rc_sample := -INF
var mem_frame_id := -1
var rc_frame_id := -1
var rc_channel_toggle: CheckButton
var mem_channel_toggle: CheckButton
var fixture_selector: OptionButton

func _ready() -> void:
	super._ready()
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.get_parent() == self:
			if enemy.role == "memristor": scientist = enemy
			else: manager = enemy
	session_owner = "level0-%d" % get_instance_id()
	ai_scroll.hide()
	var layer := hud.get_parent()
	var panel := PanelContainer.new()
	bench_panel = panel
	panel.position = Vector2(18, 170)
	panel.size = Vector2(PANEL_WIDTH, 0)
	panel.theme = Theme.new()
	panel.theme.default_font_size = 12
	var style := StyleBoxFlat.new()
	style.bg_color = Color(.04, .09, .12, .88)
	style.border_color = Color("5c736d")
	style.set_border_width_all(1)
	style.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var title := Label.new()
	title.text = "LEVEL 0 · BENCH"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	hardware_line = Label.new()
	hardware_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hardware_line)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 2)
	details.visible = false
	var row := HBoxContainer.new()
	details.add_child(row)
	pin_selector = OptionButton.new()
	for pin in range(1, 9): pin_selector.add_item("Memristor %d–%d" % [pin, pin + 8])
	pin_selector.select(5)
	pin_selector.item_selected.connect(func(index: int):
		stop_test()
		pins = [index + 1, index + 9]
		bench_status.text = "Rewire while stopped; restart the bench service with pins %d–%d." % pins)
	row.add_child(pin_selector)
	reservoir_toggle = CheckButton.new()
	reservoir_toggle.text = "LEARNED CH2"
	reservoir_toggle.disabled = not physical_readout.ready
	use_reservoir = physical_readout.ready
	reservoir_toggle.set_pressed_no_signal(use_reservoir)
	reservoir_toggle.toggled.connect(func(enabled: bool):
		stop_test()
		use_reservoir = enabled
		response_label.text = (rc_readout.status if fixture == "rc" else mem_readout().status) if enabled else "Scalar response mode: host direction, measured speed")
	row.add_child(reservoir_toggle)
	test_button = Button.new()
	test_button.text = "START PHYSICAL TEST"
	test_button.pressed.connect(func():
		if feedback_on or board_on: stop_test()
		else: start_test())
	header.add_child(test_button)
	var details_button := Button.new()
	details_button.text = "▸ DETAILS"
	details_button.pressed.connect(func():
		details.visible = not details.visible
		details_button.text = "▾ DETAILS" if details.visible else "▸ DETAILS"
		bench_panel.size.y = 0)
	header.add_child(details_button)
	plot_button = Button.new()
	plot_button.text = "SHOW RESPONSES"
	plot_button.pressed.connect(func():
		response_plot.visible = not response_plot.visible
		plot_button.text = "HIDE RESPONSES" if response_plot.visible else "SHOW RESPONSES"
		bench_panel.size.y = 0)
	row.add_child(plot_button)
	var fixture_row := HBoxContainer.new()
	details.add_child(fixture_row)
	fixture_selector = OptionButton.new()
	fixture_selector.add_item("Memristor · W2 / CH2")
	fixture_selector.add_item("LED–RC · W1 / CH1")
	fixture_selector.add_item("Both · RC manager + memristor scientist")
	fixture_selector.add_item("Memristor device 22 · W2 / CH2 · vonNeuro Messenger")
	fixture_selector.add_item("MUX-RC board · RC coprocessors · live board service")
	for index in range(BOARD_FIXTURE):
		fixture_selector.set_item_text(index, fixture_selector.get_item_text(index) + " (previous wiring)")
	fixture_selector.item_selected.connect(func(index: int):
		fixture_chosen = true
		select_fixture(index))
	fixture_row.add_child(fixture_selector)
	var nano_row := HBoxContainer.new()
	details.add_child(nano_row)
	nano_toggle = CheckButton.new()
	nano_toggle.text = "NANO P-BIT CHARACTERS"
	nano_toggle.toggled.connect(set_nano_characters)
	nano_row.add_child(nano_toggle)
	var nano_button := Button.new()
	nano_button.text = "NANO SETTINGS"
	nano_button.pressed.connect(func(): get_node("/root/NanoSource").open_settings())
	nano_row.add_child(nano_button)
	rc_channel_toggle = CheckButton.new()
	rc_channel_toggle.text = "W1 / CH1 · RC 1 s"
	rc_channel_toggle.button_pressed = true
	rc_channel_toggle.hide()
	fixture_row.add_child(rc_channel_toggle)
	mem_channel_toggle = CheckButton.new()
	mem_channel_toggle.text = "W2 / CH2 · memristor 60 ms"
	mem_channel_toggle.button_pressed = true
	mem_channel_toggle.hide()
	fixture_row.add_child(mem_channel_toggle)
	var route_label := Label.new()
	route_label.text = "Select the physically connected fixture; each test uses its own isolated service."
	route_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	route_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_child(route_label)
	bench_status = Label.new()
	bench_status.text = "Software follow · test idle. RC: W1 / Scope 1. Device 23 pins 6–14: W2 / Scope 2."
	bench_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(bench_status)
	box.add_child(details)
	response_label = Label.new()
	response_label.text = physical_readout.status if use_reservoir else "Scalar response mode: direction from Francis; measured RMS adjusts speed."
	response_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(response_label)
	response_plot = preload("res://scripts/level0_response_plot.gd").new()
	response_plot.custom_minimum_size = Vector2(PANEL_WIDTH - 14, 105)
	response_plot.visible = false
	details.add_child(response_plot)
	var messenger := get_node_or_null("/root/MessengerConnection")
	if messenger:
		messenger.hardware_changed.connect(show_hardware)
		show_hardware(messenger.hardware)
		if messenger.connected: messenger.refresh_hardware()
	else:
		show_hardware([])
	dialogue = Label.new()
	dialogue.position = Vector2(125, 108)
	dialogue.size = Vector2(900, 50)
	dialogue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialogue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue.add_theme_font_size_override("font_size", 20)
	dialogue.add_theme_color_override("font_shadow_color", Color("101d23"))
	dialogue.add_theme_constant_override("shadow_outline_size", 5)
	layer.add_child(dialogue)
	dialogue_queue.append(INTRO)
	for line in FRANCIS_LINES[0]: dialogue_queue.append(line)
	select_fixture(BOARD_FIXTURE)
	if "--rc" in OS.get_cmdline_user_args(): select_fixture(1)
	if "--dual-reservoir" in OS.get_cmdline_user_args(): select_fixture(2)
	# Only an explicit launch flag starts the already-wired physical experiment.
	# Normal title-screen/level entry remains software-only until the button.
	if "--bench" in OS.get_cmdline_user_args(): start_test.call_deferred()

func level_id(): return 0

## Level 0 speaks through its own dialogue queue, not the shared banner.
func francis_lines() -> Array: return []

## One line of operator-declared Messenger hardware: ● on, ○ off.
func show_hardware(items: Array) -> void:
	var messenger := get_node_or_null("/root/MessengerConnection")
	if messenger == null or not messenger.connected:
		hardware_line.text = "Messenger hardware: sign in to vonNeuro Messenger to see what is available."
	elif items.is_empty():
		hardware_line.text = "Messenger hardware: none declared."
	else:
		var parts := PackedStringArray()
		for item in items:
			var limit: String = " %sV" % str(item.max_voltage_v) if item.get("max_voltage_v") != null else ""
			parts.append("%s %s%s" % ["●" if item.get("enabled", false) else "○", item.get("name", item.get("id", "?")), limit])
		hardware_line.text = "Messenger: " + "   ".join(parts)
	bench_panel.size.y = 0
	var device22_on: bool = messenger != null and messenger.connected and messenger.hardware_available("memristor-d22")
	fixture_selector.set_item_disabled(MEM22_FIXTURE, messenger != null and messenger.connected and not device22_on)
	# Signed in with device 22 switched on: use the Messenger's bench unless the player picked a fixture.
	if device22_on and not fixture_chosen and not feedback_on and fixture not in ["memristor22", "board"]:
		select_fixture(MEM22_FIXTURE)

func device22_pins() -> Array:
	var messenger := get_node_or_null("/root/MessengerConnection")
	if messenger:
		for item in messenger.hardware:
			if item.get("id") == "memristor-d22" and item.get("pins") is Array and item.pins.size() == 2:
				return [int(item.pins[0]), int(item.pins[1])]
	return [2, 10]

## The trained CH2 readout for the selected memristor fixture.
func mem_readout():
	return device22_readout if fixture == "memristor22" else physical_readout

func select_fixture(index: int) -> void:
	stop_test()
	fixture_selector.select(index)
	if fixture == "memristor22" and index != MEM22_FIXTURE:
		pins = [pin_selector.selected + 1, pin_selector.selected + 9]
	if index == BOARD_FIXTURE:
		fixture = "board"
		rc_channel_toggle.hide()
		mem_channel_toggle.hide()
		pin_selector.disabled = true
		reservoir_toggle.disabled = true
		reservoir_toggle.set_pressed_no_signal(true)
		reservoir_toggle.text = "LEARNED RC READOUT"
		var names := PackedStringArray()
		for n in board_channels(): names.append("RC%02d" % n)
		response_label.text = "Trained RC channels: %s" % (", ".join(names) if not names.is_empty() else "none — train the RC factory first")
		bench_status.text = "MUX-RC board · manager and scientist each steered by an RC coprocessor · press START PHYSICAL TEST"
		return
	fixture = "rc" if index == 1 else "memristor"
	if index == 2: fixture = "dual_reservoir"
	if index == MEM22_FIXTURE:
		fixture = "memristor22"
		pins = device22_pins()
	rc_channel_toggle.visible = fixture == "dual_reservoir"
	mem_channel_toggle.visible = fixture == "dual_reservoir"
	response_plot.clear_records(fixture == "rc")
	bench_endpoint = "http://127.0.0.1:8769" if fixture == "rc" else ENDPOINT
	if fixture == "dual_reservoir": bench_endpoint = "http://127.0.0.1:8770"
	if fixture == "rc": rc_readout = preload("res://scripts/rc_vector_readout.gd").new()
	var model = rc_readout if fixture == "rc" else mem_readout()
	use_reservoir = model.ready
	if fixture == "dual_reservoir": use_reservoir = physical_readout.ready and rc_readout.ready
	reservoir_toggle.disabled = not model.ready
	reservoir_toggle.set_pressed_no_signal(use_reservoir)
	reservoir_toggle.text = "LEARNED CH1" if fixture == "rc" else "LEARNED CH2"
	if fixture == "dual_reservoir": reservoir_toggle.text = "LEARNED CH1 + CH2"
	pin_selector.disabled = fixture == "rc"
	response_label.text = model.status
	bench_status.text = "RC fixture: W1 / CH1 only, W2 OFF · isolated service on port 8769" if fixture == "rc" else "Device 23 pins 6–14: W2 / CH2 · service on port 8768"
	if fixture == "dual_reservoir":
		pin_selector.disabled = true
		reservoir_toggle.disabled = true
		bench_status.text = "Manager W1/CH1 + scientist W2/CH2 · pins 6–14 · coordinated service 8770"
	if fixture == "memristor22":
		pin_selector.disabled = true
		reservoir_toggle.text = "LEARNED CH2 · DEVICE 22"
		bench_status.text = "Device 22 pins %d–%d: W2 / CH2 · through vonNeuro Messenger · RC manager follows in software" % pins
func level_width(): return 2600.0
func level_spawn(): return Vector2(85, 490)
func level_exit_x(): return 2450.0
func uses_standard_exit_door() -> bool: return false
func uses_ballistic_aim() -> bool: return false
func level_surfaces(): return [Rect2(0, 550, 2600, 160)]
func level_gaps(): return []
func poster_points(): return []
func level_pickups() -> Array: return []
func build_posters() -> void: pass
func draw_exit_gate() -> void: pass
func draw_level_features() -> void: pass
func damage_legend() -> String: return "Movement test: two harmless followers. No combat objective."
func hud_objective() -> String: return "WELCOME TO THE HILL"
func create_background() -> Node2D: return preload("res://scripts/level0_background.gd").new()
func create_enemy() -> CharacterBody2D: return preload("res://scripts/level0_follower.gd").new()
func enemy_patrols(): return [Vector3(690, 25, 2560), Vector3(1040, 25, 2560)]

func configure_enemy(enemy: Node, index: int) -> void:
	enemy.role = "memristor" if index == 0 else "rc"
	enemy.enemy_name = "Escaped scientist" if index == 0 else "RC manager"
	enemy.body_size = Vector2(28, 58)
	enemy.contact_damage = 0

func tune_enemy_behavior(enemy: Node, index: int) -> void:
	enemy.behavior = preload("res://config/follow.tres").duplicate()
	enemy.behavior.speed = 85 if index == 0 else 70
	enemy.behavior.detection_range = 2400
	enemy.behavior.stopping_distance = 65 if index == 0 else 115
	enemy.behavior.defense_device = 0

func _physics_process(delta: float) -> void:
	if ended: return
	clock_s += delta
	if not is_instance_valid(scientist): return
	if player.position.x >= level_exit_x():
		finish(true)
		return
	if not met_scientist and absf(scientist.position.x - player.position.x) < 420:
		met_scientist = true
		dialogue_queue.append(SCIENTIST_LINE)
	if not met_manager and absf(manager.position.x - player.position.x) < 420:
		met_manager = true
		dialogue_queue.append(MANAGER_LINE)
	dialogue_time -= delta
	if dialogue_time <= 0:
		if dialogue_queue.is_empty(): dialogue.text = ""
		else:
			dialogue.text = "FRANCIS:  “%s”" % dialogue_queue.pop_front()
			dialogue_time = 5.5
	if board_on and clock_s >= board_status_at:
		board_status_at = clock_s + .5
		show_board_status()
	if feedback_on:
		var fresh := clock_s - last_sample < 1.5
		scientist.feedback_fresh = fresh and fixture != "rc"
		manager.feedback_fresh = fresh and rc_enabled
		if fixture == "dual_reservoir":
			scientist.feedback_fresh = mem_channel_toggle.button_pressed and clock_s-last_mem_sample < .8
			manager.feedback_fresh = rc_channel_toggle.button_pressed and clock_s-last_rc_sample < 2.5
		if not pending and clock_s >= next_sample: request_step()

func toggle_pause() -> void:
	if feedback_on: stop_test()
	super.toggle_pause()
	ai_scroll.hide()

func set_nano_characters(enabled: bool) -> void:
	if enabled: stop_test()
	if is_instance_valid(nano_toggle): nano_toggle.set_pressed_no_signal(enabled)
	for enemy in [scientist, manager]:
		if is_instance_valid(enemy):
			enemy.behavior.mode = 8 if enabled else 1
			enemy.response_text = "NANO WAIT" if enabled else "SOFTWARE FOLLOW"

func toggle_emulation_inspector() -> void:
	bench_status.text = "Learned velocity uses 24 measured %s features; plot compares target and output." % ("CH1" if fixture == "rc" else "CH2") if use_reservoir else "Scalar mode: host direction, measured response speed."

func victory_message() -> String:
	return "THE HILL\nLeave the old laboratory behind."

func finish(won: bool) -> void:
	stop_test()
	super.finish(won)

func go_to_next_level() -> void:
	if transitioning: return
	transitioning = true
	await stop_test()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://main.tscn")

func restart() -> void:
	await stop_test()
	super.restart()

func return_to_menu() -> void:
	await stop_test()
	super.return_to_menu()

func send(payload: Dictionary, path: String = "/live", method: int = HTTPClient.METHOD_POST) -> Dictionary:
	request_id += 1
	var expected_id := request_id
	payload["request_id"] = expected_id
	payload["owner"] = session_owner
	if fixture == "dual_reservoir":
		if stream_job_id > 0: payload["session_job_id"] = stream_job_id
		payload["rc_enabled"] = rc_channel_toggle.button_pressed
		payload["mem_enabled"] = mem_channel_toggle.button_pressed
	if session_via_messenger:
		return await get_node("/root/MessengerConnection").live_request(fixture, payload, method == HTTPClient.METHOD_GET, session_node_id)
	payload.erase("session_job_id")
	var http := HTTPRequest.new()
	http.timeout = 3.5
	http.body_size_limit = 2097152
	http.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(http)
	payload["request_id"] = expected_id
	if http.request(bench_endpoint + path, PackedStringArray(["Content-Type: application/json"]), method, JSON.stringify(payload) if method == HTTPClient.METHOD_POST else "") != OK:
		http.queue_free()
		return {"ok": false, "error": "Start the dual bench service on port 8768 first."}
	var response: Array = await http.request_completed
	http.queue_free()
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "Dual bench unavailable or timed out."}
	var data = JSON.parse_string(response[3].get_string_from_utf8())
	if not data is Dictionary: return {"ok": false, "error": "Invalid bench response."}
	if method == HTTPClient.METHOD_POST and data.get("ok", false) and data.get("request_id", -1) != expected_id:
		return {"ok": false, "error": "Unexpected response identity."}
	return data

func pin_identity_matches(value, expected: Array) -> bool:
	# JSON numbers arrive as floats; compare validated terminal numbers, not
	# Array element types. Reject fractional, nonfinite and nonnumeric pins.
	if not value is Array or value.size() != 2 or expected.size() != 2:
		return false
	for index in range(2):
		var terminal = value[index]
		if not (terminal is int or terminal is float) or not is_finite(terminal):
			return false
		if terminal != floor(terminal) or int(terminal) != int(expected[index]):
			return false
	return true

## Qualified channels of the trained RC-factory model, in order.
func board_channels() -> Array:
	var channels := []
	for entry in RCFactory.model().get("channels", []):
		if entry is Dictionary and entry.get("qualified", false):
			channels.append(int(entry.get("n", -1)))
	return channels

func start_board_test() -> void:
	var channels := board_channels()
	if channels.is_empty():
		bench_status.text = "No trained RC-factory model: train it from a level's AI menu (RC factory) first."
		return
	var messenger := get_node_or_null("/root/MessengerConnection")
	if OS.has_feature("web") and (messenger == null or not messenger.connected):
		bench_status.text = "Sign in to vonNeuro Messenger (pause menu) to reach the board from the browser."
		return
	board_on = true
	for pair in [[manager, channels[0]], [scientist, channels[1 % channels.size()]]]:
		var follower = pair[0]
		follower.behavior.mode = EnemyConfig.Mode.RC_FACTORY
		follower.behavior.nano_spin_index = pair[1]
		follower.behavior.detection_range = 600   # inputs scale over the screen, as in the old bench test
		follower.decisions.rc_factory = null
	ensure_rc_live_service()   # starts Hardware/rc_live_service.py locally (not in the browser)
	fixture_selector.disabled = true
	test_button.text = "STOP PHYSICAL TEST"
	bench_status.text = "MUX-RC board: connecting… (the board service takes a few seconds to open the instruments)"

func stop_board_test() -> void:
	board_on = false
	for follower in [manager, scientist]:
		if is_instance_valid(follower):
			follower.behavior.mode = EnemyConfig.Mode.FOLLOW
			follower.behavior.detection_range = 2400
			follower.response_text = "SOFTWARE FOLLOW"
	if is_instance_valid(test_button):
		test_button.text = "START PHYSICAL TEST"
		fixture_selector.disabled = false
		bench_status.text = "Physical test stopped · software follow."

## While the board test runs: which follower is on which channel, and whether real measurements arrive.
func show_board_status() -> void:
	var parts := PackedStringArray()
	var live := false
	for pair in [["Manager", manager], ["Scientist", scientist]]:
		var readout = pair[1].decisions.rc_factory
		if readout == null: continue
		live = live or readout.source == "LIVE"
		parts.append("%s %s · %d live measurements" % [pair[0], readout.status, readout.live_count])
	bench_status.text = ("MUX-RC board LIVE · " if live else "MUX-RC board: waiting for the board service (emulator meanwhile) · ") + " | ".join(parts)

func start_test() -> void:
	set_nano_characters(false)
	if fixture == "board":
		start_board_test()
		return
	session_via_messenger = get_node("/root/MessengerConnection").live_via_messenger or fixture == "memristor22"
	var messenger = get_node("/root/MessengerConnection")
	if fixture == "memristor22" and not messenger.connected:
		bench_status.text = "Sign in to vonNeuro Messenger (pause menu) to use device 22."
		return
	session_node_id = messenger.node_selector.get_selected_id() if is_instance_valid(messenger.node_selector) and messenger.node_selector.selected > 0 else -1
	if fixture == "rc":
		await start_rc_test()
		return
	if pending: return
	pending = true
	generation += 1
	var epoch := generation
	var selected_pins := pins.duplicate()
	bench_status.text = "Checking both fixture channels and pin identity…"
	var status: Dictionary = await send({}, "/status", HTTPClient.METHOD_GET)
	if epoch != generation:
		pending = false
		return
	var expected_profile := expected_bench_profile()
	if fixture == "dual_reservoir" and status.get("ok", false) and status.get("acquisition_mode") != "asynchronous_stream":
		pending = false
		bench_status.text = "Restart the updated asynchronous streaming bench on port 8770."
		return
	if not status.get("ok", false) or status.get("profile") != expected_profile or not pin_identity_matches(status.get("pins"), selected_pins) or status.get("device", {}).get("serial") != "SN:210384B2FA20":
		pending = false
		bench_status.text = str(status.get("error", "Bench identity differs. Rewire while stopped and restart the service."))
		return
	if use_reservoir and (not pin_identity_matches(selected_pins, mem_readout().pins) or status.get("frequency_hz") != 100 or status.get("mem_peak_v") != 1):
		pending = false
		bench_status.text = "This learned model requires device %s pins %d–%d at 1 V / 100 Hz." % [mem_readout().device_id, mem_readout().pins[0], mem_readout().pins[1]]
		return
	var claim: Dictionary = await send({"action": "claim", "owner": session_owner, "pins": selected_pins})
	pending = false
	if epoch != generation:
		if claim.get("ok", false): send({"action": "release", "owner": session_owner, "token": claim.token, "pins": selected_pins})
		return
	if not claim.get("ok", false):
		bench_status.text = str(claim.get("error", "Bench occupied."))
		return
	token = str(claim.token)
	stream_job_id = int(claim.get("session_job_id", -1))
	last_mem_sample = -INF
	last_rc_sample = -INF
	mem_frame_id = -1
	rc_frame_id = -1
	feedback_on = true
	scientist.feedback_enabled = true
	manager.feedback_enabled = true
	scientist.reservoir_enabled = use_reservoir
	manager.reservoir_enabled = fixture == "dual_reservoir" and use_reservoir
	fixture_selector.disabled = true
	rc_enabled = status.get("rc_enabled", true)
	if fixture == "dual_reservoir": rc_enabled = true
	last_sample = -INF
	next_sample = clock_s
	test_button.text = "STOP PHYSICAL TEST"
	response_plot.show()
	plot_button.text = "HIDE RESPONSES"
	pin_selector.disabled = true
	bench_status.text = "Physical feedback · RC W1 0–%.1f V / ~1 Hz · memristor W2 / 100 Hz · pins %d–%d" % [float(status.rc_peak_v), pins[0], pins[1]]
	if not rc_enabled:
		bench_status.text = "Device %s pins %d–%d · W2 / CH2 only · W1 OFF / CH1 unused" % [mem_readout().device_id, pins[0], pins[1]]
	if fixture == "dual_reservoir": bench_status.text = "ASYNCHRONOUS · RC 1 s / memristor 60 ms · separate updates · models need revalidation"
	bench_status.text += " · via vonNeuro Messenger" if session_via_messenger else " · direct local bench"

func expected_bench_profile() -> String:
	return {"dual_reservoir": "dual_reservoir", "memristor22": "device22_reservoir"}.get(fixture, "device23_dual")

func stop_test() -> void:
	if board_on:
		stop_board_test()
		return
	generation += 1
	feedback_on = false
	if is_instance_valid(scientist):
		scientist.feedback_enabled = false
		scientist.feedback_fresh = false
		scientist.reservoir_enabled = false
		scientist.reservoir_motor = 0
		manager.reservoir_enabled = false
		manager.reservoir_motor = 0
		scientist.response_text = "SOFTWARE FOLLOW"
		manager.feedback_enabled = false
		manager.feedback_fresh = false
		manager.response_text = "SOFTWARE FOLLOW"
	if is_instance_valid(test_button):
		test_button.text = "START PHYSICAL TEST"
		bench_status.text = "Stopping physical test…"
	if not token.is_empty():
		var previous := token
		token = ""
		test_button.disabled = true
		var release_body := {"action": "release", "owner": session_owner, "token": previous}
		if fixture != "rc": release_body["pins"] = pins.duplicate()
		var released: Dictionary = await send(release_body)
		stream_job_id = -1
		test_button.disabled = false
		pin_selector.disabled = fixture == "rc"
		fixture_selector.disabled = false
		bench_status.text = "Physical test stopped · software follow. Rewire only while stopped." if released.get("ok", false) else "Stop unconfirmed: end the bench service before rewiring. W1 hold expires within 1 second."
	else:
		pin_selector.disabled = fixture == "rc"
		fixture_selector.disabled = false
		bench_status.text = "Physical test stopped · software follow. Rewire only while stopped."

func request_step() -> void:
	if fixture == "dual_reservoir":
		await request_stream_step()
		return
	if fixture == "rc":
		await request_rc_step()
		return
	pending = true
	var epoch := generation
	var rc_feature := clampf((player.position.x - manager.position.x) / 600, -1, 1)
	var mem_feature := clampf((player.position.x - scientist.position.x) / 600, -1, 1)
	var reply: Dictionary = await send({"action": "step", "owner": session_owner, "token": token,
		"pins": pins.duplicate(), "rc_feature": rc_feature, "mem_feature": mem_feature, "reservoir": use_reservoir})
	pending = false
	next_sample = clock_s if fixture == "dual_reservoir" else clock_s + .15
	if epoch != generation or not feedback_on: return
	if not reply.get("ok", false):
		scientist.feedback_fresh = false
		manager.feedback_fresh = false
		last_sample = -INF
		bench_status.text = str(reply.get("error", "Measurement unavailable; followers waiting."))
		return
	var expected_profile := expected_bench_profile()
	if reply.get("profile") != expected_profile or not pin_identity_matches(reply.get("pins"), pins) or not reply.has("rc") or not reply.has("memristor"):
		stop_test()
		return
	last_sample = clock_s
	manager.feedback_level = float(reply.rc.level)
	scientist.feedback_level = float(reply.memristor.level)
	var readout = mem_readout()
	if use_reservoir:
		if not readout.accept(reply):
			scientist.feedback_fresh = false
			last_sample = -INF
			bench_status.text = "Physical readout identity or features invalid; waiting."
			return
		scientist.reservoir_motor = readout.motor
	manager.response_text = "W1 %.1f Vpk / ~1 Hz → CH1 %.3f V" % [float(reply.rc.source_v), float(reply.rc.scope_mean_v)]
	var current_kind := "meas." if reply.memristor.get("current_kind") == "measured" else "est."
	scientist.response_text = "W2 / CH2 · %.2f µA RMS (%s)" % [float(reply.memristor.current_rms_a) * 1000000, current_kind]
	response_label.text = "#%d RC %.1f Vpk / ~1 Hz / %.0f%% duty → CH1 %.3f V   |   Memristor %.1f µA RMS / %.0f%% · measured speed" % [int(reply.measurement_id), float(reply.rc.source_v), float(reply.rc.duty_cycle)*100, float(reply.rc.scope_mean_v), float(reply.memristor.current_rms_a)*1000000, scientist.feedback_level*100]
	if not rc_enabled:
		manager.response_text = "W1 OFF / CH1 unused"
		response_label.text = "#%d · W2 / CH2 · device %s · %.2f µA RMS (%s)" % [int(reply.measurement_id), str(reply.get("device_id", "?")), float(reply.memristor.current_rms_a)*1000000, current_kind]
	if use_reservoir:
		scientist.response_text = "CH2 learned %+.0f%% / %.1f px/s" % [readout.motor*100, readout.motor*scientist.behavior.speed]
		response_label.text += " | 24 measured nodes · learned motor %+.0f%% · %.1f px/s" % [readout.motor*100, readout.motor*scientist.behavior.speed]
		reply["readout"] = {"motor": readout.motor, "validation_rmse": readout.validation_rmse}
	if fixture == "dual_reservoir":
		var rc_reply: Dictionary = reply.get("rc_measurement", {})
		if not rc_reply.get("ok", false) or not rc_readout.accept(rc_reply):
			last_sample = -INF
			bench_status.text = "Invalid RC measurement; both followers waiting"
			return
		manager.reservoir_motor = rc_readout.motor
		manager.feedback_level = clampf(float(rc_reply.scope_mean_v)/4, 0, 1)
		manager.response_text = "CH1 learned %+.0f%% / %.1f px/s" % [rc_readout.motor*100, rc_readout.motor*manager.behavior.speed]
		response_label.text = "#%d · Manager CH1 motor %+.0f%% | Scientist CH2 motor %+.0f%% · both measured simultaneously" % [int(reply.measurement_id), rc_readout.motor*100, physical_readout.motor*100]
		response_plot.record_dual(reply)
	else:
		response_plot.record(reply)

func request_stream_step() -> void:
	pending = true
	var epoch := generation
	var reply: Dictionary = await send({"action": "step", "token": token, "pins": pins.duplicate(),
		"rc_feature": clampf((player.position.x-manager.position.x)/600,-1,1),
		"mem_feature": clampf((player.position.x-scientist.position.x)/600,-1,1), "reservoir": true})
	pending = false
	next_sample = clock_s + .03
	if epoch != generation or not feedback_on: return
	if not reply.get("ok",false):
		var stream_error := str(reply.get("error","Stream unavailable"))
		scientist.feedback_fresh = false
		manager.feedback_fresh = false
		await stop_test()
		bench_status.text = stream_error
		return
	var mem: Variant = reply.get("mem_measurement")
	if mem is Dictionary and int(mem.get("measurement_id",-1)) != mem_frame_id:
		if physical_readout.accept(mem):
			mem_frame_id = int(mem.measurement_id)
			last_mem_sample = clock_s
			last_sample = clock_s
			scientist.reservoir_motor = physical_readout.motor
			scientist.response_text = "CH2 #%d · 60 ms · motor %+.0f%%" % [mem_frame_id,physical_readout.motor*100]
			response_plot.record_stream_mem(mem, physical_readout.motor)
	var rc: Variant = reply.get("rc_measurement")
	if rc is Dictionary and int(rc.get("measurement_id",-1)) != rc_frame_id:
		if rc_readout.accept(rc):
			rc_frame_id = int(rc.measurement_id)
			last_rc_sample = clock_s
			manager.reservoir_motor = rc_readout.motor
			manager.response_text = "CH1 #%d · 1 s · motor %+.0f%%" % [rc_frame_id,rc_readout.motor*100]
			response_plot.record_stream_rc(rc)
	var usage: Dictionary = reply.get("channel_active_seconds",{})
	response_label.text = "RC #%d · 1 s · age %.2f s · measured %.2f s | Mem #%d · 60 ms · age %.2f s · measured %.2f s | shared instrument %.2f s" % [rc_frame_id, maxf(0,clock_s-last_rc_sample) if is_finite(last_rc_sample) else 0, float(usage.get("rc",0)), mem_frame_id,maxf(0,clock_s-last_mem_sample) if is_finite(last_mem_sample) else 0,float(usage.get("memristor",0)),float(reply.get("usage_total_seconds",0))]

func start_rc_test() -> void:
	if pending: return
	pending = true
	generation += 1
	var epoch := generation
	var status: Dictionary = await send({}, "/status", HTTPClient.METHOD_GET)
	if epoch != generation:
		pending = false
		return
	if not status.get("ok",false) or status.get("profile") != "rc_reservoir" or status.get("readout_channel") != 1 or status.get("w2_enabled") != false or status.get("peak_v") != 4 or status.get("window_s") != 1 or status.get("device",{}).get("serial") != "SN:210384B2FA20":
		pending = false
		bench_status.text = status.get("error", "Start the isolated W1/CH1 RC service on port 8769")
		return
	var claim: Dictionary = await send({"action":"claim","owner":session_owner})
	pending = false
	if epoch != generation:
		if claim.get("ok",false): send({"action":"release","owner":session_owner,"token":claim.token})
		return
	if not claim.get("ok",false):
		bench_status.text = claim.get("error","RC channel occupied")
		return
	token = claim.token
	feedback_on = true
	rc_enabled = true
	manager.feedback_enabled = true
	scientist.feedback_enabled = true
	scientist.feedback_fresh = false
	scientist.reservoir_enabled = false
	scientist.response_text = "W2 OFF / CH2 unused"
	manager.reservoir_enabled = use_reservoir
	last_sample = -INF
	next_sample = clock_s
	test_button.text = "STOP PHYSICAL TEST"
	pin_selector.disabled = true
	fixture_selector.disabled = true
	response_plot.show()
	bench_status.text = "RC: W1 0/4 V · CH1 across parallel branch · 1 s windows · W2 OFF"

func request_rc_step() -> void:
	pending = true
	var epoch := generation
	var feature := clampf((player.position.x-manager.position.x)/600,-1,1)
	var reply: Dictionary = await send({"action":"step","owner":session_owner,"token":token,"feature":feature})
	pending = false
	next_sample = clock_s+.15
	if epoch != generation or not feedback_on: return
	if not reply.get("ok",false) or reply.get("profile") != "rc_reservoir":
		last_sample = -INF
		manager.feedback_fresh = false
		bench_status.text = reply.get("error","RC measurement unavailable")
		return
	if use_reservoir and not rc_readout.accept(reply):
		last_sample = -INF
		bench_status.text = "Invalid measured RC features or model identity"
		return
	last_sample = clock_s
	manager.feedback_level = clampf(float(reply.scope_mean_v)/4,0,1)
	manager.reservoir_motor = rc_readout.motor if use_reservoir else 0.0
	manager.response_text = "CH1 learned %+.0f%% / %.1f px/s" % [rc_readout.motor*100,rc_readout.motor*manager.behavior.speed] if use_reservoir else "CH1 %.3f V mean" % reply.scope_mean_v
	response_label.text = "#%d RC · W1/CH1 · %.0f%% high duty · %.3f V mean" % [int(reply.measurement_id),reply.duty*100,reply.scope_mean_v]
	if use_reservoir: response_label.text += " | 24 measured nodes · motor %+.0f%% · validation RMSE %.3f" % [rc_readout.motor*100,rc_readout.validation_rmse]
	response_plot.record_rc(reply,rc_readout.motor if use_reservoir else null,feature)

func _exit_tree() -> void:
	# W2 resets after each burst; W1 is bounded by a one-second finite hold.
	generation += 1
