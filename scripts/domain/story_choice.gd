class_name StoryChoice
extends RefCounted

var choice_id: String = ""
var text: String = ""
var target_scene_id: String = ""
var vignette: String = ""


func _init(
	p_choice_id: String = "",
	p_text: String = "",
	p_target_scene_id: String = "",
	p_vignette: String = ""
) -> void:
	choice_id = p_choice_id
	text = p_text
	target_scene_id = p_target_scene_id
	vignette = p_vignette


func equals(other: RefCounted) -> bool:
	if other == null or not (other is StoryChoice):
		return false
	var o: StoryChoice = other as StoryChoice
	return (
		choice_id == o.choice_id
		and text == o.text
		and target_scene_id == o.target_scene_id
		and vignette == o.vignette
	)


func clone() -> RefCounted:
	return new(choice_id, text, target_scene_id, vignette)
