extends Node
## vonNeuro Messenger is an experiment queue, separate from the game's live VOLT connection.
## Emitted after sign-in, refresh or sign-out with the operator-declared bench devices.
signal hardware_changed(items: Array)
var server_url := ""
var username := ""
var access_token := ""
var connected := false
var live_via_messenger := true
var live_usage_refresh_running := false
var next_live_usage_refresh_ms := 0
var busy := false
var generation := 0
var dialog: Window
var url_field: LineEdit
var user_field: LineEdit
var password_field: LineEdit
var email_field: LineEdit
var usage_label: Label
var status_label: Label
var node_selector: OptionButton
var jobs: ItemList
var seed_control: SpinBox
var windows_control: SpinBox
var instrument_mode: OptionButton
var waveform_control: OptionButton
var amplitude_control: SpinBox
var offset_control: SpinBox
var frequency_control: SpinBox
var duration_control: SpinBox
var samples_control: SpinBox
var rate_control: SpinBox
var job_ids: Array[int] = []
## Each item: id, name, kind, enabled, scope_channel, wavegen_channel, device, pins, max_voltage_v, notes.
var hardware: Array = []
var hardware_label: Label
const SETTINGS := "user://messenger.cfg"
## Saved before the rename; read once if the new file does not exist yet.
const FORMER_SETTINGS := "user://" + "hermes" + ".cfg"
var settings_path := SETTINGS
var results_directory := "user://messenger-results"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var settings := ConfigFile.new()
	if settings.load(SETTINGS) == OK or settings.load(FORMER_SETTINGS) == OK:
		server_url = str(settings.get_value("connection", "server_url", ""))
		username = str(settings.get_value("connection", "username", ""))
		live_via_messenger = bool(settings.get_value("connection", "live_via_messenger", true))
	if OS.has_feature("web"):
		connect_from_website.call_deferred()

## The browser build is served by the Messenger website itself (/play): reuse its sign-in, the same
## account token on the same origin, so players do not sign in twice.
func website_token() -> String:
	var token = JavaScriptBridge.eval("localStorage.getItem('access_token') || ''", true)
	return token if token is String else ""

func connect_from_website() -> void:
	var origin = JavaScriptBridge.eval("window.location.origin", true)
	var token := website_token()
	if not origin is String or token.is_empty():
		return
	server_url = origin
	access_token = token
	connected = true
	if not is_instance_valid(dialog):
		build_dialog()
		dialog.hide()
	var me := await request("/api/auth/me")
	if not (me.get("ok", false) and me.data is Dictionary):
		connected = false
		access_token = ""
		return
	username = str(me.data.get("username", ""))
	status_label.text = "Signed in through the website as " + username + "."
	await load_nodes()
	await refresh_account()
	await refresh_hardware()

func valid_url(value: String) -> bool:
	var pattern := RegEx.new()
	pattern.compile("^https://[^/@?# ]+(/[A-Za-z0-9_.~%-]+)*$")
	if pattern.search(value) != null:
		return true
	pattern.compile("^http://(127\\.0\\.0\\.1|localhost|\\[::1\\])(:[0-9]+)?(/[A-Za-z0-9_.~%-]+)*$")
	return pattern.search(value) != null

func open_settings() -> void:
	if not is_instance_valid(dialog):
		build_dialog()
	url_field.text = server_url
	user_field.text = username
	password_field.clear()
	dialog.popup_centered(Vector2i(820, 580))
	url_field.grab_focus()

