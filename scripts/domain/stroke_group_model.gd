class_name StrokeGroup
extends RefCounted

static var _group_counter: int = 0

var id: String = ""
var stroke_ids: Array[String] = []
var node_id: String = ""
var free_text: String = ""
var extra_fields: Dictionary = {}


func _init(p_id: String = "", p_stroke_ids: Array[String] = []) -> void:
	if p_id.is_empty():
		_group_counter += 1
		id = "group-%08x-%06x" % [Time.get_ticks_usec() & 0xffffffff, _group_counter]
	else:
		id = p_id
	stroke_ids = p_stroke_ids.duplicate()


func clone() -> RefCounted:
	var copy: RefCounted = new(id, stroke_ids)
	copy.set("node_id", node_id)
	copy.set("free_text", free_text)
	copy.set("extra_fields", extra_fields.duplicate(true))
	return copy
