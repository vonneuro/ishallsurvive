extends PanelContainer
## Passive view: reads telemetry and never requests data or changes training.
const Config = preload("res://scripts/enemy_config.gd")
const Plot = preload("res://scripts/emulation_plot.gd")
var game: Node2D
var enemy: Node2D
var selector: OptionButton
var role_selector: OptionButton
var observed_readout: RefCounted
var observed_telemetry: RefCounted
var status_label: Label
var metrics: Label
var detail: Label
var state_title: Label
var history_title: Label
var field_selector: OptionButton
var state_plot: Control
var history_plot: Control
var enemy_ids: Array[int] = []
var refresh_elapsed := 0.0
var neuron := 0
var local_history: Array = []
var local_time := -INF
var generation := -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = Theme.new()
	theme.default_font_size = 12
	custom_minimum_size.x = 380
	var style := StyleBoxFlat.new()
	style.bg_color = Color(.035, .065, .09, .97)
	style.border_color = Color("43796d")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(12)
	add_theme_stylebox_override("panel", style)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	scroll.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var title := label(header, "DEVICE INSPECTOR", 16)
	title.custom_minimum_size.x = 0
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := Button.new()
	close.text = "F3 / CLOSE"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(toggle)
	header.add_child(close)
	selector = OptionButton.new()
	selector.item_selected.connect(select_enemy)
	box.add_child(selector)
	role_selector = OptionButton.new()
	role_selector.add_item("Device role: pursuit")
	role_selector.add_item("Device role: defense")
	role_selector.add_item("Device role: ballistic aim (software)")
	role_selector.item_selected.connect(func(_index): refresh())
	box.add_child(role_selector)
	status_label = label(box, "", 13)
	status_label.max_lines_visible = 1
	metrics = label(box, "", 13)
	field_selector = OptionButton.new()
	for text in ["Membrane potential (normalized)", "Synaptic trace", "Filtered spike features", "Refractory time (ms)"]:
		field_selector.add_item(text)
	field_selector.item_selected.connect(func(_index): refresh())
	box.add_child(field_selector)
	state_title = label(box, "", 12)
	state_plot = Plot.new()
	state_plot.tooltip_text = "Click a neuron bar to inspect its values."
	state_plot.neuron_selected.connect(func(index): neuron = index; refresh())
	box.add_child(state_plot)
	state_plot.custom_minimum_size.y = 64
	detail = label(box, "", 12)
	history_title = label(box, "", 12)
	history_plot = Plot.new()
	box.add_child(history_plot)
	history_plot.custom_minimum_size.y = 66
	label(box, "Read-only • cyan marker shows the selected enemy", 11)
	get_viewport().size_changed.connect(place_panel)
	place_panel()
	hide()

func label(parent: Node, text: String, font_size: int) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", Color("d4e8df"))
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.custom_minimum_size.x = 350
	parent.add_child(result)
	return result

func place_panel() -> void:
	position = Vector2(maxf(8, get_viewport_rect().size.x - 392), 108)
	size = Vector2(380, maxf(100, get_viewport_rect().size.y - position.y - 8))

func toggle() -> void:
	visible = not visible
	if visible:
		refresh()
		# Initially show the enemy currently using the physical channel.
		if role_selector.selected == 0:
			for item in get_tree().get_nodes_in_group("enemies"):
				if item.decisions.live_owned and enemy_ids.has(item.get_instance_id()):
					select_enemy(enemy_ids.find(item.get_instance_id()))
					break
	else:
		highlight(false)
	get_viewport().gui_release_focus()

func _process(delta: float) -> void:
	if not visible:
		return
	refresh_elapsed += delta
	if refresh_elapsed >= .1:
		refresh_elapsed = 0
		refresh()

func highlight(enabled: bool) -> void:
	if is_instance_valid(enemy):
		enemy.inspected = enabled
		enemy.queue_redraw()

