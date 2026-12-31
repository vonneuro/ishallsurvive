"""Small fixed recurrent LIF reservoir. Software model, not a Loihi emulator.

Normalized input drive arrives using the pulse envelope. Only filtered spike
activity is exposed as a readout feature; all dynamical state is explicit.
"""
from functools import lru_cache
import hashlib
import json
import math
import random

from .volt import VoltError

NEURONS = 24


@lru_cache(maxsize=32)
def network(seed):
    rng = random.Random(seed)
    gains = tuple(rng.uniform(0.8, 1.2) for _ in range(NEURONS))
    # Dale-style signs: every fourth presynaptic neuron is inhibitory.
    incoming = tuple(tuple((j, rng.uniform(0.5, 1.0) * (-2 if j % 4 == 3 else 1))
                           for j in range(NEURONS) if j != i and rng.random() < 0.2)
                     for i in range(NEURONS))
    return gains, incoming


def emulate_spiking(sequence, config, sample_count, state):
    p = config["parameters"]
    signature = hashlib.sha256(json.dumps(config, sort_keys=True).encode()).hexdigest()
    fields = {"signature", "membrane", "synaptic", "trace", "refractory_s"}
    if state and (set(state) != fields or state.get("signature") != signature):
        raise VoltError("Spiking state does not match this network configuration")

    def vector(name, maximum):
        values = state.get(name, [0.0] * NEURONS)
        if not isinstance(values, list) or len(values) != NEURONS:
            raise VoltError(f"{name} must contain {NEURONS} values")
        if any(type(v) not in (int, float) or not 0 <= v <= maximum for v in values):
            raise VoltError(f"Invalid spiking {name}")
        return list(values)

    membrane = vector("membrane", 1.0)
    synaptic = vector("synaptic", 100.0)
    trace = vector("trace", 100.0)
    refractory = vector("refractory_s", 0.002)

    def snapshot():
        return {"signature": signature, "membrane": membrane.copy(),
                "synaptic": synaptic.copy(), "trace": trace.copy(),
                "refractory_s": refractory.copy()}

    initial = snapshot()
    compiled = sequence.compile(sample_count)
    dt = compiled.sample_interval_s
    if not 0.0001 <= dt <= 0.002 or compiled.duration_s > 1.0:
        raise VoltError("Spiking integration needs 0.1–2 ms steps and at most 1 s per call")
    if any(abs(v) > 1 for v in compiled.samples_v):
        raise VoltError("Spiking normalized drive must be between -1 and +1")
    membrane_decay = math.exp(-dt / p["membrane_tau_s"])
    synaptic_decay = math.exp(-dt / p["synaptic_tau_s"])
    trace_decay = math.exp(-dt / p["trace_tau_s"])
    gains, incoming = network(config["seed"])
    counts = [0] * NEURONS
    for drive in compiled.samples_v:
        spikes = [0] * NEURONS
        for i in range(NEURONS):
            # Positive input excites the first population; negative the second.
            sensory = max(0, drive * (1 if i < NEURONS // 2 else -1))
            current = 0.15 + p["input_gain"] * gains[i] * sensory
            current += p["recurrent_gain"] * sum(w * synaptic[j] for j, w in incoming[i])
            if refractory[i] > 1e-12:
                refractory[i] = max(0.0, refractory[i] - dt)
                membrane[i] = 0.0
            else:
                membrane[i] = max(0.0, membrane_decay * membrane[i] + (1 - membrane_decay) * current)
                if membrane[i] >= 1.0:
                    spikes[i] = 1
                    counts[i] += 1
                    membrane[i] = 0.0
                    refractory[i] = 0.002
        # Simultaneous update: recurrent effects begin on the following step.
        for i in range(NEURONS):
            synaptic[i] = synaptic[i] * synaptic_decay + spikes[i]
            trace[i] = trace[i] * trace_decay + spikes[i]
    canonical = json.dumps({"samples_v": compiled.samples_v, "duration_s": compiled.duration_s},
                           sort_keys=True, allow_nan=False).encode()
    # Fixed scaling, not data-dependent normalization; approximately rate / 100 Hz.
    features = [v / (100.0 * p["trace_tau_s"]) for v in trace]
    return {"backend": config, "model_version": 1, "simulated": True,
            "input_sha256": hashlib.sha256(canonical).hexdigest(),
            "observation": {"kind": "spike_features", "features": features,
                            "spike_counts": counts, "neuron_count": NEURONS,
                            "sample_interval_s": dt, "duration_s": compiled.duration_s,
                            "readout": "exponentially_filtered_spikes_scaled_by_100Hz"},
            "initial_state": initial, "next_state": snapshot()}
