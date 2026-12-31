"""Train the SNN Nano enemy brain: an eight-neuron spiking network that realises game_brains.policy.

Neurons 0-3 are the senses: a sense that is on drives its neuron above threshold, so it fires regularly. Neurons 4-7
are the behaviours (RETREAT, HOLD, FLANK, CHASE). Each behaviour neuron gets the senses through 8-bit synapses, a
constant drive as its bias, and inhibition from every behaviour of higher priority, so a firing RETREAT silences the
others. The brain's behaviour is the behaviour neuron with the most spikes in the window (ties: higher priority;
none fires: CHASE).

Training starts from the AKD1500 brain's one-bit perceptrons (game_brains/akd1500/model.json, run akd_brain first),
scales them to 8-bit synapses, and searches the scale, the bias and the inhibition on the float64 reference
(SnnNano/snn_reference.py) for the widest spike-count margin on all 16 states. Then --hardware runs the 16 states on
the Nano itself (the snn-nano node must be stopped: it holds the port) and records the agreement:

    python -m game_brains.snn_brain [--hardware COM11]           (from Hardware/, messenger venv)

It writes game_brains/snn_nano/model.json for SimpleGame/scripts/behaviour_brain.gd.
"""
from __future__ import annotations

import argparse
import itertools
import json
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "SnnNano"))
import numpy as np                                         # noqa: E402
import snn_reference as ref                                # noqa: E402

from game_brains import policy                             # noqa: E402

OUT = HERE / "snn_nano" / "model.json"
AKD_MODEL = HERE / "akd1500" / "model.json"
SENSE_DRIVE_MV = 40.0
BASE = {"n": 8, "duration_ms": 100.0, "dt_ms": 0.2, "tau_m_ms": 20.0, "tau_s_ms": 5.0, "v_rest_mv": -70.0,
        "v_reset_mv": -70.0, "v_th_mv": -50.0, "t_ref_ms": 2.0, "w_lsb_mv": 1.0, "seed": 1}


def network(perceptrons: list[dict], scale: float, bias_mv: float, inhibition: int) -> dict:
    """Parameters of the network (everything but the sense drive)."""
    synapses = []
    for j, unit in enumerate(perceptrons):
        for i, w in enumerate(unit["weights"]):
            weight = int(max(-127, min(127, round(scale * w))))
            if weight:
                synapses.append([i, 4 + j, weight])
        for k in range(j + 1, 4):
            synapses.append([4 + j, 4 + k, -inhibition])
    # Bias: in rate terms a behaviour fires when its synaptic drive beats threshold + 0.5 of the perceptron.
    bias = [round(bias_mv - scale * (unit["threshold"] + .5) * 0.25, 2) for unit in perceptrons]
    return {**BASE, "synapses": synapses, "bias_mv": bias}


def params_for(net: dict, state: int) -> dict:
    p = {k: v for k, v in net.items() if k != "bias_mv"}
    p["drive_mv"] = [SENSE_DRIVE_MV * b for b in policy.bits(state)] + list(net["bias_mv"])
    return p


def decide(counts: list[int]) -> int:
    outputs = counts[4:8]
    if max(outputs) == 0:
        return 3
    return outputs.index(max(outputs))


def margin(counts: list[int], want: int) -> int:
    outputs = counts[4:8]
    rivals = [c for j, c in enumerate(outputs) if j != want]
    if want == 3 and max(outputs) == 0:
        return 1
    return outputs[want] - max(rivals) + (1 if all(want < j for j, c in enumerate(outputs) if c == outputs[want] and j != want) else 0)


def evaluate(net: dict, run) -> dict:
    rows = []
    for s in range(policy.STATES):
        result = run(params_for(net, s))
        rows.append({"state": s, "counts": result["counts"], "behaviour": decide(result["counts"]),
                     "margin": margin(result["counts"], policy.TABLE[s])})
    correct = sum(r["behaviour"] == policy.TABLE[r["state"]] for r in rows)
    return {"rows": rows, "correct": correct, "min_margin": min(r["margin"] for r in rows)}


def train(perceptrons: list[dict]) -> tuple[dict, dict]:
    best = None
    started = time.monotonic()
    for scale, bias, inhibition in itertools.product([8, 10, 12, 14, 16, 18], [8, 12, 16, 19, 22], [20, 40, 80, 127]):
        net = network(perceptrons, scale, bias, inhibition)
        score = evaluate(net, ref.simulate)
        key = (score["correct"], score["min_margin"])
        if best is None or key > best[0]:
            best = (key, net, score, {"scale": scale, "bias_mv": bias, "inhibition": inhibition})
            print(f"scale {scale} bias {bias} inhibition {inhibition}: {score['correct']}/16, margin {score['min_margin']}",
                  flush=True)
    print(f"search took {time.monotonic() - started:.0f} s")
    net, score, knobs = best[1], best[2], best[3]
    net["knobs"] = knobs
    return net, score


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--hardware", metavar="PORT", help="also run the 16 states on the Nano (node stopped)")
    args = parser.parse_args()
    akd = json.loads(AKD_MODEL.read_text(encoding="utf-8"))
    net, score = train(akd["neurons"])
    if score["correct"] != 16:
        raise SystemExit(f"best network gets {score['correct']}/16 on the reference: not writing the model")
    hardware = None
    if args.hardware:
        sys.path.insert(0, str(HERE.parents[1] / "Messenger"))
        from snn_nano_driver import Rig
        rig = Rig(args.hardware)

        def on_nano(p):
            built = ref.build_network(p)
            return ref.assemble(built, ref.execute(built, rig), "hardware")
        hardware = evaluate(net, on_nano)
        print(f"Nano: {hardware['correct']}/16 correct, margin {hardware['min_margin']}")
    model = {
        "version": 1, "fixture_id": "snn_nano_brain", "task": "behaviour_v1", "senses": policy.SENSES,
        "behaviours": policy.BEHAVIOURS,
        "decision": "behaviour neuron (4-7) with the most spikes; ties: higher priority; none fires: CHASE",
        "created_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "device": {"owner": "admin", "slug": "snn-emulator", "operation": "simulate"},
        "sense_drive_mv": SENSE_DRIVE_MV, "sense_neurons": [0, 1, 2, 3], "behaviour_neurons": [4, 5, 6, 7],
        "params": {k: v for k, v in net.items() if k not in ("bias_mv", "knobs")}, "bias_mv": net["bias_mv"],
        "knobs": net["knobs"],
        "table": [{**row, "reference_counts": score["rows"][row["state"]]["counts"],
                   **({"hardware_counts": hardware["rows"][row["state"]]["counts"]} if hardware else {})}
                  for row in policy.table_rows()],
        "validation": {"reference_correct": score["correct"], "reference_min_margin": score["min_margin"],
                       "hardware_correct": hardware["correct"] if hardware else None,
                       "hardware_min_margin": hardware["min_margin"] if hardware else None,
                       "hardware_matches_reference": (sum(h["behaviour"] == r["behaviour"] for h, r in
                                                          zip(hardware["rows"], score["rows"])) if hardware else None)},
    }
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(model, indent=2), encoding="utf-8")
    print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
