# Mirror — A Visual Language for the Mind

> **Express → See → Explore.**  
> An Android-first, 100% offline reflection and creative world-building experience for teenagers (initially designed for the Malaysian context), built with Godot 4.

Mirror turns mental clutter into a calm, editable 3D floating island that belongs entirely to the user. You draw or place shapes freely, see your own marks come alive as sculptures on a low-poly island diorama, and optionally explore short interactive branching stories featuring an imperfect fictional counterpart.

> **Important note:** Mirror is a creative reflection and skills-exploration prototype using synthetic demo data. It is **not** therapy, clinical treatment, diagnosis, or a brain scan—and it never infers emotions or hidden meanings from your drawings, colors, brush pressure, or shapes.

---

## Pre-built Binaries (`build-artifacts` branch)

- **Windows:** [build/windows/Mirror.zip](build/windows/Mirror.zip) — extract and run `Mirror.exe` (standalone portable executable; no installer required).
- **Android:** [build/android/Mirror.apk](build/android/Mirror.apk) — transfer to an Android device (ARM64) and install directly.

---

## How the Experience Works (The Three Stages)

### 1. Express — Draw, Stamp, or Write It Out
Bring thoughts and clutter onto a calm, pressure-free canvas:
- **Freehand drawing**: Touch/mouse ink strokes with selectable colors, brush widths, eraser, undo/redo, and clear-with-confirmation.
- **Shapes, symbols & notes**: Place geometric shapes (`star`, `rectangle`, `circle`), optional neutral metaphor symbols (`rock`, `cloud`, `wall`, `island`, `bridge`, `door`, `anchor`, etc. — with zero preset meanings), or short typed **"Aa" notes**.
- **Lasso grouping & editing**: Loop around strokes to group, ungroup, move, or delete parts before sending them to your world.
- **Optional gentle clarification**: Decide what (if anything) a mark represents—or pick **"Just drawing"**, **"Not sure yet"**, or **Neutral Drawing Mode** to simply sketch with no prompts at all.

### 2. See — Your Editable 3D Island World (and Accessible List View)
Everything you create appears on a deterministic, low-poly 3D floating island:
- **Your drawings become 3D sculptures**: Pen strokes extrude into 3D plinth sculptures in your own colors; stamps stay extruded shapes/symbols; typed notes become small wooden signposts (with words kept private until you zoom in).
- **Browse & Focus**: Orbit and pinch-zoom around the island, single-tap to highlight an object, and double-tap to enter **Focus** close-up mode.
- **Full user control**: Rename, recategorize, move, resize, restyle (switch to a symbol/mark or restore **"My drawing"** anytime), hide, connect/disconnect (only when you explicitly confirm a link), or remove items.
- **Provenance ("Where things came from")**: Inspect your own words and origin for any item; pending suggestions stay separate from your real world unless you say **Yes**.
- **Interactive island life**: Tap the decorative **carousel music box** to spin the horses and play a gentle tune (purely decorative, muteable, never stored as personal data), and customize visual decorations (`None`, `Light`, `Cozy`, plus optional local Malaysian props like hibiscus, frangipani, banana trees, and paper lanterns).
- **Full-parity 2D List View**: Switch seamlessly between the 3D island and an accessible list showing every item (including hidden items) with full editing controls.

### 3. Explore — Interactive Branching Stories
Pick a confirmed concern to play a short, third-person branching scenario starring a relatable, imperfect fictional teen character:
- **Separate Story Stage**: Stories play on their own dedicated 3D stage—exploring choices and hypothetical outcomes never alters your real island unless you explicitly choose to add a bridge afterward.
- **Possibilities, not prescriptions**: Each choice shows a short animated vignette (`pause`, `ask`, `trusted`) with honest trade-offs and an explicit *"it could go differently"* perspective. No forced positivity, streaks, or scores.
- **Optional real-world steps**: Walk away with a small, optional next step (or simply rest, replay a branch, or exit anytime).
- **Safety-gated**: Acute-crisis disclosures are automatically excluded from entertainment scenarios and routed toward human support.

---

## Safety, Privacy & Accessibility

