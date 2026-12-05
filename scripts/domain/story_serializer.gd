class_name StorySerializer
extends RefCounted

const ResultScript := preload("res://scripts/domain/result.gd")
const StoryScript := preload("res://scripts/domain/story_model.gd")
const StorySceneScript := preload("res://scripts/domain/story_scene.gd")
const StoryChoiceScript := preload("res://scripts/domain/story_choice.gd")
const StoryCharacterScript := preload("res://scripts/domain/story_character.gd")
const ReviewerRecordScript := preload("res://scripts/domain/reviewer_record.gd")
const StoryValidatorScript := preload("res://scripts/domain/story_validator.gd")


static func parse_json(json_text: String) -> ResultScript:
	var parser: JSON = JSON.new()
	var err: Error = parser.parse(json_text)
	if err != OK:
		return ResultScript.failure(
			"Invalid Story JSON at line %d: %s" % [parser.get_error_line(), parser.get_error_message()],
			"invalid_json"
		) as ResultScript
	return parse_dict(parser.data)


static func parse_dict(data: Variant) -> ResultScript:
	var validation: StoryValidatorScript.ValidationResult = StoryValidatorScript.validate_dict(data)
	if validation.is_err():
		return ResultScript.failure(validation.format_summary(), "validation_failed") as ResultScript

	var root: Dictionary = data as Dictionary
	var story: StoryScript = StoryScript.new()
	story.story_id = str(root["story_id"])
	story.schema_version = int(root["schema_version"])
	story.title = str(root["title"])
	story.review_status = str(root["review_status"])
	story.starting_scene_id = str(root["starting_scene_id"])

	var rec_dict: Dictionary = root["reviewer_record"] as Dictionary
	story.reviewer_record = ReviewerRecordScript.new(
		str(rec_dict.get("reviewer_role", "")),
		str(rec_dict.get("review_date", "")),
		str(rec_dict.get("review_scope", "")),
		bool(rec_dict.get("is_synthetic", false))
	)

	var topics: Array[String] = []
	for t: Variant in root["safety_topics"] as Array:
		topics.append(str(t))
	story.safety_topics = topics

	var ctags: Array[String] = []
	if root.has("concern_tags"):
		for ct: Variant in root["concern_tags"] as Array:
			ctags.append(str(ct))
	story.concern_tags = ctags

	var char_dict: Dictionary = root["character"] as Dictionary
	story.character = StoryCharacterScript.new(
		str(char_dict["name"]),
		str(char_dict["flaw"]),
		str(char_dict.get("role", ""))
	)

	var scenes: Array[StorySceneScript] = []
	for sc_var: Variant in root["scenes"] as Array:
		var sc_dict: Dictionary = sc_var as Dictionary
		var scene: StorySceneScript = StorySceneScript.new(
			str(sc_dict["scene_id"]),
			str(sc_dict["text"]),
			bool(sc_dict["is_ending"])
		)
		scene.practical_step = str(sc_dict.get("practical_step", ""))
		scene.trusted_human_prompt = str(sc_dict.get("trusted_human_prompt", ""))
		scene.ending_tone = str(sc_dict.get("ending_tone", ""))

		var choices: Array[StoryChoiceScript] = []
		for ch_var: Variant in sc_dict["choices"] as Array:
			var ch_dict: Dictionary = ch_var as Dictionary
			choices.append(StoryChoiceScript.new(
				str(ch_dict["choice_id"]),
				str(ch_dict["text"]),
				str(ch_dict["target_scene_id"]),
				str(ch_dict["vignette"])
			))
		scene.choices = choices
		scenes.append(scene)
	story.scenes = scenes

	return ResultScript.success(story) as ResultScript


static func to_dict(story: StoryScript) -> Dictionary:
	var rec_dict: Dictionary = {}
	if story.reviewer_record != null:
		if not story.reviewer_record.reviewer_role.is_empty():
			rec_dict["reviewer_role"] = story.reviewer_record.reviewer_role
		if not story.reviewer_record.review_date.is_empty():
			rec_dict["review_date"] = story.reviewer_record.review_date
		if not story.reviewer_record.review_scope.is_empty():
			rec_dict["review_scope"] = story.reviewer_record.review_scope
		if story.reviewer_record.is_synthetic or not rec_dict.is_empty():
			rec_dict["is_synthetic"] = story.reviewer_record.is_synthetic

	var char_dict: Dictionary = {
		"name": story.character.name if story.character != null else "",
		"flaw": story.character.flaw if story.character != null else "",
	}
	if story.character != null and not story.character.role.is_empty():
		char_dict["role"] = story.character.role

	var scenes_arr: Array[Dictionary] = []
	for sc: StorySceneScript in story.scenes:
		var choices_arr: Array[Dictionary] = []
		for ch: StoryChoiceScript in sc.choices:
			choices_arr.append({
				"choice_id": ch.choice_id,
				"text": ch.text,
				"target_scene_id": ch.target_scene_id,
				"vignette": ch.vignette,
			})
		var sc_dict: Dictionary = {
			"scene_id": sc.scene_id,
			"text": sc.text,
			"is_ending": sc.is_ending,
			"choices": choices_arr,
		}
		if not sc.practical_step.is_empty():
			sc_dict["practical_step"] = sc.practical_step
		if not sc.trusted_human_prompt.is_empty():
			sc_dict["trusted_human_prompt"] = sc.trusted_human_prompt
		if not sc.ending_tone.is_empty():
			sc_dict["ending_tone"] = sc.ending_tone
		scenes_arr.append(sc_dict)

	var out: Dictionary = {
		"story_id": story.story_id,
		"schema_version": story.schema_version,
		"title": story.title,
		"review_status": story.review_status,
		"reviewer_record": rec_dict,
		"safety_topics": story.safety_topics.duplicate(),
		"character": char_dict,
		"starting_scene_id": story.starting_scene_id,
		"scenes": scenes_arr,
	}
	if not story.concern_tags.is_empty():
		out["concern_tags"] = story.concern_tags.duplicate()
	return out


static func print_json(story: StoryScript, indent: String = "  ") -> String:
	var dict: Dictionary = to_dict(story)
	return JSON.stringify(dict, indent, false)
