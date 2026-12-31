extends RefCounted
## Safeguarded Quickprop-style secant updates on a regularized linear readout.
## Fixed features mean no gradients through spikes or recurrent connections.
const RIDGE := 0.001
const MAX_EPOCHS := 200
var weights := PackedFloat64Array()
var gram: Array[PackedFloat64Array] = []
var rhs := PackedFloat64Array()
var previous_gradient := PackedFloat64Array()
var previous_step := PackedFloat64Array()
var target_square := 0.0
var initial_loss := 0.0
var loss := 0.0
var epoch := 0
var done := false
var learning_rate := 0.1

func begin(features: Array, targets: Array[float]) -> void:
	var width: int = features[0].size() + 1 # Last coefficient is the intercept.
	weights.resize(width)
	weights.fill(0)
	rhs.resize(width)
	rhs.fill(0)
	previous_gradient.resize(width)
	previous_gradient.fill(0)
	previous_step.resize(width)
	previous_step.fill(0)
	gram.clear()
	target_square = 0
	epoch = 0
	done = false
	for j in range(width):
		var row := PackedFloat64Array()
		row.resize(width)
		row.fill(0)
		gram.append(row)
	for i in range(features.size()):
		var row := PackedFloat64Array(features[i])
		row.append(1.0)
		target_square += targets[i] * targets[i] / features.size()
		for j in range(width):
			rhs[j] += row[j] * targets[i] / features.size()
			for k in range(width):
				gram[j][k] += row[j] * row[k] / features.size()
	var trace := 0.0
	for j in range(width):
		if j < width - 1:
			gram[j][j] += RIDGE
		trace += gram[j][j]
	learning_rate = 1.0 / maxf(trace, 1.0) # Conservative gradient fallback.
	initial_loss = objective(weights)
	loss = initial_loss

func objective(candidate: PackedFloat64Array) -> float:
	var result := 0.5 * target_square
	for j in range(candidate.size()):
		result -= rhs[j] * candidate[j]
		for k in range(candidate.size()):
			result += 0.5 * candidate[j] * gram[j][k] * candidate[k]
	return result

func step() -> void:
	if done:
		return
	var gradient := PackedFloat64Array()
	var direction := PackedFloat64Array()
	gradient.resize(weights.size())
	direction.resize(weights.size())
	for j in range(weights.size()):
		gradient[j] = -rhs[j]
		for k in range(weights.size()):
			gradient[j] += gram[j][k] * weights[k]
		direction[j] = -learning_rate * gradient[j]
		var denominator := previous_gradient[j] - gradient[j]
		if absf(denominator) > 1e-12 and absf(previous_step[j]) > 1e-12:
			var secant := previous_step[j] * gradient[j] / denominator
			if is_finite(secant) and secant * gradient[j] < 0:
				var limit := minf(1.0, 1.75 * absf(previous_step[j]))
				direction[j] = clampf(secant, -limit, limit)
	var candidate := weights.duplicate()
	var candidate_loss := INF
	var scale := 1.0
	for attempt in range(16):
		for j in range(weights.size()):
			candidate[j] = weights[j] + scale * direction[j]
		candidate_loss = objective(candidate)
		if is_finite(candidate_loss) and candidate_loss <= loss:
			break
		scale *= 0.5
	if not is_finite(candidate_loss) or candidate_loss > loss:
		for j in range(weights.size()):
			candidate[j] = weights[j] - learning_rate * gradient[j]
		candidate_loss = objective(candidate)
	if is_finite(candidate_loss) and candidate_loss <= loss:
		for j in range(weights.size()):
			previous_step[j] = candidate[j] - weights[j]
		weights = candidate
		loss = candidate_loss
	else:
		previous_step.fill(0)
	previous_gradient = gradient
	epoch += 1
	done = epoch >= MAX_EPOCHS

func predict(features: Array) -> float:
	var result: float = weights[-1]
	for j in range(features.size()):
		result += weights[j] * float(features[j])
	return result
