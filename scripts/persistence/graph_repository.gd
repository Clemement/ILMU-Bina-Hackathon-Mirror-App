class_name GraphRepository
extends RefCounted

const ResultScript := preload("res://scripts/domain/result.gd")
const GraphScript := preload("res://scripts/domain/graph_model.gd")
const NodeScript := preload("res://scripts/domain/node_model.gd")
const EdgeScript := preload("res://scripts/domain/edge_model.gd")
const StrokeGroupScript := preload("res://scripts/domain/stroke_group_model.gd")
const GraphServiceScript := preload("res://scripts/domain/graph_service.gd")
const IslandGeneratorScript := preload("res://scripts/generation/island_generator.gd")
const StorageBackendScript := preload("res://scripts/persistence/storage_backend.gd")
const EncryptedBackendScript := preload("res://scripts/persistence/encrypted_keystore_backend.gd")
const MigrationsScript := preload("res://scripts/persistence/graph_migrations.gd")

const DEFAULT_STORAGE_KEY: String = "mirror_graph"
const CURRENT_SCHEMA_VERSION: int = GraphScript.CURRENT_SCHEMA_VERSION
const SUPPORTED_GENERATOR_VERSIONS: Array[int] = [IslandGeneratorScript.CURRENT_GENERATOR_VERSION]

const ROOT_KNOWN_KEYS: Array[String] = [
	"schema_version",
	"world",
	"nodes",
	"edges",
	"stroke_groups",
	"preferences",
]
const WORLD_KNOWN_KEYS: Array[String] = [
	"id",
	"seed",
	"generator_version",
]
const NODE_KNOWN_KEYS: Array[String] = [
	"id",
	"stroke_group_id",
	"label",
	"category",
	"status",
	"source",
	"visual",
	"importance",
	"overrides",
	"updated_at",
]
const EDGE_KNOWN_KEYS: Array[String] = [
	"id",
	"from",
	"to",
	"relation",
	"status",
	"provenance",
]
const STROKE_GROUP_KNOWN_KEYS: Array[String] = [
	"id",
	"stroke_ids",
	"node_id",
	"free_text",
]


class LoadOutcome extends RefCounted:
	var graph: GraphScript = null
	var migrated_from_version: int = 0
	var open_in_list_view: bool = false
	var skip_auto_generation: bool = false
	var offer_regeneration: bool = false
	var world_warning_code: String = ""
	var world_warning_message: String = ""
	var invalid_world_item: String = ""


# Injectable test hook for simulating migration step failures (Req 20.5)
var migration_fault_step: String = ""

var _backend: StorageBackendScript = null
var _storage_key: String = DEFAULT_STORAGE_KEY


func _init(p_backend: StorageBackendScript, p_storage_key: String = DEFAULT_STORAGE_KEY) -> void:
	_backend = p_backend
	_storage_key = p_storage_key if not p_storage_key.is_empty() else DEFAULT_STORAGE_KEY


func get_backend() -> StorageBackendScript:
	return _backend


func get_storage_key() -> String:
	return _storage_key


func has_saved_graph() -> bool:
	if _backend == null:
		return false
	return _backend.exists(_storage_key)


func save_graph(graph: GraphScript) -> ResultScript:
	if _backend == null:
		return ResultScript.failure("Storage backend is not configured.", "backend_unconfigured") as ResultScript
	if graph == null:
		return ResultScript.failure("Cannot save a null graph.", "null_graph") as ResultScript

	var payload: Dictionary = serialize_graph(graph)
	var val_res: ResultScript = validate_v3_dict(payload)
	if val_res.is_err():
		return ResultScript.failure(val_res.error_message, "invalid_schema") as ResultScript

	var json_text: String = JSON.stringify(payload)
	var bytes: PackedByteArray = json_text.to_utf8_buffer()
	return _backend.write_bytes(_storage_key, bytes)


func load_graph() -> ResultScript:
	if _backend == null:
		return ResultScript.failure("Storage backend is not configured.", "backend_unconfigured") as ResultScript

	var read_res: ResultScript = _backend.read_bytes(_storage_key)
	if read_res.is_err():
		return read_res
	if not (read_res.value is PackedByteArray):
		return ResultScript.failure("Stored data is unreadable.", "read_failed") as ResultScript

	var raw_bytes: PackedByteArray = read_res.value as PackedByteArray
	var raw_text: String = raw_bytes.get_string_from_utf8()
	return deserialize_from_json(raw_text)


