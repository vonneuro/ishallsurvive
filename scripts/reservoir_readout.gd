extends RefCounted
## Godot owns calibration, regression and behavior. State is opaque backend data.
const TRAIN_COUNT := 48
const VALIDATE_COUNT := 24
const SCALE_OHM := 10000.0
var state: Dictionary = {}
var features: Array[float] = []
var targets: Array[float] = []
var weight := 0.0
var bias := 0.0
var resistance := 10000.0
var prediction := 0.0
var validation_count := 0
var validation_correct := 0
var ready := false
var fitted := false
var healthy := false
var samples := 0
var status := "MEM TRAIN 0/48"
var error := ""

func _init(settings: Resource) -> void:
	if settings.reservoir_use_weights and is_finite(settings.reservoir_weight) and is_finite(settings.reservoir_bias):
		weight = settings.reservoir_weight
		bias = settings.reservoir_bias
		ready = true
		fitted = true
		status = "MEM WAIT / SAVED WEIGHTS"

func stimulus(player_offset: float, settings: Resource) -> float:
	if not ready:
		var index := validation_count if fitted else features.size()
		# Validate on faster switches, a different trajectory from the 12-step training blocks.
		var block_length := 8 if fitted else 12
		return 1.0 if (index / block_length) % 2 == 0 else -1.0
	if absf(player_offset) <= settings.stopping_distance or absf(player_offset) > settings.detection_range:
		return 0.0
	return -signf(player_offset)

func accept(reply: Dictionary, input_sign: float) -> bool:
	var result = reply.get("result", {})
	var value = result.get("value") if result is Dictionary else null
	var next_state = reply.get("next_state")
	if not reply.get("ok", false) or reply.get("execution") != "emulated" or reply.get("postprocess_input_unit") != "ohm" or not next_state is Dictionary or not result is Dictionary or result.get("kind") != "scalar" or not (value is float or value is int):
		fail(str(reply.get("error", "Invalid resistance response")))
		return false
	if not is_finite(value) or value < 1000 or value > 10000:
		fail("Resistance outside model range")
		return false
	state = next_state.duplicate(true)
	resistance = float(value)
	healthy = true
	error = ""
	samples += 1
	var feature := resistance / SCALE_OHM
	if not fitted:
		features.append(feature)
		targets.append(-input_sign)
		status = "MEM TRAIN %d/%d" % [features.size(), TRAIN_COUNT]
		if features.size() == TRAIN_COUNT:
			fit()
		return true
	prediction = weight * feature + bias
	if not ready:
		validation_count += 1
		if signf(prediction) == -input_sign:
			validation_correct += 1
		status = "MEM CHECK %d/%d" % [validation_count, VALIDATE_COUNT]
		if validation_count == VALIDATE_COUNT:
			ready = true
			state = {} # Explicit emulator reset after calibration; hardware would need a reset protocol.
			healthy = false # Wait for a fresh live measurement before steering.
			status = "MEM WAIT / FIT %d%%" % roundi(100.0 * validation_correct / VALIDATE_COUNT)
			print("Memristor readout: weight=%.8f bias=%.8f; validation=%d/%d" % [weight, bias, validation_correct, VALIDATE_COUNT])
	else:
		status = "MEM %.1f kOhm / y=%.2f" % [resistance / 1000.0, prediction]
	return true

func fit() -> void:
	var mean_u := 0.0
	var mean_y := 0.0
	for i in range(features.size()):
		mean_u += features[i] / features.size()
		mean_y += targets[i] / features.size()
	var variance := 0.0
	var covariance := 0.0
	for i in range(features.size()):
		variance += pow(features[i] - mean_u, 2) / features.size()
		covariance += (features[i] - mean_u) * (targets[i] - mean_y) / features.size()
	# Ridge regression with an unpenalized intercept; no simulator-state access.
	weight = covariance / (variance + 0.0001)
	bias = mean_y - weight * mean_u
	fitted = true
	state = {}
	status = "MEM CHECK 0/24"

func fail(message: String) -> void:
	healthy = false
	error = message
	status = "MEM SIM UNAVAILABLE / RETRY"

func command(player_offset: float, settings: Resource) -> float:
	if not ready or not healthy or absf(player_offset) <= settings.stopping_distance or absf(player_offset) > settings.detection_range:
		return 0.0
	return signf(prediction) if absf(prediction) > 0.1 else 0.0
