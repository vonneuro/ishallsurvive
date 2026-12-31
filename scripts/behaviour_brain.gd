extends RefCounted
## An enemy brain trained for a hardware device (Hardware/game_brains): four senses pick one of four behaviours.
##   senses      NEAR (player within half the detection range), ABOVE (player more than 48 px higher),
##               HURT (lost health), TIRED (pressed the player for 4 s; resets after 1.5 s of holding back)
##   behaviours  RETREAT, HOLD, FLANK (run past the player), CHASE, in priority order
## "snn": the SNN Nano's spiking network (game_brains/snn_brain.py). Each new sense state is sent to the Nano
## through the Messenger hub as a real `simulate` job; its spike counts decide (LIVE). Until the answer arrives,
## and for players not signed in, the float64 reference table decides (REF): the Nano matched it on all 16 states.
## "akd": the AKD1500's one-bit Akida network (game_brains/akd_brain.py), evaluated exactly in integers here.
## It was checked against the official Akida backend; the chip itself is not used (EMU).
const Bundle = preload("res://scripts/bundle.gd")
const MODEL_PATHS := {"snn": "res://../Hardware/game_brains/snn_nano/model.json",
	"akd": "res://../Hardware/game_brains/akd1500/model.json"}
const FIXTURES := {"snn": "snn_nano_brain", "akd": "akd1500_brain"}
const LABELS := {"snn": "SNN NANO", "akd": "AKD1500"}
const BEHAVIOURS := ["RETREAT", "HOLD", "FLANK", "CHASE"]
const RETREAT := 0
const HOLD := 1
const FLANK := 2
const CHASE := 3
const DECIDE_EVERY_S := .5
const TIRED_AFTER_S := 4.0
const REST_S := 1.5
const ABOVE_PX := 48.0
const FLANK_PAST_PX := 110.0
## A Nano answer for a state is reused this long before the state is measured again.
const LIVE_FRESH_MS := 20000
const LIVE_RETRY_MS := 10000

static var _models := {}
## The Nano's answers, shared by every SNN enemy: state -> {"behaviour": int, "at": msec}.
static var live := {}
static var live_pending := false
static var live_retry_at := 0
static var live_status := ""

var kind := ""
var model := {}
var ready := false
var status := ""
var behaviour := CHASE
var state := 0
var source := ""
var decide_clock := 0.0
var pressing := 0.0
var resting := 0.0

static func load_model(which: String) -> Dictionary:
	if not _models.has(which):
		var path := Bundle.resolve(MODEL_PATHS[which])
		use_model(which, JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null)
	return _models[which]

## Replace a model (tests, or after retraining). Brains built afterwards use it.
static func use_model(which: String, data) -> void:
	_models[which] = {}
	if not (data is Dictionary and data.get("version") == 1 and data.get("fixture_id") == FIXTURES[which]):
		return
	var table = data.get("table", [])
	if not (table is Array and table.size() == 16):
		return
	if which == "akd":
		var neurons = data.get("neurons", [])
		if not (neurons is Array and neurons.size() == 4):
			return
		for unit in neurons:
			if not (unit is Dictionary and unit.get("weights") is Array and unit.weights.size() == 4 and unit.get("threshold") is float):
				return
	else:
		for row in table:
			if not (row is Dictionary and row.get("behaviour") in BEHAVIOURS):
				return
		if not (data.get("params") is Dictionary and data.get("bias_mv") is Array and data.get("device") is Dictionary):
			return
	_models[which] = data

func _init(which: String) -> void:
	kind = which
	model = load_model(which)
	ready = not model.is_empty()
	status = LABELS[kind] + (" READY" if ready else " NO MODEL")

static func bits(value: int) -> Array:
	return [(value >> 3) & 1, (value >> 2) & 1, (value >> 1) & 1, value & 1]

func sense(offset: Vector2, hurt: bool, detection_range: float) -> int:
	var near := absf(offset.x) < detection_range / 2 and offset.length() <= detection_range
	var above := offset.y < -ABOVE_PX
	var tired := pressing >= TIRED_AFTER_S
	return (int(near) << 3) | (int(above) << 2) | (int(hurt) << 1) | int(tired)