func build_dialog() -> void:
	dialog = Window.new()
	dialog.title = "vonNeuro Messenger"
	dialog.size = Vector2i(820, 580)
	dialog.min_size = Vector2i(620, 440)
	dialog.transient = true
	dialog.exclusive = true
	dialog.close_requested.connect(func(): password_field.clear(); dialog.hide())
	add_child(dialog)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 18
	scroll.offset_right = -18
	scroll.offset_top = 12
	scroll.offset_bottom = -12
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	dialog.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	var brand := HBoxContainer.new()
	box.add_child(brand)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/vonneuro-original.png")
	logo.custom_minimum_size = Vector2(66, 58)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	brand.add_child(logo)
	label("vonNeuro Messenger", brand, 22)
	label("Sign in, choose the computer connected to your instrument, and send a job. Capture both scope inputs or generate a finite waveform on W1/W2 and measure its response. Download measurements when the job completes.\nLevel 0 can route live circuit measurements through this account. Choose the live routing option below before starting a physical test.", box)
	url_field = field("Server URL (https://messenger.example.org)", server_url, box)
	user_field = field("Username", username, box)
	email_field = field("Email (only needed when creating an account)", "", box)
	password_field = field("Password (kept only until sign-in)", "", box)
	password_field.secret = true
	password_field.text_submitted.connect(func(_text: String): sign_in())
	var connection_buttons := HBoxContainer.new()
	box.add_child(connection_buttons)
	button("SIGN IN / TEST CONNECTION", sign_in, connection_buttons)
	button("SIGN OUT", sign_out, connection_buttons)
	button("CREATE ACCOUNT", register_account, connection_buttons)
	button("REFRESH USAGE", refresh_account, connection_buttons)
	button("NANO P-BIT HARDWARE", func(): get_node("/root/NanoSource").open_settings(), box)
	status_label = label("Not connected. Server URL and username are saved; passwords and tokens are never saved.", box)
	usage_label = label("Create an account here or on the website, then sign in with the same credentials. Account usage is shared between the game and website.", box)
	hardware_label = label("Available hardware: sign in to see what the operator has switched on.", box)
	button("REFRESH HARDWARE", refresh_hardware, box)
	var live_route := CheckButton.new()
	live_route.text = "Route level 0 live circuits through Messenger (uses account time)"
	live_route.button_pressed = live_via_messenger
	live_route.toggled.connect(func(enabled: bool):
		live_via_messenger = enabled
		var settings := ConfigFile.new()
		settings.set_value("connection", "server_url", server_url)
		settings.set_value("connection", "username", username)
		settings.set_value("connection", "live_via_messenger", enabled)
		settings.save(settings_path))
	box.add_child(live_route)
	node_selector = OptionButton.new()
	node_selector.add_item("Run on the Messenger server", -1)
	box.add_child(node_selector)
	label("VOLT experiment: alternating positive / negative drive through the same spiking emulator used by the game. Requires the volt_experiment runner installed on the selected computer.", box)
	var parameters := HBoxContainer.new()
	box.add_child(parameters)
	label("Seed", parameters)
	seed_control = SpinBox.new()
	seed_control.min_value = 0
	seed_control.max_value = 2147483647
	seed_control.value = 42
	parameters.add_child(seed_control)
	label("Measurement windows", parameters)
	windows_control = SpinBox.new()
	windows_control.min_value = 2
	windows_control.max_value = 1000
	windows_control.value = 20
	parameters.add_child(windows_control)
	label("SCOPE / WAVEGEN JOB — requires the messenger_instrument runner on the selected computer. Worker fixture limits apply. A busy instrument fails the job; stop its live game service before using it here.", box)
	instrument_mode = OptionButton.new()
	instrument_mode.add_item("Scope only: measure both inputs", 0)
	instrument_mode.add_item("Drive W1 and measure both inputs", 1)
	instrument_mode.add_item("Drive W2 and measure both inputs", 2)
	box.add_child(instrument_mode)
	waveform_control = OptionButton.new()
	for waveform in ["sine", "square", "triangle", "dc"]:
		waveform_control.add_item(waveform)
	box.add_child(waveform_control)
	amplitude_control = numeric_field("Peak amplitude (V; DC requires 0)", 0, 5, 0.1, 0.01, box)
	# Both outputs feed a multiplexer: the drive stays at or above 0 V (W2 within 0..5 V; memristors
	# are driven around the array's 2.47 V bias by the memristor_array preset, not from here).
	offset_control = numeric_field("Offset / DC voltage (V; offset − amplitude ≥ 0)", 0, 5, 0.1, 0.01, box)
	frequency_control = numeric_field("Frequency (Hz)", 1, 1000000, 1000, 1, box)
	duration_control = numeric_field("Finite output duration (s)", 0.0001, 1, 0.004, 0.0001, box)
	samples_control = numeric_field("Scope samples per channel", 16, 8192, 1024, 1, box)
	rate_control = numeric_field("Scope sample rate (Hz)", 1, 100000000, 100000, 1, box)
	button("SEND SCOPE / WAVEGEN JOB", submit_instrument, box)
	var job_buttons := HBoxContainer.new()
	box.add_child(job_buttons)
	button("SUBMIT VOLT EXPERIMENT", submit_experiment, job_buttons)
	button("REFRESH JOBS", refresh_jobs, job_buttons)
	button("CANCEL SELECTED", cancel_selected, job_buttons)
	button("DOWNLOAD RESULTS", download_selected, job_buttons)
	jobs = ItemList.new()
	jobs.custom_minimum_size.y = 130
	jobs.item_selected.connect(func(_index: int): refresh_jobs())
	box.add_child(jobs)
	button("CLOSE", func(): password_field.clear(); dialog.hide(), box)

