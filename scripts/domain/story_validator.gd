class_name StoryValidator
extends RefCounted

const ALLOWED_STORY_KEYS: Array[String] = [
	"story_id",
	"schema_version",
	"title",
	"review_status",
	"reviewer_record",
	"safety_topics",
	"concern_tags",
	"character",
	"starting_scene_id",
	"scenes",
]

const ALLOWED_CHARACTER_KEYS: Array[String] = [
	"name",
	"flaw",
	"role",
]

const ALLOWED_REVIEWER_KEYS: Array[String] = [
	"reviewer_role",
	"review_date",
	"review_scope",
	"is_synthetic",
]

const ALLOWED_SCENE_KEYS: Array[String] = [
	"scene_id",
	"text",
	"is_ending",
	"choices",
	"practical_step",
	"trusted_human_prompt",
	"ending_tone",
]

const ALLOWED_CHOICE_KEYS: Array[String] = [
	"choice_id",
	"text",
	"target_scene_id",
	"vignette",
]

const ALLOWED_ENDING_TONES: Array[String] = [
	"",
	"challenging",
	"mixed",
	"hopeful",
	"neutral",
]

const SCRIPT_LIKE_KEYS: Array[String] = [
	"script",
	"code",
	"eval",
	"exec",
	"gdscript",
	"expression",
	"callback",
	"on_enter",
	"on_exit",
]

const PLACEHOLDER_TOKENS: Array[String] = [
	"placeholder",
	"tbd",
	"synthetic",
	"test",
	"todo",
	"dummy",
	"fake",
	"sample",
	"n/a",
	"none",
	"xxx",
]

const MAX_SCENES: int = 200
const MAX_CHOICES_PER_SCENE: int = 6
const MAX_TOPICS: int = 10


class ValidationResult:
	extends RefCounted

	var is_valid: bool = true
	var violations: Array[Dictionary] = []


	func add_violation(location: String, code: String, message: String) -> void:
		is_valid = false
		violations.append({
			"location": location,
			"code": code,
			"message": message,
		})


	func is_ok() -> bool:
		return is_valid


	func is_err() -> bool:
		return not is_valid


	func has_code(code: String) -> bool:
		for v: Dictionary in violations:
			if str(v.get("code", "")) == code:
				return true
		return false


	func get_violation_locations() -> Array[String]:
		var locs: Array[String] = []
		for v: Dictionary in violations:
			locs.append(str(v.get("location", "")))
		return locs


	func get_messages() -> Array[String]:
		var msgs: Array[String] = []
		for v: Dictionary in violations:
			msgs.append(str(v.get("message", "")))
		return msgs


	func format_summary() -> String:
		if is_valid:
			return "OK"
		var parts: Array[String] = []
		for v: Dictionary in violations:
			parts.append("[%s] %s: %s" % [
				str(v.get("code", "")),
				str(v.get("location", "")),
				str(v.get("message", "")),
			])
		return "; ".join(parts)


static func validate_json(json_text: String) -> ValidationResult:
	var result: ValidationResult = ValidationResult.new()
	var parser: JSON = JSON.new()
	var err: Error = parser.parse(json_text)
	if err != OK:
		result.add_violation(
			"root",
			"invalid_json",
			"Invalid JSON syntax at line %d: %s" % [parser.get_error_line(), parser.get_error_message()]
		)
		return result
	return validate_dict(parser.data)


