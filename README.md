# LabRush FP

First-person Godot port of LabRush, a clinical laboratory learning game.

**Educational use only.** Patient cases, laboratory values and procedures are simulated. This is not medical advice, clinical decision support or a substitute for supervised training and local laboratory policy.

## Prerequisites

- Godot **4.7.2**, using the GL Compatibility renderer.
- GUT 9.7.1 is included in `addons/gut`.
- For Web export: matching Godot 4.7.2 export templates, Python 3 for the local server, and a browser with WebAssembly and WebGL 2 support.

## Launch

From this directory:

```sh
godot --editor --path .
# Or run directly:
godot --path .
```

Start Shift, read the orientation, then Clock in. Morning QC must pass before patient testing unlocks.

## Controls

- **WASD**: move; **Shift**: sprint; mouse: look.
- **E / left click**: interact or place the held item.
- **Q**: put the held item back.
- **J**: journal; **H**: station help; **Esc**: close the top panel or pause.
- Pipette task (P1000 in hand at the bench): dial 500 µL, mount a fresh tip from the tip box, move the mouse to steer the pipette and the wheel to raise or lower it, hold the left button and drag down for the plunger (first stop; hold **Shift** for the second stop), **Q**/**E** tilt, right click ejects the tip over the tip waste.

Mouse look is always on in the lab: the pointer is captured when you clock in and again whenever a panel closes (button, **Esc**, or a task closing itself), with no extra click. **Esc** still opens pause (and closes the top panel); Resume captures the pointer again. On Web a browser grants pointer lock to a click or key press, and Chrome also lets the page take back a lock it released itself (opening a panel), so a panel closed by **Esc** or a timer, however long it was open, re-locks on its own once Esc is released; if you ended the lock yourself with Esc, or the browser refuses, the next key press (W, Shift, E, any key but Esc) or click captures it and also does its normal job; until then the HUD says "Click or press any key to look around". Browser shortcuts may reserve some keys; keep the game canvas focused.

## Tests

```sh
timeout 150 godot --headless -s addons/gut/gut_cmdln.gd \
  -gdir=res://tests/unit -ginclude_subdirs -gexit

godot --headless -s addons/gut/gut_cmdln.gd \
  -gdir=res://tests/integration -ginclude_subdirs -gexit
```

## Web export and local launch

The `Web` preset disables threads and GDExtensions. Serve the exported files over HTTP; do not open `index.html` as a local file.

```sh
mkdir -p build/web
godot --headless --path . --export-release Web build/web/index.html
# The resource pack must not exceed 20 MiB:
test "$(stat -c %s build/web/index.pck)" -le 20971520
python3 -m http.server 8060 --bind 127.0.0.1 --directory build/web
```

Open <http://127.0.0.1:8060/> in a current browser. Localhost is a secure context for pointer capture. A remote deployment should use HTTPS. The first click also permits browser audio playback. Single-thread export does not require cross-origin isolation headers.

Settings and progress are saved locally; browser saves belong to that browser profile and origin. Private browsing or disabled storage can prevent persistence.

## QA flags

Pass these after `--` (for example `godot --path . -- --qa-scenario=lab --qa-shot=/tmp/lab.png`):

- `--qa-scenario=<name>`: drive the game to a known state, wait 45 frames, save a PNG to `--qa-shot=<path>` and quit. Scenarios include `title`, `lab`, `qc`, `accession`, `centrifuge`, `centrifuge_focus`, `pipette`, `report`, `scorecard`, `recapture`, `sprint_probe` and `view_<station>` (with `--qa-setup`, `--qa-stand`, `--qa-look`, `--qa-mouse=captured`).
- `--qa-telemetry=<path>`: rewrite a JSON state file every 0.2 s (player position, yaw, pitch, held item, HUD prompt, objective and its station/stand point, engine status, elapsed time, open panel title, mouse mode) so hand-play drivers can navigate by reading it. It is read-only and has no effect without the flag.
