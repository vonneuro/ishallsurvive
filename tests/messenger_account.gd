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
	var test_directory := OS.get_environment("MESSENGER_TEST_DIR")
	if test_directory.is_empty():
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(test_directory)
	connection.settings_path = test_directory + "/account-test.cfg"
	connection.open_settings()
	connection.url_field.text = "http://127.0.0.1:18765"
	connection.user_field.text = "game_trial_" + str(Time.get_ticks_usec())
	connection.email_field.text = connection.user_field.text + "@example.com"
	connection.password_field.text = "game-trial-pass42"
	await connection.register_account()
	check(connection.status_label.text.contains("Account created") and connection.password_field.text.is_empty(), "Game creates account and clears password")
	connection.password_field.text = "game-trial-pass42"
	await connection.sign_in()
	check(connection.connected, "Created game account signs in")
	if not connection.connected:
		print(connection.status_label.text)
		quit(1)
		return
	check(connection.usage_label.text.contains("300s remaining") and connection.usage_label.text.contains("$1.00 USD/hour"), "Game shows trial balance and preview rate")
	connection.windows_control.value = 4
	await connection.submit_experiment()
	var job_id: int = connection.selected_job()
	check(job_id > 0, "Personal account submits server job")
	if job_id < 0:
		print(connection.status_label.text)
		connection.sign_out()
		quit(1)
		return
	var completed := false
	for attempt in range(40):
		var result: Dictionary = await connection.request("/api/jobs/%d" % job_id)
		if result.get("ok", false) and result.data.get("status") == "done":
			completed = true
			break
		await create_timer(.2).timeout
	check(completed, "Personal account experiment completes")
	await connection.refresh_jobs()
	var usage: Dictionary = await connection.request("/api/billing/usage")
	check(usage.get("ok", false) and usage.data.get("remaining_seconds", 300) < 300 and usage.data.get("billed_seconds", 0) >= 1, "Execution deducts trial time once")
	check(connection.usage_label.text.contains("usage value") and connection.usage_label.text.contains("no money charged"), "Game displays usage value and preview policy")
	connection.sign_out()
	DirAccess.remove_absolute(connection.settings_path)
	quit(1 if failures else 0)
