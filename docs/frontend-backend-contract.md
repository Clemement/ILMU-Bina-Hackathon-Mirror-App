# Frontend ↔ backend contract (`MirrorService`)

Status: v0, 2026-12-04. Frontend-owned draft for the backend owner to confirm or amend.

- Interface: `scripts/ui/services/mirror_service.gd`. It is abstract: every method reports an error with `not_implemented` until it is overridden.
- Mock: `scripts/ui/services/mock_mirror_service.gd`. It loads `content/scenarios/demo_fixture.json` and `content/scenarios/demo_story_kip.json` in memory and writes nothing to disk.
- Wiring: `scenes/design_lab/design_lab.gd` builds `AppState.new(MockMirrorService.new())`. Swap in the real implementation there.

## Ownership

| Area | Owner |
|---|---|
| `scripts/ui/**` (screens, diorama view, canvas widget + stroke buffer, themes, service interface + mock), `scenes/**`, `content/locales/**` | Frontend |
| `scripts/domain/**`, `scripts/interpretation/**`, `scripts/persistence/**`, story engine logic | Backend |

`scripts/domain/world_graph.gd` and `scripts/domain/canvas_model.gd` were written during the design lab. They are marked **"TEMP, backend owner to replace"**:
- `WorldGraph` is used only inside `MockMirrorService`.
- `CanvasModel` is no longer referenced. The frontend stroke buffer is now `scripts/ui/canvas_buffer.gd`.
- No UI file references either class. Check with `grep -rn "WorldGraph\|CanvasModel" scripts/ui scenes`; the only hits should be in the mock.

## Rules both sides rely on

1. **Plain data only.** Values crossing the boundary are `Dictionary`, `Array`, `String`, `int`, `float`, `bool` or `null`. No engine objects, no executable content.
2. **Mutation results.** Every mutation returns `{"ok": true, ...}` or `{"ok": false, "error": "<code>"}`. The UI shows a neutral "Something didn't work. Nothing was changed." on failure, so a failed call must change nothing.
3. **`world_changed` signal.** The backend emits it after any change to nodes, edges, suggestions or bridges. The diorama rebuilds from `get_world()` on that signal.
4. **Only confirmed edges.** Only confirmed edges appear in `get_world().edges` or `get_edges_of()`. Suggestions stay in `list_pending_suggestions()` and are never drawn.
5. **No inferred meaning.** The backend never invents a label, category, colour/size meaning or link from drawing geometry. Unlabeled groups come back as `label: null`, `category: "unknown"`, `status: "unconfirmed"`, and `asset` is what the user made (`"sculpture"` for pen strokes), never something picked from meaning.
6. **User text is data.** Labels, words and story text are displayed as-is and never interpreted as instructions or markup.
7. **Localised text uses keys.** User-facing story text is currently passed as `*_key` locale keys that the frontend resolves with `Loc.t()`. See open question 1.
8. **Synchronous calls.** Calls are synchronous in v0. If persistence needs async, keep the method signatures and emit `world_changed` when done. We'll add a loading state then.

### Shared shapes

**Node**:

```json
{
  "id": "n3", "stroke_group_id": "g3", "label": "Exam pressure", "category": "situation",
  "status": "confirmed", "source": "user", "origin": "drawing", "user_words": "Exam pressure",
  "visual": {"asset": "symbol:rock", "size": 0.5, "color": "#a79ab8", "position": [1.5, 0.0, -0.5],
             "detached": false, "hidden": false, "bridge_to_main": false, "placed_by": "generator"},
  "updated_at": "2026-12-04T00:00:00Z"
}
```

Field values:

