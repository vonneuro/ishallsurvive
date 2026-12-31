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
	connection.settings_path = "user://messenger-integration-test.cfg"
	connection.results_directory = "user://messenger-test-results"
	var test_directory := OS.get_environment("MESSENGER_TEST_DIR")
	if not test_directory.is_empty():
		DirAccess.make_dir_recursive_absolute(test_directory)
		connection.settings_path = test_directory + "/messenger-integration-test.cfg"
		connection.results_directory = test_directory + "/messenger-test-results"
	connection.open_settings()
	connection.url_field.text = "http://127.0.0.1:18765"
	connection.user_field.text = "francis_test"
	connection.password_field.text = "incorrect"
	await connection.sign_in()
	check(not connection.connected, "Wrong password is rejected")
	connection.password_field.text = "test & password=42"
	await connection.sign_in()
	check(connection.connected and connection.password_field.text.is_empty(), "Sign-in encodes special characters and clears the password")
	if not connection.connected:
		print(connection.status_label.text)
		quit(1)
		return
	check(connection.node_selector.item_count == 2, "vonNeuro Messenger returns the registered worker")
	connection.node_selector.select(1)
	connection.windows_control.value = 4
	await connection.submit_experiment()
	var job_id: int = connection.selected_job()
	check(job_id > 0, "The game submits a VOLT experiment to the selected worker")
	var job: Dictionary = {}
	for attempt in range(40):
		var result: Dictionary = await connection.request("/api/jobs/%d" % job_id)
		if result.get("ok", false):
			job = result.data
		if job.get("status") in ["done", "failed", "cancelled"]:
			break
		await create_timer(.25).timeout
	check(job.get("status") == "done", "Signed worker job runs to completion without a local user account")
	if job.get("status") != "done":
		print(job.get("logs", "No worker logs"))
	var outputs: Dictionary = await connection.request("/api/jobs/%d/outputs" % job_id)
	check(outputs.get("ok", false) and outputs.data is Array and not outputs.data.is_empty(), "Master retrieves the signed worker output listing")
	await connection.refresh_jobs()
	check(connection.jobs.get_item_text(0).contains("done"), "Refreshing selected job updates its remote status")
	await connection.download_selected()
	var result_path: String = connection.results_directory + "/job-%d-measurements.json" % job_id
	check(FileAccess.file_exists(result_path), "The game downloads measurements from the remote worker")
	if FileAccess.file_exists(result_path):
		var measurements: Variant = JSON.parse_string(FileAccess.get_file_as_string(result_path))
		check(measurements is Dictionary and measurements.get("protocol") == "volt-experiment/1" and measurements.get("windows") == 4, "Downloaded artifact contains the requested VOLT experiment")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(result_path))
	var settings := ConfigFile.new()
	settings.load(connection.settings_path)
	check(settings.get_section_keys("connection").size() == 2 and not settings.has_section_key("connection", "password") and not settings.has_section_key("connection", "access_token"), "Only URL and username are persisted")
	connection.access_token = "expired-token"
	await connection.refresh_jobs()
	check(not connection.connected and connection.access_token.is_empty(), "Expired token clears the session and asks for sign-in")
	connection.sign_out()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(connection.settings_path))
	print("vonNeuro Messenger connection checks: %d failures" % failures)
	quit(1 if failures else 0)