func select_enemy(index: int) -> void:
	highlight(false)
	enemy = null
	if index >= 0 and index < enemy_ids.size():
		var candidate = instance_from_id(enemy_ids[index])
		if is_instance_valid(candidate):
			enemy = candidate
	neuron = 0
	local_history.clear()
	local_time = -INF
	generation = -1
	get_viewport().gui_release_focus()
	refresh()

func refresh() -> void:
	var living := get_tree().get_nodes_in_group("enemies")
	var ids: Array[int] = []
	for item in living:
		ids.append(item.get_instance_id())
	if ids != enemy_ids:
		enemy_ids = ids
		selector.clear()
		for item in living:
			selector.add_item("%s %d" % [item.enemy_name, item.debug_id])
		if is_instance_valid(enemy) and enemy_ids.has(enemy.get_instance_id()):
			selector.select(enemy_ids.find(enemy.get_instance_id()))
		else:
			enemy = null
			if not living.is_empty():
				select_enemy(0)
				return
	if not is_instance_valid(enemy):
		status_label.text = "No living enemies"
		metrics.text = ""
		clear_plots()
		return
	highlight(visible)
	if role_selector.selected == 2:
		show_aiming()
		return
	if generation != enemy.volt_generation:
		generation = enemy.volt_generation
		local_history.clear()
		local_time = -INF
		neuron = 0
	var decisions = enemy.decisions
	var mode: int = enemy.behavior.mode
	observed_telemetry = enemy.live_telemetry if mode == Config.Mode.LIVE_RESERVOIR else enemy.telemetry
	observed_readout = decisions.spiking if mode == Config.Mode.SPIKING else decisions.reservoir
	var sample_clock: float = decisions.clock
	var device_error: String = decisions.live_readout.error if mode == Config.Mode.LIVE_RESERVOIR else enemy.volt_error
	var paused: bool = get_tree().paused or not game.player.active
	var phase: String = decisions.status.replace("\n", " • ")
	if role_selector.selected == 1:
		var defense = enemy.defense
		if defense.device == Config.DefenseDevice.OFF:
			status_label.text = "DEFENSE OFF"
			metrics.text = "Enable a second device in the pause menu.\nPursuit continues independently while defense trains."
			clear_plots()
			return
		if defense.device == Config.DefenseDevice.MEMRISTOR_ARRAY:
			var array = defense.readout
			status_label.text = "DEFENSE • " + defense.status
			metrics.text = "Memristor array C%02d (device %s) • %s • threat %+.2f • prediction %+.2f\nReal measurements used: %d • held-out guard accuracy %d/%d%s" % [
				array.channel, array.device_id, array.source, defense.threat, array.prediction,
				array.live_count, array.validation_correct, array.validation_count,
				("\n" + defense.error) if not defense.error.is_empty() else ""]
			clear_plots()
			return
		mode = Config.Mode.SPIKING if defense.device == Config.DefenseDevice.SPIKING else Config.Mode.RESERVOIR
		observed_telemetry = defense.telemetry
		observed_readout = defense.readout
		sample_clock = defense.clock
		device_error = defense.error
		phase = defense.status.replace("\n", " • ")
	var snapshot: Dictionary = observed_telemetry.latest()
	status_label.text = ("PAUSED • " if paused else "LIVE • ") + phase
	var age := "waiting for first sample"
	if not snapshot.is_empty():
		age = "sample #%d • %.2f s ago" % [snapshot.serial, maxf(0, sample_clock - float(snapshot.time))]
	metrics.text = "%s\nMovement %+.0f px/s • Francis offset %+.0f px" % [age, enemy.velocity.x, game.player.position.x - enemy.position.x]
	field_selector.visible = mode == Config.Mode.SPIKING
	state_plot.show()
	history_plot.show()
	state_plot.custom_minimum_size.y = 64
	history_plot.custom_minimum_size.y = 66
	detail.text = ""
	match mode:
		Config.Mode.LIVE_RESERVOIR:
			show_live(snapshot, sample_clock)
		Config.Mode.SPIKING:
			show_spiking(snapshot)
		Config.Mode.RESERVOIR:
			show_memristor(snapshot)
		Config.Mode.PBIT:
			show_pbit(snapshot)
		Config.Mode.NEUROMORPHIC:
			show_neural()
		_:
			clear_plots()
			metrics.text = "This mode has no device measurements.\nSelect a reservoir, P-bit, Neural Sim or live tracking mode."
	if role_selector.selected == 1:
		metrics.text += "\nThreat %+.2f • %s" % [enemy.defense.threat, "GUARD" if enemy.defense.guarding() else "CONTINUE"]
	if not device_error.is_empty() and mode in [Config.Mode.SPIKING, Config.Mode.RESERVOIR, Config.Mode.PBIT, Config.Mode.LIVE_RESERVOIR]:
		status_label.text = "DEVICE ERROR • showing last accepted sample"
		status_label.tooltip_text = device_error
	else:
		status_label.tooltip_text = ""

