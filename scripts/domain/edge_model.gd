class_name Edge
extends RefCounted

const STATUS_CONFIRMED: String = "confirmed"
const PROVENANCE_TEEN_CONFIRMED: String = "teen_confirmed"

static var _edge_counter: int = 0

var id: String = ""
var from_id: String = ""
var to_id: String = ""
var relation: String = ""
var status: String = STATUS_CONFIRMED
var provenance: String = PROVENANCE_TEEN_CONFIRMED
var extra_fields: Dictionary = {}


func _init(p_from_id: String = "", p_to_id: String = "", p_relation: String = "", p_id: String = "") -> void:
	if p_id.is_empty():
		_edge_counter += 1
		id = "edge-%08x-%06x" % [Time.get_ticks_usec() & 0xffffffff, _edge_counter]
	else:
		id = p_id
	from_id = p_from_id
	to_id = p_to_id
	relation = p_relation
	status = STATUS_CONFIRMED
	provenance = PROVENANCE_TEEN_CONFIRMED


func connects_pair(a_id: String, b_id: String) -> bool:
	return (from_id == a_id and to_id == b_id) or (from_id == b_id and to_id == a_id)


func clone() -> RefCounted:
	var copy: RefCounted = new(from_id, to_id, relation, id)
	copy.set("status", status)
	copy.set("provenance", provenance)
	copy.set("extra_fields", extra_fields.duplicate(true))
	return copy