| Field | Values |
|---|---|
| `label`, `user_words`, `stroke_group_id` | may be `null` |
| `category` | one of `get_categories()` |
| `status` | `confirmed` or `unconfirmed` |
| `origin` | `drawing`, `text`, `symbol`, `suggestion` or `user` (drives the provenance overlay) |
| `placed_by` | `user` or `generator` |
| `visual.asset` | `sculpture` (the user's own drawing), `shape:<star\|rectangle\|circle>`, `symbol:<one of get_metaphor_palette()>`, `mark` (neutral pastel pebble) or `signpost` (typed words). Older payloads with a bare symbol name or `abstract_mark` are read as `symbol:<name>` / `mark` |
| `visual.color_chosen` | `true` once the user picked a colour (on the canvas or in Style); otherwise shapes and symbols use a neutral pastel |
| `visual.size` | 0.3–1.3 |
| `visual.position` | world units. The main island radius is about 2.6. Detached nodes can be up to 7 from the centre. |

**Edge**: `{"id": "e102", "from": "n3", "to": "n4", "relation": "related_to", "status": "confirmed", "provenance": "user"}`

**Stroke** (from the canvas; coordinates normalised 0–1 per axis, `t_ms` monotonic and relative to the stroke start):

```json
{"points": [[0.4, 0.4], [0.45, 0.42]], "t_ms": [0.0, 16.0], "color": "#2b2b33", "width": 0.013, "pressure": null, "stamp": "", "size": [0, 0]}
```

`stamp` is `star`, `rectangle`, `circle` or a palette id (`rock` … `anchor`) when the user placed one instead of drawing (then there is one point, the centre, `size` is the box as `[w, h]` normalised per axis, and `width` is the line width). Shapes and symbols carry no preset meaning. `pressure` is `null` unless genuinely supported.

The examples below are real output of `tests/dump_contract_examples.gd` against the mock. Floats are rounded here for readability; the mock returns float32 noise like `4.40000009536743`.

## World (read)

### `get_world() -> Dictionary`

```json
{
  "world": {"id": "w-demo", "seed": 42, "generator_version": 1},
  "nodes": [
    {"id": "n1", "stroke_group_id": "g1", "label": "Left out of weekend plans", "category": "situation", "status": "confirmed",
     "source": "user", "origin": "drawing", "user_words": "Left out of weekend plans",
     "visual": {"asset": "symbol:island", "size": 0.35, "color": "#b9c7a8", "position": [4.4, -0.35, 1.7], "detached": true,
                "hidden": false, "bridge_to_main": false, "placed_by": "user"}, "updated_at": "2026-12-04T00:00:00Z"},
    {"id": "n4", "stroke_group_id": "g4", "label": null, "category": "unknown", "status": "unconfirmed",
     "source": "drawing", "origin": "drawing", "user_words": null,
     "visual": {"asset": "sculpture", "size": 0.4, "color": "#b8b4c8", "position": [-1.5, 0.0, 1.2], "detached": false,
                "hidden": false, "bridge_to_main": false, "placed_by": "generator"}, "updated_at": "2026-12-04T00:00:00Z"}
  ],
  "edges": []
}
```

(Abridged here to n1 and n4. The fixture also contains n2 "Lonely" and n3 "Exam pressure".)

- Hidden nodes **are** included, with `visual.hidden: true`. The 3D view skips them and the list view shows them.
- `world.seed` drives the deterministic island geometry, so keep it stable per world.

### `get_node(node_id) -> Dictionary`

Returns the node shape above, or `{}` if the id is unknown.

### `get_edges_of(node_id) -> Array[Dictionary]`

```json
[{"id": "e102", "from": "n3", "to": "n4", "relation": "related_to", "status": "confirmed", "provenance": "user"}]
```

### `get_provenance(node_id) -> Dictionary`

```json
{"node_id": "n1", "user_words": "Left out of weekend plans", "origin": "drawing", "category": "situation",
 "placed_by": "user", "asset": "symbol:island", "bridge_provenance": null}
```

After a bridge is added, `bridge_provenance` is a string such as `"explore:kip_weekend:ask"`. Unknown id returns `{}`.

### `get_categories() -> Array[String]`

```json
["situation", "thought", "feeling", "body", "behaviour", "just_drawing", "unknown", "custom"]
```

### `get_stroke_group(group_id) -> Dictionary`

The stroke group a drawn node came from, exactly as it was sent in `create_node_from_clarification` (`{"id", "strokes", "aspect"}`), or `{}`. The renderer builds the drawing sculpture from it, so the backend must keep it for as long as the node exists. Stroke data stays on the device.

### `get_metaphor_palette() -> Array[String]`

```json
["rock", "cloud", "tangled_line", "wall", "container", "island", "bridge", "path", "loop", "plant", "door", "anchor"]
```

These are shape ids only. No meanings are attached, and the frontend never shows one.

## World (write)

All of these return `{"ok": true, "node": <node>}` unless noted otherwise.

### `create_node_from_clarification(payload) -> Dictionary`

Request (drawing):

```json
{"source": "drawing", "choice": "feeling", "words": "Tired",
 "stroke_group": {"id": "g2", "strokes": [{"points": [[0.4, 0.4], [0.45, 0.42]], "t_ms": [0.0, 16.0], "color": "#2b2b33", "width": 0.013, "pressure": null, "stamp": "", "size": [0, 0], "text": "", "picked": false}], "aspect": 0.46},
 "show_as": "drawing"}
```

`show_as` is the user's explicit "Show it as" choice in Clarify: `"drawing"` (default, keep what they made), `"symbol:<id>"` or `"mark"`. Never derived from the words or the category. A stroke with `"stamp": "note"` is a typed "Aa" note; its `text` is shown only in Focus. `picked` says the user chose that stroke's colour.

Request (text): `{"source": "text", "choice": "unsure", "words": "", "text": "<what the user typed>"}`

`choice` is one of:
- `situation`, `thought`, `feeling`, `body`, `behaviour`: the category
- `just_drawing`
- `unsure`
- `custom`: the user's own label is in `words`

The frontend never sends `skip`. Skipping just navigates away.

Response:

```json
{"ok": true, "node": {"id": "n101", "stroke_group_id": "g2", "label": "Tired", "category": "feeling", "status": "confirmed",
  "source": "user", "origin": "drawing", "user_words": "Tired",
  "visual": {"asset": "sculpture", "size": 0.5, "color": "#b8b4c8", "color_chosen": false, "position": [-1.6, 0.0, -0.08],
             "detached": false, "hidden": false, "bridge_to_main": false, "placed_by": "generator"},
  "updated_at": "2026-12-04T15:08:51Z"}}
```

Mock behaviour the UI expects:

| Request | Resulting node |
|---|---|
| `unsure` with no words | `category: "unknown"`, `status: "unconfirmed"` |
| `just_drawing` | `category: "just_drawing"`, `label: null` |
| pen strokes | `asset: "sculpture"`: the strokes themselves in 3D, in their own colours |
| one placed shape or symbol | `shape:<id>` / `symbol:<id>`, in the picked colour if the user picked one |
| one typed note | `signpost` |
| `show_as` set | that asset; the stroke group is still kept so "My drawing" can be restored |

Error: `{"ok": false, "error": "invalid_choice"}`.

### `rename_node(node_id, label)`

```json
{"ok": true, "node": {"id": "n4", "label": "Racing thoughts", "user_words": "Racing thoughts", "status": "confirmed", "...": "..."}}
```

Naming an unconfirmed node confirms it.

### `set_node_category(node_id, category)`

Returns `{"ok": true, "node": {..., "category": "thought"}}`. An unknown category returns `{"ok": false, "error": "invalid_category"}`.

### `move_node(node_id, delta: [dx, dy, dz])`

Returns `{"ok": true, "node": {..., "visual": {..., "position": [1.85, 0.0, -0.5], "placed_by": "user"}}}`.
- The backend clamps the result to bounds.
- The UI sends steps of 0.35.
- A bad delta returns `invalid_delta`.

### `resize_node(node_id, delta: float)`

Returns `{"ok": true, "node": {..., "visual": {..., "size": 0.6}}}`. Size is clamped to 0.3–1.3. Size is appearance only, never severity.

### `set_node_style(node_id, style)`

`style` is any of `{"asset": "symbol:wall", "color": "#A9C2A0"}`.
- `asset: "drawing"` restores "My drawing": the asset the node's kept stroke group gives (`sculpture`, `shape:<id>`, `symbol:<id>` or `signpost`).
- Returns `{"ok": true, "node": {..., "visual": {..., "asset": "symbol:wall", "color": "#a9c2a0", "color_chosen": true}}}`.
- An unknown asset returns `invalid_asset`.
- The renderer clamps colours to a readable range on its side, so the backend should store the user's colour unchanged.

### `set_node_hidden(node_id, hidden: bool)`

Returns `{"ok": true, "node": {..., "visual": {..., "hidden": true}}}`.

### `remove_node(node_id)`

```json
{"ok": true, "removed_edges": ["e104"]}
```

Also removes that node's pending suggestions. An unknown id returns `unknown_node`.

### `connect_nodes(from_id, to_id, relation)`

```json
{"ok": true, "edge": {"id": "e102", "from": "n3", "to": "n4", "relation": "related_to", "status": "confirmed", "provenance": "user"}}
```

It is only called after an explicit user tap. A duplicate or self link returns `{"ok": false, "error": "not_connected"}`.

### `disconnect_edge(edge_id)`

Returns `{"ok": true}`.

### `set_bridge(node_id, on: bool, provenance: String)`

Request: `("n1", true, "explore:kip_weekend:ask")`. Response: `{"ok": true, "node": {..., "visual": {..., "bridge_to_main": true}}}`.

This is called only when the user taps "Add a bridge" after a story. The story's own bridge is visual-only and never calls this. A node that is not detached returns `{"ok": false, "error": "not_detached"}`.

## Suggestions (kept apart from the graph)

### `list_pending_suggestions() -> Array[Dictionary]`

```json
[{"id": "s1", "from": "n3", "to_label": "family expectations", "to_label_key": "suggestion.family_expectations",
  "relation": "related_to", "status": "pending", "source": "rule_prompt"}]
```

### `answer_suggestion(suggestion_id, answer)`

`answer` is `"yes"`, `"no"` or `"later"`.

| Answer | Response |
|---|---|
| `no` | `{"ok": true, "status": "declined"}`. Nothing else changes, and the suggestion is not offered again. |
| `later` | `{"ok": true, "status": "pending"}` |
| `yes` | the response below |

```json
{"ok": true, "status": "accepted",
 "edge": {"id": "e104", "from": "n3", "to": "n103", "relation": "related_to", "status": "confirmed", "provenance": "suggestion_accepted_by_user"},
 "node": {"id": "n103", "stroke_group_id": null, "label": "family expectations", "category": "unknown", "status": "confirmed",
          "source": "user", "origin": "suggestion", "user_words": "family expectations", "visual": {"asset": "mark", "...": "..."}}}
```

Errors: `invalid_answer`, `unknown_suggestion`.

## Drawing / interpretation

### `suggest_stroke_group(stroke, groups, aspect) -> Dictionary`

The frontend stroke buffer (`CanvasBuffer`) calls this when a stroke finishes. Request:

```json
stroke: {"points": [[0.12, 0.52], [0.14, 0.56]], "t_ms": [0, 16], "color": "#2B2B33", "width": 0.013, "pressure": null, "stamp": "", "size": [0, 0]}
groups: [{"id": 2, "bounds": [0.1, 0.5, 0.05, 0.05]}]   // [x, y, w, h], normalised
aspect: 1.6                                              // canvas height / width
```

Response: `{"group_id": 2}`, or `{"group_id": -1}` to start a new group.

- It is a hint only. The user can group or ungroup with the lasso afterwards (such groups are not offered again as join targets); that correction stays on the frontend and is sent as the final `stroke_group` in `create_node_from_clarification`.
- It must use geometry only: never speed or pressure for meaning.
- The mock uses a TEMP bounding-box proximity heuristic.

## Explore (story engine)

### `get_story_for(concern_id) -> Dictionary`

Returns a story only for a **confirmed** concern that is eligible. Otherwise returns `{}`, and the UI shows "No story is available for this yet."

```json
{"id": "kip_weekend", "version": 1, "reviewed_status": "unreviewed_demo",
 "title_key": "explore.title", "character_key": "explore.character", "setup_key": "explore.setup",
 "branches": [
   {"id": "pause", "title_key": "branch.pause_title", "help_key": "branch.pause_help", "cost_key": "branch.pause_cost"},
   {"id": "ask", "title_key": "branch.ask_title", "help_key": "branch.ask_help", "cost_key": "branch.ask_cost"},
   {"id": "trusted", "title_key": "branch.trusted_title", "help_key": "branch.trusted_help", "cost_key": "branch.trusted_cost"}]}
```

- Any `reviewed_status` other than `"reviewed"` shows the "prototype content, not reviewed yet" banner.
- The mock currently returns `version` as `1.0`, because JSON parsing gives a float. Please return an int.

### `get_outcome(story_id, branch_id) -> Dictionary`

```json
{"story_id": "kip_weekend", "branch_id": "ask", "vignette": "ask", "text_key": "outcome.ask_text", "other_key": "outcome.ask_other",
 "offers_bridge": true,
 "steps": [{"id": "write", "label_key": "outcome.step_write"}, {"id": "message", "label_key": "outcome.step_message"},
           {"id": "trusted_adult", "label_key": "outcome.step_trusted_adult"}, {"id": "rest", "label_key": "outcome.step_rest"}]}
```

- `vignette` selects the 3D animation on the frontend story stage. Supported values are `pause`, `ask` and `trusted`; anything else shows text only.
- `other_key` must always be present: every outcome shows an alternative ("it could go differently").
- Unknown ids return `{}`.

### `record_real_world_step(step_id)`

Returns `{"ok": true}`. No reminders, tracking or streaks.

## Preferences and deletion

### `get_preferences() -> Dictionary`

```json
{"reduced_motion": false, "low_graphics": false, "hide_intense": false, "text_scale": 1.0, "personal_vocabulary_opt_in": false,
 "decorations": "light", "local_set": false, "music_box_sound": true, "privacy_seen": false}
```

`decorations` is `"none"`, `"light"` (default) or `"cozy"`; `local_set` adds the frangipani, banana, hibiscus and paper-lantern props. Both are purely visual. The frontend generates decor from the world seed; the backend only stores these values. `music_box_sound` mutes the island's carousel music box (it still turns when tapped); the music box itself is decor, never a world node, and is never stored. `privacy_seen` records only that the first-run "Before you start" sheet was shown.

### `set_preference(key, value)`

Returns `{"ok": true}`. An unknown key returns `unknown_preference`.

The frontend keeps its own copy for rendering. A demo reset re-applies the frontend's comfort settings, so resetting data never flips accessibility options.

### `delete_session()`

Returns `{"ok": true, "scope": "session"}`. It removes nodes created in this session and their edges. The fixture or earlier nodes stay. The frontend also clears its stroke buffer and typed text.

### `delete_all_data()`

Returns `{"ok": true, "scope": "all"}`. It removes all nodes, edges, suggestions, stroke groups and personal vocabulary. The real implementation must also cover persisted files, backups and temp files (agent.md section 9).

## Open questions for the backend owner

1. **Story text.** Should story and suggestion text stay as locale keys (frontend translates), or should the backend return already-localised strings per agent.md's story `locale` field? The UI supports keys today, and `to_label` or plain strings as a fallback.
2. **Accepted suggestion label language.** On "yes", the mock creates the new node with the backend's English `to_label`, even when the UI showed a translated string.
3. **Placement.** Initial positions for new nodes are currently decided by the mock. Confirm whether this belongs to the backend (generation/placement) or to the frontend view layer.
4. **Async persistence.** Do we need async calls, and what should the UI show while saving?
5. **Error codes.** Codes used so far: `invalid_choice`, `invalid_category`, `invalid_delta`, `invalid_asset`, `unknown_node`, `not_connected`, `not_detached`, `invalid_answer`, `unknown_suggestion`, `unknown_preference`, `not_implemented`.

## Checking an implementation

Point `make_service()` in `tests/run_tests.gd` at your class and run:

```powershell
& $GODOT --headless --path . --script res://tests/run_tests.gd
```

The contract section passes against the mock today (47/47 checks overall, as of 2026-12-04).
