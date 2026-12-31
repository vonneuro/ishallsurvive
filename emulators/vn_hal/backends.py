"""Explicit, stateless dispatch to illustrative software device models.

Physical state travels in/out of each call. This module never imports a driver.
"""
from __future__ import annotations

import hashlib
import json
import math
import random

from .volt import VoltError


MODELS = {
    "analog": {"model": "first_order", "parameters": {
        "gain": 1.0, "offset_v": 0.0, "tau_s": 0.001, "noise_std_v": 0.0}},
    "pbit": {"model": "independent_bits", "parameters": {
        "gain_per_v": 5.0, "bias": 0.0, "output_voltage_v": 1.0}},
    "memristor": {"model": "leaky_current", "parameters": {
        "r_on_ohm": 1000.0, "r_off_ohm": 10000.0, "alpha_per_s": 2.0,
        "beta_v_s": 0.1, "transconductance_a_per_v": 0.0001}},
    "spiking": {"model": "lif_reservoir", "parameters": {
        "membrane_tau_s": 0.02, "synaptic_tau_s": 0.01,
        "trace_tau_s": 0.04, "input_gain": 4.0, "recurrent_gain": 0.15}},
}


def available_backends():
    return [{"platform": platform, "model": spec["model"], "execution": "emulated",
             "model_version": 1} for platform, spec in MODELS.items()]


def _number(value, name):
    try:
        valid = type(value) in (int, float) and math.isfinite(value)
    except OverflowError:
        valid = False
    if not valid:
        raise VoltError(f"{name} must be a finite number")
    return float(value)


def configure_backend(config):
    if not isinstance(config, dict) or set(config) - {"platform", "execution", "model", "seed", "parameters"}:
        raise VoltError("Invalid backend configuration fields")
    if config.get("execution") != "emulated":
        raise VoltError("Only execution='emulated' is available; hardware is not implemented")
    platform = config.get("platform")
    if not isinstance(platform, str) or platform not in MODELS:
        raise VoltError("Unknown platform; choose analog, pbit, memristor, or spiking")
    spec = MODELS[platform]
    if config.get("model") != spec["model"]:
        raise VoltError(f"Unsupported model for {platform}: expected {spec['model']}")
    seed = config.get("seed")
    if type(seed) is not int or not 0 <= seed <= 2**53 - 1:
        raise VoltError("seed must be an explicit integer between 0 and 2**53-1")
    supplied = config.get("parameters", {})
    if not isinstance(supplied, dict) or set(supplied) - set(spec["parameters"]):
        raise VoltError("Unknown model parameters")
    parameters = {key: _number(supplied.get(key, value), key)
                  for key, value in spec["parameters"].items()}
    for key in ("tau_s", "output_voltage_v"):
        if key in parameters and parameters[key] <= 0:
            raise VoltError(f"{key} must be positive")
    if parameters.get("noise_std_v", 0) < 0:
        raise VoltError("noise_std_v must be nonnegative")
    if platform == "memristor":
        if any(value <= 0 for value in parameters.values()):
            raise VoltError("Memristor parameters must be positive")
        if parameters["r_off_ohm"] <= parameters["r_on_ohm"]:
            raise VoltError("r_off_ohm must exceed r_on_ohm")
    if platform == "spiking":
        for key in ("membrane_tau_s", "synaptic_tau_s", "trace_tau_s"):
            if not 0.005 <= parameters[key] <= 0.2:
                raise VoltError(f"{key} must be between 0.005 and 0.2 s")
        if not 1 <= parameters["input_gain"] <= 10 or not 0 <= parameters["recurrent_gain"] <= 0.5:
            raise VoltError("Spiking gains outside supported range")
    return {"platform": platform, "execution": "emulated", "model": spec["model"],
            "seed": seed, "parameters": parameters}


