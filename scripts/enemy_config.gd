extends Resource
## One resource per behavior preset; runtime state lives in DecisionProvider.
enum Mode { WANDER, FOLLOW, NEUROMORPHIC, COPROCESSOR, PBIT, RESERVOIR, SPIKING, LIVE_RESERVOIR, NANO_PBIT, RC_FACTORY, MEMRISTOR22, CUSTOM_POLICY, SNN_NANO_BRAIN, AKD1500_BRAIN }
## Per-enemy index: Nano spin for NANO_PBIT, mux channel (modulo 16) for RC_FACTORY.
@export_range(0, 15, 1) var nano_spin_index := 0
enum DefenseDevice { OFF, SPIKING, MEMRISTOR, MEMRISTOR_ARRAY }
@export var mode: Mode = Mode.WANDER
## Live hardware first, chosen emulator second, wander if neither is ready.
@export_enum("Memristor:5", "Spiking:6") var live_fallback_mode: int = Mode.RESERVOIR
@export_range(0, 300, 1) var speed := 85.0
@export_range(1, 1500, 1) var detection_range := 450.0
@export_range(0, 100, 1) var stopping_distance := 24.0
@export_range(0.1, 10, 0.1) var wander_interval := 1.2
@export var random_seed := 0 # Zero randomizes; nonzero makes runs reproducible.
@export_range(0.01, 2, 0.01) var membrane_tau := 0.18
@export_range(0.1, 3, 0.05) var spike_threshold := 0.65
@export_range(0.01, 2, 0.01) var motor_tau := 0.25
@export_range(0.02, 5, 0.01) var hardware_interval := 0.1
@export_range(0.05, 10, 0.05) var hardware_timeout := 0.5
## Live USB requests may be slower than the maximum age of a steering sample.
@export_range(0.5, 5, 0.1) var live_request_timeout := 2.0

## Optional input transform for Tracker. Godot still owns the movement rule.
@export var volt_preprocessing := false
@export var volt_program := "offset_features"

## P-bit measurements arrive through the VOLT emulator service.
@export_range(0.1, 10, 0.1) var pbit_interval := 1.2
## Single-spin energy E = -h*s; positive h favors +1/right. Reduced units.
@export_range(-4, 4, 0.05) var pbit_field := 0.5
@export_range(0, 5, 0.05) var pbit_beta := 1.0

## Train in Godot, or paste weights printed after calibration. Feature = R / 10000 ohm.
@export_range(0.05, 0.5, 0.01) var reservoir_interval := 0.1
@export var reservoir_use_weights := false
@export var reservoir_weight := 0.0
@export var reservoir_bias := 0.0

## Fixed 24-neuron reservoir, 100 ms measurement windows; readout trained in Godot.
@export_range(0, 2147483647, 1) var spiking_seed := 42
@export var spiking_use_weights := false
@export var spiking_weights: Array[float] = []
@export var spiking_bias := 0.0

## Independent VOLT clients and reservoir states for pursuit and defense.
@export_group("Device routing")
@export var pursuit_endpoint := "http://127.0.0.1:8765/process"
@export var defense_endpoint := "http://127.0.0.1:8765/process"
@export var defense_device: DefenseDevice = DefenseDevice.OFF
@export_range(0, 2147483647, 1) var defense_seed := 43

@export_group("Ballistic aiming (software)")
@export_range(1, 4, 1) var aiming_units := 2
