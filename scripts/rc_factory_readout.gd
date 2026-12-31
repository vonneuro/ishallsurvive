extends RefCounted
## One enemy's RC coprocessor: a mux channel of the MUX-RC factory, measured live with emulated gaps.
## Readout weights were trained on the real channel. The live service multiplexes the board over the
## enemies' channels; each real measurement (24 window means of the sense voltage for this enemy's own
## input) drives the motor and shows LIVE. Between visits the calibrated emulator keeps stepping at
## the channel's own window (distance sets the ramp's height and length, side sets its direction) and
## takes over, shown EMU, once the last real measurement is older than LIVE_HOLD_S plus one window.
## Training and the live service: Hardware/examples/mux_rc_accelerator.py, Hardware/vn_hal/rc_accel_service.py.
const MODEL_PATH := "res://../Hardware/rc/mux_rc_factory/accelerator/model.json"
const FEATURE_KIND := "mux_rc_window_mean24_v1"
const NODES := 24
const R_SENSE := 100.0
const ENCODINGS := ["distance_ramp_v1", "signed_duty_v1"]
## distance_ramp_v1, as in vn_hal.rc_accel: distance sets peak voltage and ramp length, side sets direction.
const RAMP_STEPS := 24
const RAMP_FLOOR := .1
const RAMP_MIN_FRACTION := .15
const RAMP_MAX_FRACTION := .75
var encoding := "signed_duty_v1"

## A real measurement keeps control this long (plus one window) before the emulator takes over.
const LIVE_HOLD_S := 1.5

static var _model := {}
static var _loaded := false
## Live-service health by channel ({"healthy": bool}); a failed measurement marks the channel drifted.
static var hardware_health := {}
static var hardware_seen_at := -INF

var channel := 0
var ready := false
var reason := "No accelerator model"
var params := {}
var weights: Array[float] = []
var bias := 0.0
var vc := 0.0
var window_clock := 0.0
var latched_feature := 0.0
var motor := 0.0
var status := ""
## Sense voltages of the last completed window (24 nodes); current = value / R_SENSE.
var last_features: Array[float] = []
## "LIVE" when the motor comes from a real measurement, "EMU" when from the emulator.
var source := "EMU"
var clock := 0.0
var live_at := -INF
var live_seq := 0
var live_count := 0

static func model() -> Dictionary:
	if not _loaded:
		var path := Bundle.resolve(MODEL_PATH)
		use_model(JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null)
	return _model

## Replace the shared model (tests, or a reload after retraining). Readouts built afterwards use it.
static func use_model(data) -> void:
	_loaded = true
	_model = {}
	if data is Dictionary and data.get("version") == 1 and data.get("fixture_id") == "mux_rc_factory" and data.get("feature_kind") == FEATURE_KIND and data.get("input_encoding") in ENCODINGS:
		_model = data

## The rescue drone's two-axis model (examples/drone_rc.py): the same channels' emulators with
## readouts trained on the recorded hardware features for the "arrive" task.
const DRONE_MODEL_PATH := "res://../Hardware/rc/mux_rc_factory/drone/model.json"
static var _drone_model := {}
static var _drone_loaded := false

static func drone_model() -> Dictionary:
	if not _drone_loaded:
		var path := Bundle.resolve(DRONE_MODEL_PATH)
		use_drone_model(JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null)
	return _drone_model

static func use_drone_model(data) -> void:
	_drone_loaded = true
	_drone_model = {}
	if data is Dictionary and data.get("version") == 1 and data.get("fixture_id") == "mux_rc_factory" and data.get("feature_kind") == FEATURE_KIND and data.get("task") == "arrive_v1" and data.get("input_encoding") in ENCODINGS:
		_drone_model = data

## source: a model dictionary to read this channel from (default: the enemies' accelerator model).
func _init(index: int, source = null) -> void:
	channel = index
	status = "RC%02d NO MODEL" % channel
	var channels = (source if source is Dictionary else model()).get("channels", [])
	for entry in channels:
		if entry is Dictionary and int(entry.get("n", -1)) == channel:
			_load(entry)
			return

func _load(entry: Dictionary) -> void:
	reason = str(entry.get("reason", "unqualified"))
	var emulator = entry.get("emulator", {})
	var coefficients = entry.get("weights", [])
	if not entry.get("qualified", false) or not emulator is Dictionary or not coefficients is Array or coefficients.size() != NODES:
		status = "RC%02d UNQUALIFIED" % channel
		return
	for key in ["tau_s", "r_total_ohm", "drive_v", "window_s", "gain", "offset_v"]:
		if not numeric(emulator.get(key)):
			status = "RC%02d BAD MODEL" % channel
			return
		params[key] = float(emulator[key])
	encoding = str(emulator.get("input_encoding", "signed_duty_v1"))
	if encoding not in ENCODINGS:
		status = "RC%02d BAD MODEL" % channel
		return
	for value in coefficients:
		if not numeric(value):
			status = "RC%02d BAD MODEL" % channel
			return
		weights.append(float(value))
	if not numeric(entry.get("bias")) or params.tau_s <= 0 or params.window_s <= 0 or params.r_total_ohm <= 0:
		status = "RC%02d BAD MODEL" % channel
		return
	bias = float(entry.bias)
	ready = true
	status = "RC%02d READY" % channel

