extends RefCounted
const Config = preload("res://scripts/enemy_config.gd")
const Adapter = preload("res://scripts/coprocessor_adapter.gd")
const Reservoir = preload("res://scripts/reservoir_readout.gd")
const LiveReadout = preload("res://scripts/live_readout.gd")
var live_readout: RefCounted
var live_owned := false
var live_status := "W1/CH1 FREE / WANDER"
var live_using_fallback := false
var reservoir_measured_at := -INF
const Spiking = preload("res://scripts/spiking_readout.gd")
const RCFactory = preload("res://scripts/rc_factory_readout.gd")
var rc_factory: RefCounted
var spiking: RefCounted
var spiking_measured_at := -INF
var reservoir: RefCounted
var config: Resource
var adapter: RefCounted
var rng := RandomNumberGenerator.new()
var wander_clock := 0.0
var wander_command := -1.0
var membrane := Vector2.ZERO
var motor := 0.0
var clock := 0.0
var next_request := 0.0
var serial := 0
var pending := -1
var deadline := 0.0
var result_time := -INF
var hardware_command := 0.0
var status := ""
var processed_offset := 0.0
var processed_at := -INF
var volt_status := "VOLT WAIT"
var pbit_command := 0.0
var pbit_status := "P-BIT WAIT"
var pbit_samples := 0
var nano_command := 0.0
var nano_status := "NANO WAIT"
## Memristor device 22 through the Messenger; the readout is trained on the real device.
const Device22Readout = preload("res://scripts/device23_readout.gd")
const MEM22_FRESH_S := 1.5
var mem22_readout: RefCounted
var mem22_owned := false
var mem22_status := "MEM22 WAIT"
var mem22_measured_at := -INF
## A policy the player wrote on the Play page (scripts/policy_bridge.gd delivers its moves).
const POLICY_FRESH_S := 0.6
var policy_command := 0.0
var policy_at := -INF
var policy_status := "POLICY WAIT"
## Behaviour brains trained for the SNN Nano and the AKD1500 (scripts/behaviour_brain.gd).
const Brain = preload("res://scripts/behaviour_brain.gd")
var brain: RefCounted
## Set by the enemy before each decision: it has lost health.
var hurt := false

func _init(settings: Resource = null, device: RefCounted = null) -> void:
	config = settings if settings != null else Config.new()
	reservoir = Reservoir.new(config)
	live_readout = LiveReadout.new()
	mem22_readout = Device22Readout.device22()
	spiking = Spiking.new(config)
	adapter = device if device != null else Adapter.new()
	adapter.result_received.connect(_on_result)
	if config.random_seed == 0:
		rng.randomize()
	else:
		rng.seed = config.random_seed

