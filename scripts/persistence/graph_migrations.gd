class_name GraphMigrations
extends RefCounted

const ResultScript := preload("res://scripts/domain/result.gd")
const NodeScript := preload("res://scripts/domain/node_model.gd")
const EdgeScript := preload("res://scripts/domain/edge_model.gd")

const MIN_SUPPORTED_SCHEMA_VERSION: int = 1
const CURRENT_SCHEMA_VERSION: int = 3

const DEFAULT_PREFERENCES: Dictionary = {
	"text_scale": 1.0,
	"high_contrast": false,
	"reduced_motion": false,
	"low_graphics": false,
	"hide_intense_visuals": false,
	"language": "en",
	"user_customized": false,
}


static func is_whole_int(val: Variant) -> bool:
	var t: int = typeof(val)
	if t == TYPE_INT:
		return true
	if t == TYPE_FLOAT:
		var f: float = float(val)
		if is_nan(f) or is_inf(f):
			return false
		return floor(f) == f
	return false


static func migrate_to_current(raw_dict: Dictionary, fault_step: String = "") -> ResultScript:
	if not raw_dict.has("schema_version") or not is_whole_int(raw_dict["schema_version"]):
		return ResultScript.failure("Missing or invalid schema_version.", "invalid_schema") as ResultScript

	var version: int = int(raw_dict["schema_version"])
	if version < MIN_SUPPORTED_SCHEMA_VERSION:
		return ResultScript.failure("Unsupported schema_version: %d." % version, "invalid_schema") as ResultScript
	if version > CURRENT_SCHEMA_VERSION:
		return ResultScript.failure(
			"Stored data uses a newer schema version (%d > %d)." % [version, CURRENT_SCHEMA_VERSION],
			"newer_schema_version"
		) as ResultScript

	# Operate exclusively on a deep copy so original input is never modified (Req 20.5)
	var working: Dictionary = raw_dict.duplicate(true)

	if version == 1:
		if fault_step == "v1_to_v2":
			return ResultScript.failure("Migration from schema v1 to v2 failed.", "migration_failed") as ResultScript
		var r12: ResultScript = migrate_v1_to_v2(working)
		if r12.is_err():
			return ResultScript.failure(r12.error_message, "migration_failed") as ResultScript
		working = r12.value as Dictionary
		version = 2

	if version == 2:
		if fault_step == "v2_to_v3":
			return ResultScript.failure("Migration from schema v2 to v3 failed.", "migration_failed") as ResultScript
		var r23: ResultScript = migrate_v2_to_v3(working)
		if r23.is_err():
			return ResultScript.failure(r23.error_message, "migration_failed") as ResultScript
		working = r23.value as Dictionary
		version = 3

	return ResultScript.success(working) as ResultScript


static func migrate_v1_to_v2(v1_dict: Dictionary) -> ResultScript:
	var out: Dictionary = v1_dict.duplicate(true)

	if not out.has("nodes") or not (out["nodes"] is Array):
		return ResultScript.failure("v1 migration failed: 'nodes' array is missing or invalid.", "migration_failed") as ResultScript
	if not out.has("edges") or not (out["edges"] is Array):
		return ResultScript.failure("v1 migration failed: 'edges' array is missing or invalid.", "migration_failed") as ResultScript

	# Lift flat world fields into nested 'world' dictionary if not already nested
	var world_dict: Dictionary = {}
	if out.has("world"):
		if not (out["world"] is Dictionary):
			return ResultScript.failure("v1 migration failed: 'world' must be an object.", "migration_failed") as ResultScript
		world_dict = (out["world"] as Dictionary).duplicate(true)
	else:
		if out.has("world_id"):
			world_dict["id"] = str(out["world_id"])
			out.erase("world_id")
		else:
			world_dict["id"] = NodeScript.generate_stable_id("world")
		if out.has("world_seed"):
			world_dict["seed"] = out["world_seed"]
			out.erase("world_seed")
		if out.has("generator_version"):
			world_dict["generator_version"] = out["generator_version"]
			out.erase("generator_version")
	out["world"] = world_dict

	# Ensure stroke_groups array exists
	if not out.has("stroke_groups"):
		out["stroke_groups"] = []
	elif not (out["stroke_groups"] is Array):
		return ResultScript.failure("v1 migration failed: 'stroke_groups' must be an array.", "migration_failed") as ResultScript

	# Upgrade nodes: hidden -> status, ensure overrides dict exists
	var upgraded_nodes: Array[Dictionary] = []
	for item: Variant in out["nodes"] as Array:
		if not (item is Dictionary):
			return ResultScript.failure("v1 migration failed: node entry must be an object.", "migration_failed") as ResultScript
		var n: Dictionary = (item as Dictionary).duplicate(true)
		if not n.has("status"):
			var is_hidden: bool = bool(n.get("hidden", false))
			n["status"] = "hidden" if is_hidden else "active"
		n.erase("hidden")
		if not n.has("overrides"):
			n["overrides"] = {
				"position": false,
				"size": false,
				"style": false,
			}
		upgraded_nodes.append(n)
	out["nodes"] = upgraded_nodes

	# Upgrade edges: from_id/to_id -> from/to
	var upgraded_edges: Array[Dictionary] = []
	for item: Variant in out["edges"] as Array:
		if not (item is Dictionary):
			return ResultScript.failure("v1 migration failed: edge entry must be an object.", "migration_failed") as ResultScript
		var e: Dictionary = (item as Dictionary).duplicate(true)
		if not e.has("from") and e.has("from_id"):
			e["from"] = e["from_id"]
			e.erase("from_id")
		if not e.has("to") and e.has("to_id"):
			e["to"] = e["to_id"]
			e.erase("to_id")
		if not e.has("status"):
			e["status"] = EdgeScript.STATUS_CONFIRMED
		if not e.has("provenance"):
			e["provenance"] = EdgeScript.PROVENANCE_TEEN_CONFIRMED
		if not e.has("relation"):
			e["relation"] = ""
		upgraded_edges.append(e)
	out["edges"] = upgraded_edges

	out["schema_version"] = 2
	return ResultScript.success(out) as ResultScript


