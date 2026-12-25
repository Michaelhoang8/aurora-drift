<p align="center"><img src="docs/media/banner.png" alt="Aurora Drift" width="100%"></p>

<p align="center">
  <a href="https://michaelhoang8.github.io/aurora-drift/"><b>▶ Play it in your browser</b></a> &nbsp;·&nbsp; <a href="https://michaelhoang8.github.io/aurora-drift/reflexes.html"><b>Quicker than a fly?</b></a>
</p>

**Aurora Drift is a small arcade game you can play right in your browser.** You fly a streak of light through the northern lights over a mountain treeline. A swarm of shadowy wisps hunts you. Touch one and you lose a shield, but **dash** and you tear straight through them. Collect sparks to build a score multiplier, and charge up a **flare** that wipes the sky clean. The waves get bigger, then lancers that charge at you and armoured wardens join in.

Underneath, there's a flocking swarm kept fast with a spatial hash and GPU instancing, a director that adapts the difficulty, lively feedback (hit-stop, screen shake, shaders, synthesised sound), and an **automated playtester**. A bot plays the game hundreds of times in CI, and the build fails if the game gets too easy or too hard.

<p align="center"><img src="docs/media/demo.webp" alt="Aurora Drift gameplay: the title screen, the swarm, dashing through wisps, wardens, the performance overlay and the end-of-run playtest report" width="100%"></p>
<p align="center"><sub>Real gameplay, sped up 4× after the title screen. It is flown by the game's own autopilot, the same bot that playtests it in CI. <a href="docs/media/demo.mp4">MP4 version</a></sub></p>

## How to play

| | |
|---|---|
| **Steer** | WASD / arrow keys / hold the left mouse button / left stick |
| **Dash** | Space or right click. You can't be hurt mid-dash, and you destroy whatever you hit |
| **Flare** | E, when the meter is full. Clears everything near you |
| **Calm mode** | C, on the title or pause screen. Everything runs at half speed |
| Developer overlays | **F3** performance · **H** hit heatmap · **M** mute · **Esc** pause |

Enemies: **wisps** flock and swarm you. **Lancers** lock on with a red line, then charge in a straight line (wave 2+). **Wardens** are slow and armoured: it takes three dashes to break one, and it bursts into wisps (wave 4+).

## Quicker than a fly?

<p align="center"><img src="docs/media/reflexes.webp" alt="A cartoon frog on a lily pad. Tap when the fly lands, five times, then see how long a player with those reflexes lasts in the game" width="100%"></p>