func deserialize_from_json(json_text: String) -> ResultScript:
	if json_text.strip_edges().is_empty():
		return ResultScript.failure("Stored graph JSON is empty or corrupt.", "corrupt_json") as ResultScript

	var parser: JSON = JSON.new()
	var parse_err: Error = parser.parse(json_text)
	if parse_err != OK or not (parser.data is Dictionary):
		return ResultScript.failure("Stored graph data is corrupt JSON.", "corrupt_json") as ResultScript

	var raw_dict: Dictionary = parser.data as Dictionary
	if not raw_dict.has("schema_version") or not MigrationsScript.is_whole_int(raw_dict["schema_version"]):
		return ResultScript.failure("Stored graph is missing a valid schema_version.", "invalid_schema") as ResultScript

	var original_version: int = int(raw_dict["schema_version"])
	if original_version > CURRENT_SCHEMA_VERSION:
		return ResultScript.failure(
			"Stored graph uses a newer schema version (%d > %d)." % [original_version, CURRENT_SCHEMA_VERSION],
			"newer_schema_version"
		) as ResultScript
	if original_version < MigrationsScript.MIN_SUPPORTED_SCHEMA_VERSION:
		return ResultScript.failure("Stored graph has an invalid schema version.", "invalid_schema") as ResultScript

	var current_dict: Dictionary = raw_dict
	var migrated_from: int = 0
	if original_version < CURRENT_SCHEMA_VERSION:
		var mig_res: ResultScript = MigrationsScript.migrate_to_current(raw_dict, migration_fault_step)
		if mig_res.is_err():
			return ResultScript.failure(mig_res.error_message, mig_res.error_code) as ResultScript
		current_dict = mig_res.value as Dictionary
		migrated_from = original_version

	var val_res: ResultScript = validate_v3_dict(current_dict, true)
	if val_res.is_err():
		return val_res

	var world_check: Dictionary = _inspect_world_and_overrides(current_dict)
	var graph: GraphScript = _build_graph_from_v3_dict(current_dict, world_check)

	var outcome: LoadOutcome = LoadOutcome.new()
	outcome.graph = graph
	outcome.migrated_from_version = migrated_from
	outcome.open_in_list_view = bool(world_check.get("open_in_list_view", false))
	outcome.skip_auto_generation = bool(world_check.get("skip_auto_generation", false))
	outcome.offer_regeneration = bool(world_check.get("offer_regeneration", false))
	outcome.world_warning_code = str(world_check.get("world_warning_code", ""))
	outcome.world_warning_message = str(world_check.get("world_warning_message", ""))
	outcome.invalid_world_item = str(world_check.get("invalid_world_item", ""))
	return ResultScript.success(outcome) as ResultScript


func delete_node_and_persist(graph_service: GraphServiceScript, node_id: String) -> ResultScript:
	if graph_service == null:
		return ResultScript.failure("GraphService is required.", "invalid_argument") as ResultScript

	var snapshot: GraphScript = graph_service.get_graph().clone() as GraphScript
	var del_res: ResultScript = graph_service.delete_node(node_id)
	if del_res.is_err():
		return del_res

	var save_res: ResultScript = save_graph(graph_service.get_graph())
	if save_res.is_err():
		# Roll back in-memory graph if persistence failed
		graph_service.replace_graph(snapshot)
		return save_res

	return ResultScript.success(node_id) as ResultScript


func delete_all_data(confirmed: bool = true) -> ResultScript:
	if not confirmed:
		return ResultScript.failure("Delete-all was cancelled.", "cancelled") as ResultScript
	if _backend == null:
		return ResultScript.failure("Storage backend is not configured.", "backend_unconfigured") as ResultScript

	if _backend is EncryptedBackendScript:
		return (_backend as EncryptedBackendScript).delete_all(_storage_key)

	# Generic StorageBackend: delete data FIRST, keep key if data deletion fails (Req 21.8, 21.11)
	var data_res: ResultScript = _backend.delete_data(_storage_key)
	if data_res.is_err():
		return ResultScript.failure("Deletion did not finish. You can try again.", "delete_data_failed") as ResultScript

	var key_res: ResultScript = _backend.delete_key()
	if key_res.is_err():
		return ResultScript.failure("Deletion did not finish. You can try again.", "delete_key_failed") as ResultScript

	return ResultScript.success(true) as ResultScript