static func validate_dict(data: Variant) -> ValidationResult:
	var result: ValidationResult = ValidationResult.new()
	if not (data is Dictionary):
		result.add_violation("root", "invalid_type", "Story root must be a JSON object.")
		return result

	var root: Dictionary = data as Dictionary
	_check_allowed_keys(root, ALLOWED_STORY_KEYS, "story", result)

	# 1. story_id (1..64)
	_validate_required_string(root, "story_id", "story_id", 1, 64, result)

	# 2. schema_version (positive int)
	if not root.has("schema_version"):
		result.add_violation("schema_version", "missing_field", "Missing required field 'schema_version'.")
	elif not _is_positive_int(root["schema_version"]):
		result.add_violation("schema_version", "invalid_value", "'schema_version' must be a positive integer.")

	# 3. title (1..120)
	_validate_required_string(root, "title", "title", 1, 120, result)

	# 4. review_status ("reviewed" | "unreviewed")
	var review_status: String = ""
	if not root.has("review_status"):
		result.add_violation("review_status", "missing_field", "Missing required field 'review_status'.")
	elif not (root["review_status"] is String):
		result.add_violation("review_status", "invalid_type", "'review_status' must be a string.")
	else:
		review_status = str(root["review_status"])
		if review_status != "reviewed" and review_status != "unreviewed":
			result.add_violation("review_status", "invalid_value", "'review_status' must be 'reviewed' or 'unreviewed'.")

	# 5. reviewer_record (Req 13.1, 13.10, 13.11)
	_validate_reviewer_record(root, review_status, result)

	# 6. safety_topics (1..10 non-empty strings)
	_validate_string_array(root, "safety_topics", "safety_topics", 1, MAX_TOPICS, true, result)

	# 6b. optional concern_tags (0..10 non-empty strings)
	if root.has("concern_tags"):
		_validate_string_array(root, "concern_tags", "concern_tags", 0, MAX_TOPICS, false, result)

	# 7. character (required object with name & stated flaw)
	_validate_character(root, result)

	# 8. starting_scene_id (1..64)
	var starting_scene_id: String = _validate_required_string(root, "starting_scene_id", "starting_scene_id", 1, 64, result)

	# 9. scenes (1..200) and structural graph checks
	_validate_scenes_and_graph(root, starting_scene_id, result)

	return result


static func _validate_reviewer_record(root: Dictionary, review_status: String, result: ValidationResult) -> void:
	if not root.has("reviewer_record"):
		result.add_violation("reviewer_record", "missing_field", "Missing required field 'reviewer_record'.")
		return
	if not (root["reviewer_record"] is Dictionary):
		result.add_violation("reviewer_record", "invalid_type", "'reviewer_record' must be a JSON object.")
		return

	var rec: Dictionary = root["reviewer_record"] as Dictionary
	_check_allowed_keys(rec, ALLOWED_REVIEWER_KEYS, "reviewer_record", result)

	var role_val: String = ""
	var date_val: String = ""
	var scope_val: String = ""
	var is_syn: bool = false

	if rec.has("reviewer_role"):
		if not (rec["reviewer_role"] is String):
			result.add_violation("reviewer_record.reviewer_role", "invalid_type", "'reviewer_role' must be a string.")
		else:
			role_val = str(rec["reviewer_role"]).strip_edges()
			if role_val.length() > 120:
				result.add_violation("reviewer_record.reviewer_role", "invalid_length", "'reviewer_role' exceeds 120 characters.")

	if rec.has("review_date"):
		if not (rec["review_date"] is String):
			result.add_violation("reviewer_record.review_date", "invalid_type", "'review_date' must be a string.")
		else:
			date_val = str(rec["review_date"]).strip_edges()
			if date_val.length() > 40:
				result.add_violation("reviewer_record.review_date", "invalid_length", "'review_date' exceeds 40 characters.")

	if rec.has("review_scope"):
		if not (rec["review_scope"] is String):
			result.add_violation("reviewer_record.review_scope", "invalid_type", "'review_scope' must be a string.")
		else:
			scope_val = str(rec["review_scope"]).strip_edges()
			if scope_val.length() > 300:
				result.add_violation("reviewer_record.review_scope", "invalid_length", "'review_scope' exceeds 300 characters.")

	if rec.has("is_synthetic"):
		if typeof(rec["is_synthetic"]) != TYPE_BOOL:
			result.add_violation("reviewer_record.is_synthetic", "invalid_type", "'is_synthetic' must be a boolean.")
		else:
			is_syn = bool(rec["is_synthetic"])

	if review_status == "reviewed":
		# Req 13.10: missing or empty required reviewer fields
		if role_val.is_empty():
			result.add_violation("reviewer_record.reviewer_role", "missing_reviewer_field", "Reviewed story requires non-empty 'reviewer_role'.")
		if date_val.is_empty():
			result.add_violation("reviewer_record.review_date", "missing_reviewer_field", "Reviewed story requires non-empty 'review_date'.")
		if scope_val.is_empty():
			result.add_violation("reviewer_record.review_scope", "missing_reviewer_field", "Reviewed story requires non-empty 'review_scope'.")

		# Req 13.11: synthetic or placeholder reviewer record
		if is_syn:
			result.add_violation("reviewer_record.is_synthetic", "synthetic_reviewer_record", "Reviewer_Record is not genuine (marked synthetic).")
		if not role_val.is_empty() and _looks_like_placeholder(role_val):
			result.add_violation("reviewer_record.reviewer_role", "synthetic_reviewer_record", "Reviewer_Record is not genuine (placeholder reviewer_role).")
		if not date_val.is_empty() and _looks_like_placeholder(date_val):
			result.add_violation("reviewer_record.review_date", "synthetic_reviewer_record", "Reviewer_Record is not genuine (placeholder review_date).")
		if not scope_val.is_empty() and _looks_like_placeholder(scope_val):
			result.add_violation("reviewer_record.review_scope", "synthetic_reviewer_record", "Reviewer_Record is not genuine (placeholder review_scope).")


