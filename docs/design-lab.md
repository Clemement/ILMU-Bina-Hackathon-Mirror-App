# Mirror design lab (Phase 0)

Status: exploration prototype. Synthetic data only, no network, no microphone, memory-only state.
Engine: Godot 4.6.2-stable (official build `71f334935`), Compatibility renderer, typed GDScript.

## Start screen, drawings as world objects, livelier world (2026-12-05)

**Start screen** (`home_screen.gd`; the old welcome screen is gone). Only the island, a centred
"Draw your world" pill and the "?" Help corner. No body text. The island turns once per 60 s
with a gentle float bob, and holds still with reduced motion. A returning user sees their own
world, and tapping the island opens World Browse. With an empty world a tap does nothing. The
first tap on "Draw your world" opens a "Before you start" sheet: three icon rows, the "How Mirror
handles your data" link and "Got it". Only `privacy_seen` is stored. The same rows and details are
in Help under "Your data" (`PrivacyInfo` is shared by both).

**Tell ("Aa")**: a rail tool. A tap on the canvas asks for a note of up to 40 characters, which
becomes its own stroke group with `stamp: "note"`. No meaning is assigned. In the world it is a
small wooden signpost, and the words appear only on the Focus card. The colour dot moved into the
history bar so that six rail tools fit in 360 dp.

**Drawings become objects** (`scripts/generation/object_shapes.gd`). The old renderer turned every
unlabelled mark into the same grey "abstract_mark" pebble (#B8B4C8), the "dark cloud" in the bug
report. That default has been removed:
- **My drawing (default) is a sculpture:**
  - Each stroke is simplified with RDP (epsilon grows until the sculpture fits 720 tris) and drawn
    as a 5-sided tube in its own colour and relative width.
  - Closed loops become a flat extrusion 0.15 deep with a rim 22 % darker.
  - The result is normalised to the same 0.9 size and stands on a two-tone 10-sided pastel plinth.
  - Flat pieces (the drawing, shapes and the signpost) turn to face the default camera, and Focus
    looks at them from the front (24° pitch instead of 40°).
- **Shapes and symbols:** star, rectangle and circle are extruded. The 12 symbols are separate
  low-poly assets, in the user's picked colour or else a neutral pastel. The cloud is always light.
- **Show it as**, in Clarify and in the edit panel's Style: My drawing / A symbol (opens the
  symbol grid) / A simple mark. The choice is stored as `visual.asset`. The stroke group is kept
  (`get_stroke_group`), so "My drawing" can always be restored.
- No bevel was added: edges are flat-shaded hard edges.
- Measured triangles per object:

  | Object | Triangles |
  |---|---|
  | Test scribble | 440 |
  | Dense 12-stroke drawing | 320 (after simplification) |
  | Capture scribble | 640 |
  | Closed loop | 156 |
  | Star | 116 |
  | Rectangle | 92 |
  | Circle | 204 |
  | Rock | 120 |
  | Cloud | 280 |
  | Tangled line | 1,008 |
  | Wall | 204 |
  | Container | 168 |
  | Island | 146 |
  | Bridge | 198 |
  | Path | 140 |
  | Loop | 300 |
  | Plant | 168 |
  | Door | 96 |
  | Anchor | 268 |
  | Signpost | 80 |

  Each object is one mesh and one draw call, on the shared decor material.

**Livelier world** (decor only; never driven by user content or mood):
- **Sky:** a gradient from light blue at the top of the screen, through lavender, to peach. It is
  a sky shader keyed on view height. The screen-space version rendered flat in Compatibility.