static func numeric(value) -> bool:
	return (value is int or value is float) and is_finite(value)

## False only when the hardware check service reported this channel as drifted.
func hardware_ok() -> bool:
	var entry = hardware_health.get(channel)
	return not (entry is Dictionary and entry.get("healthy") == false)

func hardware_label() -> String:
	if source == "LIVE":
		return "LIVE"
	# A provisional model was built from a sweep; its readouts never saw hardware features.
	return "EMU PROVISIONAL" if model().get("provisional", false) else "EMU"

func live_fresh() -> bool:
	return clock - live_at < LIVE_HOLD_S + params.window_s

func readout(features: Array) -> float:
	var result := bias
	for index in range(NODES):
		result += weights[index] * float(features[index])
	return clampf(result, -1, 1) if is_finite(result) and absf(result) > .05 else 0.0

## A real measurement of this channel from the live service; it drives the motor while fresh.
func accept_live(features, seq: int) -> bool:
	if not ready or seq <= live_seq or not features is Array or features.size() != NODES:
		return false
	var measured: Array[float] = []
	for value in features:
		if not numeric(value):
			return false
		measured.append(float(value))
	live_seq = seq
	live_count += 1
	live_at = clock
	last_features = measured
	motor = readout(measured)
	source = "LIVE"
	return true

func command(offset_x: float, config: Resource, delta: float) -> float:
	clock += delta
	window_clock += delta
	# Catch up whole windows (e.g. after a frame hitch); the input stays latched within a window.
	while window_clock >= params.window_s:
		window_clock -= params.window_s
		var features := step(latched_feature)
		latched_feature = clampf(offset_x / maxf(1, config.detection_range), -1, 1)
		# The emulator always advances its state, but only steers in the gaps between real measurements.
		if not live_fresh():
			last_features = features
			motor = readout(features)
			source = "EMU"
	status = "RC%02d %.0f ms / %s / %+.0f%%" % [channel, params.window_s * 1000, hardware_label(), motor * 100]
	return motor

## The stimulus for one window as constant steps [duration_s, volts]; mirrors vn_hal.rc_accel.waveform.
func waveform(feature: float) -> Array:
	var v: float = params.drive_v
	var w: float = params.window_s
	if encoding == "signed_duty_v1":
		var duty := .5 - .35 * feature
		return [[duty * w, v], [(1 - duty) * w, 0.0]]
	var distance := absf(feature)
	var peak := v * (RAMP_FLOOR + (1 - RAMP_FLOOR) * distance)
	var fraction := RAMP_MIN_FRACTION + (RAMP_MAX_FRACTION - RAMP_MIN_FRACTION) * distance
	var steps := []
	for k in range(RAMP_STEPS):
		# Right: staircase up to the peak. Left: jump to the peak, staircase down.
		var level := peak * ((k + 1) if feature >= 0 else (RAMP_STEPS - k)) / RAMP_STEPS
		steps.append([fraction * w / RAMP_STEPS, level])
	steps.append([(1 - fraction) * w, 0.0])
	return steps

## Exact window means of the sense voltage for one stimulus; mirrors vn_hal.rc_accel.emulate_step.
func step(feature: float) -> Array[float]:
	var tau: float = params.tau_s
	var r: float = params.r_total_ohm
	var w: float = params.window_s
	var segments := []  # [start, end, source volts, capacitor volts at start]
	var t0 := 0.0
	for piece in waveform(feature):
		segments.append([t0, t0 + piece[0], piece[1], vc])
		vc = piece[1] + (vc - piece[1]) * exp(-piece[0] / tau)
		t0 += piece[0]
	var features: Array[float] = []
	for node in range(NODES):
		var a := node * w / NODES
		var b := (node + 1) * w / NODES
		var charge := 0.0
		for segment in segments:
			var p := maxf(a, segment[0])
			var q := minf(b, segment[1])
			if q > p:
				charge += (segment[2] - segment[3]) / r * tau * (exp(-(p - segment[0]) / tau) - exp(-(q - segment[0]) / tau))
		features.append(params.gain * charge / (b - a) * R_SENSE + params.offset_v)
	return features
