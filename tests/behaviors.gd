extends SceneTree
const Config = preload("res://scripts/enemy_config.gd")
const Provider = preload("res://scripts/decision_provider.gd")
const Adapter = preload("res://scripts/coprocessor_adapter.gd")
var failures := 0

func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		push_error(description)
	else:
		print("PASS: ", description)

func _initialize() -> void:
	var config := Config.new()
	config.random_seed = 42
	var a := Provider.new(config)
	var b := Provider.new(config)
	var commands := {}
	var reproducible := true
	for i in range(100):
		var command := a.decide(0.2, Vector2.ZERO, Vector2.ZERO, -100, 100)
		reproducible = reproducible and command == b.decide(0.2, Vector2.ZERO, Vector2.ZERO, -100, 100)
		commands[command] = true
	check(reproducible and commands.size() == 3, "Seeded wander reproduces left, idle, and right choices")
	config.mode = Config.Mode.FOLLOW
	check(a.decide(0.02, Vector2.ZERO, Vector2(100, 0), -200, 200) == 1, "Follow moves toward player on right")
	check(a.decide(0.02, Vector2.ZERO, Vector2(-100, 0), -200, 200) == -1, "Follow moves toward player on left")
	check(a.decide(0.02, Vector2.ZERO, Vector2(10, 0), -200, 200) == 0, "Follow respects stopping distance")
	check(a.decide(0.02, Vector2(200, 0), Vector2(300, 0), -200, 200) <= 0, "Platform bounds override outward pursuit")
	config.mode = Config.Mode.NEUROMORPHIC
	var command := 0.0
	for i in range(60):
		command = a.decide(1.0 / 60, Vector2.ZERO, Vector2(100, 0), -200, 200)
	check(command > 0.1 and a.membrane.y > 0, "Neural integration produces rightward motor activity")
	for i in range(120):
		command = a.decide(1.0 / 60, Vector2.ZERO, Vector2(-100, 0), -200, 200)
	check(command < -0.1, "Neural activity reverses when target crosses")
	for i in range(180):
		command = a.decide(1.0 / 60, Vector2.ZERO, Vector2(2000, 0), -200, 200)
	check(absf(command) < 0.01, "Neural motor decays without sensory input")
	config.mode = Config.Mode.COPROCESSOR
	var device := Adapter.new()
	var hw := Provider.new(config, device)
	check(hw.decide(0.02, Vector2.ZERO, Vector2(100, 0), -200, 200) == 1 and hw.status.contains("OFFLINE"), "Absent hardware falls back immediately")
	device.connected = true
	hw.decide(0.02, Vector2.ZERO, Vector2(100, 0), -200, 200)
	var request_id: int = hw.pending
	device.deliver_result(request_id + 10, -1)
	check(hw.result_time == -INF, "Unmatched hardware results ignored")
	device.deliver_result(request_id, NAN)
	check(hw.result_time == -INF, "Nonfinite hardware results ignored")
	device.deliver_result(request_id, -0.5)
	check(hw.decide(0.02, Vector2.ZERO, Vector2(100, 0), -200, 200) == -0.5 and hw.status == "HW LIVE", "Matching hardware result controls movement")
	check(hw.decide(0.6, Vector2.ZERO, Vector2(100, 0), -200, 200) == 1, "Expired hardware result falls back")
	device.deliver_result(request_id, -1)
	check(hw.decide(0.02, Vector2.ZERO, Vector2(100, 0), -200, 200) == 1, "Late response cannot restore stale control")
	device.connected = false
	hw.decide(0.02, Vector2.ZERO, Vector2(100, 0), -200, 200)
	check(hw.pending == -1 and hw.status.contains("OFFLINE"), "Disconnect invalidates pending request")
	config.mode = Config.Mode.PBIT
	a.set_config(config)
	check(a.decide(.02, Vector2.ZERO, Vector2.ZERO, -100, 100) == 0, "P-bit waits for its first measurement")
	check(a.accept_pbit(1) and a.decide(.02, Vector2.ZERO, Vector2(-50, 0), -100, 100) == 1, "Positive p-bit moves right regardless of player position")
	check(a.decide(2, Vector2.ZERO, Vector2.ZERO, -100, 100) == 1, "P-bit holds direction between measurements")
	check(a.accept_pbit(-1) and a.decide(.02, Vector2.ZERO, Vector2(50, 0), -100, 100) == -1, "Negative p-bit moves left")
	check(not a.accept_pbit(0) and not a.accept_pbit(NAN), "Invalid p-bit values cannot steer")
	check(a.decide(.02, Vector2(-100, 0), Vector2.ZERO, -100, 100) == 1 and a.decide(.02, Vector2(-99, 0), Vector2.ZERO, -100, 100) == 1, "Platform bounce holds without edge jitter")
	a.reject_pbit()
	check(a.decide(.02, Vector2.ZERO, Vector2.ZERO, -100, 100) == 0 and a.status.contains("UNAVAILABLE"), "Unavailable p-bit stops movement")
	config.mode = Config.Mode.FOLLOW
	a.set_config(config)
	check(not a.accept_pbit(1) and a.pbit_command == 0, "Changing modes invalidates p-bit control")
	print("Behavior checks complete: %d failures" % failures)
	quit(1 if failures else 0)
