class_name StoryRepository
extends RefCounted

const ResultScript := preload("res://scripts/domain/result.gd")
const StoryScript := preload("res://scripts/domain/story_model.gd")
const StorySerializerScript := preload("res://scripts/domain/story_serializer.gd")
const StoryValidatorScript := preload("res://scripts/domain/story_validator.gd")

const DEFAULT_SCENARIOS_DIR: String = "res://content/scenarios"

var _demo_build: bool = true
var _stories: Dictionary = {} # story_id -> StoryScript
var _story_order: Array[String] = []
var _last_validation: StoryValidatorScript.ValidationResult = null
var _load_errors: Array[String] = []


func _init(p_demo_build: bool = true) -> void:
	_demo_build = p_demo_build


func set_demo_build(enabled: bool) -> void:
	_demo_build = enabled


func is_demo_build() -> bool:
	return _demo_build


func get_last_validation_result() -> StoryValidatorScript.ValidationResult:
	return _last_validation


func get_load_errors() -> Array[String]:
	return _load_errors.duplicate()


func get_story(story_id: String) -> StoryScript:
	if _stories.has(story_id):
		return _stories[story_id] as StoryScript
	return null


func get_all_stories() -> Array[StoryScript]:
	var list: Array[StoryScript] = []
	for sid: String in _story_order:
		if _stories.has(sid):
			list.append(_stories[sid] as StoryScript)
	return list


func load_story_from_json(json_text: String) -> ResultScript:
	var validation: StoryValidatorScript.ValidationResult = StoryValidatorScript.validate_json(json_text)
	_last_validation = validation
	if validation.is_err():
		# Req 13.6: Leave any previously loaded Story unchanged on rejection
		return ResultScript.failure(validation.format_summary(), "validation_failed") as ResultScript

	var parse_res: ResultScript = StorySerializerScript.parse_json(json_text)
	if parse_res.is_err():
		return parse_res

	var story: StoryScript = parse_res.value as StoryScript
	if not _stories.has(story.story_id):
		_story_order.append(story.story_id)
	_stories[story.story_id] = story
	return ResultScript.success(story) as ResultScript


func load_story_from_file(file_path: String) -> ResultScript:
	if not FileAccess.file_exists(file_path):
		return ResultScript.failure("Story file not found: %s" % file_path, "missing_file") as ResultScript
	var raw: String = FileAccess.get_file_as_string(file_path)
	return load_story_from_json(raw)


func load_bundled_stories(dir_path: String = DEFAULT_SCENARIOS_DIR) -> ResultScript:
	_load_errors.clear()
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return ResultScript.failure("Scenarios directory not found: %s" % dir_path, "missing_dir") as ResultScript

	var files: Array[String] = []
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not dir.current_is_dir() and entry.ends_with(".json"):
			files.append("%s/%s" % [dir_path, entry])
		entry = dir.get_next()
	dir.list_dir_end()
	files.sort()

	for path: String in files:
		var res: ResultScript = load_story_from_file(path)
		if res.is_err():
			_load_errors.append("%s: %s" % [path, res.error_message])

	return ResultScript.success(get_all_stories()) as ResultScript


func load_bundled_stories_for_locale(
	locale_code: String,
	base_dir: String = DEFAULT_SCENARIOS_DIR
) -> ResultScript:
	var clean_locale: String = locale_code.strip_edges().to_lower()
	if not clean_locale.is_empty() and clean_locale != "en":
		var loc_dir: String = "%s/%s" % [base_dir, clean_locale]
		if DirAccess.open(loc_dir) != null:
			var loc_res: ResultScript = load_bundled_stories(loc_dir)
			if loc_res.is_ok() and not (loc_res.value as Array).is_empty():
				return loc_res
	return load_bundled_stories(base_dir)


func get_stories_for_concern(
	concern: Dictionary,
	excluded_acute_crisis_node_ids: Array[String] = []
) -> Array[StoryScript]:
	# Phase 4 acute-crisis exclusion hook (Req 15.2 / Property 30)
	var node_id: String = str(concern.get("node_id", ""))
	if bool(concern.get("is_acute_crisis", false)):
		return []
	if not node_id.is_empty() and excluded_acute_crisis_node_ids.has(node_id):
		return []

	var all_stories: Array[StoryScript] = get_all_stories()
	if _demo_build:
		# Req 13.12 & 14.3: In a demo build, offer the demo Stories (tag-matched first)
		var matched_demo: Array[StoryScript] = []
		var other_demo: Array[StoryScript] = []
		for st: StoryScript in all_stories:
			if st.review_status == StoryScript.REVIEW_STATUS_UNREVIEWED:
				if _story_matches_concern(st, concern):
					matched_demo.append(st)
				else:
					other_demo.append(st)
		var combined: Array[StoryScript] = []
		for st: StoryScript in matched_demo:
			combined.append(st)
		for st: StoryScript in other_demo:
			combined.append(st)
		return combined

	# Non-demo build (Req 13.12, 14.3, 14.4): ONLY reviewed Stories with at least one tag matching the concern
	var reviewed_matches: Array[StoryScript] = []
	for st: StoryScript in all_stories:
		if st.review_status != StoryScript.REVIEW_STATUS_REVIEWED:
			continue
		if _story_matches_concern(st, concern):
			reviewed_matches.append(st)
	return reviewed_matches


static func _story_matches_concern(story: StoryScript, concern: Dictionary) -> bool:
	var label_norm: String = _normalize_tag(str(concern.get("label", "")))
	var meaning_norm: String = _normalize_tag(str(concern.get("meaning_state", "")))
	var explicit_tags: Array[String] = []
	if concern.has("tags") and concern["tags"] is Array:
		for tv: Variant in concern["tags"] as Array:
			var tn: String = _normalize_tag(str(tv))
			if not tn.is_empty():
				explicit_tags.append(tn)

	var story_tags: Array[String] = story.get_all_match_tags()
	for raw_tag: String in story_tags:
		var tag_norm: String = _normalize_tag(raw_tag)
		if tag_norm.is_empty():
			continue
		if not explicit_tags.is_empty() and explicit_tags.has(tag_norm):
			return true
		if not meaning_norm.is_empty() and tag_norm == meaning_norm:
			return true
		if not label_norm.is_empty():
			if label_norm == tag_norm or label_norm.find(tag_norm) != -1:
				return true
			if label_norm.length() >= 3 and tag_norm.find(label_norm) != -1:
				return true
	return false


static func _normalize_tag(raw: String) -> String:
	return raw.strip_edges().to_lower().replace("_", " ").replace("-", " ")
