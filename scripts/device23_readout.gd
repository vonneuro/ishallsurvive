extends RefCounted
## Readout of physical CH2 features. No input position is used in prediction.
## Defaults are device 23; device 22 uses its own model, pins and feature kind.
const FEATURE_KIND := "scope2_cycle_quarter_mean_v_v1"
const MODEL_PATH := "res://../Hardware/burnandlearn/23/report_2026-10-12/reservoir_model.json"
const DEVICE22_FEATURE_KIND := "scope2_resistor_quarter_mean_v_v1"
const DEVICE22_MODEL_PATH := "res://../Hardware/burnandlearn/22/reservoir_model.json"
var ready := false
var weights: Array[float] = []
var bias := 0.0
var prediction := 0.0
var motor := 0.0
var validation_rmse := 0.0
var status := "No qualified physical readout"
var device_id := "23"
var feature_kind := FEATURE_KIND
var pins := [6, 14]

static func device22() -> RefCounted:
	return load("res://scripts/device23_readout.gd").new(DEVICE22_MODEL_PATH, "22", [2, 10], DEVICE22_FEATURE_KIND)

func _init(path: String = MODEL_PATH, device: String = "23", terminals: Array = [6, 14], kind: String = FEATURE_KIND) -> void:
	device_id = device
	pins = terminals
	feature_kind = kind
	path = Bundle.resolve(path)
	if not FileAccess.file_exists(path): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.get("qualified", false) or data.get("version") != 1 or data.get("device_id") != device_id or data.get("feature_kind") != feature_kind or data.get("input_encoding") != "signed_amplitude_v1" or data.get("frequency_hz") != 100 or data.get("mem_peak_v") != 1:
		return
	if not same_pins(data.get("pins")): return
	var coefficients = data.get("weights")
	if not coefficients is Array or coefficients.size() != 24: return
	for value in coefficients:
		if not numeric(value): return
		weights.append(float(value))
	if not numeric(data.get("bias")): return
	var validation = data.get("validation", {})
	if not validation is Dictionary or not numeric(validation.get("rmse")) or not numeric(validation.get("direction_count")) or not numeric(validation.get("direction_correct")): return
	if validation.rmse >= .25 or validation.direction_count < 20 or float(validation.direction_correct) / validation.direction_count < .85: return
	bias = float(data.bias)
	validation_rmse = float(validation.rmse)
	ready = true
	status = "24 CH2 features / held-out RMSE %.3f" % validation_rmse

func numeric(value) -> bool:
	return (value is int or value is float) and is_finite(value)

func same_pins(terminals) -> bool:
	return terminals is Array and terminals.size() == 2 and terminals[0] == pins[0] and terminals[1] == pins[1]

func accept(reply: Dictionary) -> bool:
	var mem = reply.get("memristor", {})
	if not ready or reply.get("execution") != "hardware" or reply.get("device_id") != device_id or not same_pins(reply.get("pins")) or reply.get("frequency_hz") != 100 or reply.get("mem_peak_v") != 1 or not mem is Dictionary or mem.get("feature_kind") != feature_kind or mem.get("input_encoding") != "signed_amplitude_v1":
		motor = 0
		return false
	var features = mem.get("reservoir_features_v")
	if not features is Array or features.size() != weights.size():
		motor = 0
		return false
	var result := bias
	for index in range(weights.size()):
		if not numeric(features[index]):
			motor = 0
			return false
		result += weights[index] * float(features[index])
	if not is_finite(result):
		motor = 0
		return false
	prediction = result
	motor = clampf(result, -1, 1) if absf(result) > .05 else 0.0
	status = "CH2 learned motor %+.0f%% / validation RMSE %.3f" % [motor * 100, validation_rmse]
	return true