func serialize_graph(graph: GraphScript) -> Dictionary:
	# Preserve unknown root fields verbatim (Req 20.13); never store generated meshes (Req 7.5)
	var out: Dictionary = graph.extra_fields.duplicate(true)
	out["schema_version"] = CURRENT_SCHEMA_VERSION

	var world_dict: Dictionary = graph.world_extra_fields.duplicate(true)
	world_dict["id"] = graph.world_id
	world_dict["seed"] = graph.world_seed
	world_dict["generator_version"] = graph.generator_version
	out["world"] = world_dict

	var nodes_arr: Array[Dictionary] = []
	for n: NodeScript in graph.nodes:
		var nd: Dictionary = n.extra_fields.duplicate(true)
		nd["id"] = n.id
		nd["stroke_group_id"] = n.stroke_group_id
		nd["label"] = n.label
		nd["category"] = n.meaning_state
		nd["status"] = "hidden" if n.hidden else "active"
		nd["source"] = n.source
		nd["visual"] = {
			"size": n.size_scale,
			"style_id": n.style_id,
			"position": [n.position.x, n.position.y],
		}
		nd["importance"] = n.importance
		nd["overrides"] = {
			"position": bool(n.overrides.get("position", false)),
			"size": bool(n.overrides.get("size", false)),
			"style": bool(n.overrides.get("style", false)),
		}
		nd["updated_at"] = n.updated_at
		nodes_arr.append(nd)
	out["nodes"] = nodes_arr

	var edges_arr: Array[Dictionary] = []
	for e: EdgeScript in graph.edges:
		var ed: Dictionary = e.extra_fields.duplicate(true)
		ed["id"] = e.id
		ed["from"] = e.from_id
		ed["to"] = e.to_id
		ed["relation"] = e.relation
		ed["status"] = e.status
		ed["provenance"] = e.provenance
		edges_arr.append(ed)
	out["edges"] = edges_arr

	var groups_arr: Array[Dictionary] = []
	for sg: StrokeGroupScript in graph.stroke_groups:
		var sgd: Dictionary = sg.extra_fields.duplicate(true)
		sgd["id"] = sg.id
		sgd["stroke_ids"] = sg.stroke_ids.duplicate()
		sgd["node_id"] = sg.node_id
		sgd["free_text"] = sg.free_text
		groups_arr.append(sgd)
	out["stroke_groups"] = groups_arr

	out["preferences"] = graph.preferences.duplicate(true)
	return out


