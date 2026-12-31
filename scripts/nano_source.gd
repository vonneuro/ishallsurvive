extends Node
## One Messenger job supplies all characters; no USB or implicit mock fallback.
var enabled := false
var busy := false
var spins: Array = []
var sampled_at := -INF
var source_mode := ""
var message := "NANO NOT CONNECTED"
var next_sample := 0.0
var dialog: Window
var mode: OptionButton
var port: LineEdit
var model: TextEdit
var display: Label
var use_game: CheckButton

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(_delta: float) -> void:
	if is_instance_valid(display):
		display.text = message + "\n" + str(spins)
	if not enabled or busy or get_tree().paused or Time.get_ticks_msec() / 1000.0 < next_sample:
		return
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.behavior.mode == 8 and not enemy.dead:
			sample_once()
			break

func read_spin(index: int) -> Dictionary:
	var valid := enabled and Time.get_ticks_msec() / 1000.0 - sampled_at < 3.0 and index >= 0 and index < spins.size()
	return {"command": float(spins[index]) if valid else 0.0, "status": message if valid else "NANO WAIT / spin %d" % index}

func call_api(path: String, method: int = HTTPClient.METHOD_GET, data: Dictionary = {}) -> Dictionary:
	var messenger := get_node("/root/MessengerConnection")
	if is_instance_valid(messenger.node_selector) and messenger.node_selector.get_selected_id() != -1:
		message = "Nano runs on the Messenger server; select that computer."
		return {"ok": false}
	var reply: Dictionary = await messenger.request("/api/nano/" + path, method, JSON.stringify(data) if method != HTTPClient.METHOD_GET else "")
	if not reply.get("ok", false):
		message = str(reply.get("error", "Nano request failed"))
		spins.clear()
		enabled = false
		if is_instance_valid(use_game): use_game.button_pressed = false
	return reply

func command(action: String, data: Dictionary = {}) -> void:
	if busy: return
	busy = true
	var reply := await call_api("command", HTTPClient.METHOD_POST, {"action": action, "data": data})
	if reply.get("ok", false):
		spins.clear()
		message = "Nano: " + action
		var state: Dictionary = reply.data.get("state", {})
		source_mode = str(state.get("mode", ""))
	busy = false

func sample_once() -> void:
	if busy: return
	busy = true
	var reply := await call_api("sample", HTTPClient.METHOD_POST, {"burn_in": 0, "thin": 10})
	if reply.get("ok", false):
		var job_id: int = int(reply.data.job_id)
		var deadline := Time.get_ticks_msec() + 65000
		while Time.get_ticks_msec() < deadline:
			await get_tree().create_timer(0.1).timeout
			var status := await call_api("status")
			if not status.get("ok", false): break
			var operation = status.data.get("operation")
			if operation == null or int(operation.id) != job_id: continue
			if str(operation.status).to_lower() == "running": continue
			if str(operation.status).to_upper() == "DONE":
				var latest: Dictionary = status.data.get("latest", {})
				var values: Array = latest.get("spins", [])
				var valid := not values.is_empty() and values.size() <= 16
				for value in values:
					valid = valid and (value == -1 or value == 1)
				if valid:
					spins = values
					sampled_at = Time.get_ticks_msec() / 1000.0
					source_mode = str(latest.get("source_mode", ""))
					message = ("NANO HARDWARE" if source_mode == "serial" else "NANO MOCK") + " / %d sweeps" % int(latest.get("completed_sweeps", 0))
				else:
					spins.clear()
					enabled = false
					message = "Invalid Nano spin vector"
			else:
				spins.clear()
				message = str(operation.get("error", "Nano sample failed"))
				enabled = false
			break
		if Time.get_ticks_msec() >= deadline:
			await call_api("command", HTTPClient.METHOD_POST, {"action": "cancel"})
			spins.clear()
			enabled = false
			message = "Nano sample timed out; cancellation requested"
	busy = false
	next_sample = Time.get_ticks_msec() / 1000.0 + 1.0

func open_settings() -> void:
	if not is_instance_valid(dialog): build_dialog()
	dialog.popup_centered(Vector2i(700, 550))
	var reply := await call_api("status")
	if reply.get("ok", false):
		port.text = str(reply.data.get("allowed_port") if reply.data.get("allowed_port") != null else "COM3")
		message = "Choose mock or physical Nano, connect, load a model, then enable game sampling."

func add_button(box: Container, title: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.pressed.connect(callback)
	box.add_child(button)

func build_dialog() -> void:
	dialog = Window.new()
	dialog.title = "Nano p-bit source · vonNeuro Messenger"
	dialog.min_size = Vector2i(620, 420)
	dialog.close_requested.connect(func(): dialog.hide())
	add_child(dialog)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 14
	scroll.offset_right = -14
	scroll.offset_top = 10
	scroll.offset_bottom = -10
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dialog.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.text = "Sign in through Messenger first. Hardware uses onboard software Gibbs sampling.\nSpins are virtual; sampling does not select mux channels. Wiring: Messenger → Hardware."
	box.add_child(info)
	mode = OptionButton.new()
	mode.add_item("Mock (PC reference)")
	mode.add_item("Physical Arduino Nano")
	box.add_child(mode)
	port = LineEdit.new()
	port.text = "COM3"
	box.add_child(port)
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	add_button(buttons, "Connect", func(): command("connect", {"mode": "mock" if mode.selected == 0 else "serial", "port": null if mode.selected == 0 else port.text}))
	add_button(buttons, "Disconnect", func(): enabled = false; command("disconnect"))
	add_button(buttons, "Cancel", func(): await call_api("command", HTTPClient.METHOD_POST, {"action": "cancel"}))
	model = TextEdit.new()
	model.custom_minimum_size.y = 180
	model.text = JSON.stringify({"J": [[0, 0.7], [0.7, 0]], "h": [0, 0], "temperature": 1, "seed": 42}, "  ")
	box.add_child(model)
	add_button(box, "Random 16 spins · temperature 1", func():
		var matrix: Array = []
		var fields: Array = []
		for i in range(16):
			matrix.append([])
			fields.append(randf_range(-1, 1))
			for j in range(16): matrix[i].append(0.0)
		for i in range(16):
			for j in range(i + 1, 16):
				matrix[i][j] = randf_range(-1, 1)
				matrix[j][i] = matrix[i][j]
		model.text = JSON.stringify({"J": matrix, "h": fields, "temperature": 1, "seed": randi()}, "  "))
	add_button(box, "Load model JSON (J, h, temperature, seed; or explicit VOLT model)", func():
		var parsed = JSON.parse_string(model.text)
		if parsed is Dictionary: command("load", parsed)
		else: message = "Invalid model JSON")
	add_button(box, "Sample one vector", sample_once)
	use_game = CheckButton.new()
	use_game.text = "Continuously sample for Nano p-bit characters (uses account time)"
	use_game.toggled.connect(func(value: bool): enabled = value)
	box.add_child(use_game)
	display = Label.new()
	display.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(display)
