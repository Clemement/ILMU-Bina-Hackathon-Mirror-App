class_name BackendMirrorService
extends MirrorService

const GraphScript := preload("res://scripts/domain/graph_model.gd")
const NodeScript := preload("res://scripts/domain/node_model.gd")
const EdgeScript := preload("res://scripts/domain/edge_model.gd")
const StrokeGroupScript := preload("res://scripts/domain/stroke_group_model.gd")
const GraphServiceScript := preload("res://scripts/domain/graph_service.gd")
const ResultScript := preload("res://scripts/domain/result.gd")
const StorageBackendScript := preload("res://scripts/persistence/storage_backend.gd")
const PlaintextBackendScript := preload("res://scripts/persistence/plaintext_local_backend.gd")
const EncryptedBackendScript := preload("res://scripts/persistence/encrypted_keystore_backend.gd")
const AndroidKeystoreBridgeScript := preload("res://scripts/persistence/android_keystore_bridge.gd")
const GraphRepositoryScript := preload("res://scripts/persistence/graph_repository.gd")
const ObjectShapesScript := preload("res://scripts/generation/object_shapes.gd")
const IslandGeneratorScript := preload("res://scripts/generation/island_generator.gd")
const SafetyClassifierScript := preload("res://scripts/safety/safety_classifier.gd")
const HelpPathwayRepoScript := preload("res://scripts/safety/help_pathway_repository.gd")

const FIXTURE_PATH: String = "res://content/scenarios/demo_fixture.json"
const STORY_PATH: String = "res://content/scenarios/demo_story_kip.json"
const METAPHORS_PATH: String = "res://content/metaphors.json"
const DEFAULT_PREFS: Dictionary = {
	"reduced_motion": false,
	"low_graphics": false,
	"hide_intense": false,
	"text_scale": 1.0,
	"personal_vocabulary_opt_in": false,
	"decorations": "light",
	"local_set": false,
	"music_box_sound": true,
	"privacy_seen": false,
}
const CATEGORIES: Array[String] = [
	"situation",
	"thought",
	"feeling",
	"body",
	"behaviour",
	"just_drawing",
	"unknown",
	"custom",
]
const MAIN_RADIUS: float = 2.6
const DETACHED_RADIUS: float = 7.0
const SIZE_MIN: float = 0.3
const SIZE_MAX: float = 1.3
const GROUP_MARGIN: float = 0.05

var _graph_service: GraphServiceScript = null
var _storage_backend: StorageBackendScript = null
var _graph_repository: GraphRepositoryScript = null
var _safety_classifier: SafetyClassifierScript = null
var _help_pathway_repository: HelpPathwayRepoScript = null
var _metaphors: Array[String] = []
var _story: Dictionary = {}
var _prefs: Dictionary = {}
var _steps: Array[String] = []
var _personal_vocabulary: Array[String] = []
var _suggestions: Array[Dictionary] = []
var _stroke_group_payloads: Dictionary = {} # group_id -> Dictionary
var _session_node_ids: Dictionary = {} # node_id -> true (ephemeral, never persisted)
var _id_counter: int = 100
var _world_id: String = "w-demo"
var _persist_on_mutate: bool = false
var _last_load_error: String = ""


func _init(
	p_storage_backend: StorageBackendScript = null,
	p_load_fixture: bool = true
) -> void:
	_graph_service = GraphServiceScript.new()
	if p_storage_backend != null:
		_storage_backend = p_storage_backend
		_persist_on_mutate = true
	elif OS.get_name() == "Android":
		var prod_dir: String = ProjectSettings.globalize_path("user://mirror_secure_data")
		var raw_prod: PlaintextBackendScript = PlaintextBackendScript.new(prod_dir, false)
		var bridge: AndroidKeystoreBridgeScript = AndroidKeystoreBridgeScript.new()
		_storage_backend = EncryptedBackendScript.new(raw_prod, bridge)
		_persist_on_mutate = true
	else:
		var proto_dir: String = ProjectSettings.globalize_path("user://mirror_prototype_data")
		_storage_backend = PlaintextBackendScript.new(proto_dir, true)
		_persist_on_mutate = false

	_graph_repository = GraphRepositoryScript.new(_storage_backend)
	_safety_classifier = SafetyClassifierScript.new()
	_safety_classifier.load_from_file()
	_help_pathway_repository = HelpPathwayRepoScript.new()
	_help_pathway_repository.load_from_file()

	_prefs = DEFAULT_PREFS.duplicate(true)
	_load_metaphors()
	_story = _read_json(STORY_PATH)

	if _graph_repository.has_saved_graph():
		_load_from_repository()
	elif p_load_fixture:
		_load_fixture_json(FIXTURE_PATH)


func reset_demo() -> void:
	_prefs = DEFAULT_PREFS.duplicate(true)
	_load_metaphors()
	_story = _read_json(STORY_PATH)
	_steps.clear()
	_personal_vocabulary.clear()
	_session_node_ids.clear()
	_load_fixture_json(FIXTURE_PATH)
	world_changed.emit()


func get_last_load_error() -> String:
	return _last_load_error


func get_graph_service() -> GraphServiceScript:
	return _graph_service


func get_graph_repository() -> GraphRepositoryScript:
	return _graph_repository


func get_safety_classifier() -> SafetyClassifierScript:
	return _safety_classifier


func get_help_pathway_repository() -> HelpPathwayRepoScript:
	return _help_pathway_repository


# --- world (read) --------------------------------------------------------------------------

func get_world() -> Dictionary:
	var g: GraphScript = _graph_service.get_graph()
	var nodes: Array = []
	for n: NodeScript in g.nodes:
		nodes.append(_node_dict(n))
	var edges: Array = []
	for e: EdgeScript in g.edges:
		if e.status == EdgeScript.STATUS_CONFIRMED:
			edges.append(_edge_dict(e))
	return {
		"world": {
			"id": _world_id,
			"seed": g.world_seed,
			"generator_version": g.generator_version,
		},
		"nodes": nodes,
		"edges": edges,
	}