func label(text: String, parent: Node, font_size: int = 14) -> Label:
	var control := Label.new()
	control.text = text
	control.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.add_theme_font_size_override("font_size", font_size)
	parent.add_child(control)
	return control

func numeric_field(text: String, minimum: float, maximum: float, value: float, step: float, parent: Node) -> SpinBox:
	var row := HBoxContainer.new()
	parent.add_child(row)
	label(text, row)
	var control := SpinBox.new()
	control.min_value = minimum
	control.max_value = maximum
	control.step = step
	control.value = value
	row.add_child(control)
	return control

func field(placeholder: String, value: String, parent: Node) -> LineEdit:
	var control := LineEdit.new()
	control.placeholder_text = placeholder
	control.text = value
	control.custom_minimum_size.y = 34
	parent.add_child(control)
	return control

func button(text: String, callback: Callable, parent: Node) -> Button:
	var control := Button.new()
	control.text = text
	control.custom_minimum_size.y = 34
	control.pressed.connect(callback)
	parent.add_child(control)
	return control

func sign_out() -> void:
	generation += 1
	access_token = ""
	connected = false
	password_field.clear()
	jobs.clear()
	job_ids.clear()
	node_selector.clear()
	node_selector.add_item("Run on the Messenger server", -1)
	status_label.text = "Signed out. Remote jobs continue running on vonNeuro Messenger."
	usage_label.text = "Signed out. Sign in to see your account's compute time and pricing."
	hardware.clear()
	set_hardware_text("Available hardware: sign in to see what the operator has switched on.")
	hardware_changed.emit(hardware)

func register_account() -> void:
	if busy:
		return
	var candidate := url_field.text.strip_edges().trim_suffix("/")
	if not valid_url(candidate):
		status_label.text = "Enter an HTTPS server URL, or localhost HTTP for testing."
		return
	if user_field.text.strip_edges().is_empty() or email_field.text.strip_edges().is_empty() or password_field.text.is_empty():
		status_label.text = "Enter a username, email and password to create an account."
		return
	var secret := password_field.text
	sign_out()
	server_url = candidate
	username = user_field.text.strip_edges()
	busy = true
	var response := await request("/api/auth/register", HTTPClient.METHOD_POST, JSON.stringify({"username": username, "email": email_field.text.strip_edges(), "password": secret}), false)
	secret = ""
	password_field.clear()
	if response.get("ok", false):
		status_label.text = "Account created. Re-enter your password and sign in. Your trial and job history belong to this account."
	else:
		show_error(response)
	busy = false