func validate_v3_dict(data: Dictionary, allow_world_fallback: bool = false) -> ResultScript:
	if not data.has("schema_version") or not MigrationsScript.is_whole_int(data["schema_version"]):
		return ResultScript.failure("schema_version must be a positive integer.", "invalid_schema") as ResultScript
	if int(data["schema_version"]) != CURRENT_SCHEMA_VERSION:
		return ResultScript.failure("schema_version must equal %d." % CURRENT_SCHEMA_VERSION, "invalid_schema") as ResultScript

	if not allow_world_fallback:
		var w_check: Dictionary = _inspect_world_and_overrides(data)
		if not str(w_check.get("invalid_world_item", "")).is_empty():
			return ResultScript.failure(str(w_check.get("world_warning_message", "Invalid world metadata.")), "invalid_schema") as ResultScript

	if not data.has("nodes") or not (data["nodes"] is Array):
		return ResultScript.failure("'nodes' must be an array.", "invalid_schema") as ResultScript
	if not data.has("edges") or not (data["edges"] is Array):
		return ResultScript.failure("'edges' must be an array.", "invalid_schema") as ResultScript
	if not data.has("stroke_groups") or not (data["stroke_groups"] is Array):
		return ResultScript.failure("'stroke_groups' must be an array.", "invalid_schema") as ResultScript
	if not data.has("preferences") or not (data["preferences"] is Dictionary):
		return ResultScript.failure("'preferences' must be an object.", "invalid_schema") as ResultScript

	var node_ids: Dictionary = {}
	for item: Variant in data["nodes"] as Array:
		if not (item is Dictionary):
			return ResultScript.failure("Each node must be an object.", "invalid_schema") as ResultScript
		var nd: Dictionary = item as Dictionary
		if not nd.has("id") or not (nd["id"] is String) or str(nd["id"]).strip_edges().is_empty():
			return ResultScript.failure("Each node must have a non-empty string 'id'.", "invalid_schema") as ResultScript
		var nid: String = str(nd["id"])
		if node_ids.has(nid):
			return ResultScript.failure("Duplicate node id found.", "invalid_schema") as ResultScript
		node_ids[nid] = true

		if not nd.has("label") or not (nd["label"] is String) or str(nd["label"]).length() > GraphServiceScript.MAX_LABEL_LENGTH:
			return ResultScript.failure("Node 'label' must be a string of at most 60 characters.", "invalid_schema") as ResultScript
		if not nd.has("importance") or not MigrationsScript.is_whole_int(nd["importance"]):
			return ResultScript.failure("Node 'importance' must be an integer 1..5.", "invalid_schema") as ResultScript
		var imp: int = int(nd["importance"])
		if imp < NodeScript.MIN_IMPORTANCE or imp > NodeScript.MAX_IMPORTANCE:
			return ResultScript.failure("Node 'importance' must be between 1 and 5.", "invalid_schema") as ResultScript
		if not nd.has("category") or not (nd["category"] is String):
			return ResultScript.failure("Node 'category' must be a string.", "invalid_schema") as ResultScript
		var status_str: String = str(nd.get("status", ""))
		if status_str != "active" and status_str != "hidden":
			return ResultScript.failure("Node 'status' must be 'active' or 'hidden'.", "invalid_schema") as ResultScript
		if not nd.has("visual") or not (nd["visual"] is Dictionary):
			return ResultScript.failure("Node 'visual' must be an object.", "invalid_schema") as ResultScript
		var vis: Dictionary = nd["visual"] as Dictionary
		if not _is_finite_number(vis.get("size", null)):
			return ResultScript.failure("Node 'visual.size' must be numeric.", "invalid_schema") as ResultScript
		if not MigrationsScript.is_whole_int(vis.get("style_id", null)):
			return ResultScript.failure("Node 'visual.style_id' must be an integer.", "invalid_schema") as ResultScript
		var st_id: int = int(vis["style_id"])
		if st_id < NodeScript.MIN_STYLE_ID or st_id > NodeScript.MAX_STYLE_ID:
			return ResultScript.failure("Node 'visual.style_id' must be between 0 and 5.", "invalid_schema") as ResultScript
		if not (vis.get("position", null) is Array) or (vis["position"] as Array).size() < 2:
			return ResultScript.failure("Node 'visual.position' must be a 2-number array.", "invalid_schema") as ResultScript
		var pos_arr: Array = vis["position"] as Array
		if not _is_finite_number(pos_arr[0]) or not _is_finite_number(pos_arr[1]):
			return ResultScript.failure("Node 'visual.position' coordinates must be finite numbers.", "invalid_schema") as ResultScript

	var seen_edge_pairs: Dictionary = {}
	for item: Variant in data["edges"] as Array:
		if not (item is Dictionary):
			return ResultScript.failure("Each edge must be an object.", "invalid_schema") as ResultScript
		var ed: Dictionary = item as Dictionary
		if not ed.has("id") or not (ed["id"] is String) or str(ed["id"]).strip_edges().is_empty():
			return ResultScript.failure("Each edge must have a non-empty string 'id'.", "invalid_schema") as ResultScript
		if not (ed.get("from", null) is String) or not (ed.get("to", null) is String):
			return ResultScript.failure("Edge endpoints must be strings.", "invalid_schema") as ResultScript
		var f_id: String = str(ed["from"])
		var t_id: String = str(ed["to"])
		if f_id == t_id:
			return ResultScript.failure("Edge must not be a self-loop.", "invalid_schema") as ResultScript
		if not node_ids.has(f_id) or not node_ids.has(t_id):
			return ResultScript.failure("Edge references a non-existent node.", "invalid_schema") as ResultScript
		var pair_key: String = "%s|%s" % [f_id, t_id] if f_id < t_id else "%s|%s" % [t_id, f_id]
		if seen_edge_pairs.has(pair_key):
			return ResultScript.failure("Duplicate edge between the same pair of nodes.", "invalid_schema") as ResultScript
		seen_edge_pairs[pair_key] = true
		if str(ed.get("status", "")) != EdgeScript.STATUS_CONFIRMED:
			return ResultScript.failure("Edge status must be 'confirmed'.", "invalid_schema") as ResultScript
		if str(ed.get("provenance", "")) != EdgeScript.PROVENANCE_TEEN_CONFIRMED:
			return ResultScript.failure("Edge provenance must be 'teen_confirmed'.", "invalid_schema") as ResultScript

	for item: Variant in data["stroke_groups"] as Array:
		if not (item is Dictionary):
			return ResultScript.failure("Each stroke_group must be an object.", "invalid_schema") as ResultScript
		var sgd: Dictionary = item as Dictionary
		if not (sgd.get("id", null) is String) or str(sgd["id"]).strip_edges().is_empty():
			return ResultScript.failure("StrokeGroup must have a non-empty string 'id'.", "invalid_schema") as ResultScript
		if not (sgd.get("stroke_ids", null) is Array):
			return ResultScript.failure("StrokeGroup 'stroke_ids' must be an array.", "invalid_schema") as ResultScript
		for sid: Variant in sgd["stroke_ids"] as Array:
			if not (sid is String):
				return ResultScript.failure("StrokeGroup 'stroke_ids' must contain only strings.", "invalid_schema") as ResultScript
		if sgd.has("node_id") and not (sgd["node_id"] is String):
			return ResultScript.failure("StrokeGroup 'node_id' must be a string.", "invalid_schema") as ResultScript
		if sgd.has("free_text") and not (sgd["free_text"] is String):
			return ResultScript.failure("StrokeGroup 'free_text' must be a string.", "invalid_schema") as ResultScript

	return ResultScript.success(true) as ResultScript