func scope_samples(snapshot: Dictionary, channel: int) -> Array:
	var capture: Dictionary = snapshot.get("capture", {})
	var channels: Dictionary = capture.get("channels_v", {})
	return channels.get(str(channel), channels.get(channel, []))

func electrical_values(snapshot: Dictionary) -> Dictionary:
	var volts := scope_samples(snapshot, 1)
	var result := {"voltage": null, "peak": null}
	if snapshot.get("execution") != "hardware" or volts.is_empty():
		return result
	var total := 0.0
	var peak := -INF
	for value in volts:
		total += float(value)
		peak = maxf(peak, float(value))
	result.voltage = total / volts.size()
	result.peak = peak
	return result

func show_live(snapshot: Dictionary, sample_clock: float) -> void:
	field_selector.hide()
	state_plot.custom_minimum_size.y = 48
	history_plot.custom_minimum_size.y = 48
	var values := electrical_values(snapshot)
	var readout = enemy.decisions.live_readout
	metrics.text += "\nScope 1 voltage: %s" % ("%.3f V mean / %.3f V peak" % [values.voltage, values.peak] if values.voltage != null else "waiting for a capture")
	if snapshot.get("profile") == "led_rc":
		metrics.text += "\nLED-RC input: %.1f V / physical memory" % float(snapshot.get("drive_voltage_v", 0))
	metrics.text += "\nReadout y %+.3f • calibration %s" % [readout.prediction, "saved / ready" if readout.ready else "in progress"]
	if not snapshot.is_empty() and (get_tree().paused or not enemy.decisions.live_owned or not readout.healthy or sample_clock - float(snapshot.time) >= enemy.behavior.hardware_timeout):
		metrics.text += "\nLast capture retained • waiting for fresh readout"
	var fallback = enemy.decisions.spiking if enemy.behavior.live_fallback_mode == Config.Mode.SPIKING else enemy.decisions.reservoir
	detail.text = "Physical voltage from accepted scope 1 captures.\nFallback: %s" % fallback.status
	if not fallback.error.is_empty():
		detail.text += "\n" + fallback.error
	var waveform := scope_samples(snapshot, 1)
	state_title.text = "Scope 1 waveform (V) • latest capture"
	state_plot.update_plot("line", waveform, minf(0, waveform.min()) if not waveform.is_empty() else 0, upper_bound(waveform))
	history_title.text = "Scope 1 mean voltage (V) • last 96 captures"
	var history: Array = []
	for sample in observed_telemetry.history:
		if sample.execution == "hardware":
			history.append(sample.result.get("value", 0))
	history_plot.update_plot("line", history, 0, upper_bound(history))

