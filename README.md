# The Lost Diamond: Level 1 (The Crime Scene)

An isometric 2D detective mystery for Windows, built with **Godot 4** (GDScript) and **Python 3**.
You investigate a stolen diamond in Bellhaven's Royal Museum. The mystery is built on a real
**Constraint Satisfaction Problem (CSP)**: you identify the variables , track what each clue allows or
forbids, and combine the evidence yourself. The game never solves the case for you.

This is **Level 1 only**. The code is organised so Levels 2 and 3 can be added without rewriting it.

---

## 1. What you need (Windows)

| Tool | Version | Where from |
|---|---|---|
| **Godot Engine** (standard build, *not* ".NET") | **4.3 or newer** (developed and tested on 4.4.1) | https://godotengine.org/download/windows |
| **Python 3** | 3.9 or newer (tested on 3.12) | https://www.python.org/downloads/ |

**Python install tip:** on the first installer screen tick **"Add python.exe to PATH"**.
Check it worked: open *Command Prompt* and run `python --version`. You should see `Python 3.x.x`.
(If you only get a Microsoft Store window, install Python from python.org and turn off the "App
execution aliases" for python in Windows *Settings > Apps > Advanced app settings*. The game also tries
`py -3` automatically.)

Godot needs no installer: unzip the download and double-click the `.exe`.
Python needs **no extra packages**. Only the standard library is used.

## 2. Run the game

1. Unzip this project somewhere (for example `C:\Games\TheLostDiamond`).
2. Start Godot. In the Project Manager click **Import**, select `project.godot`, then **Import & Edit**.
   The first import takes a few seconds.
3. Press **F5** (or the play button, top right).
4. On the title screen wait for the green message **"CSP engine connected"**, then choose
   **New investigation**.

If the message is red instead, see *Troubleshooting* below.

## 3. Controls

| Key | Action |
|---|---|
| `W A S D` / arrow keys | Move (in screen directions) |
| `E` | Inspect a marker / talk to a suspect / continue dialogue |
| `J` | Journal (clues, statements, suspect profiles) |
| `B` or `Tab` | Evidence Board |
| `T` (inside the board) | Submit a preliminary theory |
| `Esc` | Pause / close any window / leave a conversation |
| `1` to `9` | Pick a dialogue topic |

Markers: a **gold bobbing diamond** is an uninspected clue; a **green tick** means inspected.
A **speech bubble** is a suspect (gold = something new to ask, grey = nothing new).
Walls between you and the camera fade out when they would hide you.

## 4. How Level 1 plays

1. **Explore** five areas: Main Gallery, Security Desk, Storage Room, Staff Corridor, Entrance Area.
2. **Inspect** the 12 clues. Each is labelled *Confirmed fact*, *Unverified observation* or *Statement*,
   and tells you what it can and cannot tell you.
3. **Question** all four suspects. Their statements are **claims, not facts**. New dialogue options
   unlock when you find clues that contradict or test what they said.
4. Open the **Evidence Board (B)** often. A toast and a "Board updated" notice tell you when new evidence
   changed what is possible.
5. When you have inspected **at least 7 clues** and questioned **at least 3 suspects**, you can submit a
   **preliminary theory**: culprit, time, route (and optionally who used card M-07) plus the evidence you
   rely on. The game tells you whether the theory is consistent with what you *found*. It never says it
   is correct and never reveals the solution. Finishing needs a theory that doesn't contradict confirmed
   evidence; a consistent theory is still *not proven*.

Your progress saves automatically (`user://lost_diamond_save.json`) and is the state Level 2 will build on.

## 5. How the CSP works

| | |
|---|---|
| **Variables** | `thief`, `theft_time`, `entry_route`, `access_card_user` |
| **Domains** | 4 people; 3 time windows; 3 routes (Main Door, Gallery Window, Service Corridor); 4 people |
| **Constraints** | Declarative rules in `data/csp_model.json` (`allowed`, `forbid`, `implies`, `same`) |

