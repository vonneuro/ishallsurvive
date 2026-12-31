extends RefCounted
## Defense on the MUX2 memristor array: one real memristor decides whether the enemy guards.
## The threat (Francis facing, in reach, weapon ready; -1 when none) is held across the memristor as a
## 0.2 s voltage step on the live board service (port 8771, action "defense"); 24 means of its current
## go through a readout trained on the real device. While the bench is busy or the service is down,
## the cubic emulator fitted on the same training run stands in (shown EMU).
## Training: Hardware/examples/memristor_defense.py; service: Hardware/vn_hal/rc_accel_service.py.
const MODEL_PATH := "res://../Hardware/memristor_defense/model.json"
const FEATURE_KIND := "memristor_step_current24_v1"
const NODES := 24
## A real measurement keeps control this long; older ones fall back to the emulator.
const LIVE_HOLD_S := .6

static var _model := {}
static var _loaded := false

var channel := -1
var device_id := ""
var weights: Array[float] = []
var bias := 0.0
var coefficients: Array = []
var prediction := 0.0
var ready := false
var healthy := false
var status := "ARRAY NO MODEL"
var error := ""
var source := "EMU"
var live_seq := 0
var live_count := 0
## Held-out guard accuracy from the hardware training run (the controller blocks below 80%).
var validation_count := 0
var validation_correct := 0
var state := {}

static func model() -> Dictionary:
	if not _loaded:
		var path := Bundle.resolve(MODEL_PATH)
		use_model(JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null)
	return _model

static func use_model(data) -> void:
	_loaded = true
	_model = {}
	if data is Dictionary and data.get("version") == 1 and data.get("fixture_id") == "mux2_memristor_array" and data.get("feature_kind") == FEATURE_KIND and data.get("best_channel") != null:
		_model = data

func _init(_settings: Resource = null) -> void:
	var data := model()
	if data.is_empty():
		error = "No memristor defense model (run Hardware/examples/memristor_defense.py)"
		return
	for entry in data.get("channels", []):
		if entry is Dictionary and int(entry.get("n", -1)) == int(data.best_channel):
			_load(entry)
			return
	error = "Best channel missing from the defense model"

func _load(entry: Dictionary) -> void:
	var w = entry.get("weights")
	var c = entry.get("emulator", {}).get("coefficients") if entry.get("emulator") is Dictionary else null
	if not entry.get("qualified", false) or not w is Array or w.size() != NODES or not c is Array or c.size() != NODES:
		error = "Defense channel not qualified: " + str(entry.get("reason", "?"))
		return
	for value in w:
		weights.append(float(value))
	coefficients = c
	bias = float(entry.get("bias", 0.0))
	channel = int(entry.n)
	device_id = str(entry.get("device_id", ""))
	var validation: Dictionary = entry.get("validation", {})
	validation_count = int(validation.get("count", 0))
	validation_correct = roundi(float(validation.get("guard_accuracy", 0.0)) * validation_count)
	ready = true
	status = "ARRAY C%02d WAIT" % channel

func predict(features: Array) -> float:
	var y := bias
	for k in range(NODES):
		y += weights[k] * float(features[k])
	return clampf(y, -1, 1)

func emulate(threat: float) -> Array:
	var features := []
	for c in coefficients:
		features.append(float(c[0]) + threat * (float(c[1]) + threat * (float(c[2]) + threat * float(c[3]))))
	return features

## The service measures the newest threat posted by any enemy; only use it for a matching threat.
const THREAT_MATCH := .15

## Use the service reply if it carries a fresh real measurement of this threat, else the emulator.
## reply_age_s: time since the reply arrived. Returns true when usable.
func accept(reply: Dictionary, threat: float, reply_age_s := 0.0) -> bool:
	if not ready:
		return false
	var measurement = reply.get("measurement")
	if reply.get("ok", false) and reply.get("profile") == "memristor_defense" and measurement is Dictionary \
			and measurement.get("ok", false) and float(measurement.get("age_s", INF)) + reply_age_s < LIVE_HOLD_S \
			and absf(float(measurement.get("threat", INF)) - threat) < THREAT_MATCH \
			and measurement.get("features_ua") is Array and measurement.features_ua.size() == NODES:
		prediction = predict(measurement.features_ua)
		if int(measurement.get("seq", 0)) != live_seq:
			live_seq = int(measurement.get("seq", 0))
			live_count += 1
		source = "LIVE"
	else:
		prediction = predict(emulate(threat))
		source = "EMU"
	healthy = true
	error = ""
	status = "ARRAY C%02d %s y=%.2f" % [channel, source, prediction]
	return true

func fail(message: String) -> void:
	healthy = false
	error = message
	status = "ARRAY UNAVAILABLE"