static func migrate_v2_to_v3(v2_dict: Dictionary) -> ResultScript:
	var out: Dictionary = v2_dict.duplicate(true)

	if not out.has("nodes") or not (out["nodes"] is Array):
		return ResultScript.failure("v2 migration failed: 'nodes' array is missing or invalid.", "migration_failed") as ResultScript
	if not out.has("edges") or not (out["edges"] is Array):
		return ResultScript.failure("v2 migration failed: 'edges' array is missing or invalid.", "migration_failed") as ResultScript
	if not out.has("stroke_groups") or not (out["stroke_groups"] is Array):
		return ResultScript.failure("v2 migration failed: 'stroke_groups' array is missing or invalid.", "migration_failed") as ResultScript

	# Merge defaults into preferences without clobbering existing values or unknown fields
	var prefs: Dictionary = DEFAULT_PREFERENCES.duplicate(true)
	if out.has("preferences"):
		if not (out["preferences"] is Dictionary):
			return ResultScript.failure("v2 migration failed: 'preferences' must be an object.", "migration_failed") as ResultScript
		var existing_prefs: Dictionary = out["preferences"] as Dictionary
		for k: Variant in existing_prefs.keys():
			prefs[k] = existing_prefs[k]
	out["preferences"] = prefs

	# Normalize nodes into v3 shape (category, visual, status, overrides), preserving unknown keys
	var upgraded_nodes: Array[Dictionary] = []
	for item: Variant in out["nodes"] as Array:
		if not (item is Dictionary):
			return ResultScript.failure("v2 migration failed: node entry must be an object.", "migration_failed") as ResultScript
		var n: Dictionary = (item as Dictionary).duplicate(true)
		if not n.has("category"):
			n["category"] = str(n.get("meaning_state", NodeScript.MEANING_UNKNOWN))
		n.erase("meaning_state")
		if not n.has("status"):
			n["status"] = "hidden" if bool(n.get("hidden", false)) else "active"
		n.erase("hidden")
		if not n.has("stroke_group_id"):
			n["stroke_group_id"] = ""
		if not n.has("label"):
			n["label"] = ""
		if not n.has("source"):
			n["source"] = ""
		if not n.has("importance"):
			n["importance"] = NodeScript.DEFAULT_IMPORTANCE
		if not n.has("updated_at"):
			n["updated_at"] = ""

		if not n.has("visual") or not (n["visual"] is Dictionary):
			var pos_arr: Array = [0.0, 0.0]
			if n.has("position") and n["position"] is Array and (n["position"] as Array).size() >= 2:
				var raw_pos: Array = n["position"] as Array
				pos_arr = [float(raw_pos[0]), float(raw_pos[1])]
			var size_val: float = float(n.get("size_scale", 1.0))
			var style_val: int = int(n.get("style_id", 0))
			n["visual"] = {
				"size": size_val,
				"style_id": style_val,
				"position": pos_arr,
			}
		n.erase("position")
		n.erase("size_scale")
		n.erase("style_id")

		upgraded_nodes.append(n)
	out["nodes"] = upgraded_nodes

	# Normalize edges into v3 shape, preserving unknown keys
	var upgraded_edges: Array[Dictionary] = []
	for item: Variant in out["edges"] as Array:
		if not (item is Dictionary):
			return ResultScript.failure("v2 migration failed: edge entry must be an object.", "migration_failed") as ResultScript
		var e: Dictionary = (item as Dictionary).duplicate(true)
		if not e.has("from") and e.has("from_id"):
			e["from"] = e["from_id"]
			e.erase("from_id")
		if not e.has("to") and e.has("to_id"):
			e["to"] = e["to_id"]
			e.erase("to_id")
		if not e.has("relation"):
			e["relation"] = ""
		if not e.has("status"):
			e["status"] = EdgeScript.STATUS_CONFIRMED
		if not e.has("provenance"):
			e["provenance"] = EdgeScript.PROVENANCE_TEEN_CONFIRMED
		upgraded_edges.append(e)
	out["edges"] = upgraded_edges

	# Normalize stroke_groups into v3 shape, preserving unknown keys
	var upgraded_groups: Array[Dictionary] = []
	for item: Variant in out["stroke_groups"] as Array:
		if not (item is Dictionary):
			return ResultScript.failure("v2 migration failed: stroke_group entry must be an object.", "migration_failed") as ResultScript
		var sg: Dictionary = (item as Dictionary).duplicate(true)
		if not sg.has("stroke_ids"):
			sg["stroke_ids"] = []
		if not sg.has("node_id"):
			sg["node_id"] = ""
		if not sg.has("free_text"):
			sg["free_text"] = ""
		upgraded_groups.append(sg)
	out["stroke_groups"] = upgraded_groups

	out["schema_version"] = CURRENT_SCHEMA_VERSION
	return ResultScript.success(out) as ResultScript