func refresh_account() -> void:
	if not connected:
		usage_label.text = "Sign in to see your remaining time and price."
		return
	var result := await request("/api/billing/usage")
	if result.get("ok", false) and result.data is Dictionary:
		var account: Dictionary = result.data
		var remaining := "unlimited" if account.get("remaining_seconds") == null else "%ds of bench time left" % int(account.remaining_seconds)
		usage_label.text = "%s · %s · %ds used. Execution time is rounded up per job; waiting in the queue does not count." % [username, remaining, int(account.get("billed_seconds", 0))]
	else:
		usage_label.text = "Usage is unavailable on this server. Check the website's Usage page."

func sign_in() -> void:
	if busy:
		return
	var candidate := url_field.text.strip_edges().trim_suffix("/")
	if not valid_url(candidate):
		status_label.text = "Enter an HTTPS server URL. HTTP is supported only for localhost testing."
		return
	if user_field.text.strip_edges().is_empty() or password_field.text.is_empty():
		status_label.text = "Enter your username and password."
		return
	var secret := password_field.text
	sign_out()
	server_url = candidate
	username = user_field.text.strip_edges()
	busy = true
	status_label.text = "Signing in…"
	var result := await request("/api/auth/login", HTTPClient.METHOD_POST, "username=" + username.uri_encode() + "&password=" + secret.uri_encode(), false, "application/x-www-form-urlencoded")
	secret = ""
	if result.get("ok", false) and result.data is Dictionary and result.data.get("access_token", "") is String and not result.data.get("access_token", "").is_empty():
		access_token = result.data.access_token
		connected = true
		var settings := ConfigFile.new()
		settings.set_value("connection", "server_url", server_url)
		settings.set_value("connection", "username", username)
		settings.set_value("connection", "live_via_messenger", live_via_messenger)
		settings.save(settings_path)
		status_label.text = "Connected as " + username + ". Choose a worker and submit an experiment."
		await load_nodes()
		await refresh_account()
		await refresh_hardware()
	else:
		show_error(result, "Invalid sign-in response")
	busy = false

func refresh_hardware() -> void:
	if not connected:
		set_hardware_text("Available hardware: sign in to see what the operator has switched on.")
		return
	var result := await request("/api/hardware/available")
	if result.get("ok", false) and result.data is Dictionary and result.data.get("items") is Array:
		hardware = result.data.items.filter(func(item): return item is Dictionary)
		var lines := PackedStringArray()
		for item in hardware:
			var wiring := PackedStringArray()
			if item.get("scope_channel") != null: wiring.append("CH%d" % int(item.scope_channel))
			if item.get("wavegen_channel") != null: wiring.append("W%d" % int(item.wavegen_channel))
			if item.get("max_voltage_v") != null: wiring.append("max %s V" % str(item.max_voltage_v))
			lines.append("%s %s (%s)" % ["●" if item.get("enabled", false) else "○", item.get("name", item.get("id", "?")), ", ".join(wiring)])
		set_hardware_text("Available hardware (● on, ○ off):\n" + "\n".join(lines) if not lines.is_empty() else "No hardware declared on this server.")
	else:
		hardware.clear()
		set_hardware_text("Hardware list unavailable on this server.")
	hardware_changed.emit(hardware)

func set_hardware_text(text: String) -> void:
	if is_instance_valid(hardware_label):
		hardware_label.text = text

## True when the operator has switched this device on (id such as "pbit", "mux16", "memristor-d22").
func hardware_available(id: String) -> bool:
	for item in hardware:
		if item.get("id") == id:
			return item.get("enabled", false)
	return false

