extends SceneTree
## Replay recorded bench voltages through the actual game decision provider.
## No new hardware output or calibration writes.
const Config = preload("res://scripts/enemy_config.gd")
const Provider = preload("res://scripts/decision_provider.gd")
const Readout = preload("res://scripts/rc_readout.gd")

func _initialize() -> void:
	var path := ProjectSettings.globalize_path("res://../.local-tools/rc-hardware-training.json")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not saved is Dictionary or not saved.get("ready", false):
		push_error("This bench replay requires the successful hardware training record")
		quit(1)
		return
	var settings := Config.new()
	settings.mode = Config.Mode.LIVE_RESERVOIR
	settings.speed = 85.0
	var provider := Provider.new(settings)
	var readout := Readout.new(false)
	readout.weight = saved.weight
	readout.bias = saved.bias
	readout.fitted = true
	readout.ready = true
	provider.live_readout = readout
	provider.live_owned = true
	var partial := 0
	var stopped := 0
	var memory_lag := 0
	var failures := 0
	for record in saved.records:
		var now: float = record.time
		provider.clock = now
		var target: float = record.target
		readout.accept({"ok": true, "execution": "hardware", "profile": "led_rc",
			"postprocess_input_unit": "V", "result": {"kind": "scalar", "value": record.voltage_v}}, target, now)
		var command: float = provider.decide(.001, Vector2(500, 0), Vector2(500 + 100 * target, 0), 0, 1000)
		if absf(command) > .1 and absf(command) < .99:
			partial += 1
		if command == 0:
			stopped += 1
		if command != 0 and signf(command) != target:
			memory_lag += 1
		if not is_equal_approx(command, readout.motor_fraction()) or absf(command * settings.speed) > settings.speed:
			failures += 1
	if partial == 0 or stopped == 0 or memory_lag == 0:
		failures += 1
	print("Recorded physical response through game controller: %d fractional-speed samples, %d stopped samples, %d transient lag samples; %d failures" % [partial, stopped, memory_lag, failures])
	quit(1 if failures else 0)