func decide(delta: float, position: Vector2, target: Vector2, left: float, right: float) -> float:
	clock += delta
	var offset := target - position
	var command := 0.0
	var training_patrol := false
	var live_patrol := false
	live_using_fallback = false
	match config.mode:
		Config.Mode.WANDER:
			status = "WANDER"
			command = _wander(delta)
		Config.Mode.FOLLOW:
			status = "TRACKER"
			if config.volt_preprocessing:
				status += " / " + ("VOLT DATA" if clock - processed_at < config.hardware_timeout else volt_status)
			command = _follow(offset, delta)
		Config.Mode.NEUROMORPHIC:
			status = "NEURAL SIM"
			command = _neural(offset, delta)
		Config.Mode.COPROCESSOR:
			command = _hardware(offset, position, left, right, delta)
		Config.Mode.PBIT:
			status = pbit_status
			command = pbit_command
		Config.Mode.NANO_PBIT:
			status = nano_status
			command = nano_command
		Config.Mode.RESERVOIR:
			status = reservoir.status
			command = reservoir.command(offset.x, config)
			training_patrol = not reservoir.ready
		Config.Mode.SPIKING:
			spiking.advance_training()
			if spiking.ready and spiking.healthy and clock - spiking_measured_at >= config.hardware_timeout:
				spiking.fail("SNN measurement expired")
			status = spiking.status
			command = spiking.command(offset.x, config)
			training_patrol = not spiking.ready
		Config.Mode.LIVE_RESERVOIR:
			status = "W1/CH1 OWNER / " + live_readout.status if live_owned else live_status
			if not live_owned or not live_readout.ready or not live_readout.healthy or clock - live_readout.measured_at >= config.hardware_timeout:
				live_using_fallback = true
				var reason := status.replace(" / WANDER", "")
				if config.live_fallback_mode == Config.Mode.SPIKING:
					spiking.advance_training()
					if spiking.ready and spiking.healthy and clock - spiking_measured_at < config.hardware_timeout:
						command = spiking.command(offset.x, config)
						status = reason + " / FALLBACK SNN"
					else:
						live_patrol = true
						status = reason + " / " + spiking.status + " / WANDER"
				else:
					if reservoir.ready and reservoir.healthy and clock - reservoir_measured_at < config.hardware_timeout:
						command = reservoir.command(offset.x, config)
						status = reason + " / FALLBACK MEM SIM"
					else:
						live_patrol = true
						status = reason + " / " + reservoir.status + " / WANDER"
				if live_patrol:
					command = training_wander(delta)
			else:
				command = live_readout.command(offset.x, config, clock)
		Config.Mode.RC_FACTORY:
			# The channel index can change after spawn; rebuild state for the new coprocessor.
			if rc_factory == null or rc_factory.channel != config.nano_spin_index % 16:
				rc_factory = RCFactory.new(config.nano_spin_index % 16)
			if rc_factory.ready and rc_factory.hardware_ok():
				command = rc_factory.command(offset.x, config, delta)
				status = rc_factory.status
			else:
				# Unqualified or drifted coprocessors chase with the software tracker instead.
				status = ("RC%02d HW DRIFT" % rc_factory.channel if rc_factory.ready else rc_factory.status) + " / FOLLOW"
				command = _follow(offset, delta)
		Config.Mode.MEMRISTOR22:
			if mem22_owned and mem22_readout.ready and clock - mem22_measured_at < MEM22_FRESH_S:
				command = mem22_readout.motor
				status = "MEM22 LIVE %+.0f%%" % (command * 100)
			else:
				# Not owner, not signed in, or stale measurement: chase with the software tracker.
				status = mem22_status + " / FOLLOW"
				command = _follow(offset, delta)
		Config.Mode.CUSTOM_POLICY:
			if clock - policy_at < POLICY_FRESH_S:
				command = policy_command
				status = "POLICY %+.0f%%" % (command * 100)
			else:
				# No policy yet, an error in it, or no browser: chase with the software tracker.
				status = policy_status + " / FOLLOW"
				command = _follow(offset, delta)
		Config.Mode.SNN_NANO_BRAIN, Config.Mode.AKD1500_BRAIN:
			var which := "snn" if config.mode == Config.Mode.SNN_NANO_BRAIN else "akd"
			if brain == null or brain.kind != which:
				brain = Brain.new(which)
			if not brain.ready:
				status = brain.status + " / FOLLOW"
				command = _follow(offset, delta)
			elif offset.length() > config.detection_range:
				status = Brain.LABELS[which] + " / OUT OF SIGHT"
				command = _wander(delta)
			else:
				command = brain.command(offset, hurt, config, delta)
				status = brain.status
	if training_patrol:
		command = training_wander(delta)
		status += " / WANDER"
	# Patrol modes bounce. Pursuit stops at a real ground edge instead of
	# alternating left/right every frame against a persistent outward command.
	var patrol_mode: bool = training_patrol or live_patrol or config.mode in [Config.Mode.WANDER, Config.Mode.PBIT]
	if position.x <= left and command < 0:
		command = 1.0 if patrol_mode else 0.0
		if not patrol_mode:
			status += " / LEDGE"
		wander_command = command
	if position.x >= right and command > 0:
		command = -1.0 if patrol_mode else 0.0
		if not patrol_mode:
			status += " / LEDGE"
		wander_command = command
	if config.mode == Config.Mode.PBIT:
		# Latch the bounce until another measurement; avoid jitter at the edge.
		pbit_command = command
	return clampf(command, -1, 1)

func training_wander(delta: float) -> float:
	var command := _wander(delta)
	if command == 0:
		wander_command = -1.0 if rng.randf() < .5 else 1.0
	return wander_command

func _wander(delta: float) -> float:
	wander_clock -= delta
	if wander_clock <= 0:
		wander_clock = maxf(0.1, config.wander_interval) * rng.randf_range(0.6, 1.4)
		wander_command = float(rng.randi_range(-1, 1))
	return wander_command

func _follow(offset: Vector2, delta: float) -> float:
	if offset.length() > config.detection_range:
		return _wander(delta)
	var sensor_x := offset.x
	if config.mode == Config.Mode.FOLLOW and config.volt_preprocessing and clock - processed_at < config.hardware_timeout:
		sensor_x = processed_offset
	return signf(sensor_x) if absf(offset.x) > config.stopping_distance else 0.0