## Strictest declared ceiling on a wavegen output among enabled devices; 0 when nothing enabled is on it, INF when none is declared.
func voltage_limit(wavegen_channel: int) -> float:
	var limit := INF
	var used := false
	for item in hardware:
		if item.get("enabled", false) and item.get("wavegen_channel") != null and int(item.wavegen_channel) == wavegen_channel:
			used = true
			if item.get("max_voltage_v") != null:
				limit = minf(limit, float(item.max_voltage_v))
	return limit if used else 0.0

func live_request(fixture: String, payload: Dictionary, status: bool = false, target_node: int = -1) -> Dictionary:
	if not connected:
		return {"ok": false, "error": "Sign in to vonNeuro Messenger before starting physical feedback."}
	var body := payload.duplicate(true)
	body["fixture"] = fixture
	if status: body["action"] = "status"
	if target_node > 0:
		body["node_id"] = target_node
	var endpoint := "/api/game/stream" if fixture == "dual_reservoir" else "/api/game/live"
	var result := await request(endpoint, HTTPClient.METHOD_POST, JSON.stringify(body))
	if not result.get("ok", false):
		return {"ok": false, "error": result.get("error", "Messenger live request failed")}
	if payload.get("action") == "step" and not live_usage_refresh_running and Time.get_ticks_msec() >= next_live_usage_refresh_ms:
		live_usage_refresh_running = true
		next_live_usage_refresh_ms = Time.get_ticks_msec() + 5000
		refresh_live_account.call_deferred()
	return result.data if result.data is Dictionary else {"ok": false, "error": "Invalid Messenger response"}

## Browser game: live RC enemies and the memristor defense reach the bench board through Messenger,
## which runs on the bench PC and meters the session. The public tunnel counts requests (the free plan
## allows 20,000 a month), so enemies do not post one by one: they leave their newest input here and
## read the newest board reply back, and one batch (/api/game/rc-live/batch) goes out every
## RC_BATCH_S while inputs keep coming. Replies have the shape the desktop board service returns.
const RC_BATCH_S := 0.8
var rc_inputs := {}          # channel -> newest feature since the last batch
var rc_threat = null         # newest defense threat since the last batch
var rc_replies := {}         # channel -> newest reply
var rc_defense_reply = null
var rc_status := ""          # why live is off right now ("" while it works)
var rc_batch_running := false
var rc_batch_id := 0
var rc_retry_after_ms := 0

func rc_live_input(channel: int, feature: float) -> void:
	rc_inputs[channel] = feature
	_start_rc_batches()

func rc_live_threat(threat: float) -> void:
	rc_threat = threat
	_start_rc_batches()

func rc_live_reply(channel: int) -> Variant:
	return rc_replies.get(channel)

func _start_rc_batches() -> void:
	if not rc_batch_running and connected:
		rc_batch_running = true
		_rc_batch_loop.call_deferred()

func _rc_batch_loop() -> void:
	while connected and (not rc_inputs.is_empty() or rc_threat != null):
		if Time.get_ticks_msec() >= rc_retry_after_ms:
			var inputs := []
			for channel in rc_inputs:
				inputs.append({"channel": channel, "feature": rc_inputs[channel]})
			var body := {"request_id": rc_batch_id + 1, "inputs": inputs}
			if rc_threat != null:
				body["threat"] = rc_threat
			rc_inputs = {}
			rc_threat = null
			rc_batch_id += 1
			var result := await request("/api/game/rc-live/batch", HTTPClient.METHOD_POST, JSON.stringify(body))
			var data = result.get("data") if result.get("ok", false) else null
			if data is Dictionary and data.get("ok", false):
				rc_status = ""
				for key in data.get("replies", {}):
					rc_replies[int(key)] = data.replies[key]
				if data.get("defense") is Dictionary:
					rc_defense_reply = data.defense
			else:
				# Refused (another player, no bench time, switched off) or the service is starting.
				rc_status = str(data.get("error", "")) if data is Dictionary else str(result.get("error", "Messenger unavailable"))
				rc_replies = {}
				rc_defense_reply = null
				rc_retry_after_ms = Time.get_ticks_msec() + (3000 if data is Dictionary else 10000)
		await get_tree().create_timer(RC_BATCH_S, true).timeout
	rc_batch_running = false

