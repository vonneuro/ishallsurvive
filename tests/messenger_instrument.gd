extends SceneTree

var failures := 0

func _initialize() -> void:
	ProjectSettings.set_setting("hardware/live/auto_start", false)
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func run() -> void:
	var connection = root.get_node("MessengerConnection")
	connection.open_settings()
	check(connection.dialog.title == "vonNeuro Messenger", "Messenger branding loads")
	var args: Array = connection.instrument_arguments()
	check(not args.has("--channel"), "Scope-only job does not request output")
	connection.instrument_mode.select(2)
	args = connection.instrument_arguments()
	check(args[args.find("--channel") + 1] == "2", "W2 selection routes to channel 2")
	check(args[args.find("--waveform") + 1] == "sine", "Waveform is passed to the runner")
	connection.duration_control.value = 1
	await connection.submit_instrument()
	check(connection.status_label.text.contains("scope window"), "Short capture is rejected before job submission")
	check(not connection.busy, "Invalid capture leaves the connection available")
	connection.sign_out()
	quit(1 if failures else 0)