**Evidence strength decides what a clue may do:**

* **Confirmed facts** can create *hard constraints*. After arc-consistency propagation they **rule options out**.
  An elimination can be a chain across clues, and the board explains each step and cites the clues.
* **Unverified observations** and **inferences** only create *soft effects*: a candidate is marked
  *leans this way*, *doubtful* or *contested*. They **never eliminate** anyone.
* **Statements** are claims. They can be *contradicted* or *corroborated* by other evidence, but a
  contradiction never eliminates anybody: lying isn't guilt.
* If an unverified clue points at something confirmed evidence rules out, the board reports a **conflict**.
* **Your own deductions** ("I suspect this", "I rule this out") are stored separately and never change
  what the evidence confirms.

**What the engine never does:** it has no solver, no stored answer and no function that returns the culprit.
A rule only becomes active when *every* clue it depends on has been discovered, so hidden clues can't
influence the board. `check_theory` evaluates *your* explicit theory against *discovered* evidence and
answers `incomplete`, `contradicted`, `doubtful` or `consistent (not proven)`.

**Godot <-> Python:** Godot starts `python/protocol.py` as a subprocess and exchanges one JSON object per
line over stdin/stdout (`hello`, `discover`, `state`, `explain`, `check_theory`, `load_evidence`, `reset`,
`shutdown`). A background thread reads the engine so gameplay never freezes; every error comes back as
`{"ok": false, "error": {"code", "message"}}`.

## 6. Project structure

```
TheLostDiamond/
  project.godot            Godot project (autoloads, 1280x720, GL Compatibility)
  run_tests.bat            Double-click to run the Python tests on Windows
  data/
    csp_model.json         Variables, domains, evidence registry, constraints, contradictions
    clues.json             The 12 clues: text, class, links, "what it tells you / can't tell you"
    suspects.json          Suspect profiles, dialogue topics, statements
  python/
    csp_engine.py          The CSP model + propagation + explanations + theory check
    protocol.py            JSON-lines protocol and the stdin/stdout server
  scenes/
    main.tscn              Entry point (title <-> level)
    levels/                level_1_crime_scene.tscn  (level_2_*, level_3_* go here later)
    characters/            player.tscn, suspect.tscn
    interactables/         clue_spot.tscn (the gold/green marker)
    ui/                    hud, dialogue_box, inspect_panel, journal, evidence_board,
                           theory_panel, pause_menu, briefing, level_complete, title_screen
  scripts/
    systems/               game_data / game_state / csp_bridge / audio_manager (autoloads),
                           iso, iso_world, iso_piece, level_base, level_1, level_1_layout, actor ...
    player/                player.gd, npc.gd
    ui/                    the UI scripts and ui_theme.gd
  tests/
    test_csp_engine.py     73 Python tests (SPOILER: contains the hidden solution, see below)
    godot/                 Headless Godot tests (load-all, bridge, full play-through, main flow)
```

There is no `assets/` folder: all artwork is drawn from code (vector shapes in an isometric projection)
and all sounds are synthesised at start-up, so there are no licences to worry about.

## 7. Running the automated tests

**Python (no Godot needed):** double-click `run_tests.bat`, or in a terminal in the project folder:

```
python -m unittest discover -s tests -v
```

**Godot (headless).** Use the *console* executable, for example:

```
Godot_v4.4.1-stable_win64_console.exe --headless --path . --import
Godot_v4.4.1-stable_win64_console.exe --headless --path . res://tests/godot/test_load_all.tscn
Godot_v4.4.1-stable_win64_console.exe --headless --path . res://tests/godot/test_bridge.tscn
Godot_v4.4.1-stable_win64_console.exe --headless --path . res://tests/godot/test_playthrough.tscn
Godot_v4.4.1-stable_win64_console.exe --headless --path . res://tests/godot/test_main_flow.tscn
```

