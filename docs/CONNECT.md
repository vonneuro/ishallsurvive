# Make your own enemy, or connect your own hardware

The enemies in I Shall Survive are a small, honest control problem: see Francis, decide, move. That
makes the game a playground for new kinds of computers. There are five ways in today:

1. [Write your own enemy policy](#1-write-your-own-enemy-policy) in Python, in the browser.
2. [Play against the vonNeuro bench](#2-play-against-the-vonneuro-bench), whose devices steer enemies live.
3. [Plug in your own hardware](#3-plug-in-your-own-hardware) to the desktop game over a local HTTP bridge.
4. [Put your device on the vonNeuro network](#4-put-your-device-on-the-vonneuro-network) for everyone to use.
5. [Train a behaviour brain for your chip](#5-train-a-behaviour-brain-for-your-chip) from a 16-row truth table.

All of them need a vonNeuro account except 3 and 5. Accounts are free:
[hub.vonneuro.com/register](https://hub.vonneuro.com/register).

---

## 1. Write your own enemy policy

On the Play page, [hub.vonneuro.com/play](https://hub.vonneuro.com/play), next to the game, there is a
Python editor. Write a function `policy(obs)`, press **Run** (or Ctrl+Enter), and every enemy in the
current and following levels follows it. In the game menu the mode is called **Your policy**.

```python
def policy(obs):
    """Move toward Francis when he is within 650 px; otherwise stand still."""
    if obs["distance"] > 650:
        return 0.0
    return 1.0 if obs["dx"] > 0 else -1.0
```

About ten times a second the game describes each enemy in that mode with an observation:

| Key | Meaning |
|---|---|
| `id`, `kind` | the enemy's number and type (`Manager`, `DeerMan`, …) |
| `x`, `y` | its position in px (y grows downwards) |
| `dx`, `dy` | Francis's position minus the enemy's |
| `distance` | distance to Francis in px |
| `health`, `max_health` | the enemy's health |
| `player_health` | Francis's health |
| `player_facing` | +1 when Francis faces right, −1 left |
| `left`, `right` | the x limits of the ground the enemy stands on |
| `time` | seconds since the game started |

Return the move as a number from −1 (full speed left) to +1 (full speed right). Module-level variables
survive between calls, so a policy can remember: the example list on the page includes *Keep your
distance*, *Ambush (only when he looks away)*, *Smooth chase with memory* and *Wounded enemies flee*.

- Your code runs in your browser (Pyodide, in a sandboxed worker), not on our servers, and uses no
  compute time. `import numpy` works.
- A step that takes longer than 2 s stops the policy; the enemies then track Francis until you press
  Run again. Errors appear under the editor.
- Add `?level=N` to the game's address to start at level N while you test.

Desktop builds show `POLICY: BROWSER GAME ONLY`. To run your own logic on the desktop, use the bridge in
section 3: its `decide()` gets the same kind of information.

## 2. Play against the vonNeuro bench

The vonNeuro bench is a set of real devices in our lab, shared through
[vonNeuro Messenger](https://hub.vonneuro.com). When you are signed in (in the browser this happens
through the website; on the desktop use **vonNeuro Messenger** in the menu), these enemy AI modes use
them:

- **SNN Nano brain:** each new situation is run on the SNN Nano, an Arduino emulating 16 spiking
  neurons, and its spike counts choose the behaviour (`LIVE` on the label).
- **RC factory:** enemies' inputs are measured on 16 real RC circuits behind a multiplexer (`LIVE`),
  with an exact emulator filling in between measurements (`EMU`).
- **Nano p-bit source** and **Memristor device 22 reservoir:** random bits from the p-bit board, and a
  real memristor's response, when those devices are online.
- **Defense: memristor array:** a real memristor decides when the enemy guards.

Jobs on real devices use your account's compute time. When a device is busy or offline, the enemies
fall back to an emulator or to tracking, and the label says so.

The same devices can be programmed directly, in Python, from the
[Python lab](https://hub.vonneuro.com/python) or with the
[messenger-api client](https://github.com/vonneuro/messenger-api).

## 3. Plug in your own hardware

The desktop game can ask your hardware for every move. Nothing about the device is assumed: an FPGA, a
microcontroller, a neuromorphic board or an analog circuit read by a DAQ all fit, as long as a small
program on your computer can talk to it.

**Try it with the reference server** (Python 3.8+, standard library only):

```sh
python tools/bridge_server.py                  # listens on http://127.0.0.1:8795/decide
```

Start the game with the bridge address in `ISHALLSURVIVE_BRIDGE`:

```sh
# Linux / macOS
ISHALLSURVIVE_BRIDGE=http://127.0.0.1:8795/decide godot --path .
# Windows PowerShell
$env:ISHALLSURVIVE_BRIDGE = "http://127.0.0.1:8795/decide"; godot --path .
```

(Or set the project setting `hardware/bridge/url`.) In a level, press **Esc**, choose **Hardware
(coprocessor)** and Resume. With method labels on, the enemies show `HW LIVE`.

**The protocol.** For each enemy in that mode the game POSTs JSON to the bridge:

```json
{"enemy": 3, "request_id": 41,
 "position": [1820.0, 529.0], "player_offset": [-240.0, 0.0],
 "bounds": [1400.0, 2600.0], "normalized_offset": [-0.43, 0.0]}
```

- `position`: the enemy, in px; `player_offset`: Francis minus the enemy.
- `bounds`: the left and right ends of the ground under the enemy.
- `normalized_offset`: `player_offset` divided by the enemy's detection range (not clamped).

Reply with `{"command": c}`, where c goes from −1 (full speed left) to +1 (full speed right).

- Each enemy asks every 0.1 s (**Hardware Interval**), with at most one request open per enemy.
- An answer later than 0.5 s (**Hardware Timeout**), malformed or out of range is ignored, and the enemy
  tracks Francis until a good answer arrives (`HW WAIT / FOLLOW`). Both times can be changed per enemy in
  its settings (`config/*.tres`).
- The game never waits for your device: it keeps running at full frame rate.

**Your device goes in `decide()`.** The reference server chases Francis with `tanh(3·dx)`. Its docstring
shows the same function talking to an FPGA over a serial port: send the scaled offset as one byte, read
one signed byte back. Ideas worth trying: a spiking network on an FPGA or a neuromorphic chip, a
reservoir made of a physical system, an analog comparator, a stochastic bit.

**Without HTTP.** Inside Godot, each enemy has a driver boundary at `enemy.decisions.adapter`
(`scripts/coprocessor_adapter.gd`): connect to its `request_sent(request_id, inputs)` signal, set
`connected = true`, and call `deliver_result(request_id, command)` on the main thread.
`scripts/http_bridge.gd` is a complete example of such a driver.

## 4. Put your device on the vonNeuro network

The vonNeuro bench runs on an open-source agent, **vonneuro-node**, that anyone can run next to their
own hardware. You write a short Python **driver** class that declares the device's operations and
their safe ranges and runs them. The agent connects out to the hub (no open ports), publishes your
device, takes the jobs people send it, and uploads the results. You decide who may use it and whether
it is free or paid.

```sh
pip install git+https://github.com/vonneuro/messenger-api.git
vonneuro-node pair --hub https://hub.vonneuro.com --code <code from My hardware → Register a node>
vonneuro-node check      # validates your driver offline
vonneuro-node run
```

The full guide, with a simulated driver to start from and a template for a real instrument, is
[docs/DRIVERS.md in messenger-api](https://github.com/vonneuro/messenger-api/blob/main/docs/DRIVERS.md).
While the hub is in early access, each new node is approved by hand.

Once your device is on the network, anyone can program it from Python. To make the **game** use it, add
an enemy mode that sends it jobs. `scripts/behaviour_brain.gd` (`measure()`) shows how the SNN Nano brain
does it: it starts a job with the device's operation, waits for it to finish, and reads the result
file. A pull request with a mode for your device is welcome.

## 5. Train a behaviour brain for your chip

The SNN Nano and AKD1500 brains solve the same small problem, which fits on almost any device: four
binary **senses** in, one of four **behaviours** out. Senses are packed into a 4-bit state, NEAR as
the most significant bit:

| State | NEAR ABOVE HURT TIRED | Behaviour |
|---:|:---:|---|
| 0 | 0000 | CHASE |
| 1 | 0001 | HOLD |
| 2 | 0010 | CHASE |
| 3 | 0011 | HOLD |
| 4 | 0100 | HOLD |
| 5 | 0101 | HOLD |
| 6 | 0110 | HOLD |
| 7 | 0111 | HOLD |
| 8 | 1000 | FLANK |
| 9 | 1001 | CHASE |
| 10 | 1010 | RETREAT |
| 11 | 1011 | RETREAT |
| 12 | 1100 | HOLD |
| 13 | 1101 | HOLD |
| 14 | 1110 | RETREAT |
| 15 | 1111 | RETREAT |

In words: RETREAT when near and hurt; otherwise HOLD when Francis is above, or when tired and not near;
otherwise FLANK when near and not tired; otherwise CHASE. The senses are defined in the
[manual](MANUAL.md#the-two-behaviour-brains).

The trained models are in `bundled/Hardware/game_brains/`:

- `akd1500/model.json` holds four threshold neurons. Neuron *j* fires when
  `sum(weights[i] * sense[i]) > threshold`; the first that fires (RETREAT, HOLD, FLANK, CHASE order)
  wins, and if none fires the enemy chases. Any device with binary threshold units can run these
  weights. You can also replace them with your own: the game uses whatever the file holds, provided
  `fixture_id` stays `akd1500_brain` and there are 4 neurons with 4 weights each.
- `snn_nano/model.json` holds the spiking network (synaptic weights, biases, drive, time step) and, for
  each of the 16 states, the spike counts of the reference simulation and of the Nano.

The trainers that produced both models are in
[`emulators/game_brains/`](../emulators/README.md#training-the-behaviour-brains), with the SNN Nano's
reference simulator in `emulators/SnnNano/`.

A good first exercise for a new chip is to make it reproduce the table above, record its answers, and
compare them with the reference. A new brain that the game can select is a short addition to
`scripts/behaviour_brain.gd` and `scripts/decision_provider.gd`.

---

Questions, results with your own hardware, or ideas: open an issue in this repository, or write to the
vonNeuro team from [www.vonneuro.com](https://www.vonneuro.com).
