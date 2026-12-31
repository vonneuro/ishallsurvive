extends SceneTree
## Memristor-array defense readout: model checks, LIVE vs EMU, and the guard decision path.
## godot --headless --path . --script res://tests/memristor_defense.gd
const Config = preload("res://scripts/enemy_config.gd")
const ArrayDefense = preload("res://scripts/memristor_defense_readout.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

## Features = threat on every node (uA); readout = mean of the nodes, so prediction == threat.
func synthetic_model(qualified := true) -> Dictionary:
	var weights := []
	var coefficients := []
	for k in range(24):
		weights.append(1.0 / 24)
		coefficients.append([0.0, 1.0, 0.0, 0.0])
	return {"version": 1, "fixture_id": "mux2_memristor_array", "feature_kind": "memristor_step_current24_v1",
		"best_channel": 3, "channels": [{"n": 3, "device_id": "23", "qualified": qualified, "reason": "test",
		"weights": weights, "bias": 0.0, "emulator": {"coefficients": coefficients},
		"validation": {"count": 36, "guard_accuracy": .9}}]}

func run() -> void:
	ArrayDefense.use_model({"version": 1, "fixture_id": "other"})
	var missing = ArrayDefense.new()
	check(not missing.ready and not missing.error.is_empty(), "A foreign or missing model is refused")
	ArrayDefense.use_model(synthetic_model(false))
	check(not ArrayDefense.new().ready, "An unqualified best channel is refused")
	ArrayDefense.use_model(synthetic_model())
	var readout = ArrayDefense.new()
	check(readout.ready and readout.channel == 3 and readout.validation_correct == 32, "The best qualified channel loads with its held-out accuracy")
	check(readout.accept({}, .8) and readout.source == "EMU" and absf(readout.prediction - .8) < 1e-6, "No service: the emulator decides")
	var live := []
	for k in range(24):
		live.append(-.5)
	var reply := {"ok": true, "profile": "memristor_defense", "measurement": {"ok": true, "age_s": .1, "seq": 4, "threat": .75, "features_ua": live}}
	check(readout.accept(reply, .8) and readout.source == "LIVE" and absf(readout.prediction + .5) < 1e-6 and readout.live_count == 1, "A fresh real measurement of this threat decides")
	check(readout.accept(reply, -1.0) and readout.source == "EMU", "Another enemy's threat is not used; the emulator decides")
	check(readout.accept(reply, .8, .7) and readout.source == "EMU", "A reply that has been waiting too long falls back to the emulator")
	reply.measurement.age_s = 2.0
	check(readout.accept(reply, .8) and readout.source == "EMU", "A stale measurement falls back to the emulator")
	var defense = preload("res://scripts/defense_controller.gd").new()
	root.add_child(defense)
	var config := Config.new()
	defense.configure(config, Config.DefenseDevice.MEMRISTOR_ARRAY)
	check(defense.readout.ready and not defense.blocked, "The defense controller accepts the array device")
	ArrayDefense.use_model(null)
	defense.configure(config, Config.DefenseDevice.MEMRISTOR_ARRAY)
	check(defense.blocked and "model" in defense.status, "Without a model the array defense stays off and says why")
	defense.queue_free()
	print("FAILURES: %d" % failures)
	quit(1 if failures else 0)
