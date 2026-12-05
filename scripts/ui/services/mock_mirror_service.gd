class_name MockMirrorService
extends MirrorService
## In-memory mock of the backend for frontend development. Loads the synthetic fixture
## (content/scenarios/demo_fixture.json) and demo story; nothing is written to disk.
## Internally it uses the TEMP domain classes in scripts/domain/ (WorldGraph). Those are
## placeholders the backend owner will replace; the frontend never touches them directly.

const FIXTURE_PATH: String = "res://content/scenarios/demo_fixture.json"
const STORY_PATH: String = "res://content/scenarios/demo_story_kip.json"
const METAPHORS_PATH: String = "res://content/metaphors.json"
const GROUP_MARGIN: float = 0.05

var _graph: WorldGraph
var _story: Dictionary = {}
var _metaphors: Array[String] = []
var _prefs: Dictionary = {}
var _steps: Array[String] = []
var _personal_vocabulary: Array[String] = []


func _init() -> void:
	reset_demo()


## Dev-only: reload the synthetic fixture (used by the design lab Reset button).
func reset_demo() -> void:
	_graph = WorldGraph.new()
	_graph.load_json(FIXTURE_PATH)
	_graph.changed.connect(_on_graph_changed)
	_story = _read_json(STORY_PATH)
	var m := _read_json(METAPHORS_PATH)
	_metaphors.assign(m.get("items", []))
	_prefs = {"reduced_motion": false, "low_graphics": false, "hide_intense": false, "text_scale": 1.0, "personal_vocabulary_opt_in": false,
		"decorations": "light", "local_set": false, "music_box_sound": true, "privacy_seen": false}
	_prefs.merge(_graph.preferences, true)
	_steps.clear()
	_personal_vocabulary.clear()
	world_changed.emit()


func _on_graph_changed() -> void:
	world_changed.emit()


static func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("MockMirrorService: missing " + path)
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


func _ok(extra: Dictionary = {}) -> Dictionary:
	var d := {"ok": true}
	d.merge(extra)
	return d


func _err(code: String) -> Dictionary:
	return {"ok": false, "error": code}


static func _node_dict(n: WorldGraph.MindNode) -> Dictionary:
	return {
		"id": n.id,
		"stroke_group_id": n.stroke_group_id if n.stroke_group_id != "" else null,
		"label": n.label if n.has_label() else null,
		"category": n.category,
		"status": n.status,
		"source": n.source,
		"origin": n.origin,
		"user_words": n.user_words if n.user_words.strip_edges() != "" else null,
		"visual": {
			"asset": n.asset, "size": n.size, "color": "#" + n.color.to_html(false), "color_chosen": n.color_chosen,
			"position": [n.position.x, n.position.y, n.position.z],
			"detached": n.detached, "hidden": n.hidden,
			"bridge_to_main": n.bridge_to_main, "placed_by": n.placed_by,
		},
		"updated_at": n.updated_at,
	}


static func _edge_dict(e: WorldGraph.MindEdge) -> Dictionary:
	return {"id": e.id, "from": e.from_id, "to": e.to_id, "relation": e.relation, "status": e.status, "provenance": e.provenance}


func _node_result(id: String) -> Dictionary:
	var n := _graph.node(id)
	return _ok({"node": _node_dict(n)}) if n != null else _err("unknown_node")


# --- world (read) ---------------------------------------------------------------------------

func get_world() -> Dictionary:
	var nodes: Array = []
	for n: WorldGraph.MindNode in _graph.nodes:
		nodes.append(_node_dict(n))
	var edges: Array = []
	for e: WorldGraph.MindEdge in _graph.edges:
		edges.append(_edge_dict(e))
	return {
		"world": {"id": _graph.world_id, "seed": _graph.world_seed, "generator_version": _graph.generator_version},
		"nodes": nodes,
		"edges": edges,
	}


func get_node(node_id: String) -> Dictionary:
	var n := _graph.node(node_id)
	return _node_dict(n) if n != null else {}