func refresh_live_account() -> void:
	await refresh_account()
	live_usage_refresh_running = false

func request(path: String, method: int = HTTPClient.METHOD_GET, body: String = "", authenticated: bool = true, content_type: String = "application/json") -> Dictionary:
	var identity := generation
	var http := HTTPRequest.new()
	http.timeout = 15
	http.max_redirects = 0
	http.body_size_limit = 16777216
	add_child(http)
	var headers := PackedStringArray(["Content-Type: " + content_type])
	if authenticated:
		if not connected:
			http.queue_free()
			return {"ok": false, "error": "Sign in first."}
		headers.append("Authorization: Bearer " + access_token)
	var error := http.request(server_url + path, headers, method, body)
	if error != OK:
		http.queue_free()
		return {"ok": false, "error": "Could not start the connection."}
	var response: Array = await http.request_completed
	http.queue_free()
	if identity != generation:
		return {"ok": false, "superseded": true}
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "Server unavailable, certificate invalid, or connection timed out."}
	var data: Variant = JSON.parse_string(response[3].get_string_from_utf8()) if not response[3].is_empty() else null
	if response[1] < 200 or response[1] >= 300:
		if response[1] == 401:
			# In the browser the /play page renews the website token; pick it up and retry once.
			if OS.has_feature("web") and authenticated and identity == generation:
				var renewed := website_token()
				if not renewed.is_empty() and renewed != access_token:
					access_token = renewed
					return await request(path, method, body, authenticated, content_type)
			access_token = ""
			connected = false
			return {"ok": false, "error": "Sign-in failed or session expired. Sign in again."}
		var raw_detail: Variant = data.get("detail", "Request rejected") if data is Dictionary else "Request rejected"
		var detail := str(raw_detail)
		if raw_detail is Array:
			var messages := PackedStringArray()
			for entry in raw_detail:
				if entry is Dictionary:
					messages.append(str(entry.get("msg", "Invalid input")))
			detail = "; ".join(messages)
		return {"ok": false, "error": "HTTP %d: %s" % [response[1], detail.left(240)]}
	return {"ok": true, "data": data, "body": response[3]}

func show_error(result: Dictionary, fallback: String = "Unexpected server response") -> void:
	if not result.get("superseded", false):
		status_label.text = str(result.get("error", fallback))

func start_operation() -> bool:
	if busy:
		return false
	if not connected:
		status_label.text = "Sign in to vonNeuro Messenger first."
		return false
	busy = true
	return true

func load_nodes() -> void:
	var result := await request("/api/nodes")
	if result.get("ok", false) and result.data is Array:
		node_selector.clear()
		node_selector.add_item("Run on the Messenger server", -1)
		for node in result.data:
			if node is Dictionary and node.get("is_active", false):
				node_selector.add_item("%s (%s)" % [node.get("name", "Worker"), node.get("status", "unknown")], int(node.id))
	else:
		show_error(result, "Connected, but worker list could not be loaded.")

func submit_experiment() -> void:
	var payload := {"name": "Francis — VOLT spiking experiment", "job_type": "volt_experiment", "payload": {"args": ["--seed", str(int(seed_control.value)), "--windows", str(int(windows_control.value))]}, "timeout_seconds": 300}
	await submit_job(payload)

func instrument_arguments() -> Array[String]:
	var args: Array[String] = ["--samples", str(int(samples_control.value)), "--sample-rate", str(rate_control.value)]
	var channel := instrument_mode.get_selected_id()
	if channel > 0:
		args.append_array(["--channel", str(channel), "--waveform", waveform_control.get_item_text(waveform_control.selected), "--amplitude", str(amplitude_control.value), "--offset", str(offset_control.value), "--frequency", str(frequency_control.value), "--duration", str(duration_control.value)])
	return args