static func _validate_character(root: Dictionary, result: ValidationResult) -> void:
	if not root.has("character"):
		result.add_violation("character", "missing_field", "Missing required field 'character'.")
		return
	if not (root["character"] is Dictionary):
		result.add_violation("character", "invalid_type", "'character' must be a JSON object.")
		return

	var ch: Dictionary = root["character"] as Dictionary
	_check_allowed_keys(ch, ALLOWED_CHARACTER_KEYS, "character", result)
	_validate_required_string(ch, "name", "character.name", 1, 80, result)
	_validate_required_string(ch, "flaw", "character.flaw", 1, 300, result)
	if ch.has("role"):
		if not (ch["role"] is String):
			result.add_violation("character.role", "invalid_type", "'character.role' must be a string.")
		elif str(ch["role"]).length() > 120:
			result.add_violation("character.role", "invalid_length", "'character.role' exceeds 120 characters.")


static func _validate_scenes_and_graph(root: Dictionary, starting_scene_id: String, result: ValidationResult) -> void:
	if not root.has("scenes"):
		result.add_violation("scenes", "missing_field", "Missing required field 'scenes'.")
		return
	if not (root["scenes"] is Array):
		result.add_violation("scenes", "invalid_type", "'scenes' must be an array.")
		return

	var scenes_arr: Array = root["scenes"] as Array
	if scenes_arr.is_empty() or scenes_arr.size() > MAX_SCENES:
		result.add_violation("scenes", "invalid_length", "'scenes' must contain between 1 and %d scenes." % MAX_SCENES)
		if scenes_arr.is_empty():
			return

	var scene_ids: Dictionary = {} # scene_id -> index
	var scene_order: Array[String] = []
	var ending_flags: Dictionary = {} # scene_id -> bool
	var adj: Dictionary = {} # scene_id -> Array[String] (existing targets only)
	var pending_targets: Array[Dictionary] = []

	for i: int in range(scenes_arr.size()):
		var loc: String = "scenes[%d]" % i
		if not (scenes_arr[i] is Dictionary):
			result.add_violation(loc, "invalid_type", "Each scene must be a JSON object.")
			continue

		var sc: Dictionary = scenes_arr[i] as Dictionary
		_check_allowed_keys(sc, ALLOWED_SCENE_KEYS, loc, result)

		var sid: String = _validate_required_string(sc, "scene_id", "%s.scene_id" % loc, 1, 64, result)
		_validate_required_string(sc, "text", "%s.text" % loc, 1, 2000, result)

		var is_ending: bool = false
		var has_valid_ending_flag: bool = false
		if not sc.has("is_ending"):
			result.add_violation("%s.is_ending" % loc, "missing_field", "Missing required field 'is_ending'.")
		elif typeof(sc["is_ending"]) != TYPE_BOOL:
			result.add_violation("%s.is_ending" % loc, "invalid_type", "'is_ending' must be a boolean.")
		else:
			is_ending = bool(sc["is_ending"])
			has_valid_ending_flag = true

		# Optional ending fields
		if sc.has("practical_step"):
			if not (sc["practical_step"] is String):
				result.add_violation("%s.practical_step" % loc, "invalid_type", "'practical_step' must be a string.")
			elif str(sc["practical_step"]).length() > 500:
				result.add_violation("%s.practical_step" % loc, "invalid_length", "'practical_step' exceeds 500 characters.")

		if sc.has("trusted_human_prompt"):
			if not (sc["trusted_human_prompt"] is String):
				result.add_violation("%s.trusted_human_prompt" % loc, "invalid_type", "'trusted_human_prompt' must be a string.")
			elif str(sc["trusted_human_prompt"]).length() > 500:
				result.add_violation("%s.trusted_human_prompt" % loc, "invalid_length", "'trusted_human_prompt' exceeds 500 characters.")

		if sc.has("ending_tone"):
			if not (sc["ending_tone"] is String):
				result.add_violation("%s.ending_tone" % loc, "invalid_type", "'ending_tone' must be a string.")
			elif not ALLOWED_ENDING_TONES.has(str(sc["ending_tone"])):
				result.add_violation("%s.ending_tone" % loc, "invalid_value", "'ending_tone' must be one of challenging, mixed, hopeful, neutral, or empty.")

		if not sid.is_empty():
			if scene_ids.has(sid):
				result.add_violation("%s.scene_id" % loc, "duplicate_scene_id", "Duplicate scene_id '%s'." % sid)
			else:
				scene_ids[sid] = i
				scene_order.append(sid)
				ending_flags[sid] = is_ending
				adj[sid] = []

		if not sc.has("choices"):
			result.add_violation("%s.choices" % loc, "missing_field", "Missing required field 'choices'.")
			continue
		if not (sc["choices"] is Array):
			result.add_violation("%s.choices" % loc, "invalid_type", "'choices' must be an array.")
			continue

		var choices_arr: Array = sc["choices"] as Array
		if choices_arr.size() > MAX_CHOICES_PER_SCENE:
			result.add_violation("%s.choices" % loc, "invalid_length", "Scene '%s' has more than %d choices." % [sid, MAX_CHOICES_PER_SCENE])

		# Req 13.9: non-ending scene with zero choices
		if has_valid_ending_flag and not is_ending and choices_arr.is_empty():
			result.add_violation(
				"%s.choices" % loc,
				"non_ending_zero_choices",
				"Non-ending scene '%s' has zero choices." % sid
			)

		var seen_choice_ids: Dictionary = {}
		for j: int in range(choices_arr.size()):
			var cloc: String = "%s.choices[%d]" % [loc, j]
			if not (choices_arr[j] is Dictionary):
				result.add_violation(cloc, "invalid_type", "Each choice must be a JSON object.")
				continue

			var ch: Dictionary = choices_arr[j] as Dictionary
			_check_allowed_keys(ch, ALLOWED_CHOICE_KEYS, cloc, result)

			var cid: String = _validate_required_string(ch, "choice_id", "%s.choice_id" % cloc, 1, 64, result)
			if not cid.is_empty():
				if seen_choice_ids.has(cid):
					result.add_violation("%s.choice_id" % cloc, "duplicate_choice_id", "Duplicate choice_id '%s' in scene '%s'." % [cid, sid])
				else:
					seen_choice_ids[cid] = true

			_validate_required_string(ch, "text", "%s.text" % cloc, 1, 200, result)
			var target_id: String = _validate_required_string(ch, "target_scene_id", "%s.target_scene_id" % cloc, 1, 64, result)
			_validate_required_string(ch, "vignette", "%s.vignette" % cloc, 1, 1000, result)

			if not sid.is_empty() and not target_id.is_empty():
				pending_targets.append({
					"scene_id": sid,
					"choice_id": cid,
					"target_scene_id": target_id,
					"location": "%s.target_scene_id" % cloc,
				})

	# Graph check 1: starting_scene_id exists
	if not starting_scene_id.is_empty() and not scene_ids.has(starting_scene_id):
		result.add_violation(
			"starting_scene_id",
			"missing_starting_scene",
			"Starting scene '%s' does not exist in scenes." % starting_scene_id
		)

	# Graph check 2 (Req 13.7): missing target_scene_id references
	var rev_adj: Dictionary = {}
	for sid: String in scene_order:
		rev_adj[sid] = []

	for edge_info: Dictionary in pending_targets:
		var from_id: String = str(edge_info["scene_id"])
		var ch_id: String = str(edge_info["choice_id"])
		var to_id: String = str(edge_info["target_scene_id"])
		var edge_loc: String = str(edge_info["location"])
		if not scene_ids.has(to_id):
			result.add_violation(
				edge_loc,
				"missing_target_scene",
				"Scene '%s' choice '%s' references missing target scene '%s'." % [from_id, ch_id, to_id]
			)
		elif adj.has(from_id):
			(adj[from_id] as Array).append(to_id)
			(rev_adj[to_id] as Array).append(from_id)

	# Graph check 3 (Req 13.8): reachability from starting_scene_id via BFS
	if not starting_scene_id.is_empty() and scene_ids.has(starting_scene_id):
		var visited: Dictionary = {}
		var queue: Array[String] = [starting_scene_id]
		visited[starting_scene_id] = true
		var head: int = 0
		while head < queue.size():
			var curr: String = queue[head]
			head += 1
			var neighbors: Array = adj.get(curr, []) as Array
			for nxt_var: Variant in neighbors:
				var nxt: String = str(nxt_var)
				if not visited.has(nxt):
					visited[nxt] = true
					queue.append(nxt)

		for sid: String in scene_order:
			if not visited.has(sid):
				var idx: int = int(scene_ids[sid])
				result.add_violation(
					"scenes[%d]" % idx,
					"unreachable_scene",
					"Scene '%s' is not reachable from starting scene '%s'." % [sid, starting_scene_id]
				)

	# Graph check 4 (Req 13.15): Tarjan SCC cycle-without-ending detection
	var can_reach_ending: Dictionary = {}
	var rev_queue: Array[String] = []
	for sid: String in scene_order:
		if bool(ending_flags.get(sid, false)):
			can_reach_ending[sid] = true
			rev_queue.append(sid)

	var rev_head: int = 0
	while rev_head < rev_queue.size():
		var curr: String = rev_queue[rev_head]
		rev_head += 1
		var parents: Array = rev_adj.get(curr, []) as Array
		for p_var: Variant in parents:
			var p: String = str(p_var)
			if not can_reach_ending.has(p):
				can_reach_ending[p] = true
				rev_queue.append(p)

	var sccs: Array[Array] = _tarjan_scc(scene_order, adj)
	for scc: Array in sccs:
		var is_cycle: bool = false
		if scc.size() > 1:
			is_cycle = true
		elif scc.size() == 1:
			var sole: String = str(scc[0])
			var sole_neighbors: Array = adj.get(sole, []) as Array
			if sole_neighbors.has(sole):
				is_cycle = true

		if not is_cycle:
			continue

		var has_unending_member: bool = false
		for m_var: Variant in scc:
			if not can_reach_ending.has(str(m_var)):
				has_unending_member = true
				break

		if has_unending_member:
			var cycle_ids: Array[String] = []
			for m_var: Variant in scc:
				cycle_ids.append(str(m_var))
			cycle_ids.sort()
			result.add_violation(
				"scenes",
				"cycle_without_ending",
				"Cycle with no path to an ending scene detected involving scenes: %s" % ", ".join(cycle_ids)
			)