def emulate(sequence, config, sample_count=256, state=None):
    config = configure_backend(config)
    if type(sample_count) is not int or not 2 <= sample_count <= 8192:
        raise VoltError("sample_count must be an integer between 2 and 8192")
    state = {} if state is None else state
    if not isinstance(state, dict):
        raise VoltError("state must be an object")
    if config["platform"] == "memristor":
        return _memristor(sequence, config, sample_count, state)
    if config["platform"] == "spiking":
        from .spiking import emulate_spiking
        return emulate_spiking(sequence, config, sample_count, state)
    analog = config["platform"] == "analog"
    if set(state) - ({"voltage_v"} if analog else set()):
        raise VoltError("Unknown state fields for this model")
    voltage = _number(state.get("voltage_v", 0), "voltage_v")
    initial_state = {"voltage_v": voltage} if analog else {}
    compiled = sequence.compile(sample_count)
    dt = compiled.sample_interval_s
    if dt <= 0:
        raise VoltError("Sample interval underflow")
    parameters = config["parameters"]
    rng = random.Random(config["seed"])
    samples = []
    fields, probabilities = [], []
    if analog:
        alpha = -math.expm1(-dt / parameters["tau_s"])
    for drive in compiled.samples_v:
        if analog:
            target = _number(parameters["gain"] * drive + parameters["offset_v"], "target voltage")
            voltage = _number((1 - alpha) * voltage + alpha * target, "model voltage")
            sample = voltage + (rng.gauss(0, parameters["noise_std_v"])
                                if parameters["noise_std_v"] else 0)
        else:
            field = _number(parameters["gain_per_v"] * drive + parameters["bias"], "pbit field")
            probability = (1 + math.tanh(field)) / 2
            fields.append(field)
            probabilities.append(probability)
            sample = parameters["output_voltage_v"] * (1 if rng.random() < probability else -1)
        samples.append(_number(sample, "sample voltage"))
    canonical_input = json.dumps({"samples_v": compiled.samples_v, "duration_s": compiled.duration_s},
                                 sort_keys=True, allow_nan=False).encode()
    return {"backend": config, "model_version": 1, "simulated": True,
            "input_sha256": hashlib.sha256(canonical_input).hexdigest(),
            "observation": {"kind": "voltage_trace", "samples_v": samples,
                            "sample_interval_s": dt, "first_sample_time_s": dt,
                            "duration_s": compiled.duration_s,
                            "segment_samples": compiled.segment_samples,
                            **({} if analog else {"dimensionless_fields": fields,
                                                  "probability_plus": probabilities})},
            "initial_state": initial_state,
            "next_state": {"voltage_v": voltage} if analog else {}}


def _memristor(sequence, config, sample_count, state):
    """Voltage-controlled ideal current fixture; instantaneous ideal R readout.

    The ODE is solved exactly for each constant current, with hard state bounds.
    No native SDK or real instrument is involved.
    """
    if set(state) - {"x"}:
        raise VoltError("Memristor state accepts only x")
    x = _number(state.get("x", 0.0), "x")
    if not 0 <= x <= 1:
        raise VoltError("Memristor x must be between 0 and 1")
    initial = {"x": x}
    compiled = sequence.compile(sample_count)
    dt = compiled.sample_interval_s
    if dt <= 0:
        raise VoltError("Sample interval underflow")
    p = config["parameters"]
    decay = math.exp(-p["alpha_per_s"] * dt)
    drive_factor = -math.expm1(-p["alpha_per_s"] * dt) / p["alpha_per_s"]
    resistances, currents, voltages = [], [], []
    for control_v in compiled.samples_v:
        current = _number(control_v * p["transconductance_a_per_v"], "drive current")
        rate = _number(p["r_on_ohm"] / p["beta_v_s"] * current, "state drive")
        x = min(1.0, max(0.0, _number(x * decay + rate * drive_factor, "state x")))
        resistance = p["r_on_ohm"] * x + p["r_off_ohm"] * (1 - x)
        resistances.append(resistance)
        currents.append(current)
        voltages.append(_number(current * resistance, "terminal voltage"))
    canonical = json.dumps({"control_voltage_v": compiled.samples_v, "duration_s": compiled.duration_s},
                           sort_keys=True, allow_nan=False).encode()
    return {"backend": config, "model_version": 1, "simulated": True,
            "input_sha256": hashlib.sha256(canonical).hexdigest(),
            "observation": {"kind": "resistance_trace", "samples_ohm": resistances,
                            "drive_current_a": currents, "terminal_voltage_v": voltages,
                            "sample_interval_s": dt, "first_sample_time_s": dt,
                            "duration_s": compiled.duration_s, "segment_samples": compiled.segment_samples,
                            "readout": "ideal_instantaneous_resistance"},
            "initial_state": initial, "next_state": {"x": x}}
