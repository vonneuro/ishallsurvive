@tool
extends Node
## Shared editor/game startup. Opening the device does not submit drive steps.
signal startup_finished
const ENDPOINT := "http://127.0.0.1:8766"
var starting := false
var error := ""
var child_pid := -1
var retry_after_msec := 0
var last_status: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Acquire USB lazily on an explicit live claim. The title screen/editor must
	# not grab the Studio away from the separate two-channel level-0 bench.
	# live_request() still starts the legacy service when that mode is selected.

func expected_serial() -> String:
	return str(ProjectSettings.get_setting("hardware/live/serial", "SN:210384B2FA20"))

func expected_profile() -> String:
	return str(ProjectSettings.get_setting("hardware/live/profile", "led_rc"))

func status_matches(data: Dictionary) -> bool:
	var device = data.get("device", {})
	return data.get("ok", false) and data.get("execution") == "hardware" and data.get("profile", "pulse") == expected_profile() and device is Dictionary and device.get("serial") == expected_serial() and float(data.get("peak_v", -1)) == float(ProjectSettings.get_setting("hardware/live/peak_voltage", 5.0))

func probe() -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 1.5
	http.body_size_limit = 16384
	add_child(http)
	if http.request(ENDPOINT + "/status") != OK:
		http.queue_free()
		return {}
	var response: Array = await http.request_completed
	http.queue_free()
	if response[0] != HTTPRequest.RESULT_SUCCESS or response[1] != 200:
		return {}
	var data = JSON.parse_string(response[3].get_string_from_utf8())
	return data if data is Dictionary else {}

func recover_device() -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 5.0
	add_child(http)
	var body := JSON.stringify({"request_id": 0, "owner": "godot-live-recovery", "action": "recover"})
	if http.request(ENDPOINT + "/live", PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, body) != OK:
		http.queue_free()
		return {"ok": false, "error": "Live recovery request could not connect"}
	var response: Array = await http.request_completed
	http.queue_free()
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "Live device recovery timed out"}
	var data = JSON.parse_string(response[3].get_string_from_utf8())
	return data if data is Dictionary else {"ok": false, "error": "Invalid recovery response"}

func ensure_ready() -> Dictionary:
	if OS.has_feature("web"):
		# The browser cannot start Python or reach 127.0.0.1 devices; live hardware goes through Messenger.
		error = "Local live hardware runs only in the desktop game; in the browser use the Messenger modes."
		return result()
	if starting:
		await startup_finished
		return result()
	if Time.get_ticks_msec() < retry_after_msec:
		return result()
	starting = true
	error = ""
	last_status = await probe()
	if not last_status.is_empty():
		if not last_status.get("ok", false) and not str(last_status.get("error", "")).is_empty():
			# Verify identity before asking this service to reopen its device.
			var identity := last_status.duplicate()
			identity["ok"] = true
			if status_matches(identity):
				var recovered: Dictionary = await recover_device()
				last_status = await probe()
				if not recovered.get("ok", false) or not status_matches(last_status):
					error = "Live device error: " + str(recovered.get("error", "Reconnect the Studio"))
			else:
				error = "Live device error: " + str(last_status.error)
		elif not status_matches(last_status):
			error = "Live service is running with different device/profile/voltage settings. Stop it and retry."
	else:
		await launch()
	starting = false
	if not error.is_empty():
		retry_after_msec = Time.get_ticks_msec() + 5000
		push_warning(error)
	else:
		print("Live hardware ready: %s / %s" % [expected_serial(), expected_profile()])
	startup_finished.emit()
	return result()

func result() -> Dictionary:
	return {"ok": error.is_empty() and status_matches(last_status), "endpoint": ENDPOINT, "error": error}

func launch() -> void:
	var script := ProjectSettings.globalize_path("res://../Hardware/game_live_service.py")
	if not FileAccess.file_exists(script):
		error = "Live service files are missing. Open Godot from the vonNeuro checkout."
		return
	var candidates: Array[String] = []
	var configured := OS.get_environment("VOLT_PYTHON")
	if not configured.is_empty():
		candidates.append(configured)
	else:
		if OS.get_name() == "Windows":
			var install_root := OS.get_environment("LOCALAPPDATA").path_join("Programs/Python")
			var directory := DirAccess.open(install_root)
			if directory != null:
				var versions := directory.get_directories()
				versions.sort()
				versions.reverse()
				for version in versions:
					var executable := install_root.path_join(version).path_join("python.exe")
					if version.begins_with("Python") and FileAccess.file_exists(executable):
						candidates.append(executable)
		for path in ["/opt/anaconda3/bin/python", "/opt/homebrew/bin/python3", "/usr/local/bin/python3"]:
			if FileAccess.file_exists(path):
				candidates.append(path)
		candidates.append("python3")
		candidates.append("python")
	var arguments := PackedStringArray(["-B", script, "--serial", expected_serial(),
		"--peak-voltage", str(ProjectSettings.get_setting("hardware/live/peak_voltage", 5.0)),
		"--voltage-limit", str(ProjectSettings.get_setting("hardware/live/voltage_limit", 5.01)),
		"--profile", expected_profile()])
	for python in candidates:
		child_pid = OS.create_process(python, arguments, false)
		if child_pid <= 0:
			continue
		var deadline := Time.get_ticks_msec() + 6000
		while Time.get_ticks_msec() < deadline:
			last_status = await probe()
			if status_matches(last_status):
				return
			if not last_status.is_empty():
				error = "Port 8766 is occupied by a different live service."
				return
			if not OS.is_process_running(child_pid):
				break
			await get_tree().create_timer(.2, true).timeout
		# Stop only this unsuccessful startup, never an existing service.
		if OS.is_process_running(child_pid):
			OS.kill(child_pid)
		child_pid = -1
	error = "Could not start live hardware. Check the Studio USB connection, close WaveForms, and see .local-tools/godot-live-service.log. VOLT_PYTHON can select Python."

func _exit_tree() -> void:
	# The editor and launched game share this service. Keep it available across
	# game restarts; every hardware drive remains bounded by the service timer.
	pass
