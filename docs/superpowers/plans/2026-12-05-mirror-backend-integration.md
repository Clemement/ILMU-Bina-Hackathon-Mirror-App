# Mirror Backend Integration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Integrate the completed Mirror backend (`GraphService`, `GraphRepository`, `EncryptedKeystoreBackend`, `SafetyClassifier`, `HelpPathwayRepository`, `PreferencesService`, `DropResolver`, and Story engine) behind the frontend's `MirrorService` contract in `ILMU-Bina-Hackathon-Mirror-App` (`backend-testing` branch) while keeping all teammate UI/design-lab scenes and screens intact.

**Architecture:** Implement `BackendMirrorService extends MirrorService` (`scripts/domain/backend_mirror_service.gd`) as a plain-data adapter implementing every method and `world_changed` signal in `docs/frontend-backend-contract.md`. Swap `MockMirrorService.new()` for `BackendMirrorService.new()` in `scenes/design_lab/design_lab.gd`, and point `tests/run_tests.gd` at `BackendMirrorService` alongside backend persistence and safety tests.

**Tech Stack:** Godot 4.6/4.7 GDScript (GL Compatibility renderer), `MirrorService` plain-data contract, AES-256-GCM Android Keystore Kotlin plugin, JSON schemas (`content/safety_terms.json`, `content/help_resources.json`, `content/scenarios/demo_story_kip.json`).

**Spec:** `docs/frontend-backend-contract.md`, `docs/architecture.md`, `agent.md`, and `.kiro/specs/mirror-app/requirements.md` (in `MirrorApp`).

## Global Constraints

- **Frontend/Backend Ownership:** Do NOT modify `scripts/ui/**`, `scenes/design_lab/design_lab.tscn`, `content/locales/**`, or `assets/**` except the single service swap line in `scenes/design_lab/design_lab.gd` (and optional `reset_demo` support).
- **Plain Data Boundary:** Every value crossing `MirrorService` must be `Dictionary`, `Array`, `String`, `int`, `float`, `bool`, or `null` — never Godot `Node`, `Resource`, or `WorldGraph` objects.
- **Zero Inferred Meaning:** Unlabeled groups return `label: null`, `category: "unknown"`, `status: "unconfirmed"`, and `visual.asset: "sculpture"` (for pen strokes). `suggest_stroke_group` uses geometry only (no speed or pressure).
- **Confirmed Edges Only:** `get_world().edges` and `get_edges_of()` return confirmed edges only; pending suggestions stay in `list_pending_suggestions()` until answered `"yes"`.
- **Offline & Zero Teen Logging:** Zero network APIs, zero forbidden Android permissions, and zero Teen labels/free-text/drawings written to logs.
- **Exact Contract Error Codes:** Reject invalid inputs without mutating state using `invalid_choice`, `invalid_category`, `invalid_delta`, `invalid_asset`, `unknown_node`, `not_connected`, `not_detached`, `invalid_answer`, `unknown_suggestion`, `unknown_preference`.

## Review Focus

1. **Acute-crisis safety exclusion on `get_story_for(concern_id)`:** A confirmed node whose `label` or `user_words` contains acute-crisis terms must return `{}` from `get_story_for()` (never offering a Story) without mutating the graph.
2. **Fail-closed persistence & `delete_all_data()`:** Mid-write failure leaves prior saved bytes untouched; `delete_all_data()` removes persisted graph files, temp files, stroke groups, suggestions, and encryption key, while leaving accessibility preferences intact if reset in session.
3. **"My drawing" restoration after style override:** Setting `set_node_style(id, {"asset": "symbol:wall"})` followed by `set_node_style(id, {"asset": "drawing"})` must restore the node's original stroke-group asset (`sculpture`, `shape:<id>`, `symbol:<id>`, or `signpost`) from the kept `stroke_group`.
4. **Malformed `move_node` / `resize_node` / `set_node_style` inputs:** Non-array or wrong-length `delta`, `NaN`/`Inf` numbers, unknown `asset` prefixes, or `set_bridge` on a non-detached node must return `{"ok": false, "error": "..."}` and leave all state unchanged.
5. **Typed JSON integer `version` in `get_story_for()`:** `version` must be returned as `int` (not `float` from `JSON.parse_string()`), and `other_key` must always be present on `get_outcome()`.

---

### Task 1: Port Backend Domain, Persistence, Safety, and Android Modules