Each prints `PASS`/`FAIL` lines and exits non-zero on failure. Add `-- --screens` (without `--headless`)
to `test_playthrough` to save screenshots of every screen to Godot's `user://screenshots` folder.

> **Spoiler warning:** `tests/test_csp_engine.py` contains the story's hidden solution. It is used only to
> prove that **no combination of discovered clues can ever wrongly eliminate the true answer**. The game
> never reads it. Don't open it until you've played.

## 8. Troubleshooting

| Symptom | Fix |
|---|---|
| Title screen says *"Python 3 was not found"* | Install Python from python.org with **Add to PATH**, restart Godot, press **Retry**. |
| Opens the Microsoft Store when launching | Disable the `python.exe` app execution alias (see section 1), or install from python.org. |
| *"Could not find the 'python' and 'data' folders"* | Run the project from the Godot editor, or copy the `python` and `data` folders next to the exported `.exe`. |
| Red *"engine protocol mismatch"* or immediate failure | Make sure you didn't edit `python/protocol.py`. Run `run_tests.bat` to check. |
| `OS.execute_with_pipe` error / script errors on open | Use Godot **4.3 or newer** (standard build). |
| No sound | Sound is synthesised; check *Pause > Sound: on* and your Windows output device. |

## 9. Exporting a Windows build (optional)

1. In Godot: *Project > Export > Add... > Windows Desktop* (download export templates if prompted).
2. Under *Resources > Filters to export non-resource files*, enter `data/*.json`.
3. Export, then **copy the `python` and `data` folders next to the exported `.exe`**. The game launches Python
   from there. The player still needs Python 3 installed.

## 10. Extending to Levels 2 and 3

* **New level scene:** add `scenes/levels/level_2_investigation.tscn` with a script that extends `LevelBase`
  and overrides `get_layout()` (a new layout script like `level_1_layout.gd`) and `level_number()`.
  `GameData.LEVELS` already lists the expected paths and `Main` loads whatever exists.
* **More logic:** append variables, evidence, constraints, contradictions to `data/csp_model.json`.
  The engine rebuilds the board by replaying `GameState.discovered`, so Level 1 discoveries carry over
  automatically (`load_evidence`). `validate_model()` rules still apply (hard constraints only from confirmed facts).
* **Carried-over state:** `GameState` already stores discovered evidence, interviews, the player's marks,
  the Level 1 theory and `progress.next_level = 2`.

## 11. What has and hasn't been tested

Be aware of the limits of what was actually run:

* **Run and passing:** 73 Python unit tests (valid deductions, contradictions, incomplete theories, multiple
  remaining possibilities, hidden-clue isolation, exhaustive check of all 4,096 clue subsets against the
  hidden solution, protocol errors, a real subprocess round-trip); 4 headless Godot test scenes (every
  script/scene loads; the Godot-to-Python bridge; a full scripted play-through of the real Level 1 scene
  covering movement, wall and glass collision, reachability of all 16 interactables, inspecting all 12 clues,
  all dialogue topics, board/journal/theory/completion, save and resume; and the title -> level -> title ->
  continue -> restart flow).
* **Environment:** Linux x86-64, **Godot 4.4.1**, Python 3.12 (the "3.9 or newer" requirement is based on the syntax used; no other Python version was tried). Screenshots were rendered with software OpenGL
  (Mesa) under a virtual display and inspected visually.
* **Not done:** the game has **not been run on Windows** or any Godot version other than 4.4.1, and not by a
  human with a real keyboard, mouse or GPU. Sounds are synthesised and the audio path ran only against
  Godot's dummy audio driver, so **nobody has listened to them**. Gameplay feel (movement speed, pacing,
  difficulty) is untested with real players. Windows-specific risks are mainly the Python launcher lookup
  and the path to the `python` folder (both have fallbacks, see Troubleshooting).
