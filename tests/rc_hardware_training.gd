extends SceneTree
## Explicit real 5 V / 0 V bench training, with >=5 seconds at each level.
const Readout = preload("res://scripts/rc_readout.gd")
var client: Node
var readout: RefCounted
var token := ""
var records: Array[Dictionary] = []
var owner := "codex-rc-training"
var request_id := 0

func _initialize() -> void:
	call_deferred("run")

func request(action: String, target: float = 1.0) -> Dictionary:
	request_id += 1
	var http := HTTPRequest.new()
	http.timeout = 5.0
	root.add_child(http)
	var body := JSON.stringify({"request_id": request_id, "owner": owner,
		"token": token, "action": action, "feature": target})
	var err := http.request("http://127.0.0.1:8766/live", PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, body)
	if err != OK:
		http.queue_free()
		return {"ok": false, "error": error_string(err)}
	var response: Array = await http.request_completed
	http.queue_free()
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "error": "HTTP transport error %s" % response[0]}
	var data = JSON.parse_string(response[3].get_string_from_utf8())
	return data if data is Dictionary else {"ok": false, "error": "Invalid response"}

func finish(exit_status: int, message: String) -> void:
	print(message)
	if not token.is_empty():
		await request("release")
	var path := ProjectSettings.globalize_path("res://../.local-tools/rc-hardware-training.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"message": message, "weight": readout.weight,
			"bias": readout.bias, "ready": readout.ready, "correct_sides": readout.correct_sides,
			"records": records}))
	quit(exit_status)

func run() -> void:
	readout = Readout.new(false)
	var claim: Dictionary = await request("claim")
	if not claim.get("ok", false) or claim.get("profile") != "led_rc":
		await finish(1, "Cannot claim RC hardware: %s" % claim.get("error", "Wrong profile"))
		return
	token = claim.token
	for phase in ["train", "check"]:
		for target in [-1.0, 1.0]:
			var side := 0 if target < 0 else 1
			var started := Time.get_ticks_msec()
			var first_voltage := 0.0
			var last_voltage := 0.0
			var samples := 0
			print("%s: holding %.1f V for at least 5 seconds" % [phase, 5.0 if target < 0 else 0.0])
			while true:
				var reply: Dictionary = await request("step", target)
				if not reply.get("ok", false):
					await finish(1, "Hardware step failed: %s" % reply.get("error", "Unknown error"))
					return
				var now := Time.get_ticks_msec() / 1000.0
				last_voltage = reply.result.value
				if samples == 0:
					first_voltage = last_voltage
				samples += 1
				records.append({"phase": phase, "target": target, "time": now,
					"voltage_v": last_voltage, "drive_voltage_v": reply.drive_voltage_v,
					"capture": reply.capture, "playback": reply.playback})
				if not readout.accept(reply, target, now):
					await finish(1, "Readout failed: %s" % readout.error)
					return
				if samples % 8 == 0:
					print("CH1 %.4f V / %s" % [last_voltage, readout.status])
				var count: int = readout.train_sides[side] if phase == "train" else readout.check_sides[side]
				var required := 32 if phase == "train" else 16
				if Time.get_ticks_msec() - started >= 5000 and count >= required:
					break
				if Time.get_ticks_msec() - started >= 20000:
					await finish(1, "Training period exceeded 20 seconds")
					return
				await create_timer(.05).timeout
			print("CH1 start %.4f V -> end %.4f V (%d captures)" % [first_voltage, last_voltage, samples])
	await finish(0 if readout.ready else 1,
		"RC TRAINING %s: weight=%.8f bias=%.8f L=%d/16 R=%d/16; calibration=%s" % [
			"PASSED" if readout.ready else "FAILED", readout.weight, readout.bias,
			readout.correct_sides[0], readout.correct_sides[1], ProjectSettings.globalize_path(Readout.rc_calibration_file)])