static func _tarjan_scc(nodes: Array[String], adj: Dictionary) -> Array[Array]:
	var index_counter: int = 0
	var indices: Dictionary = {}
	var lowlinks: Dictionary = {}
	var on_stack: Dictionary = {}
	var tarjan_stack: Array[String] = []
	var sccs: Array[Array] = []

	for start_node: String in nodes:
		if indices.has(start_node):
			continue

		indices[start_node] = index_counter
		lowlinks[start_node] = index_counter
		index_counter += 1
		tarjan_stack.append(start_node)
		on_stack[start_node] = true

		var call_stack: Array[Dictionary] = [{"node": start_node, "ni": 0}]
		while not call_stack.is_empty():
			var top: Dictionary = call_stack[call_stack.size() - 1]
			var u: String = str(top["node"])
			var ni: int = int(top["ni"])
			var neighbors: Array = adj.get(u, []) as Array

			if ni < neighbors.size():
				top["ni"] = ni + 1
				var w: String = str(neighbors[ni])
				if not indices.has(w):
					indices[w] = index_counter
					lowlinks[w] = index_counter
					index_counter += 1
					tarjan_stack.append(w)
					on_stack[w] = true
					call_stack.append({"node": w, "ni": 0})
				elif bool(on_stack.get(w, false)):
					lowlinks[u] = mini(int(lowlinks[u]), int(indices[w]))
			else:
				call_stack.pop_back()
				if not call_stack.is_empty():
					var parent: String = str(call_stack[call_stack.size() - 1]["node"])
					lowlinks[parent] = mini(int(lowlinks[parent]), int(lowlinks[u]))
				if int(lowlinks[u]) == int(indices[u]):
					var scc: Array = []
					while not tarjan_stack.is_empty():
						var popped: String = tarjan_stack.pop_back()
						on_stack[popped] = false
						scc.append(popped)
						if popped == u:
							break
					sccs.append(scc)

	return sccs


