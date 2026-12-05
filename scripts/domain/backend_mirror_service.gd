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

const FIXTURE_PATH: String = "res://content/scenarios/demo_fixture.json"
const METAPHORS_PATH: String = "res://content/metaphors.json"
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
var _metaphors: Array[String] = []
var _suggestions: Array[Dictionary] = []
var _stroke_group_payloads: Dictionary = {} # group_id -> Dictionary
var _id_counter: int = 100
var _world_id: String = "w-demo"
var _persist_on_mutate: bool = false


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
	_load_metaphors()

	if _graph_repository.has_saved_graph():
		_load_from_repository()
	elif p_load_fixture:
		_load_fixture_json(FIXTURE_PATH)


func get_graph_service() -> GraphServiceScript:
	return _graph_service


func get_graph_repository() -> GraphRepositoryScript:
	return _graph_repository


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
		"user_words": uw if not uw.is_empty() else null,
		"origin": str(n.extra_fields.get("frontend_origin", "drawing")),
		"category": str(n.extra_fields.get("frontend_category", _meaning_to_category(n.meaning_state))),
		"placed_by": str(n.extra_fields.get("placed_by", "generator")),
		"asset": str(n.extra_fields.get("asset", "mark")),
		"bridge_provenance": bridge_prov if bridge_on and not bridge_prov.is_empty() else null,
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

	var words: String = str(payload.get("words", "")).strip_edges().left(80)
	var origin: String = "text" if str(payload.get("source", "")) == "text" else "drawing"
	var group: Dictionary = payload.get("stroke_group", {}) as Dictionary if payload.get("stroke_group") is Dictionary else {}
	var group_id: String = str(group.get("id", "")) if origin == "drawing" else ""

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
	var add_res: ResultScript = _graph_service.add_node(
		final_label,
		NodeScript.DEFAULT_IMPORTANCE,
		domain_source,
		group_id,
		meaning_state,
		node_id
	)
	if add_res.is_err():
		return _err("invalid_choice")

	var n: NodeScript = add_res.value as NodeScript
	n.position = Vector2(pos3.x, pos3.z)
	n.size_scale = clampf(0.5, NodeScript.MIN_SIZE_SCALE, NodeScript.MAX_SIZE_SCALE)
	n.updated_at = _now_iso()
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
	n.extra_fields["created_this_session"] = true

	if origin == "drawing" and not group.is_empty():
		var gid_key: String = group_id if not group_id.is_empty() else _next_id("g")
		n.stroke_group_id = gid_key
		var stored_group: Dictionary = group.duplicate(true)
		stored_group["id"] = gid_key
		_stroke_group_payloads[gid_key] = stored_group
		_upsert_domain_stroke_group(gid_key, n.id, stored_group)

	_persist_and_notify()
	return _node_result(n.id)


func rename_node(node_id: String, label: String) -> Dictionary:
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null:
		return _err("unknown_node")
	var clean: String = label.strip_edges().left(80)
	n.label = clean
	n.extra_fields["user_words"] = clean
	if not clean.is_empty():
		n.extra_fields["frontend_status"] = "confirmed"
		n.extra_fields["frontend_source"] = "user"
	n.updated_at = _now_iso()
	_persist_and_notify()
	return _node_result(node_id)


func set_node_category(node_id: String, category: String) -> Dictionary:
	if not CATEGORIES.has(category):
		return _err("invalid_category")
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null:
		return _err("unknown_node")
	n.meaning_state = _category_to_meaning(category)
	n.extra_fields["frontend_category"] = category
	if category != "unknown":
		n.extra_fields["frontend_status"] = "confirmed"
	n.updated_at = _now_iso()
	_persist_and_notify()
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
	var cur: Vector3 = _get_pos3(n)
	var detached: bool = bool(n.extra_fields.get("detached", false))
	var next_pos: Vector3 = _clamp_position(cur + Vector3(float(delta[0]), float(delta[1]), float(delta[2])), detached)
	n.position = Vector2(next_pos.x, next_pos.z)
	n.overrides["position"] = true
	n.extra_fields["position_3d"] = [next_pos.x, next_pos.y, next_pos.z]
	n.extra_fields["placed_by"] = "user"
	n.updated_at = _now_iso()
	_persist_and_notify()
	return _node_result(node_id)


func resize_node(node_id: String, delta: float) -> Dictionary:
	if is_nan(delta) or is_inf(delta):
		return _err("invalid_delta")
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null:
		return _err("unknown_node")
	var cur_size: float = float(n.extra_fields.get("frontend_size", clampf(n.size_scale, SIZE_MIN, SIZE_MAX)))
	var next_size: float = clampf(cur_size + delta, SIZE_MIN, SIZE_MAX)
	n.extra_fields["frontend_size"] = next_size
	n.size_scale = clampf(next_size, NodeScript.MIN_SIZE_SCALE, NodeScript.MAX_SIZE_SCALE)
	n.overrides["size"] = true
	n.updated_at = _now_iso()
	_persist_and_notify()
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

	if apply_asset:
		n.extra_fields["asset"] = resolved_asset
		n.overrides["style"] = true
	if style.has("color"):
		var c: Color = Color.from_string(str(style["color"]), Color("#B8B4C8"))
		n.extra_fields["color"] = "#" + c.to_html(false)
		n.extra_fields["color_chosen"] = true
		n.overrides["style"] = true

	n.updated_at = _now_iso()
	_persist_and_notify()
	return _node_result(node_id)


