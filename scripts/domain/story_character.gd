class_name StoryCharacter
extends RefCounted

var name: String = ""
var flaw: String = ""
var role: String = ""


func _init(p_name: String = "", p_flaw: String = "", p_role: String = "") -> void:
	name = p_name
	flaw = p_flaw
	role = p_role


func equals(other: RefCounted) -> bool:
	if other == null or not (other is StoryCharacter):
		return false
	var o: StoryCharacter = other as StoryCharacter
	return name == o.name and flaw == o.flaw and role == o.role


func clone() -> RefCounted:
	return new(name, flaw, role)
