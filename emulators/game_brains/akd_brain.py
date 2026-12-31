"""Train the AKD1500 enemy brain: a four-neuron, one-bit Akida network that realises game_brains.policy.

Each neuron sees the four senses as one-bit inputs (x0 = MSB) with integer weights -7..7 and fires when its potential
(the sum of the weights of the active inputs) is above its threshold. The brain's behaviour is the first neuron that
fires (RETREAT, HOLD, FLANK, CHASE); none firing means CHASE. Training is an exhaustive search: for every neuron, every
weight vector, the widest margin between the states where it must fire and those where it must stay silent.

The trained network is checked against the official Akida software backend (the BrainBoard1500 node's `simulate`),
so run this with Hardware/akida-venv:

    Hardware\\akida-venv\\Scripts\\python.exe -m game_brains.akd_brain          (from Hardware/)

It writes game_brains/akd1500/model.json for SimpleGame/scripts/behaviour_brain.gd.
"""
from __future__ import annotations

import itertools
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

from game_brains import policy

OUT = Path(__file__).resolve().parent / "akd1500" / "model.json"
WEIGHTS = range(-7, 8)
THRESHOLDS = range(-64, 65)


def potentials(weights) -> list[int]:
    return [sum(w * x for w, x in zip(weights, policy.bits(s))) for s in range(policy.STATES)]


def train_neuron(j: int) -> dict:
    """Widest-margin weights for neuron j: fire where the policy says j, stay silent where it says a later behaviour."""
    must = [s for s in range(policy.STATES) if policy.TABLE[s] == j]
    silent = [s for s in range(policy.STATES) if policy.TABLE[s] > j]
    best = None
    for weights in itertools.product(WEIGHTS, repeat=4):
        p = potentials(weights)
        low = min(p[s] for s in must)
        high = max((p[s] for s in silent), default=low - 2)
        if low <= high:
            continue
        threshold = (low + high) // 2 if silent else low - 1        # fire when potential > threshold
        if threshold not in THRESHOLDS:
            continue
        margin = min(low - threshold, threshold - high + 1) if silent else low - threshold
        key = (margin, -sum(abs(w) for w in weights))
        if best is None or key > best[0]:
            best = (key, list(weights), threshold, margin)
    if best is None:
        raise SystemExit(f"neuron {j} ({policy.BEHAVIOURS[j]}) cannot be realised with one-bit weights")
    return {"behaviour": policy.BEHAVIOURS[j], "weights": best[1], "threshold": best[2], "margin": best[3]}


def decide(spikes: list[int]) -> int:
    for j, fired in enumerate(spikes):
        if fired:
            return j
    return 3


def main() -> None:
    neurons = [train_neuron(j) for j in range(4)]
    # The node's simulate takes W[i][j] row by row: output neuron i, input j.
    flat = [w for n in neurons for w in n["weights"]]
    thresholds = [n["threshold"] for n in neurons]
    ours = [[int(p > n["threshold"]) for n in neurons for p in [potentials(n["weights"])[s]]] for s in range(policy.STATES)]

    sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "Messenger"))
    from vonneuro_node.drivers.brainboard1500 import simulate
    result = simulate(flat, thresholds, list(range(policy.STATES)))
    akida = [[int(v) for v in case["output"]] for case in result["cases"]]
    agree = sum(a == o for a, o in zip(akida, ours))
    correct = sum(decide(row) == policy.TABLE[s] for s, row in enumerate(akida))
    print(f"neurons: {neurons}")
    print(f"Akida backend agrees with the integer model on {agree}/16 states; policy correct on {correct}/16")
    if agree != 16 or correct != 16:
        raise SystemExit("not writing the model: the Akida backend disagrees")
    model = {
        "version": 1, "fixture_id": "akd1500_brain", "task": "behaviour_v1", "senses": policy.SENSES,
        "behaviours": policy.BEHAVIOURS, "decision": "first neuron that fires; none fires: CHASE",
        "created_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "device": {"owner": "admin", "slug": "brainboard1500"},
        "neurons": neurons, "akida_weights": flat, "akida_thresholds": thresholds,
        "table": [{**row, "spikes": akida[row["state"]]} for row in policy.table_rows()],
        "validation": {"backend": result.get("backend", "Akida software backend"), "states": 16,
                       "akida_agreement": agree, "policy_correct": correct, "chip": False,
                       "note": "checked in the official Akida software backend; the chip runs only the verified ring "
                               "network until board power and a custom-network operation are enabled"},
    }
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(model, indent=2), encoding="utf-8")
    print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