func _inspect_world_and_overrides(data: Dictionary) -> Dictionary:
	# Checks Req 7.7 (unsupported generator_version) and Req 7.8 (missing/unreadable world_seed, generator_version, overrides)
	var world_val: Variant = data.get("world", null)
	if not (world_val is Dictionary):
		return {
			"open_in_list_view": true,
			"skip_auto_generation": true,
			"offer_regeneration": false,
			"world_warning_code": "invalid_world_seed",
			"world_warning_message": "Stored world seed could not be read. Showing List View instead.",
			"invalid_world_item": "world_seed",
		}

	var world: Dictionary = world_val as Dictionary
	if not world.has("seed") or not MigrationsScript.is_whole_int(world["seed"]):
		return {
			"open_in_list_view": true,
			"skip_auto_generation": true,
			"offer_regeneration": false,
			"world_warning_code": "invalid_world_seed",
			"world_warning_message": "Stored world_seed is missing or unreadable. Showing List View instead.",
			"invalid_world_item": "world_seed",
		}

	if not world.has("generator_version") or not MigrationsScript.is_whole_int(world["generator_version"]):
		return {
			"open_in_list_view": true,
			"skip_auto_generation": true,
			"offer_regeneration": false,
			"world_warning_code": "invalid_generator_version",
			"world_warning_message": "Stored generator_version is missing or unreadable. Showing List View instead.",
			"invalid_world_item": "generator_version",
		}

	var gen_ver: int = int(world["generator_version"])
	if not SUPPORTED_GENERATOR_VERSIONS.has(gen_ver):
		return {
			"open_in_list_view": true,
			"skip_auto_generation": true,
			"offer_regeneration": true,
			"world_warning_code": "unsupported_generator_version",
			"world_warning_message": "Stored generator_version (%d) is unsupported. Showing List View; you can choose to regenerate with the current version." % gen_ver,
			"invalid_world_item": "",
		}

	if data.has("nodes") and data["nodes"] is Array:
		for item: Variant in data["nodes"] as Array:
			if item is Dictionary:
				var nd: Dictionary = item as Dictionary
				if not nd.has("overrides") or not (nd["overrides"] is Dictionary):
					return {
						"open_in_list_view": true,
						"skip_auto_generation": true,
						"offer_regeneration": false,
						"world_warning_code": "invalid_overrides",
						"world_warning_message": "Stored overrides are missing or unreadable. Showing List View instead.",
						"invalid_world_item": "overrides",
					}
				var ov: Dictionary = nd["overrides"] as Dictionary
				for key_name: String in ["position", "size", "style"]:
					if not ov.has(key_name) or typeof(ov[key_name]) != TYPE_BOOL:
						return {
							"open_in_list_view": true,
							"skip_auto_generation": true,
							"offer_regeneration": false,
							"world_warning_code": "invalid_overrides",
							"world_warning_message": "Stored overrides are invalid. Showing List View instead.",
							"invalid_world_item": "overrides",
						}

	return {
		"open_in_list_view": false,
		"skip_auto_generation": false,
		"offer_regeneration": false,
		"world_warning_code": "",
		"world_warning_message": "",
		"invalid_world_item": "",
	}