**Files:**
- Create (copy from `MirrorApp\.worktrees\phase-2-to-4\godot_example\`):
  - `scripts/domain/result.gd`, `node_model.gd`, `edge_model.gd`, `graph_model.gd`, `stroke_point.gd`, `stroke_model.gd`, `stroke_group_model.gd`, `graph_service.gd`, `preferences_service.gd`, `story_character.gd`, `reviewer_record.gd`, `story_choice.gd`, `story_scene.gd`, `story_model.gd`, `story_serializer.gd`, `story_validator.gd`, `story_state_machine.gd`
  - `scripts/generation/drop_resolver.gd`, `scripts/generation/metaphor_palette.gd`
  - `scripts/persistence/storage_backend.gd`, `plaintext_local_backend.gd`, `in_memory_crypto_stub.gd`, `android_keystore_bridge.gd`, `encrypted_keystore_backend.gd`, `graph_migrations.gd`, `graph_repository.gd`, `story_repository.gd`
  - `scripts/safety/safety_classifier.gd`, `help_pathway_repository.gd`
  - `android/MirrorKeystorePlugin.kt`, `android/MirrorPrivacyActivity.kt`, `android/AndroidManifest_privacy_snippet.xml`
  - `content/safety_terms.json`, `content/help_resources.json`
- Test: `tests/run_tests.gd` (baseline check)

**Interfaces:**
- Produces: All backend domain models, `GraphService`, `GraphRepository`, `EncryptedKeystoreBackend`, `SafetyClassifier`, `HelpPathwayRepository`, `PreferencesService`, `DropResolver`, and `StoryValidator`.

- [ ] **Step 1: Copy backend GDScript modules, Android privacy sources, and safety/help content JSONs into `ILMU-Bina-Hackathon-Mirror-App`**

Preserve existing `scripts/domain/world_graph.gd` and `scripts/domain/canvas_model.gd` temporarily until Task 4 swaps `MockMirrorService` out, and verify no frontend files (`scripts/ui/**`, `scenes/**`, `content/locales/**`) are overwritten.

- [ ] **Step 2: Import and run baseline `tests/run_tests.gd`**

Run: `godot --headless --path . --import` then `godot --headless --path . --script res://tests/run_tests.gd`
Expected: `RESULT 47/47 passed` with 0 parse errors on the ported backend scripts.

- [ ] **Step 3: Commit ported backend modules**

```bash
git add scripts/domain scripts/generation/drop_resolver.gd scripts/generation/metaphor_palette.gd scripts/persistence scripts/safety android content/safety_terms.json content/help_resources.json
git commit -m "chore(backend): port domain, persistence, safety, and android keystore modules"
```

---

### Task 2: Implement `BackendMirrorService` World Read/Write & Stroke Grouping Hint

**Files:**
- Create: `scripts/domain/backend_mirror_service.gd`
- Test: `tests/test_backend_mirror_service.gd`

**Interfaces:**
- Consumes: `MirrorService` (`scripts/ui/services/mirror_service.gd`), `GraphService`, `GraphRepository`, `DropResolver`, `Node_`, `Edge`, `StrokeGroup`
- Produces: `BackendMirrorService` (`class_name BackendMirrorService extends MirrorService`) implementing:
  - `get_world() -> Dictionary`
  - `get_node(node_id: String) -> Dictionary`
  - `get_edges_of(node_id: String) -> Array[Dictionary]`
  - `get_provenance(node_id: String) -> Dictionary`
  - `get_categories() -> Array[String]`
  - `get_stroke_group(group_id: String) -> Dictionary`
  - `get_metaphor_palette() -> Array[String]`
  - `create_node_from_clarification(payload: Dictionary) -> Dictionary`
  - `rename_node(node_id: String, label: String) -> Dictionary`
  - `set_node_category(node_id: String, category: String) -> Dictionary`
  - `move_node(node_id: String, delta: Array) -> Dictionary`
  - `resize_node(node_id: String, delta: float) -> Dictionary`
  - `set_node_style(node_id: String, style: Dictionary) -> Dictionary`
  - `set_node_hidden(node_id: String, hidden: bool) -> Dictionary`
  - `remove_node(node_id: String) -> Dictionary`
  - `connect_nodes(from_id: String, to_id: String, relation: String) -> Dictionary`
  - `disconnect_edge(edge_id: String) -> Dictionary`
  - `set_bridge(node_id: String, on: bool, provenance: String) -> Dictionary`
  - `suggest_stroke_group(stroke: Dictionary, groups: Array, aspect: float) -> Dictionary`

- [ ] **Step 1: Write failing contract & edge-case tests in `tests/test_backend_mirror_service.gd`**

Write tests verifying:
- `create_node_from_clarification` rejects `choice == "skip"` (`error: "invalid_choice"`), handles `"just_drawing"` (`label: null`, `category: "just_drawing"`), `"unsure"` without words (`status: "unconfirmed"`, `category: "unknown"`), and preserves distinct meanings for identical shapes.
- `set_node_style(id, {"asset": "symbol:wall", "color": "#A9C2A0"})` sets `color_chosen = true`, and `set_node_style(id, {"asset": "drawing"})` restores the original stroke-group asset (`sculpture` / `shape:<id>` / `symbol:<id>` / `signpost`); invalid assets return `error: "invalid_asset"`.
- `move_node` rejects malformed `delta` (`invalid_delta`) and clamps position to `<= 2.6` on main island or `<= 7.0` when detached; `resize_node` clamps to `0.3..1.3`.
- `set_bridge` rejects non-detached nodes (`not_detached`) and records `bridge_to_main = true` + `bridge_provenance` on detached nodes.
- `connect_nodes` rejects self-loops and duplicates (`not_connected`); `remove_node` cascades to edges and pending suggestions.

- [ ] **Step 2: Run test to verify it fails**

Run: `godot --headless --path . --script res://tests/test_backend_mirror_service.gd`
Expected: FAIL because `BackendMirrorService` does not exist yet.

- [ ] **Step 3: Implement `BackendMirrorService` World Read/Write & `suggest_stroke_group` in `scripts/domain/backend_mirror_service.gd`**

- Store frontend-specific visual & provenance metadata (`asset`, `original_asset`, `color_chosen`, `position_3d`, `detached`, `bridge_to_main`, `placed_by`, `origin`, `user_words`, `status`, `bridge_provenance`, and full `stroke_group` payload `{"id", "strokes", "aspect"}`) in `Node_.extra_fields` / `StrokeGroup.extra_fields` so `GraphRepository` persists and reloads them losslessly.
- Use `PlaintextLocalBackend` (in-memory only for prototype/fixture mode, `EncryptedKeystoreBackend` when `use_encrypted_storage = true` / Android production).
- Implement `suggest_stroke_group(stroke, groups, aspect)` using pure bounding-box + aspect-ratio proximity (`GROUP_MARGIN = 0.05`) without touching speed or pressure.
- Emit `world_changed` on every successful graph/edge/bridge mutation.

- [ ] **Step 4: Run test to verify it passes**

Run: `godot --headless --path . --script res://tests/test_backend_mirror_service.gd`
Expected: PASS on all World Read/Write and grouping hint checks.

- [ ] **Step 5: Commit**

```bash
git add scripts/domain/backend_mirror_service.gd tests/test_backend_mirror_service.gd
git commit -m "feat(backend): implement BackendMirrorService world read/write and stroke grouping"
```

---

### Task 3: Implement Suggestions, Safety-Gated Explore Stories, Preferences, and Deletion

**Files:**
- Modify: `scripts/domain/backend_mirror_service.gd`
- Modify: `tests/test_backend_mirror_service.gd`

**Interfaces:**
- Consumes: `SafetyClassifier` (`content/safety_terms.json`), `HelpPathwayRepository` (`content/help_resources.json`), `PreferencesService`, `StoryValidator`, `content/scenarios/demo_story_kip.json`
- Produces:
  - `list_pending_suggestions() -> Array[Dictionary]`
  - `answer_suggestion(suggestion_id: String, answer: String) -> Dictionary`
  - `get_story_for(concern_id: String) -> Dictionary`
  - `get_outcome(story_id: String, branch_id: String) -> Dictionary`
  - `record_real_world_step(step_id: String) -> Dictionary`
  - `get_preferences() -> Dictionary`
  - `set_preference(key: String, value: Variant) -> Dictionary`
  - `delete_session() -> Dictionary`
  - `delete_all_data() -> Dictionary`
  - `reset_demo() -> void`

- [ ] **Step 1: Add failing tests for suggestions, acute-crisis Story gating, preferences, and deletion in `tests/test_backend_mirror_service.gd`**

Write tests verifying:
- `list_pending_suggestions()` stays separate from `get_world().edges`; `"no"` removes it (`status: "declined"`), `"later"` keeps it pending, `"yes"` creates node + confirmed edge (`provenance: "suggestion_accepted_by_user"`), invalid answer returns `invalid_answer`.
- `get_story_for(concern_id)` returns `{}` for unconfirmed nodes, `just_drawing` nodes, and confirmed nodes whose `label` or `user_words` match acute-crisis terms in `SafetyClassifier`; returns story with `version` as `int` for eligible confirmed concerns.
- `get_outcome(story_id, branch_id)` always includes `other_key`, returns `{}` for unknown IDs; `record_real_world_step` returns `{"ok": true}` without creating streaks/tracking.
- `set_preference` rejects unknown keys (`unknown_preference`); `delete_session()` removes only session-created nodes/edges; `delete_all_data()` clears all nodes, edges, suggestions, stroke groups, personal vocabulary, and persisted files/keys.

- [ ] **Step 2: Run test to verify it fails**

Run: `godot --headless --path . --script res://tests/test_backend_mirror_service.gd`
Expected: FAIL on unimplemented Explore/Suggestions/Preferences/Deletion assertions.

- [ ] **Step 3: Implement Suggestions, Safety-Gated Explore, Preferences, and Deletion in `scripts/domain/backend_mirror_service.gd`**

- Load `SafetyClassifier` (`content/safety_terms.json`) and `demo_story_kip.json` (plus `demo_fixture.json` when seeded for prototype/demo).
- Gate `get_story_for(concern_id)` with `SafetyClassifier.classify(label + " " + user_words)` so acute-crisis concerns return `{}` (fail-closed toward safety).
- Persist mutations via `GraphRepository` when persistence is enabled; implement `delete_all_data()` via `GraphRepository.delete_all_data(true)` + clearing in-memory suggestions, stroke groups, and personal vocabulary.

- [ ] **Step 4: Run test to verify it passes**

Run: `godot --headless --path . --script res://tests/test_backend_mirror_service.gd`
Expected: PASS on all checks.

- [ ] **Step 5: Commit**

```bash
git add scripts/domain/backend_mirror_service.gd tests/test_backend_mirror_service.gd
git commit -m "feat(backend): add suggestions, safety-gated explore, preferences, and deletion"
```

---

### Task 4: Wire `BackendMirrorService` into `DesignLab` and Run Full Contract + Scene Verification

**Files:**
- Modify: `scenes/design_lab/design_lab.gd:43-45`
- Modify: `scripts/ui/app_state.gd:43-45,62-64` (only if `reset_demo` needs to call `service.reset_demo()` cleanly via `has_method("reset_demo")`)
- Modify: `tests/run_tests.gd:20-21`

**Interfaces:**
- Consumes: `BackendMirrorService`
- Produces: Live `DesignLab` app wired to `BackendMirrorService` and full `tests/run_tests.gd` contract suite passing against `BackendMirrorService`.

- [ ] **Step 1: Point `tests/run_tests.gd` `make_service()` at `BackendMirrorService.new()`**

Update `make_service()` in `tests/run_tests.gd` to return `BackendMirrorService.new()` and run the full 47-check frontend + contract suite.

- [ ] **Step 2: Run `tests/run_tests.gd` against `BackendMirrorService`**

Run: `godot --headless --path . --script res://tests/run_tests.gd`
Expected: `RESULT 47/47 passed` (exit code 0). Fix any contract mismatch in `BackendMirrorService` if found.

- [ ] **Step 3: Wire `BackendMirrorService.new()` in `scenes/design_lab/design_lab.gd` (and `has_method("reset_demo")` in `scripts/ui/app_state.gd`)**

Replace `AppState.new(MockMirrorService.new())` with `AppState.new(BackendMirrorService.new())` in `scenes/design_lab/design_lab.gd`.

- [ ] **Step 4: Run live `design_lab.tscn` launch check and both test suites**

Run:
- `godot --headless --path . --script res://tests/run_tests.gd` → `RESULT 47/47 passed`
- `godot --headless --path . --script res://tests/test_backend_mirror_service.gd` → `PASS`
- Launch `res://scenes/design_lab/design_lab.tscn` → `0` runtime errors, `0` warnings.

- [ ] **Step 5: Commit**

```bash
git add scenes/design_lab/design_lab.gd scripts/ui/app_state.gd tests/run_tests.gd
git commit -m "feat(integration): wire BackendMirrorService into DesignLab and contract test suite"
```

---

## Self-Review

- **Spec coverage:** Covers every section of `docs/frontend-backend-contract.md` (World read/write, Suggestions, Drawing/Grouping hint, Explore story engine, Preferences, Session & Full Deletion, Error codes, Plain-data boundary) plus `SafetyClassifier` acute-crisis exclusion, `GraphRepository` atomic/encrypted persistence, and Android privacy configs.
- **Step scan:** Every step specifies exact file paths, method signatures, commands, and expected outputs with zero placeholders.
- **Type consistency:** `BackendMirrorService` extends `MirrorService` and matches every signature in `scripts/ui/services/mirror_service.gd` verbatim.
- **Review Focus:** All 5 high-risk failure modes (acute-crisis `get_story_for`, `delete_all_data` + fail-closed persistence, `"My drawing"` style restoration, malformed delta/style/bridge inputs, and `int` `version` + `other_key`) have explicit tests in Tasks 2–3.