func set_node_hidden(node_id: String, hidden: bool) -> Dictionary:
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null:
		return _err("unknown_node")
	_graph_service.set_hidden(node_id, hidden)
	n.updated_at = _now_iso()
	_persist_and_notify()
	return _node_result(node_id)


func remove_node(node_id: String) -> Dictionary:
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null:
		return _err("unknown_node")
	var removed_edges: Array = []
	for e: EdgeScript in _graph_service.get_graph().edges:
		if e.from_id == node_id or e.to_id == node_id:
			removed_edges.append(e.id)
	var old_gid: String = n.stroke_group_id
	_graph_service.delete_node(node_id)
	if not old_gid.is_empty():
		_stroke_group_payloads.erase(old_gid)
	var keep_s: Array[Dictionary] = []
	for s: Dictionary in _suggestions:
		if str(s.get("from", "")) != node_id:
			keep_s.append(s)
	_suggestions = keep_s
	_persist_and_notify()
	return _ok({"removed_edges": removed_edges})


func connect_nodes(from_id: String, to_id: String, relation: String) -> Dictionary:
	var res: ResultScript = _graph_service.connect_nodes(from_id, to_id, true)
	if res.is_err():
		return _err("not_connected")
	var e: EdgeScript = res.value as EdgeScript
	var rel: String = relation if not relation.strip_edges().is_empty() else "related_to"
	e.relation = rel
	e.provenance = "user"
	_persist_and_notify()
	return _ok({"edge": _edge_dict(e)})


func disconnect_edge(edge_id: String) -> Dictionary:
	_graph_service.disconnect_edge(edge_id)
	_persist_and_notify()
	return _ok()


func set_bridge(node_id: String, on: bool, provenance: String) -> Dictionary:
	var n: NodeScript = _graph_service.get_graph().find_node(node_id)
	if n == null or not bool(n.extra_fields.get("detached", false)):
		return _err("not_detached")
	n.extra_fields["bridge_to_main"] = on
	n.extra_fields["bridge_provenance"] = provenance if on else ""
	n.updated_at = _now_iso()
	_persist_and_notify()
	return _node_result(node_id)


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
		n.extra_fields["created_this_session"] = false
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
			e.provenance = str(ed.get("provenance", "user"))

	for raw_s: Variant in d.get("suggestions", []):
		if raw_s is Dictionary:
			_suggestions.append((raw_s as Dictionary).duplicate(true))


func _load_from_repository() -> void:
	var res: ResultScript = _graph_repository.load_graph()
	if res.is_err():
		return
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


func _persist_and_notify() -> void:
	if _persist_on_mutate and _graph_repository != null:
		var g: GraphScript = _graph_service.get_graph()
		g.world_extra_fields["id"] = _world_id
		g.extra_fields["suggestions"] = _suggestions.duplicate(true)
		_graph_repository.save_graph(g)
	world_changed.emit()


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
	var has_lbl: bool = not n.label.strip_edges().is_empty()
	var uw: String = str(n.extra_fields.get("user_words", n.label)).strip_edges()
	var pos3: Vector3 = _get_pos3(n)
	var col: Color = Color.from_string(str(n.extra_fields.get("color", "#B8B4C8")), Color("#B8B4C8"))
	return {
		"id": n.id,
		"stroke_group_id": n.stroke_group_id if not n.stroke_group_id.is_empty() else null,
		"label": n.label if has_lbl else null,
		"category": str(n.extra_fields.get("frontend_category", _meaning_to_category(n.meaning_state))),
		"status": str(n.extra_fields.get("frontend_status", "confirmed" if has_lbl else "unconfirmed")),
		"source": str(n.extra_fields.get("frontend_source", "user" if has_lbl else "drawing")),
		"origin": str(n.extra_fields.get("frontend_origin", "drawing")),
		"user_words": uw if not uw.is_empty() else null,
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
	return {
		"id": e.id,
		"from": e.from_id,
		"to": e.to_id,
		"relation": e.relation if not e.relation.is_empty() else "related_to",
		"status": e.status,
		"provenance": e.provenance if not e.provenance.is_empty() else "user",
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


func _ok(extra: Dictionary = {}) -> Dictionary:
	var d: Dictionary = {"ok": true}
	d.merge(extra)
	return d


func _err(code: String) -> Dictionary:
	return {"ok": false, "error": code}
