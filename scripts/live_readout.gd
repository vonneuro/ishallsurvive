extends RefCounted
## Black-box voltage regression with an explicit host-side fading memory.
const TRAIN_COUNT := 32
const CHECK_COUNT := 16
const CALIBRATION_VERSION := 1
static var calibration_file := "user://live_readout_calibration.json"
var features: Array[float] = []
var targets: Array[float] = []
var weight := 0.0
var bias := 0.0
var memory_v := 0.0
var voltage_v := 0.0
var prediction := 0.0
var fitted := false
var ready := false
var healthy := false
var checked := 0
var correct := 0
var measured_at := -INF
var status := "LIVE TRAIN 0/32"
var error := ""
var labels: Array[float] = []

func _init(use_saved_calibration: bool = true) -> void:
	# Separately shuffle balanced train/check labels to break time/direction shortcuts.
	var rng := RandomNumberGenerator.new()
	rng.seed = 61463
	for count in [TRAIN_COUNT, CHECK_COUNT]:
		var block: Array[float] = []
		for i in range(count):
			block.append(-1.0 if i % 2 == 0 else 1.0)
		for i in range(count - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var previous := block[i]
			block[i] = block[j]
			block[j] = previous
		labels.append_array(block)
	if use_saved_calibration:
		load_calibration()

func load_calibration() -> bool:
	if not FileAccess.file_exists(calibration_file):
		return false
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(calibration_file)) != OK:
		return false
	var saved = parser.data
	if not saved is Dictionary or saved.get("version") != CALIBRATION_VERSION:
		return false
	var saved_weight = saved.get("weight")
	var saved_bias = saved.get("bias")
	var saved_correct = saved.get("correct")
	for value in [saved_weight, saved_bias, saved_correct]:
		if not (value is float or value is int) or not is_finite(value):
			return false
	if absf(saved_weight) <= .000001 or saved_correct < 12 or saved_correct > CHECK_COUNT or saved_correct != floor(saved_correct):
		return false
	weight = float(saved_weight)
	bias = float(saved_bias)
	memory_v = -bias / weight
	if not is_finite(memory_v):
		return false
	correct = int(saved_correct)
	checked = CHECK_COUNT
	fitted = true
	ready = true
	healthy = false
	measured_at = -INF
	prediction = 0.0
	error = ""
	status = "LIVE SAVED / WAIT FOR SCOPE"
	return true

func save_calibration() -> Error:
	if not ready:
		return ERR_UNCONFIGURED
	var file := FileAccess.open(calibration_file, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"version": CALIBRATION_VERSION,
		"weight": weight, "bias": bias, "correct": correct}))
	file.flush()
	return file.get_error()

static func clear_calibration() -> void:
	if FileAccess.file_exists(calibration_file):
		var result := DirAccess.remove_absolute(calibration_file)
		if result != OK:
			push_warning("Could not clear saved live calibration: %s" % error_string(result))

func stimulus(offset: float, settings: Resource) -> float:
	if not ready:
		return labels[TRAIN_COUNT + checked] if fitted else labels[features.size()]
	return clampf(offset / maxf(1, settings.detection_range), -1, 1)

func accept(reply: Dictionary, target: float, now: float) -> bool:
	var result = reply.get("result", {})
	var value = result.get("value") if result is Dictionary else null
	if not reply.get("ok", false) or reply.get("execution") != "hardware" or reply.get("postprocess_input_unit") != "V" or not result is Dictionary or result.get("kind") != "scalar" or not (value is float or value is int) or not is_finite(value):
		fail(str(reply.get("error", "Invalid live scope response")))
		return false
	voltage_v = float(value)
	memory_v = .8 * voltage_v + .2 * memory_v
	measured_at = now
	healthy = true
	error = ""
	if not fitted:
		features.append(memory_v)
		targets.append(target)
		status = "LIVE TRAIN %d/32" % features.size()
		if features.size() == TRAIN_COUNT:
			fit()
		return error.is_empty()
	prediction = weight * memory_v + bias
	if not ready:
		checked += 1
		if signf(prediction) == signf(target):
			correct += 1
		status = "LIVE CHECK %d/16" % checked
		if checked == CHECK_COUNT:
			if correct < 12:
				fail("Live readout validation failed (%d/16); check probe wiring and retrain" % correct)
				return false
			ready = true
			healthy = false
			# Start live history at the measured calibration midpoint, not 0 V.
			memory_v = -bias / weight if absf(weight) > .000001 else 0.0
			status = "LIVE WAIT / CHECK %d%%" % roundi(100.0 * correct / CHECK_COUNT)
			var save_error := save_calibration()
			if save_error != OK:
				push_warning("Live calibration works for this session but could not be saved: %s" % error_string(save_error))
			print("Live black-box readout: weight=%.8f bias=%.8f check=%d/16" % [weight, bias, correct])
	else:
		status = "W1/CH1 LIVE %.3f V / y=%.2f" % [voltage_v, prediction]
	return true

func fit() -> void:
	var mean_u := 0.0
	var mean_y := 0.0
	for i in range(features.size()):
		mean_u += features[i] / features.size()
		mean_y += targets[i] / targets.size()
	var variance := 0.0
	var covariance := 0.0
	for i in range(features.size()):
		variance += pow(features[i] - mean_u, 2) / features.size()
		covariance += (features[i] - mean_u) * (targets[i] - mean_y) / features.size()
	# Millivolt-only/noise responses must not produce huge steering weights.
	if variance < .0001:
		fail("No resolved circuit response; check scope 1 wiring and retrain")
		return
	weight = covariance / (variance + .0001)
	bias = mean_y - weight * mean_u
	fitted = true
	memory_v = mean_u
	status = "LIVE CHECK 0/16"

func fail(message: String) -> void:
	healthy = false
	error = message
	if ready:
		status = "LIVE UNAVAILABLE / WANDER"
	elif fitted:
		status = "LIVE RETRY / CHECK %d/16" % checked
	else:
		status = "LIVE RETRY / TRAIN %d/32" % features.size()

func command(offset: float, settings: Resource, now: float) -> float:
	if not ready or not healthy or now - measured_at >= settings.hardware_timeout:
		return 0.0
	if absf(offset) <= settings.stopping_distance or absf(offset) > settings.detection_range:
		return 0.0
	return signf(prediction) if absf(prediction) > .1 else 0.0