func get_edges_of(node_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: WorldGraph.MindEdge in _graph.edges_of(node_id):
		out.append(_edge_dict(e))
	return out


func get_provenance(node_id: String) -> Dictionary:
	var n := _graph.node(node_id)
	if n == null:
		return {}
	return {
		"node_id": n.id, "user_words": n.user_words if n.user_words.strip_edges() != "" else null,
		"origin": n.origin, "category": n.category, "placed_by": n.placed_by, "asset": n.asset,
		"bridge_provenance": n.bridge_provenance if n.bridge_to_main else null,
	}


func get_categories() -> Array[String]:
	return WorldGraph.CATEGORIES.duplicate()


func get_metaphor_palette() -> Array[String]:
	return _metaphors.duplicate()


func get_stroke_group(group_id: String) -> Dictionary:
	for g: Dictionary in _graph.stroke_groups:
		if str(g.get("id", "")) == group_id:
			return g.duplicate(true)
	return {}


## "My drawing" for a node: what its own stroke group looks like (see ObjectShapes.asset_for_group).
func _drawing_asset(n: WorldGraph.MindNode) -> String:
	if n.origin == "text":
		return "signpost"
	var g := get_stroke_group(n.stroke_group_id) if n.stroke_group_id != "" else {}
	return ObjectShapes.asset_for_group(g) if not g.is_empty() else "mark"


# --- world (write) --------------------------------------------------------------------------

func create_node_from_clarification(payload: Dictionary) -> Dictionary:
	var choice := str(payload.get("choice", ""))
	if choice == "" or choice == "skip":
		return _err("invalid_choice")
	var n := WorldGraph.MindNode.new()
	n.id = _graph.new_id("n")
	n.label = str(payload.get("words", "")).strip_edges().left(80)
	n.user_words = n.label
	n.origin = "text" if str(payload.get("source", "")) == "text" else "drawing"
	n.source = "user" if n.has_label() else n.origin
	var group: Dictionary = payload.get("stroke_group", {})
	n.stroke_group_id = str(group.get("id", "")) if n.origin == "drawing" else ""
	if n.origin == "drawing" and not group.is_empty():
		_graph.stroke_groups.append(group.duplicate(true))
	n.created_this_session = true
	match choice:
		"unsure":
			n.category = "unknown"
			n.status = "confirmed" if n.has_label() else "unconfirmed"
		_:
			n.category = choice if WorldGraph.CATEGORIES.has(choice) else "custom"
			n.status = "confirmed"
	# How it shows: the user's own drawing by default, or what they explicitly chose ("show_as").
	# Never picked from the words, the category or anything inferred.
	n.asset = "signpost" if n.origin == "text" else (ObjectShapes.asset_for_group(group) if not group.is_empty() else "mark")
	var show_as := str(payload.get("show_as", ""))
	if show_as != "" and show_as != "drawing" and ObjectShapes.is_valid_asset(show_as):
		n.asset = show_as
	n.color = Color("#B8B4C8")
	var picked: Variant = ObjectShapes.picked_color(group) if n.origin == "drawing" else null
	if picked != null:
		n.color = picked
		n.color_chosen = true
	n.size = 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(n.id)
	var ang := rng.randf_range(0, TAU)
	n.position = Vector3(cos(ang) * 1.6, 0, sin(ang) * 1.6)
	if bool(_prefs.get("personal_vocabulary_opt_in", false)) and n.has_label():
		_personal_vocabulary.append(n.label)
	_graph.add_node(n)
	return _node_result(n.id)


func rename_node(node_id: String, label: String) -> Dictionary:
	_graph.rename(node_id, label)
	return _node_result(node_id)


func set_node_category(node_id: String, category: String) -> Dictionary:
	if not WorldGraph.CATEGORIES.has(category):
		return _err("invalid_category")
	_graph.set_category(node_id, category)
	return _node_result(node_id)


func move_node(node_id: String, delta: Array) -> Dictionary:
	if delta.size() != 3:
		return _err("invalid_delta")
	_graph.move_by(node_id, Vector3(float(delta[0]), float(delta[1]), float(delta[2])))
	return _node_result(node_id)


func resize_node(node_id: String, delta: float) -> Dictionary:
	_graph.resize_by(node_id, delta)
	return _node_result(node_id)


func set_node_style(node_id: String, style: Dictionary) -> Dictionary:
	if style.has("asset"):
		var asset := str(style.asset)
		if asset == "drawing":  # "My drawing": restore from the kept stroke group
			var n := _graph.node(node_id)
			if n == null:
				return _err("unknown_node")
			asset = _drawing_asset(n)
		if not ObjectShapes.is_valid_asset(asset):
			return _err("invalid_asset")
		_graph.set_asset(node_id, asset)
	if style.has("color"):
		_graph.set_color(node_id, Color.from_string(str(style.color), Color("#B8B4C8")))
	return _node_result(node_id)


func set_node_hidden(node_id: String, hidden: bool) -> Dictionary:
	_graph.set_hidden(node_id, hidden)
	return _node_result(node_id)


func remove_node(node_id: String) -> Dictionary:
	if _graph.node(node_id) == null:
		return _err("unknown_node")
	var removed: Array = []
	for e: WorldGraph.MindEdge in _graph.edges_of(node_id):
		removed.append(e.id)
	_graph.remove_node(node_id)
	return _ok({"removed_edges": removed})


func connect_nodes(from_id: String, to_id: String, relation: String) -> Dictionary:
	var before := _graph.edges.size()
	_graph.connect_nodes(from_id, to_id, relation, "user")
	if _graph.edges.size() == before:
		return _err("not_connected")
	return _ok({"edge": _edge_dict(_graph.edges[_graph.edges.size() - 1])})


func disconnect_edge(edge_id: String) -> Dictionary:
	_graph.disconnect_edge(edge_id)
	return _ok()


func set_bridge(node_id: String, on: bool, provenance: String) -> Dictionary:
	var n := _graph.node(node_id)
	if n == null or not n.detached:
		return _err("not_detached")
	_graph.set_bridge(node_id, on, provenance)
	return _node_result(node_id)


# --- suggestions ----------------------------------------------------------------------------

func list_pending_suggestions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: Dictionary in _graph.pending_suggestions():
		out.append(s.duplicate(true))
	return out


func answer_suggestion(suggestion_id: String, answer: String) -> Dictionary:
	if not ["yes", "no", "later"].has(answer):
		return _err("invalid_answer")
	var label := ""
	for s: Dictionary in _graph.suggestions:
		if str(s.get("id", "")) == suggestion_id:
			label = str(s.get("to_label", ""))
	if label == "":
		return _err("unknown_suggestion")
	var edges_before := _graph.edges.size()
	_graph.answer_suggestion(suggestion_id, answer, label)
	var result := _ok({"status": {"yes": "accepted", "no": "declined", "later": "pending"}[answer]})
	if answer == "yes" and _graph.edges.size() > edges_before:
		var e := _graph.edges[_graph.edges.size() - 1]
		result["edge"] = _edge_dict(e)
		result["node"] = _node_dict(_graph.node(e.to_id))
	return result


# --- drawing / interpretation ---------------------------------------------------------------

## TEMP heuristic (bounding-box proximity), backend/interpretation owner to replace.
func suggest_stroke_group(stroke: Dictionary, groups: Array, aspect: float) -> Dictionary:
	if str(stroke.get("stamp", "")) != "":
		return {"group_id": -1}
	var pts: Array = stroke.get("points", [])
	if pts.is_empty():
		return {"group_id": -1}
	var r := Rect2(Vector2(float(pts[0][0]), float(pts[0][1])), Vector2.ZERO)
	for p: Array in pts:
		r = r.expand(Vector2(float(p[0]), float(p[1])))
	r = r.grow(GROUP_MARGIN)
	for g: Dictionary in groups:
		var b: Array = g.get("bounds", [0, 0, 0, 0])
		var gr := Rect2(float(b[0]), float(b[1]), float(b[2]), float(b[3])).grow(GROUP_MARGIN)
		if gr.intersects(r):
			return {"group_id": int(g.get("id", -1))}
	return {"group_id": -1}


# --- explore --------------------------------------------------------------------------------

func get_story_for(concern_id: String) -> Dictionary:
	var n := _graph.node(concern_id)
	if n == null or n.status != "confirmed":
		return {}
	var eligible: Array = _story.get("eligible_concerns", [])
	if not eligible.has(concern_id):
		return {}
	var out := {}
	for k: String in ["id", "version", "reviewed_status", "title_key", "character_key", "setup_key"]:
		out[k] = _story.get(k)
	out["branches"] = (_story.get("branches", []) as Array).duplicate(true)
	return out


func get_outcome(story_id: String, branch_id: String) -> Dictionary:
	if story_id != str(_story.get("id", "")):
		return {}
	var outcomes: Dictionary = _story.get("outcomes", {})
	if not outcomes.has(branch_id):
		return {}
	var o: Dictionary = (outcomes[branch_id] as Dictionary).duplicate(true)
	o["story_id"] = story_id
	o["branch_id"] = branch_id
	o["steps"] = (_story.get("steps", []) as Array).duplicate(true)
	return o


func record_real_world_step(step_id: String) -> Dictionary:
	_steps.append(step_id)
	return _ok()


# --- preferences / deletion -----------------------------------------------------------------

func get_preferences() -> Dictionary:
	return _prefs.duplicate()


func set_preference(key: String, value: Variant) -> Dictionary:
	if not _prefs.has(key):
		return _err("unknown_preference")
	_prefs[key] = value
	return _ok()


func delete_session() -> Dictionary:
	_graph.delete_session()
	_steps.clear()
	return _ok({"scope": "session"})


func delete_all_data() -> Dictionary:
	_graph.delete_all()
	_steps.clear()
	_personal_vocabulary.clear()
	return _ok({"scope": "all"})
