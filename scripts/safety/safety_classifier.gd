class_name SafetyClassifier
extends RefCounted

const ResultScript := preload("res://scripts/domain/result.gd")

const DEFAULT_TERMS_PATH: String = "res://content/safety_terms.json"
const TOPIC_BULLYING: String = "bullying"
const TOPIC_ABUSE: String = "abuse"
const TOPIC_DANGER: String = "danger"
const TOPIC_ACUTE_CRISIS: String = "acute_crisis"

const SUPPORTED_TOPICS: Array[String] = [
	TOPIC_BULLYING,
	TOPIC_ABUSE,
	TOPIC_DANGER,
	TOPIC_ACUTE_CRISIS,
]


class SafetyResult extends RefCounted:
	const STATUS_MATCHED: String = "matched"
	const STATUS_NO_MATCH: String = "no_match"
	const STATUS_ERROR: String = "error"

	var status: String = STATUS_NO_MATCH
	var topics: Array[String] = []
	var is_acute_crisis: bool = false
	var error_message: String = ""


	func is_matched() -> bool:
		return status == STATUS_MATCHED


	func is_no_match() -> bool:
		return status == STATUS_NO_MATCH


	func is_error() -> bool:
		return status == STATUS_ERROR


	func has_topic(topic: String) -> bool:
		return topics.has(topic)


	func requires_help_pathway() -> bool:
		# Req 15.1, 15.2, 15.9: matched topics AND classifier errors fail toward showing help
		return status == STATUS_MATCHED or status == STATUS_ERROR


	func blocks_story_start() -> bool:
		# Req 15.2, 15.9: acute crisis or classifier error blocks Story start
		return is_acute_crisis or status == STATUS_ERROR


var _terms_by_topic: Dictionary = {}
var _loaded: bool = false
var _load_error: String = "Safety term list has not been loaded."
# Ephemeral per-submission offered IDs only — never stores Teen text or Teen labels (Req 15.6, 15.8)
var _offered_submissions: Dictionary = {}


func is_loaded() -> bool:
	return _loaded


func load_from_file(path: String = DEFAULT_TERMS_PATH) -> ResultScript:
	_loaded = false
	_terms_by_topic.clear()
	if not FileAccess.file_exists(path):
		_load_error = "Safety term list file not found."
		return ResultScript.failure(_load_error, "missing_terms_file") as ResultScript
	var raw: String = FileAccess.get_file_as_string(path)
	return load_from_json(raw)


func load_from_json(json_text: String) -> ResultScript:
	_loaded = false
	_terms_by_topic.clear()
	if json_text.strip_edges().is_empty():
		_load_error = "Safety term list JSON is empty."
		return ResultScript.failure(_load_error, "invalid_terms_json") as ResultScript

	var parser: JSON = JSON.new()
	if parser.parse(json_text) != OK or not (parser.data is Dictionary):
		_load_error = "Safety term list JSON is malformed."
		return ResultScript.failure(_load_error, "invalid_terms_json") as ResultScript

	return load_from_dict(parser.data as Dictionary)


func load_from_dict(raw: Dictionary) -> ResultScript:
	_loaded = false
	_terms_by_topic.clear()

	if not raw.has("topics") or not (raw["topics"] is Dictionary):
		_load_error = "Safety term list is missing 'topics' dictionary."
		return ResultScript.failure(_load_error, "invalid_terms_schema") as ResultScript

	var topics_dict: Dictionary = raw["topics"] as Dictionary
	var compiled: Dictionary = {}
	for topic: String in SUPPORTED_TOPICS:
		if not topics_dict.has(topic) or not (topics_dict[topic] is Array):
			_load_error = "Safety term list is missing topic '%s'." % topic
			return ResultScript.failure(_load_error, "invalid_terms_schema") as ResultScript
		var raw_list: Array = topics_dict[topic] as Array
		var clean_terms: Array[String] = []
		for item: Variant in raw_list:
			if not (item is String):
				_load_error = "Safety term entries must be strings."
				return ResultScript.failure(_load_error, "invalid_terms_schema") as ResultScript
			var normalized: String = _normalize_text(str(item))
			if not normalized.is_empty():
				clean_terms.append(normalized)
		if clean_terms.is_empty():
			_load_error = "Safety topic '%s' must contain at least one term." % topic
			return ResultScript.failure(_load_error, "invalid_terms_schema") as ResultScript
		compiled[topic] = clean_terms

	_terms_by_topic = compiled
	_loaded = true
	_load_error = ""
	return ResultScript.success(true) as ResultScript