func show_aiming() -> void:
	clear_plots()
	status_label.tooltip_text = ""
	if not enemy.ranged_attack:
		status_label.text = "NO RANGED ATTACK"
		metrics.text = "Ballistic aiming is available for level 7 ranged enemies."
		return
	var attack = enemy.ranged_attack
	var models = attack.models
	status_label.text = ("PAUSED • " if get_tree().paused else "") + attack.status
	metrics.text = "%d software units • gravity %.0f px/s²\nQuickprop • shared calibration\nEpoch %d/200 • train 160 / validate 64" % [attack.unit_count, models.GRAVITY, models.units[0].x.epoch]
	var errors: Array = []
	for unit in models.units.slice(0, attack.unit_count):
		errors.append(unit.rms)
		metrics.text += "\n%.2f s arc: validation RMS %.1f -> %.1f px" % [unit.time, unit.initial_rms, unit.rms] if models.trained else "\n%.2f s arc: training loss %.4f -> %.4f" % [unit.time, unit.x.initial_loss + unit.y.initial_loss, unit.x.loss + unit.y.loss]
	var launch: Dictionary = attack.plan if not attack.plan.is_empty() else attack.last_launch
	if not launch.is_empty():
		metrics.text += "\nUnit %d: angle %.1f° • speed %.0f px/s\nFlight %.2f s • vx %.0f / vy %.0f px/s" % [launch.unit, rad_to_deg(launch.angle), launch.speed, launch.time, launch.velocity.x, launch.velocity.y]
	if models.trained:
		state_title.text = "Held-out landing RMS (px) per aiming unit"
		state_plot.show()
		state_plot.update_plot("bars", errors, 0, maxf(1, errors.max()))
	detail.text = "Angle: right 0°, up −90°, left ±180°.\nPredicts constant target velocity; no homing.\nMore units add arc choices, not guaranteed hits."

func clear_plots() -> void:
	field_selector.hide()
	state_title.text = ""
	history_title.text = ""
	detail.text = ""
	state_plot.update_plot("bars", [], 0, 1)
	history_plot.rows = []
	history_plot.update_plot("line", [], 0, 1)
	state_plot.hide()
	history_plot.hide()

func show_spiking(snapshot: Dictionary) -> void:
	var readout = observed_readout
	metrics.text += "\nDrive %+.3f • readout y %+.3f" % [snapshot.get("drive", 0), readout.prediction]
	if not readout.optimizer.weights.is_empty() and not readout.features.is_empty():
		metrics.text += "\nQuickprop %d/200 • loss %.4f -> %.4f" % [readout.optimizer.epoch, readout.optimizer.initial_loss, readout.optimizer.loss]
	if readout.validation_count > 0:
		metrics.text += "\nValidation %d/%d correct" % [readout.validation_correct, readout.validation_count]
	var state: Dictionary = snapshot.get("state", {})
	var observation: Dictionary = snapshot.get("observation", {})
	var values: Array = []
	var high := 1.0
	match field_selector.selected:
		0: values = state.get("membrane", [])
		1: values = state.get("synaptic", []); high = upper_bound(values)
		2: values = observation.get("features", []); high = upper_bound(values)
		3: values = state.get("refractory_s", []).map(func(v): return float(v) * 1000); high = 2.0
	state_title.text = "24 neurons • state at last measurement"
	state_plot.selected_index = neuron
	state_plot.update_plot("bars", values, 0, high)
	if not values.is_empty():
		neuron = mini(neuron, values.size() - 1)
		var spikes: Array = observation.get("spike_counts", [])
		detail.text = "Neuron %d: %.4f • spikes/window %d\nWindow %.0f ms • membrane threshold 1" % [neuron + 1, float(values[neuron]), int(spikes[neuron]) if neuron < spikes.size() else 0, float(observation.get("duration_s", .1)) * 1000]
	history_title.text = "Spikes per neuron/window • old -> new (up to 96)"
	var rows: Array = []
	for sample in observed_telemetry.history:
		rows.append(sample.observation.get("spike_counts", []))
	history_plot.rows = rows
	history_plot.update_plot("raster", [], 0, 1)

