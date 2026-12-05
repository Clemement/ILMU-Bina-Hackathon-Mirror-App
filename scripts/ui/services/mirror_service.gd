class_name MirrorService
extends RefCounted
## Frontend <-> backend boundary. Screens, the diorama and the canvas talk ONLY to this interface.
## Everything crossing it is plain data (Dictionary / Array / String / bool / int / float) shaped
## like the agent.md section 7 JSON, so the backend owner can replace the implementation freely.
## Full payload examples: docs/frontend-backend-contract.md.
##
## Conventions
## - Node payload: {"id","stroke_group_id","label"(String or null),"category","status","source",
##   "origin","user_words"(String or null),"visual":{"asset","size","color":"#RRGGBB","color_chosen",
##   "position":[x,y,z],"detached","hidden","bridge_to_main","placed_by"},"updated_at"}
## - visual.asset: "sculpture" (the user's drawing, default for pen strokes) | "shape:<star|rectangle|circle>"
##   | "symbol:<metaphor id>" | "mark" (neutral pebble) | "signpost" (typed words). Never chosen from meaning.
## - Edge payload: {"id","from","to","relation","status","provenance"} (confirmed only)
## - Mutations return {"ok": bool, ...}; on failure {"ok": false, "error": "<code>"}.
## - All calls are synchronous for now. A real backend may emit world_changed after async work.

## Emitted after any change to nodes, edges, suggestions or the bridge record.
signal world_changed

const NOT_IMPLEMENTED: String = "not_implemented"


func _todo(method: String) -> Dictionary:
	push_error("MirrorService.%s is not implemented by %s" % [method, get_script().resource_path])
	return {"ok": false, "error": NOT_IMPLEMENTED}


# --- world (read) --------------------------------------------------------------------------

## {"world": {"id","seed","generator_version"}, "nodes": [node...], "edges": [edge...]}
func get_world() -> Dictionary:
	return _todo("get_world")


## Node payload, or {} if unknown.
func get_node(_node_id: String) -> Dictionary:
	return _todo("get_node")


## Confirmed edges touching a node.
func get_edges_of(_node_id: String) -> Array[Dictionary]:
	_todo("get_edges_of")
	return []


## {"node_id","user_words","origin","category","placed_by","asset","bridge_provenance"}
func get_provenance(_node_id: String) -> Dictionary:
	return _todo("get_provenance")


## Allowed category ids for the clarify sheet / Type editor.
func get_categories() -> Array[String]:
	_todo("get_categories")
	return []


## The kept stroke group {"id","strokes":[stroke...],"aspect"} behind a node, or {}. Used to build
## "My drawing" and to restore it after another look was chosen.
func get_stroke_group(_group_id: String) -> Dictionary:
	return _todo("get_stroke_group")


## Optional metaphor shape ids (no meanings attached).
func get_metaphor_palette() -> Array[String]:
	_todo("get_metaphor_palette")
	return []


# --- world (write) -------------------------------------------------------------------------

## payload: {"source": "drawing"|"text", "choice": <clarify option>, "words": String,
##           "text": String (source=text), "stroke_group": {"id", "strokes": [stroke...], "aspect"} (source=drawing),
##           "show_as": "" | "drawing" | "symbol:<id>" | "mark" (optional, the user's explicit choice)}
## -> {"ok", "node": node}   Choice "skip" must not be sent (the frontend simply navigates away).
func create_node_from_clarification(_payload: Dictionary) -> Dictionary:
	return _todo("create_node_from_clarification")


func rename_node(_node_id: String, _label: String) -> Dictionary:
	return _todo("rename_node")


func set_node_category(_node_id: String, _category: String) -> Dictionary:
	return _todo("set_node_category")


## delta: [dx, dy, dz] in world units. Backend clamps to placement bounds.
func move_node(_node_id: String, _delta: Array) -> Dictionary:
	return _todo("move_node")