func submit_instrument() -> void:
	if instrument_mode.get_selected_id() > 0 and duration_control.value > samples_control.value / rate_control.value:
		status_label.text = "Increase the scope window (samples / sample rate) to cover the output duration."
		return
	await submit_job({"name": "vonNeuro — scope / wavegen measurement", "job_type": "messenger_instrument", "payload": {"args": instrument_arguments()}, "timeout_seconds": 60})

func submit_job(payload: Dictionary) -> void:
	if not start_operation():
		return
	var node_id := node_selector.get_selected_id()
	# The first item is the local server; Godot auto-assigns an ID to add_item(..., -1).
	if node_selector.selected > 0 and node_id >= 0:
		payload["node_id"] = node_id
	status_label.text = "Submitting experiment…"
	# Do not automatically retry submissions: an uncertain response may still mean a job was created.
	var result := await request("/api/jobs", HTTPClient.METHOD_POST, JSON.stringify(payload))
	if result.get("ok", false) and result.data is Dictionary and result.data.has("id"):
		status_label.text = "Job #%d submitted (%s). Refresh jobs to follow progress." % [int(result.data.id), result.data.get("status", "queued")]
		await load_jobs(int(result.data.id))
	else:
		show_error(result)
	busy = false

func refresh_jobs() -> void:
	if not start_operation():
		return
	await load_jobs(selected_job())
	await refresh_account()
	busy = false

func load_jobs(preferred: int = -1) -> void:
	# vonNeuro Messenger refreshes a remote worker's state through the per-job endpoint.
	if preferred >= 0:
		var detail := await request("/api/jobs/%d" % preferred)
		if detail.get("ok", false) and detail.data is Dictionary:
			status_label.text = "Job #%d: %s" % [preferred, detail.data.get("status", "unknown")]
			if detail.data.get("status") == "failed":
				status_label.text += " · " + str(detail.data.get("logs", "")).left(240)
		elif not detail.get("ok", false):
			show_error(detail)
			return
	var result := await request("/api/jobs")
	if result.get("ok", false) and result.data is Array:
		jobs.clear()
		job_ids.clear()
		for job in result.data:
			if job is Dictionary and job.has("id"):
				job_ids.append(int(job.id))
				jobs.add_item("#%d · %s · %s" % [int(job.id), job.get("status", "unknown"), job.get("name", "")])
				if int(job.id) == preferred:
					jobs.select(job_ids.size() - 1)
		if job_ids.is_empty():
			status_label.text = "Connected. No jobs yet."
	else:
		show_error(result)

func selected_job() -> int:
	var selected := jobs.get_selected_items()
	return job_ids[selected[0]] if not selected.is_empty() and selected[0] < job_ids.size() else -1

func cancel_selected() -> void:
	var job_id := selected_job()
	if job_id < 0:
		status_label.text = "Select a job to cancel."
		return
	if not start_operation():
		return
	var result := await request("/api/jobs/%d" % job_id, HTTPClient.METHOD_DELETE)
	if result.get("ok", false):
		status_label.text = "Cancellation requested for job #%d." % job_id
		await load_jobs(job_id)
	else:
		show_error(result)
	busy = false

func download_selected() -> void:
	var job_id := selected_job()
	if job_id < 0:
		status_label.text = "Select a completed VOLT experiment."
		return
	if not start_operation():
		return
	var result := await request("/api/jobs/%d/outputs/measurements.json" % job_id)
	if result.get("ok", false):
		var destination := results_directory + "/job-%d-measurements.json" % job_id
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(results_directory))
		var file := FileAccess.open(destination, FileAccess.WRITE)
		if file:
			file.store_buffer(result.body)
			file.close()
			status_label.text = "Saved: " + ProjectSettings.globalize_path(destination)
		else:
			status_label.text = "Could not save the result file."
	else:
		show_error(result)
	busy = false
