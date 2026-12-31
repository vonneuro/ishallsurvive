extends RefCounted
## Godot learns the readout; the emulator exposes only measured spike features.
const Optimizer = preload("res://scripts/quickprop_readout.gd")
const NEURONS := 24
const TRAIN_COUNT := 80
const VALIDATE_COUNT := 40
const WINDOW_S := 0.1
var optimizer := Optimizer.new()
var state: Dictionary = {}
var features: Array = []
var targets: Array[float] = []
var validation_count := 0
var validation_correct := 0
var samples := 0
var prediction := 0.0
var ready := false
var fitting := false
var fitted := false
var blocked := false
var healthy := false
var network_seed := 42
var error := ""
var status := "SNN COLLECT 0/80"

func _init(settings: Resource) -> void:
	network_seed = settings.spiking_seed
	if settings.spiking_use_weights:
		if settings.spiking_weights.size() != NEURONS or not is_finite(settings.spiking_bias):
			blocked = true
			fail("Saved SNN readout needs 24 finite weights and a finite bias")
			return
		for value in settings.spiking_weights:
			if not is_finite(value):
				blocked = true
				fail("Saved SNN weights must be finite")
				return
		optimizer.weights = PackedFloat64Array(settings.spiking_weights)
		optimizer.weights.append(settings.spiking_bias)
		fitted = true
		ready = true
		status = "SNN WAIT / SAVED WEIGHTS"

func stimulus(player_offset: float, settings: Resource) -> float:
	if not fitted:
		return [0.35, -0.35, 0.65, -0.65, 1.0, -1.0, 0.5, -0.5][features.size() / 10]
	if not ready:
		# Unseen amplitudes and faster switches; never used by the optimizer.
		return [-0.45, 0.85, -0.85, 0.45, 0.85, -0.45, 0.45, -0.85][validation_count / 5]
	if absf(player_offset) <= settings.stopping_distance or absf(player_offset) > settings.detection_range:
		return 0.0
	return -signf(player_offset) * (0.35 + 0.65 * minf(absf(player_offset) / maxf(1, settings.detection_range), 1))

func accept(reply: Dictionary, input_drive: float) -> bool:
	var result = reply.get("result", {})
	var values = result.get("values") if result is Dictionary else null
	var backend = reply.get("backend", {})
	var next_state = reply.get("next_state")
	if not reply.get("ok", false) or reply.get("execution") != "emulated" or reply.get("postprocess_input_unit") != "dimensionless" or not backend is Dictionary or backend.get("platform") != "spiking" or backend.get("model") != "lif_reservoir" or backend.get("seed") != network_seed or not next_state is Dictionary or not result is Dictionary or result.get("kind") != "vector" or not values is Array:
		fail(str(reply.get("error", "Invalid SNN feature response")))
		return false
	if values.size() != NEURONS:
		fail("Expected 24 neural measurements")
		return false
	for value in values:
		if not (value is float or value is int) or not is_finite(value) or value < 0 or value > 100:
			fail("Invalid neural activity")
			return false
	state = next_state.duplicate(true)
	healthy = true
	error = ""
	samples += 1
	if not fitted:
		features.append(values.duplicate())
		targets.append(-signf(input_drive))
		status = "SNN COLLECT %d/%d" % [features.size(), TRAIN_COUNT]
		if features.size() == TRAIN_COUNT:
			optimizer.begin(features, targets)
			fitting = true
			healthy = false
		return true
	prediction = optimizer.predict(values)
	if not ready:
		validation_count += 1
		if signf(prediction) == -signf(input_drive):
			validation_correct += 1
		status = "SNN CHECK %d/%d" % [validation_count, VALIDATE_COUNT]
		if validation_count == VALIDATE_COUNT:
			ready = validation_correct >= 32
			blocked = not ready
			state = {}
			healthy = false
			status = "SNN WAIT / CHECK %d%%" % roundi(100.0 * validation_correct / VALIDATE_COUNT)
			if blocked:
				fail("SNN validation below 80%; retrain or adjust the model")
			print("SNN readout: weights=%s bias=%.8f; loss=%.6f -> %.6f; validation=%d/%d" % [str(Array(optimizer.weights).slice(0, NEURONS)), optimizer.weights[-1], optimizer.initial_loss, optimizer.loss, validation_correct, VALIDATE_COUNT])
	else:
		status = "SNN EMULATED / y=%.2f" % prediction
	return true

func advance_training() -> void:
	if not fitting:
		return
	# Bounded work per physics frame; requests pause while fitting.
	for i in range(4):
		optimizer.step()
	status = "SNN QUICKPROP %d/%d\nloss %.3f -> %.3f" % [optimizer.epoch, optimizer.MAX_EPOCHS, optimizer.initial_loss, optimizer.loss]
	if optimizer.done:
		fitting = false
		fitted = true
		state = {}
		status = "SNN CHECK 0/40"

func fail(message: String) -> void:
	healthy = false
	error = message
	status = "SNN FIT FAILED / RETRAIN" if blocked else "SNN SIMULATOR ERROR / RETRY"

func command(player_offset: float, settings: Resource) -> float:
	if not ready or not healthy or absf(player_offset) <= settings.stopping_distance or absf(player_offset) > settings.detection_range:
		return 0.0
	return signf(prediction) if absf(prediction) > 0.1 else 0.0
