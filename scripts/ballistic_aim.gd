extends Node
## Software aiming units, not a hardware/SNN emulator. Physics supplies training
## labels only; runtime velocity comes exclusively from the learned readouts.
const Optimizer = preload("res://scripts/quickprop_readout.gd")
const GRAVITY := 650.0
const TIMES := [.65, .9, 1.15, 1.4]
const SCALE := 1000.0
const MAX_SPEED := 1300.0
const SAMPLES := 160
const VALIDATION := 64
var units: Array = []
var trained := false
var generation := 0
var status := "AIM TRAINING"

func _ready() -> void:
	retrain()

func retrain() -> void:
	units.clear()
	trained = false
	generation += 1
	status = "AIM TRAINING"
	for flight in TIMES:
		var features: Array = []
		var xs: Array[float] = []
		var ys: Array[float] = []
		var rng := RandomNumberGenerator.new()
		rng.seed = 721
		for i in range(SAMPLES):
			var example := sample(rng)
			features.append(encode(example.offset, example.motion))
			var desired := teacher(example.offset, example.motion, flight)
			xs.append(desired.x / SCALE)
			ys.append(desired.y / SCALE)
		var x_model := Optimizer.new()
		var y_model := Optimizer.new()
		x_model.begin(features, xs)
		y_model.begin(features, ys)
		units.append({"x": x_model, "y": y_model, "time": flight, "rms": 0.0, "initial_rms": 0.0})

static func sample(rng: RandomNumberGenerator) -> Dictionary:
	return {"offset": Vector2(rng.randf_range(120, 520), rng.randf_range(-220, 220)),
		"motion": Vector2(rng.randf_range(-440, 440), rng.randf_range(-700, 500))}

static func encode(offset: Vector2, motion: Vector2) -> Array:
	return [offset.x / 520.0, offset.y / 220.0, motion.x / 440.0, motion.y / 700.0]

static func teacher(offset: Vector2, motion: Vector2, flight: float) -> Vector2:
	return offset / flight + motion - Vector2(0, .5 * GRAVITY * flight)

func _physics_process(_delta: float) -> void:
	if trained:
		return
	# Eight tiny readouts, one epoch each per frame; never block Play for fitting.
	for unit in units:
		unit.x.step()
		unit.y.step()
	status = "AIM QUICKPROP %d/200" % units[0].x.epoch
	if units[0].x.done:
		validate()
		trained = true
		status = "AIM EMULATED / READY"

func validate() -> void:
	for unit in units:
		var rng := RandomNumberGenerator.new()
		rng.seed = 9823 # Held-out examples are never passed to the optimizers.
		var squared := 0.0
		var initial := 0.0
		for i in range(VALIDATION):
			var example := sample(rng)
			var velocity := predict_unit(unit, example.offset, example.motion)
			var desired: Vector2 = example.offset + example.motion * unit.time
			var gravity_shift := Vector2(0, .5 * GRAVITY * unit.time * unit.time)
			squared += (velocity * unit.time + gravity_shift).distance_squared_to(desired)
			initial += gravity_shift.distance_squared_to(desired)
		unit.rms = sqrt(squared / VALIDATION)
		unit.initial_rms = sqrt(initial / VALIDATION)

func predict_unit(unit: Dictionary, offset: Vector2, motion: Vector2) -> Vector2:
	var features := encode(offset, motion)
	return Vector2(unit.x.predict(features), unit.y.predict(features)) * SCALE

func candidates(offset: Vector2, motion: Vector2, count: int) -> Array:
	var results: Array = []
	if not trained or not offset.is_finite() or not motion.is_finite() or absf(offset.x) < 120 or absf(offset.x) > 520 or absf(offset.y) > 220:
		return results
	var side := signf(offset.x)
	var canonical := Vector2(absf(offset.x), offset.y)
	var movement := Vector2(clampf(motion.x * side, -440, 440), clampf(motion.y, -700, 500))
	for i in range(clampi(count, 1, TIMES.size())):
		var unit: Dictionary = units[i]
		if unit.rms > 12: # Refuse poorly calibrated units instead of firing blindly.
			continue
		var velocity := predict_unit(unit, canonical, movement)
		velocity.x *= side
		var speed := velocity.length()
		if not velocity.is_finite() or speed < 80 or speed > MAX_SPEED:
			continue
		results.append({"velocity": velocity, "speed": speed, "angle": velocity.angle(),
			"time": unit.time, "unit": i + 1, "rms": unit.rms})
	return results

static func arc_clear(space: PhysicsDirectSpaceState2D, origin: Vector2, velocity: Vector2, flight: float) -> bool:
	var previous := origin
	# Same parabola as the projectile; only terrain blocks a candidate path.
	for i in range(1, ceili(flight * 120) + 1):
		var t := minf(i / 120.0, flight)
		var point := origin + velocity * t + Vector2(0, .5 * GRAVITY * t * t)
		var query := PhysicsRayQueryParameters2D.create(previous, point, 1)
		query.hit_from_inside = true
		if not space.intersect_ray(query).is_empty():
			return false
		previous = point
	return true
