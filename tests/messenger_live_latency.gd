extends SceneTree

class SlowUsageConnection extends "res://scripts/messenger_connection.gd":
	var usage_requests := 0
	var usage_finished := false
	func request(path: String, _method: int = HTTPClient.METHOD_GET, _body: String = "", _authenticated: bool = true, _content_type: String = "application/json") -> Dictionary:
		if path == "/api/billing/usage":
			usage_requests += 1
			await get_tree().create_timer(.2).timeout
			usage_finished = true
			return {"ok": true, "data": {"remaining_seconds": 290}}
		return {"ok": true, "data": {"ok": true, "measurement_id": 1}}

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var connection := SlowUsageConnection.new()
	root.add_child(connection)
	connection.build_dialog()
	connection.connected = true
	connection.username = "latency-test"
	var first := await connection.live_request("dual_reservoir", {"action": "step"})
	var second := await connection.live_request("dual_reservoir", {"action": "step"})
	var immediate: bool = first.ok and second.ok and not connection.usage_finished
	await process_frame
	var single_request: bool = connection.usage_requests == 1
	await create_timer(.3).timeout
	var completed: bool = connection.usage_finished and not connection.live_usage_refresh_running
	print("PASS: " if immediate else "FAIL: ", "Measurements return before slow usage refresh")
	print("PASS: " if single_request else "FAIL: ", "Usage refresh is throttled with no concurrent duplicates")
	print("PASS: " if completed else "FAIL: ", "Background refresh completes")
	connection.queue_free()
	await process_frame
	quit(0 if immediate and single_request and completed else 1)
