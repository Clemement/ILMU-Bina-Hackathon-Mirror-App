# Architecture decisions

- **2026-12-04: Engine pinned to Godot 4.6.2-stable, Compatibility renderer.** This was the newest stable build already on the dev machine.
- **2026-12-04: Procedural meshes.** All diorama geometry is built in GDScript (`MeshBuilder`, `DioramaShapes`) with one surface per material "part". Shared materials are recoloured by a `VariantPreset`, so geometry stays identical across visual variants and no external meshes are needed yet.
- **2026-12-04: Screens are built in code.** Screens are GDScript `Control` builders (`scripts/ui/screens/`) using the active `Theme` and `Loc` strings. They are rebuilt on variant, locale or text-size change, and state lives in `AppState` plus `MirrorService` (data).
- **2026-12-04: Explore runs on a separate story stage.** The stage is a `StoryStage` far from the user's world, so story visuals (including the hypothetical bridge) cannot change, or be mistaken for, the real world record.
- **2026-12-04: Picking uses ray–sphere tests.** Tap picking does ray–sphere tests against per-object bounds instead of physics bodies. This is the "simplified collision shapes" in agent.md section 5, with no physics server cost.
- **2026-12-04: State is memory-only.** No persistence in Phase 0.
- **2026-12-04: Frontend/backend boundary.** The frontend reaches backend logic only through `MirrorService` (plain-data payloads). `MockMirrorService` is the in-memory stand-in. Domain, interpretation, persistence and story engine logic belong to the backend owner; `scripts/domain/*` is TEMP. Contract: `docs/frontend-backend-contract.md`.
- **2026-12-04: Stroke buffer stays on the frontend.** The canvas stroke buffer (capture, undo/redo, lasso move/group/ungroup/delete) is frontend state in `scripts/ui/canvas_buffer.gd`. Only the automatic grouping hint is a service call.
- **2026-12-04: Variant D "Ink & Pastel" is the default look.** A/B/C stay in the dev bar for comparison. D's theme is built by `ThemeFactory._build_ink` with a bundled font (Nunito, OFL). It is the only third-party asset (`assets/LICENSES.md`).
- **2026-12-04: Pinned primary action.** `MirrorScreen.sheet()` and `page()` split a screen into scrolling content plus a pinned `dock`. Screens add their single primary action with `primary()`, so it is never scrolled away. Choices that must stay neutral (suggestion answers, story branches, bridge offer) use equal-weight buttons, not `primary()`.
- **2026-12-04: Icons are SVG strings rendered at runtime.** `InkIcons` renders them in white and tints them through theme colours, so one icon set serves light and dark variants. No image files.

## 2026-12-05: landscape world, Browse/Focus

- The world screen owns a two-state machine (Browse, Focus); the edit panel and Exit sheet are overlays. `DioramaView` only provides highlight, fade, framing and anchors; `OrbitCamera` decides single vs double tap.
- Static scenery is one vertex-coloured mesh, rebuilt when the variant changes, to hold the 60 draw-call budget.
- Android Back and Esc go to the current screen's `handle_back()` first (`quit_on_go_back=false`).