func _build_graph_from_v3_dict(data: Dictionary, _world_check: Dictionary) -> GraphScript:
	var world: Dictionary = data.get("world", {}) as Dictionary if data.get("world", null) is Dictionary else {}
	var world_seed: int = int(world["seed"]) if world.has("seed") and MigrationsScript.is_whole_int(world["seed"]) else 1
	var gen_ver: int = int(world["generator_version"]) if world.has("generator_version") and MigrationsScript.is_whole_int(world["generator_version"]) else IslandGeneratorScript.CURRENT_GENERATOR_VERSION
	var world_id: String = str(world.get("id", ""))

	var graph: GraphScript = GraphScript.new(world_seed, gen_ver, world_id)
	graph.schema_version = CURRENT_SCHEMA_VERSION
	graph.extra_fields = _extract_unknown_fields(data, ROOT_KNOWN_KEYS)
	graph.world_extra_fields = _extract_unknown_fields(world, WORLD_KNOWN_KEYS)
	graph.preferences = (data.get("preferences", {}) as Dictionary).duplicate(true)

	for item: Variant in data["nodes"] as Array:
		var nd: Dictionary = item as Dictionary
		var node: NodeScript = NodeScript.new(str(nd["id"]))
		node.stroke_group_id = str(nd.get("stroke_group_id", ""))
		node.label = str(nd.get("label", ""))
		node.meaning_state = str(nd.get("category", NodeScript.MEANING_UNKNOWN))
		node.hidden = str(nd.get("status", "active")) == "hidden"
		node.source = str(nd.get("source", ""))
		node.importance = int(nd.get("importance", NodeScript.DEFAULT_IMPORTANCE))
		node.updated_at = str(nd.get("updated_at", ""))

		var vis: Dictionary = nd["visual"] as Dictionary
		var pos_arr: Array = vis["position"] as Array
		node.position = Vector2(float(pos_arr[0]), float(pos_arr[1]))
		node.size_scale = clampf(float(vis["size"]), NodeScript.MIN_SIZE_SCALE, NodeScript.MAX_SIZE_SCALE)
		node.style_id = clampi(int(vis["style_id"]), NodeScript.MIN_STYLE_ID, NodeScript.MAX_STYLE_ID)

		if nd.has("overrides") and nd["overrides"] is Dictionary:
			var ov: Dictionary = nd["overrides"] as Dictionary
			node.overrides = {
				"position": bool(ov.get("position", false)),
				"size": bool(ov.get("size", false)),
				"style": bool(ov.get("style", false)),
			}
		else:
			node.overrides = {"position": false, "size": false, "style": false}

		node.extra_fields = _extract_unknown_fields(nd, NODE_KNOWN_KEYS)
		graph.nodes.append(node)

	for item: Variant in data["edges"] as Array:
		var ed: Dictionary = item as Dictionary
		var edge: EdgeScript = EdgeScript.new(
			str(ed["from"]),
			str(ed["to"]),
			str(ed.get("relation", "")),
			str(ed["id"])
		)
		edge.status = str(ed.get("status", EdgeScript.STATUS_CONFIRMED))
		edge.provenance = str(ed.get("provenance", EdgeScript.PROVENANCE_TEEN_CONFIRMED))
		edge.extra_fields = _extract_unknown_fields(ed, EDGE_KNOWN_KEYS)
		graph.edges.append(edge)

	for item: Variant in data["stroke_groups"] as Array:
		var sgd: Dictionary = item as Dictionary
		var s_ids: Array[String] = []
		for sid: Variant in sgd["stroke_ids"] as Array:
			s_ids.append(str(sid))
		var sg: StrokeGroupScript = StrokeGroupScript.new(str(sgd["id"]), s_ids)
		sg.node_id = str(sgd.get("node_id", ""))
		sg.free_text = str(sgd.get("free_text", ""))
		sg.extra_fields = _extract_unknown_fields(sgd, STROKE_GROUP_KNOWN_KEYS)
		graph.stroke_groups.append(sg)

	return graph


static func _extract_unknown_fields(source_dict: Dictionary, known_keys: Array[String]) -> Dictionary:
	var extras: Dictionary = {}
	for k: Variant in source_dict.keys():
		var ks: String = str(k)
		if not known_keys.has(ks):
			var v: Variant = source_dict[k]
			if v is Dictionary:
				extras[ks] = (v as Dictionary).duplicate(true)
			elif v is Array:
				extras[ks] = (v as Array).duplicate(true)
			else:
				extras[ks] = v
	return extras


static func _is_finite_number(val: Variant) -> bool:
	var t: int = typeof(val)
	if t == TYPE_INT:
		return true
	if t == TYPE_FLOAT:
		var f: float = float(val)
		return not is_nan(f) and not is_inf(f)
	return false
