class_name StoryScene
extends RefCounted

const StoryChoiceScript := preload("res://scripts/domain/story_choice.gd")

var scene_id: String = ""
var text: String = ""
var is_ending: bool = false
var choices: Array[StoryChoiceScript] = []
var practical_step: String = ""
var trusted_human_prompt: String = ""
var ending_tone: String = ""


func _init(
	p_scene_id: String = "",
	p_text: String = "",
	p_is_ending: bool = false
) -> void:
	scene_id = p_scene_id
	text = p_text
	is_ending = p_is_ending


func find_choice(p_choice_id: String) -> StoryChoiceScript:
	for ch: StoryChoiceScript in choices:
		if ch.choice_id == p_choice_id:
			return ch
	return null


func equals(other: RefCounted) -> bool:
	if other == null or not (other is StoryScene):
		return false
	var o: StoryScene = other as StoryScene
	if (
		scene_id != o.scene_id
		or text != o.text
		or is_ending != o.is_ending
		or practical_step != o.practical_step
		or trusted_human_prompt != o.trusted_human_prompt
		or ending_tone != o.ending_tone
	):
		return false
	if choices.size() != o.choices.size():
		return false
	for i: int in range(choices.size()):
		if not choices[i].equals(o.choices[i]):
			return false
	return true


func clone() -> RefCounted:
	var copy: RefCounted = new(scene_id, text, is_ending)
	copy.set("practical_step", practical_step)
	copy.set("trusted_human_prompt", trusted_human_prompt)
	copy.set("ending_tone", ending_tone)
	var copied_choices: Array[StoryChoiceScript] = []
	for ch: StoryChoiceScript in choices:
		copied_choices.append(ch.clone() as StoryChoiceScript)
	copy.set("choices", copied_choices)
	return copy
