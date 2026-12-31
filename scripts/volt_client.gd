extends Node
## Generic VOLT pre/post-processing call. No enemy behavior or device access here.
@export var endpoint := "http://127.0.0.1:8765/process"
@export var auto_start_emulator := true
@export_enum("pursuit", "defense") var emulator_role := "pursuit"
var next_id := 0
var active_calls := 0

func live_request(action: String, owner: String, token: String = "", feature: float = 0.0) -> Dictionary:
	if action == "claim" and ProjectSettings.get_setting("hardware/live/auto_start", true):
		var manager := get_node_or_null("/root/LocalLiveService")
		if manager != null:
			var startup: Dictionary = await manager.ensure_ready()
			if not startup.get("ok", false):
				return startup
	return await _send("http://127.0.0.1:8766/live", {
		"action": action, "owner": owner, "token": token, "feature": feature}, "hardware")

func prepare_emulator() -> Dictionary:
	# Custom endpoints remain explicit; never spawn a replacement for a remote service.
	if not auto_start_emulator or endpoint != "http://127.0.0.1:8765/process":
		return {"ok": true, "endpoint": endpoint}
	var manager := get_node_or_null("/root/LocalEmulator")
	if manager == null:
		return {"ok": false, "error": "Local simulator manager is missing; restart the game."}
	return await manager.ensure_ready(emulator_role)

func process_data(program: String, inputs: Dictionary) -> Dictionary:
	return await _send(endpoint, {"program": program, "inputs": inputs}, "software")

func execute_pipeline(preprocessing: Dictionary, backend: Dictionary, postprocessing: Dictionary = {}, sample_count: int = 256, state: Dictionary = {}) -> Dictionary:
	var payload := {"preprocess": preprocessing, "backend": backend, "sample_count": sample_count, "state": state}
	if not postprocessing.is_empty():
		payload["postprocess"] = postprocessing
	return await _send(endpoint.trim_suffix("/process") + "/execute", payload, "emulated")

func _send(url: String, payload: Dictionary, execution: String) -> Dictionary:
	# Hardware requests keep their live endpoint and never start an emulator.
	if execution != "hardware":
		var local := await prepare_emulator()
		if not local.get("ok", false):
			return local
		url = str(local.endpoint).trim_suffix("/process") + ("/execute" if url.ends_with("/execute") else "/process")
	if active_calls >= 16:
		return {"ok": false, "error": "VOLT client busy"}
	active_calls += 1
	next_id += 1
	var request_id := next_id
	var http := HTTPRequest.new()
	http.timeout = 2.0 if execution == "hardware" else 0.5
	http.body_size_limit = 1048576
	add_child(http)
	payload["request_id"] = request_id
	var error := http.request(url, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, JSON.stringify(payload))
	if error != OK:
		http.queue_free()
		active_calls -= 1
		return {"ok": false, "error": "VOLT service unavailable"}
	var response: Array = await http.request_completed
	http.queue_free()
	active_calls -= 1
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "VOLT service unavailable or timed out (HTTP result %d)" % response[0]}
	var data = JSON.parse_string(response[3].get_string_from_utf8())
	if not data is Dictionary:
		return {"ok": false, "error": "Invalid VOLT response"}
	if response[1] != 200 or not data.get("ok", false):
		return {"ok": false, "error": str(data.get("error", "VOLT processing failed"))}
	if data.get("request_id", -1) != request_id or data.get("execution", "") != execution:
		return {"ok": false, "error": "Unexpected VOLT response identity"}
	return data