- **100% Offline & Local-Only**: Zero cloud backend, zero paid APIs, zero analytics, zero accounts, zero microphone, and zero streak/engagement pressure.
- **Encrypted Production Storage**: Prototype mode runs in memory; Android production builds use `EncryptedKeystoreBackend` (AES-256-GCM via Android Keystore in [MirrorKeystorePlugin.kt](android/MirrorKeystorePlugin.kt)), `allowBackup=false`, and `FLAG_SECURE` recent-apps protection.
- **Delete Controls**: Delete only items from the current session, or wipe all data, stroke groups, suggestions, and stored files/keys at once.
- **Always-Reachable Help**: A persistent 1-tap **Help** button sits in the top corner of every screen with offline Malaysia support resources (Talian Kasih, Befrienders, Talian HEAL, Emergency) and a plain-language trusted-adult option.
- **Comfort & Accessibility**: Text scaling up to 200%, Reduced Motion (instant camera cuts, stops birds/motion), Low Graphics mode, Calm mode (Hide Intense Visuals), 48dp+ touch targets, and externalized locales (`en`, `pseudo_bm`, ready for Bahasa Melayu & Tamil).

---

## Architecture

Screens, the 3D diorama, and the drawing canvas talk **only** through the plain-data [`MirrorService`](scripts/ui/services/mirror_service.gd) contract ([`docs/frontend-backend-contract.md`](docs/frontend-backend-contract.md)):

| Area | Responsibility |
|---|---|
| `scripts/ui/**`, `scenes/**`, `assets/**`, `content/locales/**` | Frontend screens, Variant D ("Ink & Pastel") themes, `DioramaView`, `CanvasBuffer`, runtime SVG icons |
| `scripts/domain/**` | `BackendMirrorService` (real `MirrorService` implementation), `GraphService`, domain models, Story engine & validator |
| `scripts/persistence/**` | `GraphRepository` (atomic writes, migrations), `PlaintextLocalBackend`, `EncryptedKeystoreBackend`, `AndroidKeystoreBridge` |
| `scripts/safety/**`, `content/safety_terms.json`, `content/help_resources.json` | Offline `SafetyClassifier` (acute-crisis gating) & `HelpPathwayRepository` |
| `android/` | Kotlin AES-256-GCM Keystore plugin, `FLAG_SECURE` activity, backup-exclusion manifest snippet |

See [`docs/architecture.md`](docs/architecture.md) and [`docs/design-lab.md`](docs/design-lab.md) for visual and engineering decisions.

---

## Running & Testing (Developer Quick Start)

### Engine
Built for **Godot 4.6.2+ / 4.7.2-stable**, **GL Compatibility** renderer. Below, `$GODOT` refers to your Godot console executable (e.g., `Godot_v4.7.2-stable_win64_console.exe`).

### Run the App (Desktop Debug)
Open the project in Godot and press **F5**, or run:

```powershell
& $GODOT --path .
```

- **F1**: Toggle the debug dev bar (switch visual variants `D`/`A`/`B`/`C`, jump between screens, test locales, toggle reduced motion & low graphics).
- **Esc**: Android Back navigation.

### Run Automated Tests
```powershell
& $GODOT --headless --path . --import                                            # first time / after new scripts
& $GODOT --headless --path . --script res://tests/run_tests.gd                   # 300 frontend, 3D & MirrorService contract checks
& $GODOT --headless --path . --script res://tests/test_backend_mirror_service.gd # 100 backend, persistence & safety checks
```

### Design Lab & Profiling Tools
```powershell
& $GODOT --headless --path . --script res://tests/dump_contract_examples.gd      # print real MirrorService payloads
& $GODOT --headless --path . --script res://scripts/tools/build_variant_resources.gd  # regenerate theme/preset .tres
python -I scripts/tools/make_pseudo_locale.py                                    # regenerate pseudo_bm.json from en.json
& $GODOT --path . -- --capture=C:/tmp/mirror-caps --variants=d                   # capture screen PNGs (Variant D)
& $GODOT --path . -- --drawcalls                                                 # draw calls per screen & world state
& $GODOT --path . -- --profile                                                   # measured frame times (vsync off)
& $GODOT --path . -- --decor=C:/tmp/mirror-decor                                 # decoration levels & Focus budgets
& $GODOT --path . -- --musicbox=C:/tmp/mirror-mb                                 # music box idle/playing/close-up
& $GODOT --path . -- --objects=C:/tmp/mirror-objects                             # start, canvas, sculptures & Focus
& $GODOT --headless --path . --script res://scripts/tools/render_music_box_tune.gd    # re-render music box WAV
```

### Android Debug Export
1. Install matching Godot export templates (**Editor → Manage Export Templates**).
2. Configure **Editor Settings → Export → Android** with your Java SDK and Android SDK paths.
3. Export:

```powershell
& $GODOT --headless --path . --export-debug "Android Debug" build/android/mirror-debug.apk
```
