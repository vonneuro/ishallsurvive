extends SceneTree
const Config = preload("res://scripts/enemy_config.gd")
const Decisions = preload("res://scripts/decision_provider.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	print("PASS: " if ok else "FAIL: ", message)
	if not ok:
		failures += 1

func _initialize() -> void:
	var settings := Config.new()
	settings.mode = Config.Mode.LIVE_RESERVOIR
	var decisions := Decisions.new(settings)
	decisions.reservoir.ready = true
	decisions.reservoir.healthy = true
	decisions.reservoir.prediction = -1
	decisions.reservoir_measured_at = 0
	var movement: float = decisions.decide(.1, Vector2(200, 0), Vector2(300, 0), 0, 1000)
	check(movement == -1 and decisions.status.contains("FALLBACK MEM SIM"), "Unavailable hardware uses a fresh chosen memristor readout")
	movement = decisions.decide(0, Vector2(200, 0), Vector2(200, 0), 0, 1000)
	check(movement == 0 and not decisions.status.contains("WANDER"), "Valid stopping command does not trigger another fallback")
	decisions.wander_clock = 10
	decisions.wander_command = 1
	movement = decisions.decide(.6, Vector2(200, 0), Vector2(300, 0), 0, 1000)
	check(movement == 1 and decisions.status.contains("WANDER"), "Expired emulator reading falls through to wander")
	settings.live_fallback_mode = Config.Mode.SPIKING
	decisions.spiking.ready = true
	decisions.spiking.healthy = true
	decisions.spiking.prediction = -1
	decisions.spiking_measured_at = decisions.clock
	movement = decisions.decide(0, Vector2(200, 0), Vector2(300, 0), 0, 1000)
	check(movement == -1 and decisions.status.contains("FALLBACK SNN"), "Selecting spiking fallback uses its readout")
	decisions.live_owned = true
	decisions.live_readout.ready = true
	decisions.live_readout.healthy = true
	decisions.live_readout.prediction = 1
	decisions.live_readout.measured_at = decisions.clock
	movement = decisions.decide(0, Vector2(200, 0), Vector2(300, 0), 0, 1000)
	check(movement == 1 and not decisions.live_using_fallback, "Fresh physical readout takes priority when hardware recovers")
	decisions.live_readout.fail("Disconnected")
	decisions.spiking.fail("Simulator disconnected")
	movement = decisions.decide(0, Vector2(200, 0), Vector2(300, 0), 0, 1000)
	check(movement == 1 and decisions.status.contains("WANDER") and decisions.live_readout.ready, "Both failures wander without erasing physical calibration")
	print("Live fallback checks: %d failures" % failures)
	quit(1 if failures else 0)
