extends SceneTree
const Manager = preload("res://scripts/local_live_service.gd")
var failures := 0

class FakeManager extends Manager:
	var available := false
	var launches := 0
	var wrong_profile := false
	var device_error := false
	var recoveries := 0
	var fail_recovery := false
	func probe() -> Dictionary:
		await get_tree().process_frame
		if not available:
			return {}
		return {"ok": not device_error, "error": "USB disconnected" if device_error else "", "execution": "hardware", "profile": "pulse" if wrong_profile else "led_rc",
			"peak_v": 5.0, "device": {"serial": "SN:210384B2FA20"}, "occupied": false}
	func launch() -> void:
		launches += 1
		await get_tree().process_frame
		available = true
		last_status = await probe()
	func recover_device() -> Dictionary:
		recoveries += 1
		await get_tree().process_frame
		if fail_recovery:
			return {"ok": false, "error": "USB disconnected"}
		device_error = false
		return {"ok": true}

func check(ok: bool, message: String) -> void:
	print("PASS: " if ok else "FAIL: ", message)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var manager := FakeManager.new()
	root.add_child(manager)
	var first: Dictionary = await manager.ensure_ready()
	check(first.ok and manager.launches == 1, "Unavailable live service launches and is verified before use")
	var reused: Dictionary = await manager.ensure_ready()
	check(reused.ok and manager.launches == 1, "An existing matching service is reused")
	manager.available = false
	var recovered: Dictionary = await manager.ensure_ready()
	check(recovered.ok and manager.launches == 2, "A stopped service is restarted on the next claim")
	manager.device_error = true
	var reconnected: Dictionary = await manager.ensure_ready()
	check(reconnected.ok and manager.recoveries == 1 and manager.launches == 2, "A device error reopens the existing service without launching a competing driver")
	manager.device_error = true
	manager.fail_recovery = true
	var absent: Dictionary = await manager.ensure_ready()
	check(not absent.ok and absent.error.contains("USB disconnected"), "Recovery failure retains the actual device error for the user")
	manager.device_error = false
	manager.fail_recovery = false
	manager.retry_after_msec = 0
	manager.wrong_profile = true
	var mismatch: Dictionary = await manager.ensure_ready()
	check(not mismatch.ok and manager.launches == 2 and mismatch.error.contains("different"), "A different service is reported without launching a competing driver")
	check(not manager.status_matches({"ok": true, "execution": "emulated", "profile": "led_rc", "peak_v": 5, "device": {"serial": "SN:210384B2FA20"}}), "Software cannot masquerade as the hardware service")
	manager.queue_free()
	await process_frame
	quit(1 if failures else 0)
