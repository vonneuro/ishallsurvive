# The vonNeuro emulators

These are **the emulators of vonNeuro**: the software models of the devices on the
[vonNeuro](https://www.vonneuro.com) lab bench that the game runs when it is not talking to the real
hardware. They are the same code the vonNeuro lab uses, published here with the game.

The desktop game starts them by itself for the **P-bit**, **Memristor reservoir**, **Spiking
reservoir** and **Defense: SNN / memristor emulator** enemy AI modes. All you need is Python 3.10 or
newer on your computer: no packages, no hardware. If Godot does not find Python, set `VOLT_PYTHON` to
the full path of `python` (or `python.exe`).

## What is here

| Path | What it is |
|---|---|
| `game_emulator.py` | The process the game launches: one private emulator service per enemy role, on a free local port. |
| `vn_hal/volt.py`, `vn_hal/processing.py`, `vn_hal/pulses.py` | **VOLT**, vonNeuro's small language for pulse programs and for processing measurements. |
| `vn_hal/volt_service.py` | The HTTP service (`POST /process`) that runs VOLT programs and the emulators. `python -m vn_hal.volt_service --port 8766` starts one by hand. |
| `vn_hal/backends.py` | The device models: an analog **first-order** circuit, **independent p-bits** (P(+1) = (1 + tanh x)/2), a **memristor** with a leaky internal state, and a **spiking reservoir**. Every call carries the device state in and out, so runs are reproducible. |
| `vn_hal/spiking.py` | The spiking reservoir: a small fixed recurrent network of leaky integrate-and-fire neurons, read out through filtered spike activity. |
| `vn_hal/objectives.py` | Ising objectives (fields and couplings) for p-bit sampling, with an exact solver for small problems. |
| `vn_hal/contract.py`, `vn_hal/serial_protocol.py` | Device capability contracts and the framing used by vonNeuro's serial devices. |
| `programs/processing/*.volt` | The VOLT programs the game calls: stimuli (`pbit_sample`, `memristor_stimulus`, `spiking_stimulus`, `defense_stimulus`, …) and readouts (`decode_pbit`, `memristor_readout`, `spiking_readout`, …). Edit one and the next call uses it. |
| `SnnNano/snn_reference.py` | The reference model of the **SNN Nano**: the exact leaky integrate-and-fire algorithm the vonNeuro Nano board runs, in float32 or float64, and a simulated board that speaks its serial protocol. Needs `numpy`. |
| `game_brains/` | The trainers of the two behaviour brains (see [docs/CONNECT.md](../docs/CONNECT.md#5-train-a-behaviour-brain-for-your-chip)). |

## Training the behaviour brains

From this folder:

```sh
python -m game_brains.akd_brain     # AKD1500: exhaustive search for 1-bit integer weights
python -m game_brains.snn_brain     # SNN Nano: grid search on snn_reference (needs numpy)
```

`game_brains/policy.py` holds the 16-row truth table both brains learn. `akd_brain` checks its weights
with the AKD1500 driver of the [vonneuro-node agent](https://github.com/vonneuro/messenger-api)
(`pip install git+https://github.com/vonneuro/messenger-api.git`), which uses BrainChip's Akida
software. `snn_brain` starts from the AKD1500 brain, so run `akd_brain` first;
`snn_brain --hardware <port>` also runs the network on a real SNN Nano board. They write
`game_brains/akd1500/model.json` and `game_brains/snn_nano/model.json`; copy them to
`bundled/Hardware/game_brains/akd1500/` and `…/snn_nano/` for the game to use.

## What is not here

The real devices: the drivers for vonNeuro's instruments (the waveform generator and scope, the
memristor array, the p-bit and SNN Nano boards, the RC multiplexer, the AKD1500) live in the lab and
on the vonNeuro network. You can use the devices themselves through
[hub.vonneuro.com](https://hub.vonneuro.com), and put your own devices on the network with the
[vonneuro-node agent](https://github.com/vonneuro/messenger-api/blob/main/docs/DRIVERS.md).

These models are illustrative: they behave like the devices in the ways the game needs, and they are
not calibrated simulations of any particular physical device. The code is under the repository's
[MIT license](../LICENSE).