func get_node(node_id: String) -> Dictionary:
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	return _node_dict(n) if n != null else {}


func get_edges_of(node_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: EdgeScript in _graph_service.get_graph().edges:
		if e.status == EdgeScript.STATUS_CONFIRMED and (e.from_id == node_id or e.to_id == node_id):
			out.append(_edge_dict(e))
	return out


func get_provenance(node_id: String) -> Dictionary:
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null:
		return {}
	var uw: String = str(n.extra_fields.get("user_words", n.label)).strip_edges()
	var bridge_on: bool = bool(n.extra_fields.get("bridge_to_main", false))
	var bridge_prov: String = str(n.extra_fields.get("bridge_provenance", ""))
	return {
		"node_id": n.id,
		"user_words": _str_or_null(uw),
		"origin": str(n.extra_fields.get("frontend_origin", "drawing")),
		"category": str(n.extra_fields.get("frontend_category", _meaning_to_category(n.meaning_state))),
		"placed_by": str(n.extra_fields.get("placed_by", "generator")),
		"asset": str(n.extra_fields.get("asset", "mark")),
		"bridge_provenance": _str_or_null(bridge_prov) if bridge_on else null,
	}


func get_categories() -> Array[String]:
	return CATEGORIES.duplicate()


func get_stroke_group(group_id: String) -> Dictionary:
	if _stroke_group_payloads.has(group_id):
		return (_stroke_group_payloads[group_id] as Dictionary).duplicate(true)
	for sg: StrokeGroupScript in _graph_service.get_graph().stroke_groups:
		if sg.id == group_id and sg.extra_fields.has("frontend_payload"):
			var fp: Variant = sg.extra_fields["frontend_payload"]
			if fp is Dictionary:
				return (fp as Dictionary).duplicate(true)
	return {}


func get_metaphor_palette() -> Array[String]:
	return _metaphors.duplicate()


# --- world (write) -------------------------------------------------------------------------

func create_node_from_clarification(payload: Dictionary) -> Dictionary:
	var choice: String = str(payload.get("choice", "")).strip_edges()
	if choice.is_empty() or choice == "skip":
		return _err("invalid_choice")

	var snap: Dictionary = _capture_snapshot()
	var words: String = str(payload.get("words", "")).strip_edges().left(80)
	var origin: String = "text" if str(payload.get("source", "")) == "text" else "drawing"
	var group: Dictionary = payload.get("stroke_group", {}) as Dictionary if payload.get("stroke_group") is Dictionary else {}
	var raw_group_id: String = str(group.get("id", "")) if origin == "drawing" else ""

	var category: String = "unknown"
	var status: String = "unconfirmed"
	var final_label: String = words
	if choice == "unsure":
		category = "unknown"
		status = "confirmed" if not final_label.is_empty() else "unconfirmed"
	elif choice == "just_drawing":
		category = "just_drawing"
		status = "confirmed"
		final_label = ""
	else:
		category = choice if CATEGORIES.has(choice) else "custom"
		status = "confirmed"

	var node_id: String = _next_id("n")
	var gid_key: String = ""
	if origin == "drawing" and not group.is_empty():
		gid_key = _allocate_unique_group_id(raw_group_id)

	var asset: String = "signpost" if origin == "text" else (ObjectShapesScript.asset_for_group(group) if not group.is_empty() else "mark")
	var show_as: String = str(payload.get("show_as", ""))
	if not show_as.is_empty() and show_as != "drawing" and ObjectShapesScript.is_valid_asset(show_as):
		asset = show_as

	var col: Color = Color("#B8B4C8")
	var color_chosen: bool = false
	var picked: Variant = ObjectShapesScript.picked_color(group) if origin == "drawing" else null
	if picked is Color:
		col = picked as Color
		color_chosen = true

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(node_id)
	var ang: float = rng.randf_range(0.0, TAU)
	var pos3: Vector3 = _clamp_position(Vector3(cos(ang) * 1.6, 0.0, sin(ang) * 1.6), false)

	var domain_source: String = NodeScript.SOURCE_TEEN_LABEL if not final_label.is_empty() else NodeScript.SOURCE_STROKE_GROUP
	var meaning_state: String = _category_to_meaning(category)
	var domain_label: String = final_label.left(GraphServiceScript.MAX_LABEL_LENGTH)
	var add_res: ResultScript = _graph_service.add_node(
		domain_label,
		NodeScript.DEFAULT_IMPORTANCE,
		domain_source,
		gid_key,
		meaning_state,
		node_id
	)
	if add_res.is_err():
		_restore_snapshot(snap)
		return _err("invalid_choice")

	var n: NodeScript = add_res.value as NodeScript
	n.position = Vector2(pos3.x, pos3.z)
	n.size_scale = clampf(0.5, NodeScript.MIN_SIZE_SCALE, NodeScript.MAX_SIZE_SCALE)
	n.updated_at = _now_iso()
	n.extra_fields["frontend_label"] = final_label
	n.extra_fields["frontend_category"] = category
	n.extra_fields["frontend_status"] = status
	n.extra_fields["frontend_source"] = "user" if not final_label.is_empty() else origin
	n.extra_fields["frontend_origin"] = origin
	n.extra_fields["user_words"] = final_label
	n.extra_fields["asset"] = asset
	n.extra_fields["frontend_size"] = 0.5
	n.extra_fields["color"] = "#" + col.to_html(false)
	n.extra_fields["color_chosen"] = color_chosen
	n.extra_fields["position_3d"] = [pos3.x, pos3.y, pos3.z]
	n.extra_fields["detached"] = false
	n.extra_fields["bridge_to_main"] = false
	n.extra_fields["bridge_provenance"] = ""
	n.extra_fields["placed_by"] = "generator"
	_session_node_ids[n.id] = true

	if origin == "drawing" and not group.is_empty():
		n.stroke_group_id = gid_key
		var stored_group: Dictionary = group.duplicate(true)
		stored_group["id"] = gid_key
		_stroke_group_payloads[gid_key] = stored_group
		_upsert_domain_stroke_group(gid_key, n.id, stored_group)

	if bool(_prefs.get("personal_vocabulary_opt_in", false)) and not final_label.is_empty():
		_personal_vocabulary.append(final_label)

	var save_res: ResultScript = _persist_and_notify(snap)
	if save_res.is_err():
		return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return _node_result(n.id)


func rename_node(node_id: String, label: String) -> Dictionary:
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null:
		return _err("unknown_node")
	var snap: Dictionary = _capture_snapshot()
	var clean: String = label.strip_edges().left(80)
	n.label = clean.left(GraphServiceScript.MAX_LABEL_LENGTH)
	n.extra_fields["frontend_label"] = clean
	n.extra_fields["user_words"] = clean
	if not clean.is_empty():
		n.extra_fields["frontend_status"] = "confirmed"
		n.extra_fields["frontend_source"] = "user"
	n.updated_at = _now_iso()
	var save_res: ResultScript = _persist_and_notify(snap)
	if save_res.is_err():
		return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return _node_result(node_id)


func set_node_category(node_id: String, category: String) -> Dictionary:
	if not CATEGORIES.has(category):
		return _err("invalid_category")
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null:
		return _err("unknown_node")
	var snap: Dictionary = _capture_snapshot()
	n.meaning_state = _category_to_meaning(category)
	n.extra_fields["frontend_category"] = category
	if category != "unknown":
		n.extra_fields["frontend_status"] = "confirmed"
	n.updated_at = _now_iso()
	var save_res: ResultScript = _persist_and_notify(snap)
	if save_res.is_err():
		return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return _node_result(node_id)


func move_node(node_id: String, delta: Array) -> Dictionary:
	if delta.size() != 3:
		return _err("invalid_delta")
	for comp: Variant in delta:
		if typeof(comp) != TYPE_INT and typeof(comp) != TYPE_FLOAT:
			return _err("invalid_delta")
		var f: float = float(comp)
		if is_nan(f) or is_inf(f):
			return _err("invalid_delta")
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null:
		return _err("unknown_node")
	var snap: Dictionary = _capture_snapshot()
	var cur: Vector3 = _get_pos3(n)
	var detached: bool = bool(n.extra_fields.get("detached", false))
	var next_pos: Vector3 = _clamp_position(cur + Vector3(float(delta[0]), float(delta[1]), float(delta[2])), detached)
	n.position = Vector2(next_pos.x, next_pos.z)
	n.overrides["position"] = true
	n.extra_fields["position_3d"] = [next_pos.x, next_pos.y, next_pos.z]
	n.extra_fields["placed_by"] = "user"
	n.updated_at = _now_iso()
	var save_res: ResultScript = _persist_and_notify(snap)
	if save_res.is_err():
		return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return _node_result(node_id)


func resize_node(node_id: String, delta: float) -> Dictionary:
	if is_nan(delta) or is_inf(delta):
		return _err("invalid_delta")
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null:
		return _err("unknown_node")
	var snap: Dictionary = _capture_snapshot()
	var cur_size: float = float(n.extra_fields.get("frontend_size", clampf(n.size_scale, SIZE_MIN, SIZE_MAX)))
	var next_size: float = clampf(cur_size + delta, SIZE_MIN, SIZE_MAX)
	n.extra_fields["frontend_size"] = next_size
	n.size_scale = clampf(next_size, NodeScript.MIN_SIZE_SCALE, NodeScript.MAX_SIZE_SCALE)
	n.overrides["size"] = true
	n.updated_at = _now_iso()
	var save_res: ResultScript = _persist_and_notify(snap)
	if save_res.is_err():
		return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return _node_result(node_id)


func set_node_style(node_id: String, style: Dictionary) -> Dictionary:
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null:
		return _err("unknown_node")

	var resolved_asset: String = ""
	var apply_asset: bool = false
	if style.has("asset"):
		resolved_asset = str(style["asset"])
		if resolved_asset == "drawing":
			resolved_asset = _drawing_asset(n)
		if not ObjectShapesScript.is_valid_asset(resolved_asset):
			return _err("invalid_asset")
		apply_asset = true

	var snap: Dictionary = _capture_snapshot()
	if apply_asset:
		n.extra_fields["asset"] = resolved_asset
		n.overrides["style"] = true
	if style.has("color"):
		var c: Color = Color.from_string(str(style["color"]), Color("#B8B4C8"))
		n.extra_fields["color"] = "#" + c.to_html(false)
		n.extra_fields["color_chosen"] = true
		n.overrides["style"] = true

	n.updated_at = _now_iso()
	var save_res: ResultScript = _persist_and_notify(snap)
	if save_res.is_err():
		return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return _node_result(node_id)


func set_node_hidden(node_id: String, hidden: bool) -> Dictionary:
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null:
		return _err("unknown_node")
	var snap: Dictionary = _capture_snapshot()
	_graph_service.set_hidden(node_id, hidden)
	n.updated_at = _now_iso()
	var save_res: ResultScript = _persist_and_notify(snap)
	if save_res.is_err():
		return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return _node_result(node_id)


func remove_node(node_id: String) -> Dictionary:
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null:
		return _err("unknown_node")
	var snap: Dictionary = _capture_snapshot()
	var removed_edges: Array = []
	for e: EdgeScript in _graph_service.get_graph().edges:
		if e.from_id == node_id or e.to_id == node_id:
			removed_edges.append(e.id)
	var old_gid: String = n.stroke_group_id
	_graph_service.delete_node(node_id)
	_session_node_ids.erase(node_id)
	if not old_gid.is_empty():
		_remove_domain_stroke_group(old_gid)
	var keep_s: Array[Dictionary] = []
	for s: Dictionary in _suggestions:
		if str(s.get("from", "")) != node_id:
			keep_s.append(s)
	_suggestions = keep_s
	var save_res: ResultScript = _persist_and_notify(snap)
	if save_res.is_err():
		return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return _ok({"removed_edges": removed_edges})


func connect_nodes(from_id: String, to_id: String, relation: String) -> Dictionary:
	var snap: Dictionary = _capture_snapshot()
	var res: ResultScript = _graph_service.connect_nodes(from_id, to_id, true)
	if res.is_err():
		_restore_snapshot(snap)
		return _err("not_connected")
	var e: EdgeScript = res.value as EdgeScript
	var rel: String = relation if not relation.strip_edges().is_empty() else "related_to"
	e.relation = rel
	e.provenance = EdgeScript.PROVENANCE_TEEN_CONFIRMED
	e.extra_fields["frontend_provenance"] = "user"
	var save_res: ResultScript = _persist_and_notify(snap)
	if save_res.is_err():
		return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return _ok({"edge": _edge_dict(e)})


func disconnect_edge(edge_id: String) -> Dictionary:
	var snap: Dictionary = _capture_snapshot()
	_graph_service.disconnect_edge(edge_id)
	var save_res: ResultScript = _persist_and_notify(snap)
	if save_res.is_err():
		return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return _ok()


func set_bridge(node_id: String, on: bool, provenance: String) -> Dictionary:
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null or not bool(n.extra_fields.get("detached", false)):
		return _err("not_detached")
	var snap: Dictionary = _capture_snapshot()
	n.extra_fields["bridge_to_main"] = on
	n.extra_fields["bridge_provenance"] = provenance if on else ""
	n.updated_at = _now_iso()
	var save_res: ResultScript = _persist_and_notify(snap)
	if save_res.is_err():
		return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return _node_result(node_id)


# --- suggestions (separate from the confirmed graph) ---------------------------------------

func list_pending_suggestions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var g: GraphScript = _graph_service.get_graph()
	for s: Dictionary in _suggestions:
		if str(s.get("status", "")) == "pending" and g.find_node(str(s.get("from", ""))) != null:
			out.append(s.duplicate(true))
	return out


func answer_suggestion(suggestion_id: String, answer: String) -> Dictionary:
	if not ["yes", "no", "later"].has(answer):
		return _err("invalid_answer")

	var target: Dictionary = {}
	var target_idx: int = -1
	for i: int in range(_suggestions.size()):
		if str(_suggestions[i].get("id", "")) == suggestion_id:
			target = _suggestions[i]
			target_idx = i
			break
	if target_idx == -1:
		return _err("unknown_suggestion")

	if answer == "no":
		var snap_no: Dictionary = _capture_snapshot()
		_suggestions[target_idx]["status"] = "declined"
		var save_no: ResultScript = _persist_and_notify(snap_no)
		if save_no.is_err():
			return _err(save_no.error_code if not save_no.error_code.is_empty() else "save_failed")
		return _ok({"status": "declined"})

	if answer == "later":
		var snap_l: Dictionary = _capture_snapshot()
		_suggestions[target_idx]["status"] = "pending"
		var save_l: ResultScript = _persist_and_notify(snap_l)
		if save_l.is_err():
			return _err(save_l.error_code if not save_l.error_code.is_empty() else "save_failed")
		return _ok({"status": "pending"})

	# answer == "yes": add confirmed node + confirmed edge (transactional)
	var snap: Dictionary = _capture_snapshot()
	var from_id: String = str(target.get("from", ""))
	var new_label: String = str(target.get("to_label", "")).strip_edges().left(80)
	var rel: String = str(target.get("relation", "related_to"))

	var node_id: String = _next_id("n")
	var from_node: NodeScript = _graph_service.get_graph().find_node(from_id)
	var base_pos: Vector3 = _get_pos3(from_node) if from_node != null else Vector3.ZERO
	var pos3: Vector3 = _clamp_position(base_pos + Vector3(0.9, 0.0, 0.7), false)

	var add_res: ResultScript = _graph_service.add_node(
		new_label.left(GraphServiceScript.MAX_LABEL_LENGTH),
		NodeScript.DEFAULT_IMPORTANCE,
		NodeScript.SOURCE_TEEN_LABEL,
		"",
		NodeScript.MEANING_UNKNOWN,
		node_id
	)
	if add_res.is_err():
		_restore_snapshot(snap)
		return _err("unknown_suggestion")

	_suggestions[target_idx]["status"] = "accepted"
	var n: NodeScript = add_res.value as NodeScript
	n.position = Vector2(pos3.x, pos3.z)
	n.size_scale = clampf(0.55, NodeScript.MIN_SIZE_SCALE, NodeScript.MAX_SIZE_SCALE)
	n.updated_at = _now_iso()
	n.extra_fields["frontend_label"] = new_label
	n.extra_fields["frontend_category"] = "unknown"
	n.extra_fields["frontend_status"] = "confirmed"
	n.extra_fields["frontend_source"] = "user"
	n.extra_fields["frontend_origin"] = "suggestion"
	n.extra_fields["user_words"] = new_label
	n.extra_fields["asset"] = "mark"
	n.extra_fields["frontend_size"] = 0.55
	n.extra_fields["color"] = "#c9c3b6"
	n.extra_fields["color_chosen"] = false
	n.extra_fields["position_3d"] = [pos3.x, pos3.y, pos3.z]
	n.extra_fields["detached"] = false
	n.extra_fields["bridge_to_main"] = false
	n.extra_fields["bridge_provenance"] = ""
	n.extra_fields["placed_by"] = "generator"
	_session_node_ids[n.id] = true

	var edge_res: ResultScript = _graph_service.connect_nodes(from_id, n.id, true)
	var result: Dictionary = _ok({"status": "accepted", "node": _node_dict(n)})
	if edge_res.is_ok():
		var e: EdgeScript = edge_res.value as EdgeScript
		e.relation = rel if not rel.is_empty() else "related_to"
		e.provenance = EdgeScript.PROVENANCE_TEEN_CONFIRMED
		e.extra_fields["frontend_provenance"] = "suggestion_accepted_by_user"
		result["edge"] = _edge_dict(e)

	var save_res: ResultScript = _persist_and_notify(snap)
	if save_res.is_err():
		return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return result


# --- explore (story engine, safety-gated) --------------------------------------------------

func get_story_for(concern_id: String) -> Dictionary:
	var n: NodeScript = _graph_service.get_graph().find_node(concern_id)
	if n == null:
		return {}
	var status: String = str(n.extra_fields.get("frontend_status", "unconfirmed"))
	var cat: String = str(n.extra_fields.get("frontend_category", "unknown"))
	if status != "confirmed" or cat == "just_drawing":
		return {}

	# Req 15.2 / 15.9: Acute-crisis concerns (or classifier error) are excluded from Story matching
	if _safety_classifier != null:
		var full_lbl: String = str(n.extra_fields.get("frontend_label", n.label))
		var combined_text: String = "%s %s" % [full_lbl, str(n.extra_fields.get("user_words", ""))]
		var sres: SafetyClassifierScript.SafetyResult = _safety_classifier.classify(combined_text)
		if sres.is_acute_crisis or sres.is_error():
			return {}

	var eligible: Array = _story.get("eligible_concerns", []) as Array if _story.get("eligible_concerns") is Array else []
	if not eligible.has(concern_id):
		return {}

	var out: Dictionary = {
		"id": str(_story.get("id", "")),
		"version": int(_story.get("version", 1)),
		"reviewed_status": str(_story.get("reviewed_status", "unreviewed_demo")),
		"title_key": str(_story.get("title_key", "")),
		"character_key": str(_story.get("character_key", "")),
		"setup_key": str(_story.get("setup_key", "")),
		"branches": (_story.get("branches", []) as Array).duplicate(true),
	}
	return out


func get_outcome(story_id: String, branch_id: String) -> Dictionary:
	if story_id != str(_story.get("id", "")):
		return {}
	var outcomes: Dictionary = _story.get("outcomes", {}) as Dictionary if _story.get("outcomes") is Dictionary else {}
	if not outcomes.has(branch_id):
		return {}
	var raw_o: Variant = outcomes[branch_id]
	if not (raw_o is Dictionary):
		return {}
	var o: Dictionary = (raw_o as Dictionary).duplicate(true)
	if not o.has("other_key") or str(o.get("other_key", "")).is_empty():
		return {}
	o["story_id"] = story_id
	o["branch_id"] = branch_id
	o["steps"] = (_story.get("steps", []) as Array).duplicate(true)
	return o


func record_real_world_step(step_id: String) -> Dictionary:
	_steps.append(step_id)
	return _ok()


# --- preferences / deletion ----------------------------------------------------------------

func get_preferences() -> Dictionary:
	return _prefs.duplicate(true)


func set_preference(key: String, value: Variant) -> Dictionary:
	if not _prefs.has(key):
		return _err("unknown_preference")
	var prev_val: Variant = _prefs[key]
	_prefs[key] = value
	if _persist_on_mutate and _graph_repository != null:
		var g: GraphScript = _graph_service.get_graph()
		var prev_g_prefs: Dictionary = g.preferences.duplicate(true)
		g.preferences = _prefs.duplicate(true)
		var save_res: ResultScript = _graph_repository.save_graph(g)
		if save_res.is_err():
			_prefs[key] = prev_val
			g.preferences = prev_g_prefs
			return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return _ok()


func delete_session() -> Dictionary:
	var snap: Dictionary = _capture_snapshot()
	var to_remove: Array[String] = []
	for n: NodeScript in _graph_service.get_graph().nodes:
		if _session_node_ids.has(n.id):
			to_remove.append(n.id)
	for nid: String in to_remove:
		var node: NodeScript = _graph_service.get_graph().find_node(nid)
		var old_gid: String = node.stroke_group_id if node != null else ""
		_graph_service.delete_node(nid)
		_session_node_ids.erase(nid)
		if not old_gid.is_empty():
			_remove_domain_stroke_group(old_gid)
		var keep_s: Array[Dictionary] = []
		for s: Dictionary in _suggestions:
			if str(s.get("from", "")) != nid:
				keep_s.append(s)
		_suggestions = keep_s
	_steps.clear()
	var save_res: ResultScript = _persist_and_notify(snap)
	if save_res.is_err():
		return _err(save_res.error_code if not save_res.error_code.is_empty() else "save_failed")
	return _ok({"scope": "session"})


func delete_all_data() -> Dictionary:
	if _graph_repository != null:
		var del_res: ResultScript = _graph_repository.delete_all_data(true)
		if del_res.is_err():
			return _err(del_res.error_code if not del_res.error_code.is_empty() else "delete_failed")
	var cur: GraphScript = _graph_service.get_graph()
	var empty_graph: GraphScript = GraphScript.new(cur.world_seed, cur.generator_version)
	empty_graph.world_extra_fields["id"] = _world_id
	empty_graph.preferences = _prefs.duplicate(true)
	_graph_service.replace_graph(empty_graph)
	_suggestions.clear()
	_stroke_group_payloads.clear()
	_session_node_ids.clear()
	_steps.clear()
	_personal_vocabulary.clear()
	world_changed.emit()
	return _ok({"scope": "all"})


# --- drawing / interpretation ---------------------------------------------------------------

func suggest_stroke_group(stroke: Dictionary, groups: Array, _aspect: float) -> Dictionary:
	# Pure geometry only: never uses speed or pressure for meaning.
	if not str(stroke.get("stamp", "")).is_empty():
		return {"group_id": -1}
	var pts: Array = stroke.get("points", []) as Array if stroke.get("points") is Array else []
	if pts.is_empty():
		return {"group_id": -1}
	var p0: Array = pts[0] as Array
	var r: Rect2 = Rect2(Vector2(float(p0[0]), float(p0[1])), Vector2.ZERO)
	for p: Variant in pts:
		if p is Array and (p as Array).size() >= 2:
			var pa: Array = p as Array
			r = r.expand(Vector2(float(pa[0]), float(pa[1])))
	r = r.grow(GROUP_MARGIN)
	for g_var: Variant in groups:
		if not (g_var is Dictionary):
			continue
		var g: Dictionary = g_var as Dictionary
		var b: Array = g.get("bounds", [0.0, 0.0, 0.0, 0.0]) as Array
		if b.size() < 4:
			continue
		var gr: Rect2 = Rect2(float(b[0]), float(b[1]), float(b[2]), float(b[3])).grow(GROUP_MARGIN)
		if gr.intersects(r):
			return {"group_id": int(g.get("id", -1))}
	return {"group_id": -1}


# --- internal helpers ----------------------------------------------------------------------

func _load_metaphors() -> void:
	_metaphors.clear()
	var m: Dictionary = _read_json(METAPHORS_PATH)
	var items: Array = m.get("items", []) as Array if m.get("items") is Array else []
	for item: Variant in items:
		_metaphors.append(str(item))


func _load_fixture_json(path: String) -> void:
	var d: Dictionary = _read_json(path)
	if d.is_empty():
		return
	var w: Dictionary = d.get("world", {}) as Dictionary if d.get("world") is Dictionary else {}
	_world_id = str(w.get("id", "w-demo"))
	var g: GraphScript = GraphScript.new(int(w.get("seed", 42)), int(w.get("generator_version", 1)))
	g.world_extra_fields["id"] = _world_id
	_graph_service.replace_graph(g)
	_suggestions.clear()
	_stroke_group_payloads.clear()

	for raw_sg: Variant in d.get("stroke_groups", []):
		if raw_sg is Dictionary:
			var sgd: Dictionary = (raw_sg as Dictionary).duplicate(true)
			var gid: String = str(sgd.get("id", ""))
			if not gid.is_empty():
				_stroke_group_payloads[gid] = sgd
				_upsert_domain_stroke_group(gid, "", sgd)

	for raw_n: Variant in d.get("nodes", []):
		if not (raw_n is Dictionary):
			continue
		var rd: Dictionary = raw_n as Dictionary
		var nid: String = str(rd.get("id", _next_id("n")))
		var lbl: String = str(rd.get("label")) if rd.get("label") != null else ""
		var cat: String = str(rd.get("category", "unknown"))
		var gid: String = str(rd.get("stroke_group_id")) if rd.get("stroke_group_id") != null else ""
		var dom_src: String = NodeScript.SOURCE_TEEN_LABEL if not lbl.is_empty() else NodeScript.SOURCE_STROKE_GROUP
		var add_res: ResultScript = _graph_service.add_node(lbl, NodeScript.DEFAULT_IMPORTANCE, dom_src, gid, _category_to_meaning(cat), nid)
		if add_res.is_err():
			continue
		var n: NodeScript = add_res.value as NodeScript
		var vis: Dictionary = rd.get("visual", {}) as Dictionary if rd.get("visual") is Dictionary else {}
		var detached: bool = bool(vis.get("detached", false))
		var raw_pos: Array = vis.get("position", [0.0, 0.0, 0.0]) as Array if vis.get("position") is Array else [0.0, 0.0, 0.0]
		var pos3: Vector3 = Vector3(float(raw_pos[0]), float(raw_pos[1]), float(raw_pos[2])) if raw_pos.size() == 3 else Vector3.ZERO
		pos3 = _clamp_position(pos3, detached)
		var fsize: float = clampf(float(vis.get("size", 0.6)), SIZE_MIN, SIZE_MAX)
		var asset: String = ObjectShapesScript.normalise_asset(str(vis.get("asset", "mark")))
		var col: Color = Color.from_string(str(vis.get("color", "#B8B4C8")), Color("#B8B4C8"))

		n.position = Vector2(pos3.x, pos3.z)
		n.size_scale = clampf(fsize, NodeScript.MIN_SIZE_SCALE, NodeScript.MAX_SIZE_SCALE)
		n.hidden = bool(vis.get("hidden", false))
		n.updated_at = str(rd.get("updated_at", _now_iso()))
		n.extra_fields["frontend_category"] = cat
		n.extra_fields["frontend_status"] = str(rd.get("status", "unconfirmed"))
		n.extra_fields["frontend_source"] = str(rd.get("source", "drawing"))
		n.extra_fields["frontend_origin"] = str(rd.get("origin", str(rd.get("source", "drawing"))))
		n.extra_fields["user_words"] = str(rd.get("user_words")) if rd.get("user_words") != null else ""
		n.extra_fields["asset"] = asset
		n.extra_fields["frontend_size"] = fsize
		n.extra_fields["color"] = "#" + col.to_html(false)
		n.extra_fields["color_chosen"] = bool(vis.get("color_chosen", false))
		n.extra_fields["position_3d"] = [pos3.x, pos3.y, pos3.z]
		n.extra_fields["detached"] = detached
		n.extra_fields["bridge_to_main"] = bool(vis.get("bridge_to_main", false))
		n.extra_fields["bridge_provenance"] = str(vis.get("bridge_provenance", ""))
		n.extra_fields["placed_by"] = str(vis.get("placed_by", "generator"))
		n.extra_fields["frontend_label"] = lbl
		if not gid.is_empty():
			for sg: StrokeGroupScript in _graph_service.get_graph().stroke_groups:
				if sg.id == gid:
					sg.node_id = n.id
					break

	for raw_e: Variant in d.get("edges", []):
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		if str(ed.get("status", "confirmed")) != "confirmed":
			continue
		var cres: ResultScript = _graph_service.connect_nodes(str(ed.get("from", "")), str(ed.get("to", "")), true)
		if cres.is_ok():
			var e: EdgeScript = cres.value as EdgeScript
			if not str(ed.get("id", "")).is_empty():
				e.id = str(ed["id"])
			e.relation = str(ed.get("relation", "related_to"))
			e.provenance = EdgeScript.PROVENANCE_TEEN_CONFIRMED
			e.extra_fields["frontend_provenance"] = str(ed.get("provenance", "user"))

	for raw_s: Variant in d.get("suggestions", []):
		if raw_s is Dictionary:
			_suggestions.append((raw_s as Dictionary).duplicate(true))

	if d.get("preferences") is Dictionary:
		var raw_prefs: Dictionary = d["preferences"] as Dictionary
		for pk: Variant in raw_prefs.keys():
			var pks: String = str(pk)
			if _prefs.has(pks):
				_prefs[pks] = raw_prefs[pk]
	_session_node_ids.clear()
	_sync_id_counter_from_graph()


func _load_from_repository() -> void:
	var res: ResultScript = _graph_repository.load_graph()
	if res.is_err():
		# Fail closed: never overwrite existing stored bytes after a failed load
		_persist_on_mutate = false
		_last_load_error = res.error_code if not res.error_code.is_empty() else "load_failed"
		return
	_last_load_error = ""
	var outcome: GraphRepositoryScript.LoadOutcome = res.value as GraphRepositoryScript.LoadOutcome
	_graph_service.replace_graph(outcome.graph)
	_world_id = str(outcome.graph.world_extra_fields.get("id", "w-demo"))
	_stroke_group_payloads.clear()
	for sg: StrokeGroupScript in outcome.graph.stroke_groups:
		if sg.extra_fields.has("frontend_payload") and sg.extra_fields["frontend_payload"] is Dictionary:
			_stroke_group_payloads[sg.id] = (sg.extra_fields["frontend_payload"] as Dictionary).duplicate(true)
	_suggestions.clear()
	if outcome.graph.extra_fields.has("suggestions") and outcome.graph.extra_fields["suggestions"] is Array:
		for s: Variant in outcome.graph.extra_fields["suggestions"]:
			if s is Dictionary:
				_suggestions.append((s as Dictionary).duplicate(true))
	if not outcome.graph.preferences.is_empty():
		for pk: Variant in outcome.graph.preferences.keys():
			var pks: String = str(pk)
			if _prefs.has(pks):
				_prefs[pks] = outcome.graph.preferences[pk]
	_session_node_ids.clear()
	_sync_id_counter_from_graph()


func _capture_snapshot() -> Dictionary:
	return {
		"graph": _graph_service.get_graph().clone(),
		"suggestions": _suggestions.duplicate(true),
		"stroke_group_payloads": _stroke_group_payloads.duplicate(true),
		"session_node_ids": _session_node_ids.duplicate(true),
		"prefs": _prefs.duplicate(true),
		"personal_vocabulary": _personal_vocabulary.duplicate(),
		"id_counter": _id_counter,
	}


func _restore_snapshot(snap: Dictionary) -> void:
	if snap.has("graph") and snap["graph"] is GraphScript:
		_graph_service.replace_graph(snap["graph"] as GraphScript)
	_suggestions.clear()
	for s: Variant in snap.get("suggestions", []):
		if s is Dictionary:
			_suggestions.append((s as Dictionary).duplicate(true))
	_stroke_group_payloads = (snap.get("stroke_group_payloads", {}) as Dictionary).duplicate(true)
	_session_node_ids = (snap.get("session_node_ids", {}) as Dictionary).duplicate(true)
	_prefs = (snap.get("prefs", {}) as Dictionary).duplicate(true)
	_personal_vocabulary.clear()
	for v: Variant in snap.get("personal_vocabulary", []):
		_personal_vocabulary.append(str(v))
	_id_counter = int(snap.get("id_counter", _id_counter))


func _persist_and_notify(snap: Dictionary = {}) -> ResultScript:
	if _persist_on_mutate and _graph_repository != null:
		var g: GraphScript = _graph_service.get_graph()
		g.world_extra_fields["id"] = _world_id
		g.extra_fields["suggestions"] = _suggestions.duplicate(true)
		g.preferences = _prefs.duplicate(true)
		var save_res: ResultScript = _graph_repository.save_graph(g)
		if save_res.is_err():
			if not snap.is_empty():
				_restore_snapshot(snap)
			return save_res
	world_changed.emit()
	return ResultScript.success(true) as ResultScript


func _allocate_unique_group_id(candidate: String) -> String:
	var clean: String = candidate.strip_edges()
	if not clean.is_empty() and not _group_id_exists(clean):
		return clean
	var next_gid: String = _next_id("g")
	while _group_id_exists(next_gid):
		next_gid = _next_id("g")
	return next_gid


func _group_id_exists(gid: String) -> bool:
	if _stroke_group_payloads.has(gid):
		return true
	for sg: StrokeGroupScript in _graph_service.get_graph().stroke_groups:
		if sg.id == gid:
			return true
	return false


func _remove_domain_stroke_group(gid: String) -> void:
	_stroke_group_payloads.erase(gid)
	var g: GraphScript = _graph_service.get_graph()
	var keep: Array[StrokeGroupScript] = []
	for sg: StrokeGroupScript in g.stroke_groups:
		if sg.id != gid:
			keep.append(sg)
	g.stroke_groups = keep


func _sync_id_counter_from_graph() -> void:
	var g: GraphScript = _graph_service.get_graph()
	for n: NodeScript in g.nodes:
		_bump_counter_for_id(n.id)
	for e: EdgeScript in g.edges:
		_bump_counter_for_id(e.id)
	for sg: StrokeGroupScript in g.stroke_groups:
		_bump_counter_for_id(sg.id)
	for gid: Variant in _stroke_group_payloads.keys():
		_bump_counter_for_id(str(gid))


func _bump_counter_for_id(id_str: String) -> void:
	if id_str.length() < 2:
		return
	var suffix: String = id_str.substr(1)
	if suffix.is_valid_int():
		_id_counter = maxi(_id_counter, int(suffix))


func _upsert_domain_stroke_group(gid: String, node_id: String, payload: Dictionary) -> void:
	var g: GraphScript = _graph_service.get_graph()
	for sg: StrokeGroupScript in g.stroke_groups:
		if sg.id == gid:
			sg.node_id = node_id
			sg.extra_fields["frontend_payload"] = payload.duplicate(true)
			return
	var sids: Array[String] = []
	var strokes: Array = payload.get("strokes", []) as Array if payload.get("strokes") is Array else []
	for idx: int in range(strokes.size()):
		sids.append("%s-s%d" % [gid, idx])
	var new_sg: StrokeGroupScript = StrokeGroupScript.new(gid, sids)
	new_sg.node_id = node_id
	new_sg.extra_fields["frontend_payload"] = payload.duplicate(true)
	g.stroke_groups.append(new_sg)


func _drawing_asset(n: NodeScript) -> String:
	if str(n.extra_fields.get("frontend_origin", "drawing")) == "text":
		return "signpost"
	var g: Dictionary = get_stroke_group(n.stroke_group_id) if not n.stroke_group_id.is_empty() else {}
	return ObjectShapesScript.asset_for_group(g) if not g.is_empty() else "mark"


func _node_dict(n: NodeScript) -> Dictionary:
	var display_lbl: String = str(n.extra_fields.get("frontend_label", n.label))
	var has_lbl: bool = not display_lbl.strip_edges().is_empty()
	var uw: String = str(n.extra_fields.get("user_words", display_lbl)).strip_edges()
	var pos3: Vector3 = _get_pos3(n)
	var col: Color = Color.from_string(str(n.extra_fields.get("color", "#B8B4C8")), Color("#B8B4C8"))
	return {
		"id": n.id,
		"stroke_group_id": _str_or_null(n.stroke_group_id),
		"label": _str_or_null(display_lbl) if has_lbl else null,
		"category": str(n.extra_fields.get("frontend_category", _meaning_to_category(n.meaning_state))),
		"status": str(n.extra_fields.get("frontend_status", "confirmed" if has_lbl else "unconfirmed")),
		"source": str(n.extra_fields.get("frontend_source", "user" if has_lbl else "drawing")),
		"origin": str(n.extra_fields.get("frontend_origin", "drawing")),
		"user_words": _str_or_null(uw),
		"visual": {
			"asset": str(n.extra_fields.get("asset", "mark")),
			"size": float(n.extra_fields.get("frontend_size", clampf(n.size_scale, SIZE_MIN, SIZE_MAX))),
			"color": "#" + col.to_html(false),
			"color_chosen": bool(n.extra_fields.get("color_chosen", false)),
			"position": [pos3.x, pos3.y, pos3.z],
			"detached": bool(n.extra_fields.get("detached", false)),
			"hidden": n.hidden,
			"bridge_to_main": bool(n.extra_fields.get("bridge_to_main", false)),
			"placed_by": str(n.extra_fields.get("placed_by", "generator")),
		},
		"updated_at": n.updated_at,
	}


func _edge_dict(e: EdgeScript) -> Dictionary:
	var front_prov: String = str(e.extra_fields.get("frontend_provenance", "user"))
	return {
		"id": e.id,
		"from": e.from_id,
		"to": e.to_id,
		"relation": e.relation if not e.relation.is_empty() else "related_to",
		"status": e.status,
		"provenance": front_prov if not front_prov.is_empty() else "user",
	}


func _node_result(node_id: String) -> Dictionary:
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	return _ok({"node": _node_dict(n)}) if n != null else _err("unknown_node")


func _get_pos3(n: NodeScript) -> Vector3:
	if n.extra_fields.has("position_3d") and n.extra_fields["position_3d"] is Array:
		var arr: Array = n.extra_fields["position_3d"] as Array
		if arr.size() == 3:
			return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3(n.position.x, 0.0, n.position.y)


static func _clamp_position(pos: Vector3, detached: bool) -> Vector3:
	var max_r: float = DETACHED_RADIUS if detached else MAIN_RADIUS
	var xz: Vector2 = Vector2(pos.x, pos.z)
	if xz.length() > max_r and xz.length() > 0.0001:
		xz = xz.normalized() * max_r
	return Vector3(xz.x, clampf(pos.y, -2.0, 4.0), xz.y)


static func _category_to_meaning(cat: String) -> String:
	match cat:
		"situation":
			return NodeScript.MEANING_SITUATION
		"thought":
			return NodeScript.MEANING_THOUGHT
		"feeling":
			return NodeScript.MEANING_FEELING
		"body":
			return NodeScript.MEANING_BODY_SENSATION
		"behaviour":
			return NodeScript.MEANING_SOMETHING_I_DO
		"just_drawing":
			return NodeScript.MEANING_JUST_DRAWING
		"unknown":
			return NodeScript.MEANING_UNKNOWN
		_:
			return "custom"


static func _meaning_to_category(meaning: String) -> String:
	match meaning:
		NodeScript.MEANING_SITUATION:
			return "situation"
		NodeScript.MEANING_THOUGHT:
			return "thought"
		NodeScript.MEANING_FEELING:
			return "feeling"
		NodeScript.MEANING_BODY_SENSATION:
			return "body"
		NodeScript.MEANING_SOMETHING_I_DO:
			return "behaviour"
		NodeScript.MEANING_JUST_DRAWING:
			return "just_drawing"
		NodeScript.MEANING_UNKNOWN:
			return "unknown"
		_:
			return "custom"


func _next_id(prefix: String) -> String:
	_id_counter += 1
	return "%s%d" % [prefix, _id_counter]


static func _now_iso() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"


static func _read_json(path: String) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed as Dictionary if parsed is Dictionary else {}


static func _str_or_null(s: String) -> Variant:
	if s.is_empty():
		return null
	return s


func _ok(extra: Dictionary = {}) -> Dictionary:
	var d: Dictionary = {"ok": true}
	d.merge(extra)
	return d


func _err(code: String) -> Dictionary:
	return {"ok": false, "error": code}
