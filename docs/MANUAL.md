# I Shall Survive — manual

- [Story](#story)
- [Controls](#controls)
- [Health, weapons and pickups](#health-weapons-and-pickups)
- [The levels](#the-levels)
- [Enemies](#enemies)
- [Enemy AI](#enemy-ai)
- [Signing in to vonNeuro](#signing-in-to-vonneuro)
- [Device inspector (F3)](#device-inspector-f3)
- [For developers](#for-developers)

## Story

The scientists gave the AI the keys. Together they built the bomb, and it went off. Every scientist had
been fired before the end; the managers survived, mutated by radiation into the creatures you fight.
Francis lost his wife and son in the blast. He crosses the ruined city, the quarantined grove and the
military fence to reach the laboratory, where the Neuromorphs, implants that rebuild a damaged mind,
were made. Then he goes home.

**Start Game** plays the intro video (skip it with Enter, Space, Esc or the Skip button) and starts at
level 0. Illustrated story pages separate some chapters. They advance by themselves; turn off
**Auto-advance** to linger, or press **Skip**.

## Controls

| Action | Keyboard | Xbox controller |
|---|---|---|
| Move | A / D or ← / → | Left stick or D-pad |
| Jump (release early for a short hop) | Space, W or ↑ | A |
| Melee | J or X | X |
| Shotgun (from level 6) | K or C | RT or RB |
| Give a Family Neuromorph (level 10) | E | Y |
| Pause, help and settings | Esc | Menu |
| Device inspector | F3 | View |
| Restart the level | R | from the pause menu |
| Title menu | M | from the pause menu |

You can jump up through the thin platforms and land on top of them. Hold jump to reach high ledges.
Menus work with the mouse, the keyboard and the controller. Unplugging the controller pauses the game.
**MUSIC: ON/OFF** and the **− / +** buttons in the top-right corner control the music.

## Health, weapons and pickups

- Francis has **5 health points**. Every contact with an enemy costs health (see the table below), and
  he is protected for 1.1 s after each hit. Falling into a pit ends the run.
- **Melee** removes one health point from an enemy. **Stomping** on an enemy from above does the same
  and bounces Francis without hurting him.
- **Neuromorphs** (from level 2): Francis moves 12% faster and his melee reaches further.
- **Shotgun** (from level 6): five pellets per shell, 0.8 s to pump. Close range hurts most: up to 3 HP
  within 140 px, 2 HP within 260 px, 1 HP within 360 px. Pellets stop at walls. Level 6 starts with
  36 shells, later levels with 8.
- **Pickups** (from level 7): a **shell pack** gives 6 shells (36 at most). A **cyan Neuromorph chip**
  makes Francis 35% faster for 8 seconds.
- The **HUD** shows Francis's portrait and health, his shells, the Neuromorph charge, the level and how
  many enemies are left.

Clear every enemy, and the gate at the right end of the level opens. Walk through it and choose
**Continue**.

## The levels

| Level | Name | What happens |
|---|---|---|
| 0 | Welcome to the Hill | Francis arrives. A scientist and a manager follow him; nobody fights. Walk to the road. |
| 1 | The ruined city | Six radioactive managers, pits with radioactive trees. |
| 2 | The breached district | After the story pages, Neuromorphs make Francis faster. |
| 3 | The Boardroom | Ten senior managers, taller and faster, two hits each. |
| 4 | Quarantine Grove | Eight radioactive deer. |
| 5 | The Crossing | Deer, DeerMen and managers. A supply cache follows. |
| 6 | The Antler District | Twelve DeerMen and six deer. Francis has the shotgun. |
| 7 | Fallout Depot | Managers throw radioactive paperwork, DeerMen spit. Watch for the 0.65 s warning, then dodge. |
| 8 | Lab Perimeter | Gas-masked guards (3 HP) and the steel doors of the laboratory. |
| 9 | Inside the Lab | Twelve harmless scientists. Clear the lab to reach the loading bay. |
| 10 | Home | Every kind of manager. Find the two Family Neuromorphs on the high ledges, clear the street, and enter the house. |

Each level can be opened directly from the Godot editor (`main.tscn` is level 1, the others are in
`levels/`), or in the browser game with `?level=N` in the address.

## Enemies

| Enemy | Contact damage | Health | Speed (px/s) |
|---|---:|---:|---:|
| Manager | 1 | 1 | 85 |
| Senior manager | 1 | 2 | 112 |
| Deer | 1 | 1 | 125 |
| Radioactive deer | 2 | 2 | 140 |
| DeerMan | 3 | 3 | 95 |
| Lab guard | 2 | 3 | 100 |
| Scientist (level 9) | 0 | 1 | — |

From level 7, managers and DeerMen also attack from a distance. Their aim is learned at the start of
the level: small software networks are trained to pick a launch angle and speed that reach where
Francis will be (**Esc → Ballistic aim** sets how many candidate arcs each enemy has). Hitting an
enemy during its wind-up stops the throw.

## Enemy AI

Press **Esc**, choose an entry under **Enemy AI — all living enemies**, then **Resume**. The choice
applies to every enemy still alive and stays until you change it or close the game. **Level defaults**
gives each enemy its own preset. Turn on **Show AI method labels** to see, above each enemy, which brain
moves it and what it is doing (for example `SNN NANO LIVE · CHASE`).

"Anywhere" below means the browser game, the desktop game from this repository, and the vonNeuro lab.

| Entry | What it does | Where it runs |
|---|---|---|
| Wander | Walks left, right or stands still at random. | Anywhere |
| Tracker | Chases Francis inside its detection range. | Anywhere |
| Neuromorphic (simulation) | Two leaky integrate-and-fire neurons, one for each side, drive a motor signal: pulsed, gradual pursuit. | Anywhere |
| Hardware (coprocessor) | Asks a hardware driver for each move. Without one it tracks (`HW OFFLINE`). | Desktop, with the [HTTP bridge](CONNECT.md#3-plug-in-your-own-hardware) |
| P-bit (emulated) | Each step samples a probabilistic bit, P(+1) = (1 + tanh βh)/2: +1 goes right, −1 left. Set h, β and the interval in the menu. | Desktop, with the vonNeuro emulators |
| Memristor reservoir (emulated) | Learns a readout of an emulated memristor's resistance, then follows Francis with its lag. | Desktop, with the vonNeuro emulators |
| Spiking reservoir (Quickprop) | A 24-neuron recurrent spiking network; only its readout is trained, with Quickprop, while the enemies patrol. | Desktop, with the vonNeuro emulators |
| Live black-box tracker | Steered by a circuit measured on the lab's waveform generator and scope. | vonNeuro lab bench |
| Nano p-bit source | Real random bits from the p-bit board on the vonNeuro bench. | Signed in, when that device is online |
| RC factory (16 coprocessors) | Each enemy gets one of 16 RC circuits from the bench. A readout trained on that circuit's measurements decides; channels that failed training track instead. | Anywhere (exact emulation); live measurements when signed in and the board is free |
| Memristor device 22 reservoir | A trained readout of a real memristor on the bench. | Signed in, when that device is online |
| Your policy | Your own Python function decides. | Browser, from the [Play page](CONNECT.md#1-write-your-own-enemy-policy) |
| SNN Nano brain | A spiking network of 8 neurons: 4 senses, 4 behaviours. | Anywhere (recorded answers); live on the Nano when signed in |
| AKD1500 brain | A one-bit network for the BrainChip AKD1500, evaluated exactly. | Anywhere |

The entries marked *with the vonNeuro emulators* run on [the emulators of vonNeuro](../emulators/README.md),
the Python models of the bench's devices included in `emulators/`. The game starts them by itself; it
needs Python 3.10 or newer on your computer (set `VOLT_PYTHON` if Godot does not find it). While they
start and train, the enemies patrol; if Python is missing, they keep wandering and their label says why.

### The two behaviour brains

Both brains read four **senses** and choose one of four **behaviours** every half second:

| Sense | True when |
|---|---|
| NEAR | Francis is within half the detection range |
| ABOVE | Francis is more than 48 px higher |
| HURT | the enemy has lost health |
| TIRED | it has pressed Francis for 4 s (resets after 1.5 s of holding back) |

The behaviours, in priority order, are **RETREAT** (when near and hurt), **HOLD** (when Francis is above,
or when tired and not near), **FLANK** (run 110 px past Francis, when near and not tired) and **CHASE**
otherwise.

- The **SNN Nano** brain is a spiking network: four sense neurons drive four behaviour neurons, and
  higher-priority behaviours inhibit the others. The behaviour that spikes most in 100 ms wins. It was
  trained in a reference simulator and then run on the Nano (an Arduino emulating 16 integrate-and-fire
  neurons), which gave the same spike counts in all 16 situations. Signed in, each new situation is sent
  to the Nano as a real job (`LIVE`); otherwise the recorded answers decide (`REF`).
- The **AKD1500** brain has four one-bit neurons with integer weights from −7 to 7, found by exhaustive
  search and checked against BrainChip's Akida software on all 16 situations. The first neuron that
  fires picks the behaviour; if none fires, the enemy chases.

The models are in `bundled/Hardware/game_brains/`.

### Second device: defense

Under **Second device — Defense** an enemy can get a second brain that predicts when Francis is about to
strike, from his distance, height, facing and weapon state. When it predicts a threat, the enemy steps
back and guards for 0.35 s; a guard reduces the damage it takes by one (never below 1). The choices are
an SNN or a memristor emulator (desktop, with the vonNeuro emulators), or the **memristor array**, a readout trained on
the bench's memristor array (anywhere, with live measurements when available).

## Signing in to vonNeuro

**vonNeuro Messenger** on the title or pause menu opens the connection dialog. Use your vonNeuro
account (create one at [hub.vonneuro.com/register](https://hub.vonneuro.com/register)). In the browser
game you are signed in through the website. Signing in lets the game send jobs to the vonNeuro bench:
the SNN Nano brain, the RC factory, the Nano p-bit source and the memristor device. Jobs on real
devices use your account's compute time. Passwords are never saved.

## Device inspector (F3)

**F3** opens a panel that shows the inside of one enemy's brain while you play. Pick the enemy in the
list; a cyan ring marks it. Depending on the mode you see membrane potentials and spike counts, the
memristor's state and resistance, the p-bit's samples against the expected probabilities, the
training loss and validation, and, under **Device role**, the defense device or the ballistic aim.

## For developers

- The levels are built in code at run time: `scripts/game.gd` holds the shared level logic and
  `scripts/levelN.gd` each level's layout. The editor viewport of a level scene is empty until you run it.
- Enemy brains: `scripts/decision_provider.gd` picks the move for each mode; `scripts/enemy_config.gd`
  holds the tunable settings, with presets in `config/`.
- Trained models are read from `bundled/Hardware/…` (`scripts/bundle.gd`).
- Run the tests from the repository folder, for example:

  ```sh
  godot --headless --path . --script res://tests/gameplay.gd
  godot --headless --path . --script res://tests/behaviour_brains.gd
  godot --headless --path . --script res://tests/level10.gd
  ```

  Each prints `PASS`/`FAIL` lines and exits with 1 on a failure. Tests that need bench hardware or a
  vonNeuro server (names with `live`, `messenger`, `nano` or `level0_`) fail without them.
- `emulators/` holds the vonNeuro emulators (Python) that the emulated modes start; see its README.
- `tools/capture_screenshots.gd` regenerates the pictures in `docs/screenshots/`:
  `godot --path . --script res://tools/capture_screenshots.gd -- --out docs/screenshots`
- To build the browser version, install Godot's export templates and export the **Web** preset
  (`godot --headless --path . --export-release "Web" build/index.html`). It is single-threaded, so any
  static web server can host it.