func resize_node(_node_id: String, _delta: float) -> Dictionary:
	return _todo("resize_node")


## style: any of {"asset": String, "color": "#RRGGBB"}. asset "drawing" restores "My drawing" from the
## node's kept stroke group; a colour set here becomes color_chosen.
func set_node_style(_node_id: String, _style: Dictionary) -> Dictionary:
	return _todo("set_node_style")


func set_node_hidden(_node_id: String, _hidden: bool) -> Dictionary:
	return _todo("set_node_hidden")


## Removes the node, its edges and its pending suggestions. -> {"ok", "removed_edges": [ids]}
func remove_node(_node_id: String) -> Dictionary:
	return _todo("remove_node")


## Only called after explicit user action. -> {"ok", "edge": edge}
func connect_nodes(_from_id: String, _to_id: String, _relation: String) -> Dictionary:
	return _todo("connect_nodes")


func disconnect_edge(_edge_id: String) -> Dictionary:
	return _todo("disconnect_edge")


## Real-world bridge to a detached node. Only after the user taps "Add a bridge".
func set_bridge(_node_id: String, _on: bool, _provenance: String) -> Dictionary:
	return _todo("set_bridge")


# --- suggestions (separate from the confirmed graph) ---------------------------------------

## [{"id","from","to_label","to_label_key"?, "relation","status":"pending"}]
func list_pending_suggestions() -> Array[Dictionary]:
	_todo("list_pending_suggestions")
	return []


## answer: "yes" | "no" | "later". -> {"ok","status", "node"? , "edge"?}
func answer_suggestion(_suggestion_id: String, _answer: String) -> Dictionary:
	return _todo("answer_suggestion")


# --- drawing / interpretation ---------------------------------------------------------------

## Automatic grouping hint for a newly finished stroke. The user can always merge/split after.
## stroke: {"points": [[x,y]...], "t_ms": [...], "color", "width", "stamp"}
## groups: [{"id": int, "bounds": [x, y, w, h]}]   (normalized canvas coords)
## -> {"group_id": int}  (an existing id, or -1 for "start a new group")
func suggest_stroke_group(_stroke: Dictionary, _groups: Array, _aspect: float) -> Dictionary:
	return _todo("suggest_stroke_group")


# --- explore (story engine) -----------------------------------------------------------------

## Story offered for a confirmed concern, or {} if none is eligible.
## {"id","version","reviewed_status","title_key","character_key","setup_key",
##  "branches": [{"id","title_key","help_key","cost_key"}]}
func get_story_for(_concern_id: String) -> Dictionary:
	return _todo("get_story_for")


## {"story_id","branch_id","vignette": "pause"|"ask"|"trusted","text_key","other_key",
##  "offers_bridge": bool, "steps": [{"id","label_key"}]}
func get_outcome(_story_id: String, _branch_id: String) -> Dictionary:
	return _todo("get_outcome")


## Optional real-world step chosen by the user. -> {"ok"}
func record_real_world_step(_step_id: String) -> Dictionary:
	return _todo("record_real_world_step")


# --- preferences / deletion ----------------------------------------------------------------

## {"reduced_motion","low_graphics","hide_intense","text_scale","personal_vocabulary_opt_in",
##  "decorations" ("none" | "light" | "cozy", default "light"), "local_set" (bool, default false),
##  "music_box_sound" (bool, default true), "privacy_seen" (bool, default false: first-run sheet not yet shown)}
func get_preferences() -> Dictionary:
	return _todo("get_preferences")


func set_preference(_key: String, _value: Variant) -> Dictionary:
	return _todo("set_preference")


## Removes everything created in this session. -> {"ok","scope":"session"}
func delete_session() -> Dictionary:
	return _todo("delete_session")


## Removes all nodes, edges, suggestions, stroke groups and personal vocabulary. -> {"ok","scope":"all"}
func delete_all_data() -> Dictionary:
	return _todo("delete_all_data")
