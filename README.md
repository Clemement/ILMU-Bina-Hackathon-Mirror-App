# Mirror (Phase 0 design lab)

Offline reflection prototype. Read `agent.md` first. Synthetic data only.

## Pinned engine

Godot **4.6.2-stable** (official, `71f334935`), Compatibility renderer. Below, `GODOT` means the path to `Godot_v4.6.2-stable_win64_console.exe`.

## Run (desktop debug)

```powershell
& $GODOT --path .
```

Open the editor and press F5, or run the command above (780x360 landscape window). The dev bar (hidden until F1) switches variant (D "Ink & Pastel" is the default), screen, locale, reduced motion and low graphics. **Esc** acts as Android Back.

## Tools

```powershell
& $GODOT --headless --path . --import                                          # first time / after new scripts
& $GODOT --headless --path . --script res://tests/run_tests.gd                 # service contract + frontend checks
& $GODOT --headless --path . --script res://tests/dump_contract_examples.gd   # print real MirrorService payloads
& $GODOT --headless --path . --script res://scripts/tools/build_variant_resources.gd  # regenerate theme/preset .tres (overwrites edits)
python -I scripts/tools/make_pseudo_locale.py                                  # regenerate pseudo_bm.json from en.json
& $GODOT --path . -- --capture=C:/tmp/mirror-caps                              # PNG of every variant x screen (dev bar hidden)
& $GODOT --path . -- --capture=C:/tmp/mirror-caps --variants=d                 # only Variant D
& $GODOT --path . -- --drawcalls                                               # draw calls per screen and world state
& $GODOT --path . -- --profile                                                 # measured frame times (vsync off)
& $GODOT --path . -- --decor=C:/tmp/mirror-decor                               # world at each decoration level + Focus, with measured draw calls / primitives (no spaces in the path)
& $GODOT --path . -- --musicbox=C:/tmp/mirror-mb                             # music box idle / playing / close-up with measured draw calls (no spaces in the path)
& $GODOT --path . -- --objects=C:/tmp/mirror-objects                           # start screen, first-run sheet, scribble/star/rock -> world -> Focus, world close-up (no spaces in the path)
& $GODOT --headless --path . --script res://scripts/tools/render_music_box_tune.gd  # re-render the original music box tune (WAV)
```

## Android debug export (skipped for now: export templates not installed)

1. Install the 4.6.2 export templates (Editor → Manage Export Templates).
2. Set Editor Settings → Export → Android → Java SDK Path (for example `C:/Program Files/Android/Android Studio/jbr`), and the Android SDK path.
3. Let Godot create a debug keystore, or set `debug_keystore`.
4. Run:

```powershell
& $GODOT --headless --path . --export-debug "Android Debug" build/android/mirror-design-lab-debug.apk
```

See `docs/design-lab.md` for the current status.

## Frontend / backend

Screens talk only to `MirrorService` (`scripts/ui/services/`). See `docs/frontend-backend-contract.md`.