The robot that tests this game was cheating. It reacts instantly, and nobody can do that. So I gave it slower hands and had it play 100 more games at each speed. [This page](https://michaelhoang8.github.io/aurora-drift/reflexes.html) measures your own reflexes with a hungry frog, then shows how long the robot lasts at your speed.

| Time between seeing and doing | Usual game | Got past wave 1 |
|---|---:|---:|
| Instant (how the robot used to play) | 78 s | 100 of 100 |
| A twentieth of a second | 52 s | 97 |
| A tenth | 37 s | 89 |
| A quarter, about what most people manage | 17 s | 24 |
| **A quarter, in calm mode** | **70 s** | **83** |

So a game balanced only on that robot is much harder than its numbers say. That's why there's now a **calm mode** that runs everything at half speed. High scores only count at full speed. Real people see trouble coming and move early, which the robot doesn't, so you'll likely beat it. It's there to compare one version of the game with the next.

## Screenshots

<table>
<tr><td><img src="docs/media/title.png" alt="Title screen"></td><td><img src="docs/media/swarm.png" alt="The swarm"></td></tr>
<tr><td align="center"><sub>Title screen with the autopilot flying behind it</sub></td><td align="center"><sub>The wisp swarm flocks with boids and draws in one instanced call</sub></td></tr>
<tr><td><img src="docs/media/wardens.png" alt="Wardens in wave 4"></td><td><img src="docs/media/perf.png" alt="Performance overlay"></td></tr>
<tr><td align="center"><sub>Wave 4: armoured wardens, sparks and an x8 multiplier</sub></td><td align="center"><sub>F3: the spatial hash skips most of the n² collision checks</sub></td></tr>
<tr><td colspan="2"><img src="docs/media/gameover.png" alt="Playtest report"></td></tr>
<tr><td colspan="2" align="center"><sub>Every run ends with a playtest report; H shows where you got hit</sub></td></tr>
</table>

## What's under the hood

**Swarm AI and performance**
- Wisps are [boids](https://www.red3d.com/cwr/boids/): separation, alignment and cohesion, plus a pull toward the player and a push off the walls. All of it is plain vector maths in `world.gd`.
- Neighbour and collision queries go through a uniform-grid **spatial hash** (`spatial_hash.gd`). At the peak of a recorded run (88 wisps on screen, 900+ destroyed over the run), the hash did 373 pair checks where comparing everything to everything takes 7,744: 95% fewer. The F3 overlay shows the live numbers, and `tools/hash_stats.gd` reproduces the measurement.
- The swarm is stored struct-of-arrays (`PackedVector2Array`s) and drawn with a **MultiMesh**: one draw call for the whole swarm, in glow and core layers.

**Game feel**
- Hit-stop, camera shake, chromatic aberration and colour flashes on impacts. The particle bursts come from a pre-allocated pool.
- A procedural **aurora sky shader**: noise-based curtains, stars, a moonlit mountain ridge and a spruce treeline. It's the most expensive thing on screen and changes slowly, so it renders into a half-resolution viewport. There's also a post-processing pass (bloom, aberration, vignette, grain).
- **All audio is synthesised in code** at startup (`sfx.gd`): blips, whooshes, impacts and a looping ambient pad. There are no sound files to license, and it behaves the same on the web.

**Design systems**
- A **wave director** (`director.gd`) spends a per-wave budget on enemies, unlocks new types as waves climb, and adjusts its pacing. It eases off when you've taken hits recently and pushes harder when you're tearing through the swarm.
- Lancers are built around a readable telegraph: drift, lock on with a red line, then charge.

**Playtesting with data**
- `telemetry.gd` logs every hit, kill and wave clear with time and position. It saves each run as JSON and builds the **hit heatmap** (H) and the end-of-run report.
- `autopilot.gd` is a bot that plays the game using a potential field: sparks pull it in, threats push it away, and it dashes through clusters and away from lancer lines. It flies the title screen, recorded the demo above, and runs the balance playtests.
- `-- --playtest=12` runs 12 seeded games headlessly, at about 70× real time (roughly 18 minutes of play in 15 seconds), and writes a report. **CI fails the build** if the median wave or run length leaves the target band (`tools/check_playtest.py`).

The balancing in this repo was driven by those reports (`docs/playtests/`):

| Pass | Change | Median wave | Median run | Worst run |
|---|---|---|---|---|
| 1 | Baseline | 3 | 80 s | wave 2 |
| 2 | Slower swarm, longer invulnerability after a hit, shorter dash cooldown | 4 | 87 s | wave 2 |
| 3 | Spawns kept further from the player and harmless for 0.9 s (runs were ending on spawn-ins) | 4 | 91 s | wave 3 |
| 4 | Bigger swarms for spectacle, balanced by a smaller wisp hitbox and a wider dash | 3 | 74 s | wave 3 |

**Engineering**
- The simulation (`World.step`) is independent of rendering and fully seeded, so a run replays exactly. A test checks this.
- 16 headless tests (`tests/run_tests.gd`) cover the spatial hash against brute force, director budgets and adaptive pacing, dash kills, shields and invulnerability, the multiplier, the flare, wardens, the lancer telegraph, telemetry, determinism, a bot smoke test, slow hands and calm mode. Six more check the reflexes page, and a browser catches flies on it at computer and phone size.
- **CI** (GitHub Actions) runs the tests, runs the playtest and balance gate, exports **Web** and **Windows** builds, and deploys the web build to GitHub Pages.

## Run it yourself

Requires [Godot 4.3](https://godotengine.org/download/archive/4.3-stable/) (standard build). Every CI run also builds a Windows `.exe` (the `aurora-drift-windows` artifact).

```bash
godot --path .                                                 # play
godot --headless --path . --script res://tests/run_tests.gd    # tests
godot --headless --path . -- --playtest=12 --out=build/pt      # bot playtest + report
python tools/check_playtest.py build/pt/report.json            # balance gate
python tools/reflexes.py                                       # 1,500 games with slower and slower hands (~15 min)
godot --path . -- --demo --seed=25                             # the scripted demo
```

## Honest scope

- It's a small solo arcade game: one arena, three enemy types and endless waves. It's not a content-rich game.
- It's written in **GDScript**, because Godot 4.3 can't export C# projects to the web, and a browser-playable game was the point. The architecture (data-oriented swarm, pure simulation step, seeded RNG) would carry straight over to C# or C++.
- All visuals are procedural: shaders, vector shapes and generated textures. There's no hand-made art.
- The autopilot is a decent player, not a human. Its playtests catch balance swings and regressions, but they don't replace real players.
- Gamepad and touch controls are mapped but were only lightly tested.

## Credits

Fonts: [Orbitron](https://fonts.google.com/specimen/Orbitron) and [Exo 2](https://fonts.google.com/specimen/Exo+2), both under the SIL Open Font License (`assets/fonts/`). Everything else is original. Code: MIT.
