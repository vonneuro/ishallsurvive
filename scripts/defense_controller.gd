extends Node
## A second, independent emulated device. Godot owns sensing and motor arbitration.
const Config = preload("res://scripts/enemy_config.gd")
const Spiking = preload("res://scripts/spiking_readout.gd")
const Memristor = preload("res://scripts/reservoir_readout.gd")
const ArrayDefense = preload("res://scripts/memristor_defense_readout.gd")
const BOARD_URL := "http://127.0.0.1:8771/live"
var board_request_id := 0
const GUARD_SECONDS := .35
const RECOVERY_SECONDS := 1.4
var device := Config.DefenseDevice.OFF
var settings: Resource
var readout: RefCounted
var client: Node
var telemetry := preload("res://scripts/emulation_telemetry.gd").new()
var clock := 0.0
var generation := 0
var pending := false
var next_request := 0.0
var measured_at := -INF
var guard_remaining := 0.0
var recovery := 0.0
var retreat := 0.0
var threat := -1.0
var blocked := false
var status := "DEFENSE OFF"
var error := ""

func _ready() -> void:
	client = preload("res://scripts/volt_client.gd").new()
	client.emulator_role = "defense"
	add_child(client)

func configure(config: Resource, selection: int) -> void:
	generation += 1
	device = selection
	settings = Config.new()
	settings.spiking_seed = config.defense_seed
	settings.detection_range = 1000
	settings.stopping_distance = 0
	settings.hardware_timeout = config.hardware_timeout
	client.endpoint = config.defense_endpoint
	if device == Config.DefenseDevice.SPIKING:
		readout = Spiking.new(settings)
	elif device == Config.DefenseDevice.MEMRISTOR_ARRAY:
		readout = ArrayDefense.new(settings)
		blocked = not readout.ready
		error = readout.error
	else:
		readout = Memristor.new(settings)
	telemetry.clear()
	measured_at = -INF
	next_request = 0
	guard_remaining = 0
	recovery = 0
	if device != Config.DefenseDevice.MEMRISTOR_ARRAY:
		blocked = false
		error = ""
	status = "DEFENSE OFF" if device == Config.DefenseDevice.OFF else "DEFENSE / COLLECTING"
	if blocked:
		status = "DEFENSE / " + error

func sense(enemy: Node2D) -> float:
	var player = enemy.player
	var offset: Vector2 = enemy.global_position - player.global_position
	# React to visible facing, range and weapon readiness, not future key presses.
	if offset.x * player.facing <= 0 or absf(offset.y) > enemy.body_size.y / 2 + 22:
		return -1.0
	var reach := 108.0 if player.powered_up else 82.0
	var danger := 0.0
	if player.cooldown <= .1 or player.attack_time > 0:
		danger = clampf(1 - (absf(offset.x) - reach) / 100, 0, 1)
	if player.has_shotgun and player.shotgun_shells != 0 and player.shotgun.cooldown <= .15:
		danger = maxf(danger, clampf(1 - (absf(offset.x) - 180) / 180, 0, 1))
	return danger * 2 - 1

func tick(delta: float, enemy: Node2D, pursuit: float, bounds: Vector2) -> float:
	clock += delta
	if device == Config.DefenseDevice.OFF:
		return pursuit
	threat = sense(enemy)
	guard_remaining = maxf(0, guard_remaining - delta)
	recovery = maxf(0, recovery - delta)
	if device == Config.DefenseDevice.SPIKING:
		readout.advance_training()
	if readout.ready and readout.healthy and clock - measured_at >= settings.hardware_timeout:
		readout.fail("Defense measurement expired")
		error = readout.error
	if not pending and clock >= next_request and not blocked:
		if device != Config.DefenseDevice.SPIKING or (not readout.fitting and not readout.blocked):
			request_sample()
	if not fresh():
		guard_remaining = 0
	elif recovery <= 0 and readout.prediction > .25 and threat > 0:
		guard_remaining = GUARD_SECONDS
		recovery = RECOVERY_SECONDS
		retreat = signf(enemy.position.x - enemy.player.position.x)
	status = "DEFENSE / " + readout.status
	if guarding():
		status = "DEFENSE / GUARD + RETREAT"
		# Safety arbitration always wins over either learned output.
		if (retreat < 0 and enemy.position.x <= bounds.x + 3) or (retreat > 0 and enemy.position.x >= bounds.y - 3):
			return 0
		return retreat
	return pursuit