func classify(text: String) -> SafetyResult:
	var result: SafetyResult = SafetyResult.new()
	if not _loaded:
		result.status = SafetyResult.STATUS_ERROR
		result.error_message = _load_error
		return result

	var normalized: String = _normalize_text(text)
	if normalized.is_empty():
		result.status = SafetyResult.STATUS_NO_MATCH
		return result

	var matched: Array[String] = []
	for topic: String in SUPPORTED_TOPICS:
		var terms: Array = _terms_by_topic.get(topic, []) as Array
		for term_var: Variant in terms:
			var term: String = str(term_var)
			if _contains_phrase_with_boundaries(normalized, term):
				matched.append(topic)
				break

	if matched.is_empty():
		result.status = SafetyResult.STATUS_NO_MATCH
		return result

	result.status = SafetyResult.STATUS_MATCHED
	result.topics = matched
	result.is_acute_crisis = matched.has(TOPIC_ACUTE_CRISIS)
	return result


func mark_offered(submission_id: String) -> void:
	if not submission_id.is_empty():
		_offered_submissions[submission_id] = true


func was_offered(submission_id: String) -> bool:
	if submission_id.is_empty():
		return false
	return _offered_submissions.has(submission_id)


func should_offer_help(submission_id: String, result: SafetyResult) -> bool:
	if result == null:
		return true
	if not result.requires_help_pathway():
		return false
	if was_offered(submission_id):
		return false
	return true


func clear_offered_state() -> void:
	_offered_submissions.clear()


func get_acute_crisis_node_ids(concerns: Array[Dictionary]) -> Array[String]:
	# Returns ONLY truly acute-crisis node IDs (Req 15.2); classifier error state is handled separately per Req 15.9.
	var excluded: Array[String] = []
	for concern: Dictionary in concerns:
		var combined_text: String = _concern_text(concern)
		var res: SafetyResult = classify(combined_text)
		if res.is_acute_crisis:
			var nid: String = str(concern.get("node_id", ""))
			if not nid.is_empty() and not excluded.has(nid):
				excluded.append(nid)
	return excluded


func filter_concerns_for_stories(concerns: Array[Dictionary]) -> Array[Dictionary]:
	# Req 15.2 & 15.9: exclude any concern flagged acute_crisis (or if classifier errors)
	var eligible: Array[Dictionary] = []
	for concern: Dictionary in concerns:
		var res: SafetyResult = classify(_concern_text(concern))
		if res.blocks_story_start():
			continue
		eligible.append(concern)
	return eligible


static func _concern_text(concern: Dictionary) -> String:
	var parts: Array[String] = []
	var label_str: String = str(concern.get("label", "")).strip_edges()
	if not label_str.is_empty():
		parts.append(label_str)
	var note_str: String = str(concern.get("free_text", "")).strip_edges()
	if not note_str.is_empty():
		parts.append(note_str)
	return " ".join(parts)


static func _normalize_text(raw: String) -> String:
	var lower: String = raw.to_lower()
	var out: String = ""
	var prev_space: bool = true
	for i: int in range(lower.length()):
		var ch: String = lower.substr(i, 1)
		var is_ws: bool = ch == " " or ch == "\t" or ch == "\n" or ch == "\r"
		if is_ws:
			if not prev_space:
				out += " "
				prev_space = true
		else:
			out += ch
			prev_space = false
	return out.strip_edges()


static func _contains_phrase_with_boundaries(haystack: String, needle: String) -> bool:
	if needle.is_empty() or haystack.length() < needle.length():
		return false
	var start: int = 0
	while start <= haystack.length() - needle.length():
		var idx: int = haystack.find(needle, start)
		if idx == -1:
			return false
		var left_ok: bool = idx == 0 or not _is_alnum(haystack.unicode_at(idx - 1))
		var right_idx: int = idx + needle.length()
		var right_ok: bool = right_idx >= haystack.length() or not _is_alnum(haystack.unicode_at(right_idx))
		if left_ok and right_ok:
			return true
		start = idx + 1
	return false


static func _is_alnum(code: int) -> bool:
	return (code >= 48 and code <= 57) or (code >= 97 and code <= 122) or (code >= 65 and code <= 90)