static func _check_allowed_keys(dict: Dictionary, allowed: Array[String], path_prefix: String, result: ValidationResult) -> void:
	for k_var: Variant in dict.keys():
		var k: String = str(k_var)
		if not allowed.has(k):
			var loc: String = "%s.%s" % [path_prefix, k]
			if SCRIPT_LIKE_KEYS.has(k.to_lower()):
				result.add_violation(loc, "unknown_field", "Executable or script field '%s' is forbidden (data-only schema)." % k)
			else:
				result.add_violation(loc, "unknown_field", "Unknown field '%s' is not allowed by Story_JSON schema." % k)


static func _validate_required_string(
	dict: Dictionary,
	key: String,
	location: String,
	min_len: int,
	max_len: int,
	result: ValidationResult
) -> String:
	if not dict.has(key):
		result.add_violation(location, "missing_field", "Missing required field '%s'." % key)
		return ""
	if not (dict[key] is String):
		result.add_violation(location, "invalid_type", "Field '%s' must be a string." % key)
		return ""
	var val: String = str(dict[key])
	var trimmed: String = val.strip_edges()
	if trimmed.length() < min_len or val.length() > max_len:
		result.add_violation(
			location,
			"invalid_length",
			"Field '%s' must be %d to %d characters." % [key, min_len, max_len]
		)
	return val


