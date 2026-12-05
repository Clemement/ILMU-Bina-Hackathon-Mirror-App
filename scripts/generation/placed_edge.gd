class_name PlacedEdge
extends RefCounted

var edge_id: String = ""
var from_id: String = ""
var to_id: String = ""


func _init(p_edge_id: String = "", p_from_id: String = "", p_to_id: String = "") -> void:
	edge_id = p_edge_id
	from_id = p_from_id
	to_id = p_to_id


func to_canonical_dict() -> Dictionary:
	return {
		"edge_id": edge_id,
		"from_id": from_id,
		"to_id": to_id,
	}
