extends SceneTree
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)
	else: print("PASS: ", message)

func run() -> void:
	var source := root.get_node("NanoSource")
	source.build_dialog()
	check(is_instance_valid(source.dialog) and source.dialog.get_child(0) is ScrollContainer, "Nano settings scroll so connection and sampling controls remain accessible")
	check(not source.enabled and source.spins.is_empty(), "Nano has no automatic connection or game sampling")
	source.enabled = true
	source.spins = [-1, 1]
	source.sampled_at = Time.get_ticks_msec() / 1000.0
	source.message = "NANO MOCK"
	check(source.read_spin(0).command == -1 and source.read_spin(1).command == 1, "Characters receive separate ordered spins from one vector")
	check(source.read_spin(2).command == 0, "Missing spins stop movement")
	var config := preload("res://scripts/enemy_config.gd").new()
	config.mode = config.Mode.NANO_PBIT
	var decision := preload("res://scripts/decision_provider.gd").new(config)
	decision.nano_command = source.read_spin(1).command
	decision.nano_status = source.read_spin(1).status
	check(decision.decide(.01, Vector2.ZERO, Vector2(10, 0), -100, 100) == 1, "Nano mode steers from hardware source separately from emulated p-bits")
	check(decision.status == "NANO MOCK", "Mock source is labeled")
	source.sampled_at -= 4
	check(source.read_spin(0).command == 0, "Stale spins stop movement")
	source.enabled = false
	decision.set_config(config)
	check(decision.nano_command == 0, "Mode changes clear stale steering")
	print("Nano checks: %d failures" % failures)
	quit(1 if failures else 0)