- **Light:** warm golden key light (#FFD596, 1.05, lower sun) and a cool ambient fill (#C9D2F2).
- **Colours:** slightly richer pastels; two tree greens; a warm coral roof; flowers in coral,
  butter, lilac and white; a teal pond with a soft moving shimmer (its own surface, +1 draw call).
- **Life:**
  - 4 clouds at two depths, drifting at two speeds.
  - 4 birds circling far off: one new decor MultiMesh, +1 draw call.
  - The existing butterflies and waterfall flow.
  - Grass, flowers, reeds and trees sway. This uses vertex flag 0.5 in the decor shader, and the
    trees use a sway twin of the decor material.
- **Reduced motion:** all of it stops, and the birds are removed.
- **Low graphics:** keeps the motion but shows half of the props and life (2 birds, 2 clouds).
- **Focus:** still hides moving and floating decor.
- **Clear ring:** decor still keeps its clear ring around user objects. Sky life (clouds, birds)
  is outside the island.

**Budget, measured** (Godot 4.6.2, Compatibility, RTX 2050, Variant D):
- `--drawcalls`, before → after:

  | Screen | Before (total / 3D) | After (total / 3D) |
  |---|---|---|
  | Home | 40 / 23 | 25 / 20 |
  | World | 33 / 23 | 30 / 20 |
  | World Focus (exam) | 29 / 19 | 25 / 15 |
  | Outcome | 51 / 28 | 51 / 28 |

  These runs use reduced motion, so the birds are not shown. Each user object is now one draw call.
- With motion on (`--objects`):

  | Scene | 3D draw calls | 3D primitives |
  |---|---|---|
  | Start screen, saved world, birds flying | 21 | 4,318 |
  | World with 3 new objects | 21 | 4,806 |

  Earlier world baseline: 23 3D draw calls, 3,806 primitives.
- Headless worst cases:

  | Case | Triangles | 3D draw calls |
  |---|---|---|
  | Variant A, Cozy + local | 5,287 | 26 |
  | With the music box | 7,041 | 37 |
  | Start screen, Cozy + local | 7,430 | 23 |

  All are well inside 30k triangles and 60 draw calls.

**Captures**: `docs/design-lab-captures/obj_01..07_*.png`:
- start screen as a new user
- first-run sheet
- canvas with a scribble, a star and a rock
- the resulting world
- Focus close-up of the sculpture
- start screen with the saved world
- world close-up

**Tests**: `tests/run_tests.gd`, 300/300. New checks cover:
- the start screen has one button plus Help and no text
- turntable speed, and stillness with reduced motion
- the first-run sheet shows once, and its content is in Help
- tapping the island opens Browse, or does nothing in an empty world
- the "Aa" tool makes its own group, which becomes a signpost; the words appear only in Focus
- the scribble sculpture keeps its own colours, within 800 tris, at a normalised size
- a dense drawing is simplified; a loop is extruded
- the star is a 3D star in the picked colour
- all 12 symbols are distinct and within 2k tris
- no dark defaults; the cloud is never dark
- Show it as switching and restore, and no choice made from words
- birds and motion with reduced motion and low graphics
- start screen budget

## Island decor props (2026-12-05)

**What.** Plants (flower clusters in three colours, bushes, grass tufts, mushrooms, lily pads, reeds), garden (stepping stones, low fence, bench, lamp post with emissive lamp and no real light, tree swing), life (butterflies, dusk-only fireflies capped at 12, a small waterfall off the rim), sky (three low clouds behind the island) and an optional Local set (frangipani, banana plant, hibiscus, paper lanterns). All original procedural meshes (MeshBuilder geometry, committed through SurfaceTool); no external assets.

**Rendering.** One MultiMeshInstance3D per type (19 types, one draw call each when visible) and one shared ShaderMaterial (vertex colours, per-vertex lighting, flags in vertex alpha for emissive glow and moving water streaks). The first version tinted flower heads and wings per instance with MultiMesh custom data; that rendered black in the Compatibility renderer here, so colour mixes are baked into the meshes instead.

**Placement** (`scripts/generation/decor_placer.gd`). Candidates are laid out once from the world seed and the fixed scenery (rim, cottage, pond, path, trees, stones). User objects only remove candidates inside their clearance (object radius x 2, i.e. a clear ring of about one radius; objects floating above y = 1, such as the cloud, only clear their own footprint). Adding or moving an object never moves other decor; moving it away brings the same decor back. Nothing on the path except stepping stones. Decor is never pickable, never in Focus cards or the List view, and never depends on labels, categories, colours or mood. Focus hides clouds, butterflies and fireflies; tall local trees count as occluders when the close-up picks its angle.

**Settings.** Decorations None / Light (default) / Cozy, and a Local set toggle, in Settings (right column, under Your data). Low graphics halves scattered decor and removes animated life. Reduced motion stops all decor motion (butterflies rest by their flowers, clouds and water streaks stop).

**Measured (desktop, Compatibility, Variant D, demo fixture, World Browse unless noted).** From `--decor`; "3D" is the 3D viewport, "total" includes the UI.

| State | Decor types | Decor triangles | 3D draw calls | 3D primitives | Total draw calls | Total primitives |
|---|---|---|---|---|---|---|
| None | 0 | 0 | 12 | 1,619 | 22 | 3,361 |
| Light | 8 | 1,195 | 20 | 2,814 | 30 | 4,556 |
| Light + Local set | 10 | 1,443 | 22 | 3,062 | 32 | 4,804 |
| Cozy | 10 | 1,676 | 22 | 3,295 | 32 | 5,037 |
| Cozy + Local set | 12 | 2,172 | 24 | 3,791 | 34 | 5,533 |
| Light, low graphics | 7 | 931 | 19 | 2,150 | 29 | 3,892 |
| Cozy + Local, low graphics | 9 | 1,279 | 21 | 2,498 | 31 | 4,240 |
| Light, Focus "Exam pressure" | 6 | 997 | 18 | 2,436 | 28 | 4,518 |
| Cozy + Local, Focus "Exam pressure" | 10 | 1,974 | 21 | 3,133 | 31 | 5,215 |

Heaviest headless estimate (Variant A with stars and fireflies, Cozy + Local): 4,091 triangles, 26 3D draw calls. All well inside 30k triangles / 60 draw calls. Not measured on a phone; frame times were not profiled for this change.

**Tests.** 26 new headless checks (214/214 pass): same seed same layout, other seed differs, a new object removes only overlapping decor and never reshuffles, clear ring around every object, walkable path, taps on decor never select decor and objects stay tappable, not in List view, unchanged by labels/categories/hide intense, None < Light < Cozy with Light a subset, Local set adds only its own props, low graphics halves density and stops life, reduced motion, Focus hiding, dusk-only capped fireflies, budget, Settings controls (48 dp, ticked choice).

**Known limits.** With the demo fixture most of the island is inside object clearances, so Light looks sparse and Light + Local set shows only hibiscus and lanterns; the bench and swing appear only where no object stands. The decor clouds sit low behind the island so they cannot be confused with the user's "Lonely" cloud, which means they are only partly visible from the default view.

Captures: `docs/design-lab-captures/decor/` (`d_decor_none`, `_light`, `_light_local`, `_cozy`, `_cozy_local`, `_lowgfx` variants, `_focus_exam`, `_focus_unnamed`, `_settings`).

## Music box carousel (2026-12-05)

**What.** One small low-poly carousel per island (`scripts/ui/world/music_box.gd`, geometry in `DecorShapes.music_box_body` / `music_box_horse`): scalloped deck in lavender/pink over a mint plinth, striped lavender/cream cone roof with a scalloped valance, rim bulbs, gold finial and poles, 4 horses as one MultiMesh. Shared decor material, Variant D pastels. **1,200 triangles, 2 draw calls** (body 712 + 4 x 122 horses).

**Placement.** `DecorPlacer._place_music_box` builds up to 16 seeded spots, nearest the bench and the cottage first, then island-wide fallbacks ranked by distance to them. The first spot is reserved during layout (no decor on it). The music box takes the first spot outside every user object's clearance ring; a fallback spot clears the small decor under it (removal only). With the demo fixture all spots near the bench and cottage are inside object clearances, so it sits at fallback #9, at the front of the island (about 2.4 from the bench). On an empty island it sits by the bench or cottage. Decorations "None" hides it.

**Interaction.** The only interactive decor. A single tap toggles play / pause (no toast, highlight, label or Focus; a double tap toggles once; in Focus a tap on it counts as empty space). Playing: slow spin (0.45 rad/s) and horse bob (3 cm). Reduced motion: sound only. Never a world node: not in `get_world()`, the List view or saved data.

**Sound.** `assets/audio/music_box_tune.wav`, an original 12-bar melody in C major pentatonic, 3/4 at 70 BPM, bell tone with soft decay, 30.9 s, rendered by `scripts/tools/render_music_box_tune.gd`. Note tails wrap round to the start so the loop is seamless (measured seam jump 0.0017 of full scale); imported as compressed WAV (QOA) with a forward loop. **Not OGG:** this machine has no Vorbis encoder (no ffmpeg/oggenc, and Godot cannot write Ogg), so the asset is WAV; re-encoding to OGG later is a drop-in change of the preload path. AudioStreamPlayer3D, 0.5 s fade in / out. Stops when the World screen is left (`DioramaView.frame`, which covers Draw, Explore, List, Settings, Home), when the Exit sheet opens, and at once on `NOTIFICATION_APPLICATION_PAUSED` (plus focus-out on mobile). Setting: Settings > Decorations > "Music box sound" (pref `music_box_sound`, default on); with it off the carousel still turns, silently.

**Measured (Variant D, Light, demo world, 780x360 window).**

| State | 3D draw calls | 3D primitives | Total draw calls | Total primitives |
|---|---|---|---|---|
| Music box hidden | 21 | 2,606 | 31 | 4,348 |
| Idle | 23 | 3,806 | 33 | 5,548 |
| Playing | 23 | 3,806 | 33 | 5,548 |
| Close-up | 18 | 3,656 | 28 | 5,398 |

Heaviest headless estimate (Variant A, Cozy + local set, with the music box): 5,341 triangles, 51 3D draw calls (`_scene_budget` counts every surface; the measured figures above are lower).

**Tests.** 34 new checks (248/248 pass): forward loop, default on, one per island, outside clearance, nearest free spot, seeded, fallback when blocked, no decor under it, tappable, tap toggles with fade in/out, no toast/highlight/Focus, spin and bob, paused is still, double tap toggles once, reduced motion sound only, sound switch, stops on leaving World / Draw / Explore / Exit sheet / backgrounded / Decorations None, not in world data or List view, Settings switch, triangle and draw-call budget measured in the scene.

Captures: `docs/design-lab-captures/music_box/` (`d_musicbox_idle`, `d_musicbox_playing`, `d_musicbox_closeup`). Command: `& $GODOT --path . -- --musicbox=C:/tmp/mirror-mb`.

## Express canvas redesign (2026-12-05)

**Layout (780x360).** Canvas from (24,24) to (704,336), radius 22, 2.5px ink border. A "<" floats over its top left; "Skip" and "Next" float over its bottom right. "?" Help is top right with the tool rail under it: pen, eraser, lasso, shapes, colour, line width (22px glyphs, 48dp cells). Next is enabled once anything is drawn.

**Where it differs from the brief.** Undo, redo and clear are a small bar over the canvas's bottom-left corner, not in the rail: nine 48dp cells need 432px and the screen is 360px tall.

**Tools.** Shapes popover: a "Shapes" tab (star, rectangle, circle) and a "Symbols" tab (rock, cloud, tangled line, wall, container, island, bridge, path, loop, plant, door, anchor), none with a preset meaning; "Build with symbols" opens on Symbols with nothing chosen. Colour: eight dots, each with a name; the chosen one is ringed. Width: continuous slider with three guide dots and a live preview. Clear asks "Clear your drawing?" (Clear / Keep) and can still be undone. The Example button and the text labels are gone; tools keep accessible names and tooltips.

**Lasso.** A dashed loop closes on release. A stroke or shape is selected when more than half of its points are inside. Move, Group, Ungroup and Delete are undoable. Group and Ungroup change only the stroke group ids. A group the user made or split is never extended by automatic grouping, so Clarify receives exactly those strokes.

**Fixed on the way.** The colour swatch was always black because the theme tinted button icons with ink (same fix applied to the world edit panel's colour buttons). Read-only previews no longer change the drawing's aspect ratio; they zoom to what was drawn.

**Draw calls (desktop, Compatibility).** All strokes are one mesh, so the count does not grow with the drawing: 1, 10 and 40 strokes all gave 30 (before batching: 32, 59, 149).

| State | Draw calls |
|---|---|
| Express, empty | 27 |
| Express, drawn | 30 |
| Lasso with action bar | 41 |
| Shapes / width / colour popover | 37 / 42 / 47 |
| Clear confirmation | 37 |
| Clarify | 32 |

Captures: `docs/design-lab-captures/variant_d_landscape/d_02a_*.png` to `d_02g_*.png`. Checks (before the follow-up above): 138/138 headless tests, plus one desktop run with injected mouse events. Not tried on a phone; finger accuracy of the lasso is untested.

## Back in the rail, drag-to-draw shapes, glow highlight (2026-12-05)

This replaces parts of the two sections below.

- **Rail.** A round Back heads the rail with "?" directly under it, then pen, eraser, lasso, shapes and colour. Line width moved to the bar with undo, redo and clear: eight 48dp cells (384px) do not fit 360px. On this screen "?" therefore sits second in the rail, not in the top corner. No other landscape screen has Back over its content. The neutral-drawing banner moved into the margin above the canvas.
- **Shapes and symbols are dragged, not stamped.** Press sets one corner, a thin dashed preview follows, release creates. Rectangle and ellipse take the drag box; the star and symbols keep their proportions inside it. A drag under 12px creates nothing and, once per session, shows "Drag to draw a shape." The new shape has four corner handles (these are new) until a press elsewhere or a tool change. Create and resize are undoable. Shapes use the current line width; the eraser must touch their line.
- **Highlight.** No boxes or "Part N" labels anywhere. Selected paths (and the part Clarify asks about) get a lavender glow about 3x the line width under them. The glow is pre-mixed with the paper so crossing paths do not darken it. Clarify no longer fades the other strokes.
- **Draw calls, 40 strokes:** drawn 30; all 40 selected 40 before this change, 38 after. Symbols tab 59.
- Captures `d_02j` (star mid-drag), `d_02k` (handles), `d_02l` (lasso on a scribble). Not tried on a phone. Contract: placed shapes now send `size` as well as their centre point.

## Clarify parts, symbol tabs, Browse Help (2026-12-05)

- **Clarify** preselects the group made last with the lasso (else the first part) and highlights it. Tapping another part switches to it (nearest drawn line first, then its box). After an answer or a skip it offers "Another part?" (next part not yet answered or skipped) and "Done". One question at a time; no part is required. An added part is not asked twice; a skipped one can be tapped again. Automatic grouping no longer adds new strokes to a part already dealt with.
- **World Browse** shows the "?" top right, as every other screen does; Help is still first in the Exit sheet.
- Draw calls: Express with the Symbols tab open 59 (just under the 60 budget), Clarify 30, World Browse 22.
- Captures `d_02c2`, `d_02h`, `d_02i`. Not tried on a phone. Switching parts needs a tap on the drawing; there is no keyboard or screen reader way to pick a particular part yet ("Another part?" steps through them).

## Landscape + minimal world (2026-12-05)

This supersedes the portrait layout, the 3D label and the World selection sheet notes further down, which are kept as history.

**Layout.** 780x360 viewport, `sensor_landscape`. Non-world screens use a left rail (Back, top) with a right-hand panel or full-width page; Help is a small "?" top right (moved there from bottom left on 2026-12-05). The dev bar is an overlay, hidden by default (F1).

**World screen.** Only a round "<", **Draw** (yellow) and **Explore** (grey). Explore is greyed without a named or categorised concern and says why when tapped. "<" opens the Exit sheet: Help (first, full width), List view, Neutral drawing, Settings, Leave world.

**Browse <-> Focus** (`scripts/ui/screens/world_screen.gd`).
- Single tap: ring and scale pulse (no pulse with reduced motion). One-time hint "Double-tap to look closer."
- Double tap: 0.4 s ease-out close-up (instant with reduced motion), other user objects fade paler and greyer, card with the user's words, category tag and pencil. Unnamed objects show "Not named yet" and "Name it?".
- Exit: tap empty space, "<", Back/Esc, or double-tap again. The previous framing returns.
- The close-up turns the camera only as far as needed to keep scenery from hiding the object.
- No floating 3D labels in the world. Story speech bubbles (Explore only) remain.

**Choices made that the brief did not cover.**
- Recenter (required by agent.md) is now **double-tap on empty space**.
- The "optional question" chip left the World screen; it stays in List view.
- Focus shows the same top-right "?" as other screens, so Help is one tap away there. Browse shows it too.

**Draw calls** (whole frame, Variant D, desktop, dev bar hidden, `-- --drawcalls`). Before is the portrait build, after is landscape, so layouts differ as well as the rendering.

| Screen | Before | After |
|---|---|---|
| Welcome | 46 | 31 |
| Home | 45 | 30 |
| Express | 62 | 35 |
| Clarify | 71 | 42 |
| World | 54 | 20 |
| World, object highlighted | (n/a) | 24 |
| World, Focus (named / unnamed) | (n/a) | 25 / 20 |
| World, Exit sheet | (n/a) | 38 |
| World, edit panel (before: selection sheet) | 72 | 41 |
| World list | 76 | 49 |
| Suggestion | 56 | 31 |
| Explore intro | 41 | 43 |
| Branch | 52 | 22 |
| Outcome | 56 | 52 |
| Safety | 60 | 34 |
| Settings | 58 | 31 |

The earlier "74" for World included the visible dev bar. The savings come from: island, cottage, pond, path and stones merged into one vertex-coloured mesh (plus emissive windows); one surface per tree type; no node or link `Label3D`; 3D rendering off behind opaque pages. Frame times were **not** re-measured, and nothing was measured on Android.

**Review (one fix pass)** using `design:design-critique`, `design:accessibility-review`, `design:ux-copy`.
- Fixed: "<" chevron instead of an arrow, with a per-state accessible name; larger island in Browse; thicker ink edge on the highlight ring (the yellow band alone is 1.03:1 on grass, the ink edge 10.5:1); hint shown 6 s instead of 4; "Neutral drawing" and "Your words" labels; softer Explore-off hint; Branch now shows each choice's cost without scrolling; larger story bubbles.
- Measured contrast (theme colours): Draw 10.9, Explore 12.0, Explore-off text 5.3 and border 4.1, card title 15.4, tag 10.7, Help 12.6.
- Left open: double-tap is only discoverable after a first single tap (List view "Show in 3D" is the non-gesture route); no keyboard way to pick a 3D object and no screen reader pass; scenery can still partly cover the unnamed mark's ring; Branch and Clarify scroll with the long pseudo-locale; pinch and double-tap are untested on a touch device.

Captures: `docs/design-lab-captures/variant_d_landscape/`.
**Tests:** 99/99 passed headless on 2026-12-05. Real mouse and touch events were also pushed through the viewport once on desktop with a temporary script.

## What was built

- `scenes/design_lab/design_lab.tscn`: a 360x780 portrait window. One 3D diorama sits behind all 12 Mirror screens.
- **Dev bar** (debug builds only, `OS.is_debug_build()`). **F1** hides/shows it for clean screenshots. It switches the variant (D default, A/B/C for comparison), the screen (1–12), the locale (EN or long pseudo-BM), reduced motion and low graphics, and can reset the fixture. It also shows a rolling frame time. It can be collapsed.
- **Variant files.** Each variant is a Godot `Theme` (`assets/ui/themes/variant_{a,b,c,d}.tres`) plus a `VariantPreset` (`scenes/design_lab/presets/variant_{a,b,c,d}.tres`) holding sky, lights, ambient and the material palette. Island, cottage, trees and node geometry are generated once from seed 42 and are **identical** in every variant. A preset only recolours shared materials. Presets are fixed per variant, and nothing in user content (labels, categories, colours) can darken or degrade the world.
- **Reusable code.** Screens live in `scripts/ui/screens/`; UI helpers, themes, locale code and the canvas stroke buffer in `scripts/ui/`; diorama, camera and story stage in `scripts/ui/world/`; mesh generation in `scripts/generation/`.
- **Frontend/backend split (2026-12-04).** Every screen, the diorama and the canvas talk only to `MirrorService` (`scripts/ui/services/`). The in-memory `MockMirrorService` loads the fixture and the demo story. The earlier domain code in `scripts/domain/` is marked "TEMP, backend owner to replace" and is used only inside the mock. See `docs/frontend-backend-contract.md`.
- **Strings.** All user-facing strings are in `content/locales/en.json`. `pseudo_bm.json` is generated by `scripts/tools/make_pseudo_locale.py`. It is **not Malay**: it adds accents and about 45% extra length for layout testing.
- **Fixture.** `content/scenarios/demo_fixture.json` holds n1 to n4 as specified. It has no edges. The "family expectations" link exists only as a pending entry in `suggestions` and is never drawn unless the user taps Yes.

Variant D captures of all 12 screens (plus a selected-object World and five pseudo-BM screens) are in `docs/design-lab-captures/variant_d/`, made with `-- --capture=<dir> --variants=d` with the dev bar hidden. Earlier A/B/C captures are in `docs/design-lab-captures/`; `compare_variants.png` shows Home, World and Outcome across A/B/C. All captures were produced by `-- --capture=<dir>` on this desktop.

## Variant D: Ink & Pastel (primary direction since 2026-12-04, the default)

**Look.**
- Light cream ground (#FFF8EE), ink navy (#1F2240) for all text and outlines.
- Lavender, mint and peach card fills. Warm yellow (#FFD45C) is used only for the single primary action.
- Every card and button has an ink border, radius 22 and a hard offset shadow (an ink copy 4 px down).
  - StyleBoxFlat border widths are integers, so borders are 2 px plus a 1 px anti-aliased edge (about 2.5 px visually).
  - The shadow uses a 1 px feather, which reads as hard.
- Buttons move 2 px down onto their shadow when pressed. With reduced motion on, `ThemeFactory.apply_motion` swaps in a still pressed box, so only the fill changes.
- One font: Nunito (SIL OFL 1.1, `assets/fonts/`), in three sizes:
  - 26 bold for titles
  - 16 for body text and buttons
  - 13 for captions and dense tool buttons
- Outline icons are original SVG paths with a 2.5 stroke (`scripts/ui/ink_icons.gd`): objects and symbols only, with no faces or mascots.
- 3D preset: pale sky gradient, mint grass, lavender rocks, a warm cottage, no stars, faceted per-vertex shading. **No outline shader** was added; the 3D budget was not spent on it.

**Declutter rules as implemented.**
- `MirrorScreen.sheet()` and `page()` put scrolling content above a pinned `dock`. Each screen's one primary action lives in the dock, so it is always visible without scrolling.
- The top bar holds only a back arrow and Help. Screen titles are no longer drawn.
- Detail text sits behind "More" links (`UiKit.more`). Bullets became icon + text rows.
- Margins are 24 px and the gap between cards is 16 px.
- Welcome, Home and World keep the island in the top half with the panel below it.
- Home cards: "Your world", "Build with symbols", "Tell it in words", plus the primary "Start drawing".
- No levels, locks, progress bars, scores or streaks.

**Deliberately not yellow.** Suggestion (Yes / No / Not now), Branch (three story choices), the Outcome bridge offer (Add / Keep) and the Clarify answers all use equal-weight buttons. A yellow "Yes" would nudge the user towards a connection or interpretation Mirror must not push, so these screens have no primary-coloured action.

**Review of the D captures against the declutter rules (one fix pass, 2026-12-04).**

Fixed:
1. Help showed as "Hel" and every "More" link (including Welcome's "How Mirror handles your data") showed only a chevron. Wrapping/ellipsis/clip removed the text from the button's minimum width. Text buttons now size to their text. *The first attempt (removing `clip_text` only) did not fix it. It was finished in the same pass by also turning off wrapping and trimming.*
2. Tool and chip buttons split words mid-word ("Exampl/e", "Disconnec/t", "Defaul/t", "Show in …"). They now wrap only between words, and dense tool rows use the 13 px label size.
3. On Safety, Settings, World list and Express the 3D island showed through behind body text. Full-height pages now sit on an opaque cream sheet.
4. Outcome's "Leave without one" was truncated in the pinned row. It is now "Leave the story".
5. Home's Settings text action had a gear icon detached from its centred text. The icon was removed.

Left alone (seen in review, not fixed in this pass):
- **World with an object selected.** The action sheet (about 46% of the height) covers the lower island. Only the selected object and the top of the island stay visible. Fixing it needs a camera framing for selection, or a smaller action set.
- **3D labels.** They still use Godot's default font, not Nunito. They clip at the screen edge ("Left out of weekend pla…") and overlap at some angles (existing risk 3).
- **Clarify.** The 8 answer chips scroll inside the sheet, and the last row is partly hidden until scrolled. The 26 px question takes two lines.
- **Express.** It is still the densest screen (4 tool rows). Undo/Redo show as disabled boxes when there is nothing to undo.
- **Content-heavy screens.** Branch (three cards) and Outcome (text, More, bridge card) scroll, so the bridge offer is below the fold on 780 px. The helpline placeholder banner is 3 lines.
- **Pseudo-BM.** Long strings truncate on Home tiles ("Build with symbols…") and wrap the Safety title to two lines.
- The Welcome "Not a test or diagnosis" icon (a crossed-out tick) may read as "error". It needs a user check.
- Contrast for D was not recomputed. Ink on cream and ink on the pastels are high-contrast by construction, but no ratios were measured for this table.

## Variant rationale (earlier A/B/C, kept for comparison)

**A. Dusk starfield (reference look).**
- Deep blue sky, sparse geometric stars, warm emissive cottage windows, translucent navy panels with thin light borders, amber primary buttons.
- It is closest to the visual direction and keeps the world visible through panels, so the diorama feels like the "place" and the UI is a light layer over it.
- Trade-offs:
  - Translucent panels drop the diorama's detail behind the text. Contrast is still high (see below), but the world reads busier behind long sheets.
  - The dark night palette may feel heavy to some users in the evening, or read as "sad". That needs testing with teens, not assuming.

**B. Soft morning.**
- Pale blue-to-peach sky gradient, pastel facets, no stars, opaque white cards with soft shadows, navy primary buttons.
- It is the calmest and most "everyday" look. It suits daytime use and users who find dark UIs gloomy.
- Text on white cards has the strongest legibility.
- Trade-offs:
  - The windows' warm glow (the cozy cue in A) mostly disappears.
  - Pastel greens and the light world flatten depth a little.
  - The cards are more opaque and cover more of the world.

**C. Lantern night.**
- Warm, dimmer plum and brown palette with a low orange key light. Rounded 24 px panels and chunky tactile buttons (58 px minimum height, 5 px "pressed-in" bottom edge, larger 18 px base text).
- It is the most physical and toy-like interaction feel, with the largest touch targets. The warmth avoids the cold blue of A.
- Trade-offs:
  - Chunky padding costs horizontal space. In dense rows (canvas tools, world toolbar) this needed a compact `ToolButton` variation, and some labels still wrap in pseudo-BM.
  - The dim palette makes the 3D world the least legible of the three.
  - The heavy buttons risk feeling childish if pushed further.

All three use the same type scale, named colour choices (colour is never the only cue), ✓ prefixes for selected states, focus rings, and text-labelled buttons (no icon-only controls).

### Measured contrast (WCAG ratio, computed from theme colours)

| Pair | A | B | C |
|---|---|---|---|
| Body text on panel (A/C composited over sky) | 14.9 | 15.0 | 15.2 |
| Muted/caption text on panel | 10.9 | 7.8 | 10.9 |
| Primary button text | 11.7 | 7.5 | 8.7 |
| 3D label text vs outline | 16.3 | 14.8 | 16.0 |

These are computed from colour values, not measured on a device display. 3D labels sit over varying scene colours; the outline is what keeps them readable.

## Risks for 13–17 year-old users

1. **Childishness vs. warmth.** C's chunky buttons and the round "pebble sprite" character could read as made for younger children. Teens may disengage if it feels patronising. B can feel like a generic wellness app.
2. **Dark palettes and mood.** A and C are night scenes. Mirror must never darken the world because of user content, and it doesn't. Still, a uniformly dark theme could be read as the app "matching" a low mood. Offer a choice, or default to B, and test this.
3. **3D labels and clutter.** Labels are billboarded with fixed pixel size. With 4 objects they already overlap at some camera angles, and labels near the screen edge get clipped. At the 12-object budget this will get worse. The accessible list view (screen 6) is the reliable fallback; label decluttering is still to do.
4. **Fiction framing.** "Kip" is clearly labelled as imaginary, not a person, not a friend or therapist, and the content as unreviewed. The vignette still uses relatable social dialogue. Some users may still project onto it or take an outcome as advice. The "one possible outcome, not a prediction" banner and the "could go differently" line need user testing.
5. **Hypothetical bridge confusion.** The story bridge is ghosted and labelled "imagined". The real bridge only appears after "Add a bridge". Users may still believe the story changed their world; the provenance overlay records that the bridge was user-added after a story.
6. **The suggestion card can feel like an inference.** "Is exam pressure connected to family expectations?" introduces a theme the user never drew. Even as an optional question it could feel intrusive or leading. Suggestions should probably be rarer and come only from the user's own words, which needs content/clinical review.
7. **Helplines are placeholders.** Numbers are marked "PLACEHOLDER, verify before release" and must be verified, including hours and age suitability, before any real use.
8. **Confidentiality.** The welcome screen says honestly that anyone with the device could see the world and that the prototype doesn't encrypt (memory only). A shared family phone is a realistic risk for Malaysian teens.
9. **Long strings.** With pseudo-BM (+45%), titles truncate with an ellipsis and dense button grids wrap to 2–3 lines. Real Malay and Tamil strings need checking. Tamil script will also need a bundled font; the Godot default font was only checked here for Latin with accents.

## Hardest screens

- **Express canvas (3).** It fits about 12 controls plus a usable drawing area into 360 px width. Rows overflowed horizontally in pseudo-BM until dropdowns were set to clip, and C's chunky padding forced a compact button style. With the Shapes palette open, the canvas shrinks noticeably. A collapsible tool tray is probably needed.
- **World selection panel (5).**
  - Ten actions plus provenance in a bottom sheet, with each sub-action (move pad, style grid, connect list) replacing the grid. It works, but it takes up 55% of the screen and covers the object being edited.
  - Move is step buttons, not drag, for accessibility. Drag-to-move should be added as an option.
- **Outcome vignette (10).**
  - It has to show an animated scene, uncertainty text, an optional bridge offer and three exit routes without the sheet hiding the scene. On 780 px the sheet covers about half the stage.
  - Story bubbles near the screen edge partly clip.
- **Clarify (4).** Nine options plus Close in one sheet next to a readable highlighted group. In pseudo-BM the options wrap to two lines and the list scrolls.

## Performance (actually measured, desktop only)

**Re-run after the Variant D restyle (2026-12-04)**, same machine and method. Raw output: `docs/profile-desktop-2026-12-04-variant-d.txt`.

| Variant | Screen | avg ms | p95 | 3D draw calls | 3D primitives | total draw calls incl. UI |
|---|---|---|---|---|---|---|
| D | World | 1.639 | 2.923 | 35 | 1,995 | 74 |
| D | Outcome | 1.640 | 2.699 | 28 | 1,482 | 76 |

- In the same run A/B/C measured 1.36–1.64 ms on these screens, about twice the earlier table below. The new layout, icons and shadows are shared by all variants, so this is a UI cost (or run-to-run noise), not specific to D. It was not isolated further.
- Total draw calls are now 73–76, still over a 60-call whole-frame budget. The 3D part stays at 28–36.

Earlier run, before the restyle:

Command: `Godot_v4.6.2-stable_win64_console.exe --path . -- --profile` (vsync off, `max_fps=0`, instant camera framing, 1 s settle, then 600 frames). Raw output: `docs/profile-desktop-2026-12-04.txt`.

| Device | Variant | Screen | avg ms | p50 | p95 | max | 3D draw calls | 3D primitives (tris) | total draw calls incl. UI |
|---|---|---|---|---|---|---|---|---|---|
| Desktop, NVIDIA GeForce RTX 2050, OpenGL 3.3 Compatibility, 360x780 window | A | World | 0.715 | 0.640 | 1.146 | 1.549 | 36 | 2,255 | 73 |
|  | A | Outcome | 0.672 | 0.608 | 1.061 | 1.526 | 29 | 1,742 | 68 |
|  | B | World | 0.727 | 0.641 | 1.183 | 1.971 | 35 | 1,995 | 72 |
|  | B | Outcome | 0.627 | 0.579 | 0.934 | 1.479 | 28 | 1,482 | 67 |
|  | C | World | 0.717 | 0.641 | 1.160 | 1.975 | 36 | 2,255 | 73 |
|  | C | Outcome | 0.642 | 0.585 | 0.961 | 1.611 | 29 | 1,742 | 68 |

How to read this:
- These are **desktop discrete-GPU numbers** and say nothing about the agent.md section 10 Android targets (30 FPS, low-end 3–4 GB devices). **No Android device was profiled**, because no APK was produced (see below).
- 3D scene cost is well under the ~30k triangle and 60 draw-call starting budgets: at most 2,255 visible primitives and 36 draw calls.
- Total draw calls including the 2D UI reach 73. If the 60-call budget is meant to cover the whole frame, UI batching needs attention. Variant B has no stars, so it has one fewer 3D draw call.
- One directional light, no shadows, no post-processing, sky radiance and reflections disabled, per-vertex shading, MultiMesh trees.

## Android debug APK export: skipped

The Godot 4.6.2 export templates are not installed on this machine, so the APK export step is **skipped** for now (decision 2026-12-04).

An earlier attempt on 2026-12-04 failed for three reasons:
- the templates were missing (`%APPDATA%/Godot/export_templates/4.6.2.stable/android_debug.apk`)
- the Java SDK path in Editor Settings was empty
- the configured debug keystore did not exist

`export_presets.cfg` keeps the "Android Debug" preset. It requests no internet, microphone or network-state permissions, disallows backup, and includes `content/*.json`. Touch orbit/pinch is **not** verified on a device. No Android build, install or frame time exists.

## Tests that actually ran

`godot --headless --path . --script res://tests/run_tests.gd` → **47/47 passed** on 2026-12-04, after the frontend/backend split and again after the Variant D restyle. The checks cover:
- the `MirrorService` contract against `MockMirrorService`: fixture invariants, suggestion yes/no/later, validation errors, bridge only after explicit choice, distinct meanings for identical shapes, delete session/all
- the frontend `CanvasBuffer`: grouping via the service hint, merge, split, undo, redo, zero-length strokes, payload shape
- deterministic island geometry
- locale coverage, including every story key

The Variant D capture run (`-- --capture=<dir> --variants=d`) rendered all 12 screens plus pseudo-BM screens with no console errors. The earlier windowed capture run rendered all 12 screens × 3 variants plus pseudo-locale screens with no console errors after the split. A spot-check of Clarify, World, World list, Suggestion, Outcome, Explore and Safety matched the earlier layout.

Not done: no Android smoke test, no screen reader pass, no reduced-motion user test, no review of story content (it is labelled unreviewed in the UI).

## Known limitations / next steps

- 3D label decluttering, and keeping labels inside the safe area.
- A drag-to-move option in the world. Pinch has not been tested on hardware.
- The Express tool tray needs a collapsible layout for long locales.
- The world rebuilds every object mesh on each edit. This is fine for ≤12 objects; the pipeline should become incremental (agent.md section 5, step 7).
- `docs/` did not contain `Mirror.pdf` or `image.webp` when this work started. The look follows the agent.md section 5 written description only. No reference image was used or bundled.