## The behaviour for a sense state: the Nano's answer if fresh, else the model (reference table or Akida integers).
func choose(value: int) -> int:
	if kind == "akd":
		source = "EMU"
		var senses := bits(value)
		for j in range(4):
			var unit: Dictionary = model.neurons[j]
			var potential := 0
			for i in range(4):
				potential += int(unit.weights[i]) * senses[i]
			if potential > int(unit.threshold):
				return j
		return CHASE
	var answer = live.get(value)
	if answer is Dictionary and Time.get_ticks_msec() - int(answer.at) < LIVE_FRESH_MS:
		source = "LIVE"
		return int(answer.behaviour)
	source = "REF"
	return BEHAVIOURS.find(str(model.table[value].behaviour))

## Horizontal motor command in [-1, 1]. Out of the detection range the caller wanders instead.
func command(offset: Vector2, hurt: bool, config: Resource, delta: float) -> float:
	if behaviour in [CHASE, FLANK]:
		pressing += delta
		resting = 0
	else:
		resting += delta
		if resting >= REST_S:
			pressing = 0
	decide_clock -= delta
	if decide_clock <= 0:
		decide_clock = DECIDE_EVERY_S
		state = sense(offset, hurt, config.detection_range)
		behaviour = choose(state)
	status = "%s %s %s" % [LABELS[kind], source, BEHAVIOURS[behaviour]]
	if kind == "snn" and source != "LIVE" and not live_status.is_empty():
		status += " / " + live_status
	match behaviour:
		RETREAT:
			return -signf(offset.x) if offset.x != 0 else 1.0
		HOLD:
			return 0.0
		FLANK:
			var aim := offset.x + signf(offset.x) * FLANK_PAST_PX
			return signf(aim) if absf(aim) > config.stopping_distance else 0.0
	return signf(offset.x) if absf(offset.x) > config.stopping_distance else 0.0

## Does this state need a Nano measurement?
static func needs_live(value: int) -> bool:
	var answer = live.get(value)
	return not (answer is Dictionary and Time.get_ticks_msec() - int(answer.at) < LIVE_FRESH_MS)

## The simulate parameters for a sense state: the trained network plus the senses' drive.
static func live_params(value: int) -> Dictionary:
	var data: Dictionary = load_model("snn")
	var params: Dictionary = data.params.duplicate(true)
	var drive := []
	for b in bits(value):
		drive.append(float(data.sense_drive_mv) * b)
	drive.append_array(data.bias_mv)
	params["drive_mv"] = drive
	return params

## The model's decision rule: the behaviour neuron (4-7) with the most spikes; ties go to the higher priority.
static func decide_counts(counts: Array) -> int:
	if counts.size() < 8:
		return -1
	var best := CHASE
	var most := 0
	for j in range(4):
		if int(counts[4 + j]) > most:
			most = int(counts[4 + j])
			best = j
	return best

## Run one sense state on the Nano through the hub: queue the job, wait for it, read its spike counts.
static func measure(messenger: Node, value: int) -> void:
	if live_pending or Time.get_ticks_msec() < live_retry_at:
		return
	var device: Dictionary = load_model("snn").device
	live_pending = true
	var body := JSON.stringify({"operation": "simulate", "params": live_params(value), "name": "game brain (SNN Nano)"})
	var queued: Dictionary = await messenger.request("/api/devices/%s/%s/run" % [device.owner, device.slug], HTTPClient.METHOD_POST, body)
	var error := ""
	if queued.get("ok", false) and queued.data is Dictionary and queued.data.has("id"):
		var job := int(queued.data.id)
		var state_name := ""
		for attempt in range(4):
			var waited: Dictionary = await messenger.request("/api/jobs/%d/wait?timeout=12" % job)
			if not waited.get("ok", false):
				error = str(waited.get("error", "wait failed"))
				break
			state_name = str(waited.data.get("status", ""))
			if state_name in ["done", "failed", "cancelled"]:
				break
		if error.is_empty() and state_name == "done":
			var file: Dictionary = await messenger.request("/api/jobs/%d/outputs/simulation.json" % job)
			var result = file.data if file.get("ok", false) else null
			var choice := decide_counts(result.get("counts", []) if result is Dictionary else [])
			if choice >= 0:
				live[value] = {"behaviour": choice, "at": Time.get_ticks_msec()}
				live_status = ""
			else:
				error = "no spike counts"
		elif error.is_empty():
			error = "job " + (state_name if not state_name.is_empty() else "timed out")
	else:
		error = str(queued.get("error", "not queued"))
	if not error.is_empty():
		live_status = "NANO " + error.left(40).to_upper()
		live_retry_at = Time.get_ticks_msec() + LIVE_RETRY_MS
	live_pending = false
