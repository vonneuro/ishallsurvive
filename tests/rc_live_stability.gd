extends SceneTree
## Real Studio reliability check. Twelve >=5 s periods; no calibration writes.
const Readout = preload("res://scripts/rc_readout.gd")
var client: Node
var token := ""
var owner := "rc-stability-check"
var readout: RefCounted
var captures := 0
var reclaims := 0
var worst_ms := 0
var recoveries := 0
var calibration_before := ""
var summaries: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("run")

func finish(code: int, message: String) -> void:
	print(message)
	if not token.is_empty():
		await client.live_request("release", owner, token)
	var calibration_after := FileAccess.get_file_as_string(Readout.rc_calibration_file) if FileAccess.file_exists(Readout.rc_calibration_file) else ""
	if calibration_after != calibration_before:
		code = 1
		message += "; calibration was changed outside this test"
	var file := FileAccess.open(ProjectSettings.globalize_path("res://../.local-tools/rc-live-stability.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"ok": code == 0, "message": message,
			"captures": captures, "reclaims": reclaims, "recoveries": recoveries, "worst_request_ms": worst_ms, "periods": summaries}))
	quit(code)

func claim_when_available() -> bool:
	var deadline := Time.get_ticks_msec() + 120000
	var last_error := ""
	while Time.get_ticks_msec() < deadline:
		var claim: Dictionary = await client.live_request("claim", owner)
		if claim.get("ok", false):
			token = claim.token
			reclaims += 1
			return true
		var message: String = claim.get("error", "Unknown connection error")
		if message != last_error:
			print("Waiting for Studio: ", message)
			last_error = message
		await create_timer(1.0).timeout
	return false

func run() -> void:
	client = preload("res://scripts/volt_client.gd").new()
	root.add_child(client)
	readout = Readout.new()
	calibration_before = FileAccess.get_file_as_string(Readout.rc_calibration_file) if FileAccess.file_exists(Readout.rc_calibration_file) else ""
	for period in range(12):
		if not await claim_when_available():
			await finish(1, "Studio did not become available within two minutes")
			return
		var target := -1.0 if period % 2 == 0 else 1.0
		var started := Time.get_ticks_msec()
		var first_v := 0.0
		var last_v := 0.0
		var count := 0
		while Time.get_ticks_msec() - started < 5000:
			var requested := Time.get_ticks_msec()
			var reply: Dictionary = await client.live_request("step", owner, token, target)
			worst_ms = maxi(worst_ms, Time.get_ticks_msec() - requested)
			if not reply.get("ok", false):
				print("Capture interrupted at period %d: %s" % [period + 1, reply.get("error", "Unknown error")])
				await client.live_request("release", owner, token)
				token = ""
				if not await claim_when_available():
					await finish(1, "Studio did not reconnect within two minutes")
					return
				recoveries += 1
				started = Time.get_ticks_msec()
				print("Studio reconnected; resuming sustained input")
				continue
			if readout.ready and not readout.accept(reply, target, Time.get_ticks_msec() / 1000.0):
				await finish(1, "Readout rejected capture: %s" % readout.error)
				return
			var value = reply.get("result", {}).get("value")
			if not (value is float or value is int) or not is_finite(value) or reply.get("postprocess_input_unit") != "V":
				await finish(1, "Invalid physical voltage response")
				return
			last_v = value
			if count == 0:
				first_v = last_v
			captures += 1
			count += 1
			await create_timer(.05).timeout
		var summary := {"period": period + 1, "drive_v": 5.0 if target < 0 else 0.0,
			"first_v": first_v, "last_v": last_v, "captures": count}
		summaries.append(summary)
		print("Period %d/12: %.1f V input, CH1 %.3f -> %.3f V, %d captures" % [period + 1, summary.drive_v, first_v, last_v, count])
		if period == 5:
			# Stop polling long enough for the lease to expire. Then prove that a
			# stale token is refused and the next period acquires a new token.
			await create_timer(3.5).timeout
			var expired: Dictionary = await client.live_request("step", owner, token, target)
			if expired.get("ok", false) or not str(expired.get("error", "")).contains("Session expired"):
				await finish(1, "Lease expiry did not reject the stale drive token")
				return
			print("Lease expiry rejected the stale token; calibration unchanged")
		else:
			var released: Dictionary = await client.live_request("release", owner, token)
			if not released.get("ok", false):
				await finish(1, "Release failed: %s" % released.get("error", "Unknown error"))
				return
		token = ""
	await finish(0, "STABILITY PASSED: %d captures, %d channel claims, %d reconnects, lease-expiry recovery, worst request %d ms; calibration unchanged" % [captures, reclaims, recoveries, worst_ms])