func fresh() -> bool:
	return device != Config.DefenseDevice.OFF and not blocked and readout.ready and readout.healthy and clock - measured_at < settings.hardware_timeout

func guarding() -> bool:
	return guard_remaining > 0 and fresh()

func request_sample() -> void:
	if pending or device == Config.DefenseDevice.OFF or blocked:
		return
	pending = true
	var version := generation
	var sampled_device := device
	var sampled_readout := readout
	if sampled_device == Config.DefenseDevice.MEMRISTOR_ARRAY:
		await request_board(version, sampled_readout)
		return
	var startup: Dictionary = await client.prepare_emulator()
	if version != generation:
		pending = false
		return
	# Give the slower memristor enough settling time to distinguish both classes.
	var window := .1 if sampled_device == Config.DefenseDevice.SPIKING else .2
	next_request = clock + window
	if not startup.get("ok", false):
		pending = false
		readout.fail(str(startup.get("error", "Defense simulator unavailable")))
		error = readout.error
		return
	var requested_at := clock
	var drive: float = readout.stimulus(threat * 1000, settings)
	var spiking: bool = sampled_device == Config.DefenseDevice.SPIKING
	var reply: Dictionary = await client.execute_pipeline(
		{"program": "defense_stimulus", "inputs": {"threat": -drive, "duration_s": window}},
		{"platform": "spiking" if spiking else "memristor", "execution": "emulated",
			"model": "lif_reservoir" if spiking else "leaky_current", "seed": settings.spiking_seed},
		{"program": "spiking_readout" if spiking else "memristor_readout", "inputs": {}},
		100 if spiking else 16, readout.state)
	pending = false
	if version != generation or sampled_readout != readout:
		return
	if clock - requested_at >= settings.hardware_timeout:
		readout.fail("Defense response expired")
	elif readout.accept(reply, drive):
		measured_at = requested_at
		telemetry.record(reply, drive, clock)
		# Memristor's legacy pursuit readout reports validation without gating it.
		# Require held-out accuracy here for either defense device.
		if readout.ready and readout.validation_count > 0 and float(readout.validation_correct) / readout.validation_count < .8:
			blocked = true
			readout.fail("Defense validation below 80%; retrain")
	error = readout.error

## Memristor array: decide at once every 0.2 s from the newest real measurement of this threat
## (LIVE), else from the emulator of the same training run (EMU). The post to the board service runs
## in the background, one at a time, so a busy bench never makes the defense stale.
var board_reply := {}
var board_reply_clock := -INF
var board_in_flight := false
var board_restart_at := 0.0

func request_board(version: int, sampled_readout: RefCounted) -> void:
	next_request = clock + .2
	var sampled_threat := threat
	if readout.accept(board_reply, sampled_threat, clock - board_reply_clock):
		measured_at = clock
	error = readout.error
	pending = false
	var messenger: Node = get_node_or_null("/root/MessengerConnection") if is_inside_tree() else null
	var via_messenger := OS.has_feature("web")  # the browser reaches the bench board through Messenger
	if board_in_flight or (via_messenger and (messenger == null or not messenger.connected)):
		return
	board_in_flight = true
	board_request_id += 1
	var request := {"request_id": board_request_id, "action": "defense", "threat": clampf(sampled_threat, -1, 1)}
	var data = null
	if via_messenger:
		# Batched with the enemies' inputs: leave the threat, take the newest defense reply.
		messenger.rc_live_threat(request.threat)
		data = messenger.rc_defense_reply
	else:
		var http := HTTPRequest.new()
		http.timeout = 1.0
		add_child(http)
		if http.request(BOARD_URL, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, JSON.stringify(request)) == OK:
			var response: Array = await http.request_completed
			if response[0] == HTTPRequest.RESULT_SUCCESS:
				data = JSON.parse_string(response[3].get_string_from_utf8())
		http.queue_free()
	board_in_flight = false
	if version != generation or sampled_readout != readout:
		return
	if data is Dictionary:
		if data != board_reply:  # batched replies repeat until a new one arrives: keep the age honest
			board_reply = data
			board_reply_clock = clock
	elif clock >= board_restart_at:
		board_restart_at = clock + 15.0  # The service takes a few seconds to open USB and COM3.
		var scene := get_tree().current_scene if is_inside_tree() else null
		if scene != null and scene.has_method("ensure_rc_live_service"):
			scene.ensure_rc_live_service()
