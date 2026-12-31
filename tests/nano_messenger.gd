extends SceneTree
## Explicit mock-only integration against a running Messenger server.
## Set NANO_TEST_USER and NANO_TEST_PASSWORD; never opens a physical port.
func _initialize() -> void:
	ProjectSettings.set_setting("hardware/live/auto_start", false)
	call_deferred("run")

func run() -> void:
	var messenger := root.get_node("MessengerConnection")
	messenger.server_url = "http://127.0.0.1:8765"
	var username := OS.get_environment("NANO_TEST_USER")
	var password := OS.get_environment("NANO_TEST_PASSWORD")
	if username.is_empty() or password.is_empty():
		push_error("Set explicit Nano test credentials")
		quit(1)
		return
	var login: Dictionary = await messenger.request("/api/auth/login", HTTPClient.METHOD_POST, "username=" + username.uri_encode() + "&password=" + password.uri_encode(), false, "application/x-www-form-urlencoded")
	if not login.get("ok", false):
		push_error("Test sign-in failed")
		quit(1)
		return
	messenger.access_token = login.data.access_token
	messenger.connected = true
	var nano := root.get_node("NanoSource")
	var connection: Dictionary = await nano.call_api("command", HTTPClient.METHOD_POST, {"action":"connect", "data":{"mode":"mock"}})
	if not connection.get("ok", false):
		push_error(nano.message)
		quit(1)
		return
	await nano.command("load", {"J":[[0,.7],[.7,0]], "h":[0,0], "temperature":1, "seed":42})
	await nano.sample_once()
	var valid: bool = nano.spins.size() == 2 and nano.source_mode == "mock" and nano.message.begins_with("NANO MOCK")
	print("Messenger → Nano mock → Godot vector: ", nano.spins, " / ", nano.message)
	await nano.command("disconnect")
	quit(0 if valid else 1)