func _neural(offset: Vector2, delta: float) -> float:
	# Two leaky integrate-and-fire units encode left/right sensory drive.
	# This is a toy software controller, not a model calibrated to the hardware.
	var drive := Vector2.ZERO
	if offset.length() <= config.detection_range and absf(offset.x) > config.stopping_distance:
		var strength := 1.0 + minf(absf(offset.x) / maxf(1, config.detection_range), 1.0)
		drive = Vector2(strength, 0) if offset.x < 0 else Vector2(0, strength)
	var remaining := delta
	while remaining > 0:
		var step := minf(remaining, 0.005)
		remaining -= step
		membrane += (drive - membrane) * (1.0 - exp(-step / maxf(0.01, config.membrane_tau)))
		motor *= exp(-step / maxf(0.01, config.motor_tau))
		for neuron in range(2):
			if membrane[neuron] >= maxf(0.1, config.spike_threshold):
				membrane[neuron] = 0
				motor = clampf(motor + (-0.7 if neuron == 0 else 0.7), -1, 1)
	return motor

func _hardware(offset: Vector2, position: Vector2, left: float, right: float, delta: float) -> float:
	if not adapter.connected:
		pending = -1
		result_time = -INF
		status = "HW OFFLINE / FOLLOW"
		return _follow(offset, delta)
	if pending != -1 and clock >= deadline:
		pending = -1
	if pending == -1 and clock >= next_request:
		serial += 1
		pending = serial
		deadline = clock + maxf(0.05, config.hardware_timeout)
		next_request = clock + maxf(0.02, config.hardware_interval)
		adapter.request(pending, {"position": position, "player_offset": offset,
			"bounds": Vector2(left, right), "normalized_offset": offset / maxf(1, config.detection_range)})
	if clock - result_time < config.hardware_timeout:
		status = "HW LIVE"
		return hardware_command
	status = "HW WAIT / FOLLOW"
	return _follow(offset, delta)

func _on_result(request_id: int, command: float) -> void:
	if not adapter.connected or request_id != pending or clock >= deadline or not is_finite(command) or absf(command) > 1:
		return
	hardware_command = command
	result_time = clock
	pending = -1

func set_config(settings: Resource) -> void:
	# Keep the adapter and monotonically increasing IDs across mode switches.
	# Invalidate pending/cached hardware work so late replies cannot steer a new mode.
	config = settings
	reservoir = Reservoir.new(config)
	# Channel leases and mode switches do not erase measured calibration.
	if live_readout == null:
		live_readout = LiveReadout.new()
	live_owned = false
	live_status = "W1/CH1 FREE / WANDER"
	spiking = Spiking.new(config)
	spiking_measured_at = -INF
	reservoir_measured_at = -INF
	processed_at = -INF
	volt_status = "VOLT WAIT"
	pending = -1
	result_time = -INF
	next_request = clock
	membrane = Vector2.ZERO
	motor = 0
	wander_clock = 0
	wander_command = -1
	pbit_command = 0
	pbit_status = "P-BIT WAIT"
	pbit_samples = 0
	if config.random_seed == 0:
		rng.randomize()
	else:
		rng.seed = config.random_seed
	nano_command = 0
	nano_status = "NANO WAIT"
	rc_factory = null
	mem22_owned = false
	mem22_status = "MEM22 WAIT"
	mem22_measured_at = -INF
	brain = null
	if config.mode in [Config.Mode.SNN_NANO_BRAIN, Config.Mode.AKD1500_BRAIN]:
		status = "SNN NANO WAIT" if config.mode == Config.Mode.SNN_NANO_BRAIN else "AKD1500 WAIT"
		return
	status = ["WANDER", "TRACKER", "NEURAL SIM", "HW WAIT / FOLLOW" if adapter.connected else "HW OFFLINE / FOLLOW", "P-BIT WAIT", reservoir.status, spiking.status, live_status, nano_status, "RC FACTORY", "MEM22 WAIT / FOLLOW", "POLICY WAIT / FOLLOW"][config.mode]

func accept_pbit(value: float) -> bool:
	if config.mode != Config.Mode.PBIT or not is_finite(value) or (value != -1 and value != 1):
		return false
	# Movement interpretation belongs to Godot.
	pbit_command = 1.0 if value == 1 else -1.0
	pbit_samples += 1
	pbit_status = "P-BIT EMULATED / " + ("+1" if value == 1 else "-1")
	return true

func reject_pbit() -> void:
	pbit_command = 0
	pbit_status = "P-BIT UNAVAILABLE"

func accept_processed_offset(value: float) -> void:
	processed_offset = value
	processed_at = clock
	volt_status = "VOLT DATA"