static func _validate_string_array(
	dict: Dictionary,
	key: String,
	location: String,
	min_count: int,
	max_count: int,
	required: bool,
	result: ValidationResult
) -> void:
	if not dict.has(key):
		if required:
			result.add_violation(location, "missing_field", "Missing required field '%s'." % key)
		return
	if not (dict[key] is Array):
		result.add_violation(location, "invalid_type", "Field '%s' must be an array of strings." % key)
		return
	var arr: Array = dict[key] as Array
	if arr.size() < min_count or arr.size() > max_count:
		result.add_violation(location, "invalid_length", "Field '%s' must contain %d to %d entries." % [key, min_count, max_count])
	for i: int in range(arr.size()):
		if not (arr[i] is String) or str(arr[i]).strip_edges().is_empty():
			result.add_violation("%s[%d]" % [location, i], "invalid_value", "Each entry in '%s' must be a non-empty string." % key)


static func _is_positive_int(val: Variant) -> bool:
	var t: int = typeof(val)
	if t == TYPE_INT:
		return int(val) >= 1
	if t == TYPE_FLOAT:
		var f: float = float(val)
		return is_finite(f) and f >= 1.0 and f == floor(f)
	return false


static func _looks_like_placeholder(text: String) -> bool:
	var lower: String = text.strip_edges().to_lower()
	if PLACEHOLDER_TOKENS.has(lower):
		return true
	var cleaned: String = lower.replace("-", " ").replace("_", " ").replace(".", " ").replace(",", " ")
	var tokens: PackedStringArray = cleaned.split(" ", false)
	for tok: String in tokens:
		if PLACEHOLDER_TOKENS.has(tok):
			return true
	return false
