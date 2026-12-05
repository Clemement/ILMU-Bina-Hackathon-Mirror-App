class_name Story
extends RefCounted

const StoryCharacterScript := preload("res://scripts/domain/story_character.gd")
const ReviewerRecordScript := preload("res://scripts/domain/reviewer_record.gd")
const StorySceneScript := preload("res://scripts/domain/story_scene.gd")

const REVIEW_STATUS_REVIEWED: String = "reviewed"
const REVIEW_STATUS_UNREVIEWED: String = "unreviewed"

var story_id: String = ""
var schema_version: int = 1
var title: String = ""
var review_status: String = REVIEW_STATUS_UNREVIEWED
var reviewer_record: ReviewerRecordScript = null
var safety_topics: Array[String] = []
var concern_tags: Array[String] = []
var character: StoryCharacterScript = null
var starting_scene_id: String = ""
var scenes: Array[StorySceneScript] = []


func _init() -> void:
	reviewer_record = ReviewerRecordScript.new()
	character = StoryCharacterScript.new()


func is_demo_content() -> bool:
	return review_status == REVIEW_STATUS_UNREVIEWED


func find_scene(p_scene_id: String) -> StorySceneScript:
	for sc: StorySceneScript in scenes:
		if sc.scene_id == p_scene_id:
			return sc
	return null


func get_starting_scene() -> StorySceneScript:
	return find_scene(starting_scene_id)


func get_ending_scenes() -> Array[StorySceneScript]:
	var endings: Array[StorySceneScript] = []
	for sc: StorySceneScript in scenes:
		if sc.is_ending:
			endings.append(sc)
	return endings


func get_all_match_tags() -> Array[String]:
	var tags: Array[String] = []
	for t: String in concern_tags:
		if not tags.has(t):
			tags.append(t)
	for s: String in safety_topics:
		if not tags.has(s):
			tags.append(s)
	return tags


func equals(other: RefCounted) -> bool:
	if other == null or not (other is Story):
		return false
	var o: Story = other as Story
	if (
		story_id != o.story_id
		or schema_version != o.schema_version
		or title != o.title
		or review_status != o.review_status
		or starting_scene_id != o.starting_scene_id
	):
		return false
	if (reviewer_record == null) != (o.reviewer_record == null):
		return false
	if reviewer_record != null and not reviewer_record.equals(o.reviewer_record):
		return false
	if (character == null) != (o.character == null):
		return false
	if character != null and not character.equals(o.character):
		return false
	if safety_topics.size() != o.safety_topics.size():
		return false
	for i: int in range(safety_topics.size()):
		if safety_topics[i] != o.safety_topics[i]:
			return false
	if concern_tags.size() != o.concern_tags.size():
		return false
	for i: int in range(concern_tags.size()):
		if concern_tags[i] != o.concern_tags[i]:
			return false
	if scenes.size() != o.scenes.size():
		return false
	for i: int in range(scenes.size()):
		if not scenes[i].equals(o.scenes[i]):
			return false
	return true
