extends SceneTree
const Optimizer = preload("res://scripts/quickprop_readout.gd")
var failures := 0

func check(ok: bool, description: String) -> void:
	print("PASS: " if ok else "FAIL: ", description)
	if not ok:
		failures += 1

func _initialize() -> void:
	var optimizer := Optimizer.new()
	var targets: Array[float] = [1.25, -4.75, 5.25, -0.75]
	optimizer.begin([[-1, -1], [-1, 1], [1, -1], [1, 1]], targets)
	var monotonic := true
	while not optimizer.done:
		var previous: float = optimizer.loss
		optimizer.step()
		monotonic = monotonic and optimizer.loss <= previous
	# Orthogonal inputs: exact ridge solution is known independently.
	check(absf(optimizer.weights[0] - 2.0 / 1.001) < 0.000001 and absf(optimizer.weights[1] + 3.0 / 1.001) < 0.000001, "Quickprop reaches analytic ridge coefficients on orthogonal features")
	check(absf(optimizer.weights[2] - .25) < 0.000001, "Readout intercept is not regularized")
	check(monotonic, "Regularized loss never increases")
	# Restart the optimizer on a rank-deficient feature matrix.
	optimizer.begin([[0, 0], [0, 0], [0, 0], [0, 0]], targets)
	while not optimizer.done:
		optimizer.step()
	check(is_finite(optimizer.loss) and absf(optimizer.predict([0, 0]) - .25) < .000001, "Degenerate features stay finite and learn the mean target")
	print("Quickprop checks: %d failures" % failures)
	quit(1 if failures else 0)
