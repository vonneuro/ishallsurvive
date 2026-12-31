"""Write tests/rc_factory_model.json: a synthetic MUX-RC accelerator model for tests/rc_factory.gd.

Channels 3 and 5 are trained on emulator data (so they qualify); channel 8 is noise only (it does not).
Also records reference emulator outputs so the GDScript emulator can be checked against vn_hal.rc_accel.
Run from Hardware/:  python ../SimpleGame/tests/make_rc_factory_fixture.py
"""
import json
from pathlib import Path
import random
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "Hardware"))
from vn_hal import rc_accel  # noqa: E402
from examples.mux_rc_accelerator import nominal  # noqa: E402

rng = random.Random(7)
train, val = rc_accel.trajectory(1, 64), rc_accel.trajectory(2, 32)
channels = []
for ch in (3, 5, 8):
    p = nominal(ch)
    if ch == 8:
        rows = [[rng.gauss(0, 1e-4) for _ in range(rc_accel.NODES)] for _ in train + val]
    else:
        truth = {**p, "tau_s": p["tau_s"] * 1.1, "gain": .95, "offset_v": -5e-4}
        rows = [[x + rng.gauss(0, 2e-4) for x in r] for r in rc_accel.emulate_sequence(truth, train + val)[0]]
    result = rc_accel.train_channel(p, train, rows[:64], val, rows[64:])
    channels.append({"n": ch, "window_s": p["window_s"], "drive_v": p["drive_v"], **result})
reference = {"params": channels[1]["emulator"], "vc": 0.0, "steps": []}
vc = 0.0
for feature in (.7, -.7, .2):
    features, vc = rc_accel.emulate_step(channels[1]["emulator"], feature, vc)
    reference["steps"].append({"feature": feature, "features_v": features, "vc_end": vc})
model = {"version": 1, "fixture_id": "mux_rc_factory", "feature_kind": rc_accel.FEATURE_KIND,
         "input_encoding": rc_accel.INPUT_ENCODING, "task": "chase", "run": "test_fixture",
         "channels": channels, "reference": reference}
out = Path(__file__).with_name("rc_factory_model.json")
out.write_text(json.dumps(model, indent=1), encoding="utf-8")
print(out, [(c["n"], c["qualified"]) for c in channels])
