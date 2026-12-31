# I Shall Survive

**A 2D platformer whose enemies can think on real neuromorphic hardware.**

![Title screen](docs/screenshots/title.png)

The scientists gave the AI the keys, and together they built the bomb. Francis lost his family in the
blast. The managers survived, mutated by radiation. Now he walks the ruins, from the hills outside the
city to a still-powered laboratory and, at the end, home.

The game is made with [Godot 4](https://godotengine.org). It is also a test bench: every enemy can be
driven by a different "brain". Some brains are simple scripts. Others are spiking neural networks,
memristors, RC circuits or p-bits, emulated in the game or measured live on the
[vonNeuro](https://www.vonneuro.com) lab bench. You can also write your own enemy brain in Python, or
plug in your own hardware.

## Play

- **In the browser:** [hub.vonneuro.com/play](https://hub.vonneuro.com/play). Sign in with a free vonNeuro
  account. The browser version can run the live hardware modes and your own Python enemy policy.
- **On your computer:** install [Godot 4.7](https://godotengine.org/download), clone this repository,
  open `project.godot` and press **F5**. From the command line: `godot --path .`

Keyboard: **A/D** or arrows to move, **Space** to jump, **J** melee, **K** shotgun, **Esc** pause and
settings, **F3** device inspector. Xbox controllers work too. The full controls, the levels, the
enemies and every AI mode are in the **[manual](docs/MANUAL.md)**.

## The levels

| | |
|:---:|:---:|
| ![Level 0](docs/screenshots/level00.png) **0 · Welcome to the Hill.** Francis arrives; a scientist and a manager tag along. | ![Level 1](docs/screenshots/level01.png) **1 · The ruined city.** Six radioactive managers and the first pits. |
| ![Level 2](docs/screenshots/level02.png) **2 · The breached district.** Neuromorphs in his eye: faster, longer reach. | ![Level 3](docs/screenshots/level03.png) **3 · The Boardroom.** Ten senior managers, two hits each. |
| ![Level 4](docs/screenshots/level04.png) **4 · Quarantine Grove.** Eight radioactive deer. | ![Level 5](docs/screenshots/level05.png) **5 · The Crossing.** Deer, DeerMen and managers together. |
| ![Level 6](docs/screenshots/level06.png) **6 · The Antler District.** Twelve DeerMen and a shotgun. | ![Level 7](docs/screenshots/level07.png) **7 · Fallout Depot.** Supplies, and enemies that throw and spit. |
| ![Level 8](docs/screenshots/level08.png) **8 · Lab Perimeter.** Gas-masked guards at the fence. | ![Level 9](docs/screenshots/level09.png) **9 · Inside the Lab.** The scientists, and the way out. |
| ![Level 10](docs/screenshots/level10.png) **10 · Home.** Every kind of manager, and two Neuromorphs for his family. | ![Story](docs/screenshots/story.png) **Between levels,** illustrated story pages. |

![Pause menu with the help and the enemy AI settings](docs/screenshots/pause-menu.png)

## Enemy brains

Press **Esc** during a level and pick the **Enemy AI** for every enemy still alive. There are fifteen
choices, from *Wander* and *Tracker* to spiking networks, memristor and RC reservoirs, p-bits, and two
behaviour brains trained for real chips: the **SNN Nano** (16 spiking neurons on a microcontroller) and
the **AKD1500** (a BrainChip Akida neuromorphic processor). The [manual](docs/MANUAL.md#enemy-ai) lists
what each one does and where it runs.

## The vonNeuro emulators

The folder [`emulators/`](emulators/README.md) holds **the emulators of vonNeuro**: the Python models of
the devices on the vonNeuro bench (p-bits, memristors, a spiking reservoir, the SNN Nano), the VOLT
language that programs them, and the trainers of the behaviour brains. The desktop game starts them by
itself for its emulated modes; you only need Python 3.10 or newer.

## Make your own enemy, or connect your own hardware

[docs/CONNECT.md](docs/CONNECT.md) explains the ways in:

1. **Write an enemy policy in Python** on the Play page, with your vonNeuro account. Your function gets
   what each enemy sees ten times a second and returns its move.
2. **Play against the vonNeuro bench.** Signed in, some enemies are steered by measurements on real
   devices in the lab.
3. **Plug in your own hardware** (FPGA, microcontroller, SNN board, analog circuit) through the local
   HTTP bridge in the desktop game. `tools/bridge_server.py` is a starting point: replace one function.
4. **Put your device on the vonNeuro network** with the open-source
   [vonneuro-node agent](https://github.com/vonneuro/messenger-api), so other people can run on it too.
5. **Train a behaviour brain for your chip:** the AKD1500 and SNN Nano brains share a 16-row truth table
   that any device can learn.

## Who made it

I Shall Survive is a [vonNeuro](https://www.vonneuro.com) project. vonNeuro is a spin-off of
[INeP, the Institute for Nonequilibrium Phenomena](https://np.institute), whose research on
neuromorphic and physical computing (memristors, reservoir computing, p-bits) the game puts to play.
Francesco Caravelli managed the project. The game was written with a great deal of help from the
AI coding assistants Claude (Anthropic) and Codex (OpenAI). See [CREDITS.md](CREDITS.md).

## License

- **Code** (scripts, scenes, tests, tools, the vonNeuro emulators): [MIT](LICENSE).
- **Art, story and video** made for the game: [CC BY 4.0](LICENSE-ASSETS.md).
- **Music** is by Karl Casey at White Bat Audio, under his own terms; see [CREDITS.md](CREDITS.md).
- "vonNeuro", "I Shall Survive" and the vonNeuro logo are names of the project. The licenses above do
  not grant the right to use them for your own products.

Contributions are welcome: open an issue or a pull request. Run the tests before sending changes
([docs/MANUAL.md](docs/MANUAL.md#for-developers)).
