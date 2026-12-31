extends SceneTree
var failures := 0
const Readout = preload("res://scripts/device23_readout.gd")
const ModelPath = "res://../Hardware/burnandlearn/23/report_2026-10-12/reservoir_model.json"

func check(ok: bool, message: String) -> void:
	print("PASS: " if ok else "FAIL: ", message)
	if not ok: failures += 1

func _initialize() -> void:
	var model := Readout.new()
	check(model.ready and model.weights.size() == 24, "Actual held-out-qualified physical model loads")
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://../Hardware/burnandlearn/23/reservoir_2026-10-13_scope2/results.json"))
	var correct := 0
	var count := 0
	for record in data.records:
		if record.phase != "validation": continue
		var reply := {"execution": "hardware", "device_id": "23", "pins": [6,14], "frequency_hz": 100, "mem_peak_v": 1,
			"memristor": {"feature_kind": Readout.FEATURE_KIND, "input_encoding": "signed_amplitude_v1", "reservoir_features_v": record.features_v}}
		check(model.accept(reply), "Recorded CH2 feature vector accepted")
		if absf(record.target_motor) > .1:
			count += 1
			if model.motor * record.target_motor > 0: correct += 1
	check(correct == count and count == 39, "Godot matches all 39 held-out non-neutral directions")
	check(not model.accept({"execution":"emulated"}) and model.motor == 0, "Invalid hardware provenance cannot steer")
	quit(1 if failures else 0)