func show_memristor(snapshot: Dictionary) -> void:
	var readout = observed_readout
	var state: Dictionary = snapshot.get("state", {})
	var observation: Dictionary = snapshot.get("observation", {})
	var current: Array = observation.get("drive_current_a", [])
	var resistance: Array = observation.get("samples_ohm", [])
	state_title.text = "Memristor internal state x (0–1)"
	state_plot.update_plot("bars", [state.x] if state.has("x") else [], 0, 1)
	if not resistance.is_empty():
		metrics.text += "\nR %.3f kΩ • x %.4f • I %+.1f µA\nReadout y %+.3f • drive %+.1f" % [float(resistance[-1]) / 1000, float(state.get("x", 0)), float(current[-1]) * 1000000 if not current.is_empty() else 0, readout.prediction, snapshot.get("drive", 0)]
	detail.text = "Fit w %.4f • bias %.4f • validation %d/%d" % [readout.weight, readout.bias, readout.validation_correct, readout.validation_count]
	history_title.text = "Measured resistance (kΩ) • last 96 samples"
	var history: Array = []
	for sample in observed_telemetry.history:
		var samples: Array = sample.observation.get("samples_ohm", [])
		if not samples.is_empty():
			history.append(float(samples[-1]) / 1000)
	history_plot.update_plot("line", history, 1, 10)

func show_pbit(snapshot: Dictionary) -> void:
	state_plot.hide()
	state_title.text = "Single Ising spin • no persistent internal state"
	if not snapshot.is_empty():
		metrics.text += "\nMeasured bit %+.0f • applied direction %+.0f" % [snapshot.result.get("value", 0), enemy.decisions.pbit_command]
	var expected := "Waiting for probability from emulator"
	var probabilities: Array = snapshot.get("observation", {}).get("probability_plus", [])
	if not probabilities.is_empty():
		var probability := float(probabilities[-1])
		expected = "Expected right %.1f%% / left %.1f%%" % [100 * probability, 100 * (1 - probability)]
	var positive := 0
	for sample in enemy.telemetry.history:
		if sample.result.get("value", 0) == 1:
			positive += 1
	var observed := "No samples yet"
	if not enemy.telemetry.history.is_empty():
		observed = "Observed +1: %d/%d (%.1f%%)" % [positive, enemy.telemetry.history.size(), 100.0 * positive / enemy.telemetry.history.size()]
	detail.text = "E = -h·s • h %+.2f • β %.2f • every %.1f s\n%s\n%s • last ≤96 draws\nPatrol edges can override the sampled direction." % [enemy.behavior.pbit_field, enemy.behavior.pbit_beta, enemy.behavior.pbit_interval, expected, observed]
	history_title.text = "Measured ±1 outcomes • last 96 samples"
	var history: Array = []
	for sample in enemy.telemetry.history:
		history.append(sample.result.get("value", 0))
	history_plot.update_plot("steps", history, -1, 1)

func show_neural() -> void:
	var decisions = enemy.decisions
	metrics.text = "Godot two-neuron simulation • no external service\nLeft membrane %.3f • right %.3f\nMotor %+.3f • movement %+.0f px/s" % [decisions.membrane.x, decisions.membrane.y, decisions.motor, enemy.velocity.x]
	state_title.text = "Left / right membrane • threshold %.2f" % enemy.behavior.spike_threshold
	state_plot.update_plot("bars", [decisions.membrane.x, decisions.membrane.y], 0, maxf(1, enemy.behavior.spike_threshold))
	if decisions.clock != local_time:
		local_history.append(decisions.motor)
		if local_history.size() > 96:
			local_history.pop_front()
		local_time = decisions.clock
	history_title.text = "Motor activity • recent inspector samples"
	history_plot.update_plot("line", local_history, -1, 1)

func upper_bound(values: Array) -> float:
	var result := 1.0
	for value in values:
		result = maxf(result, float(value))
	return result

func _exit_tree() -> void:
	highlight(false)
