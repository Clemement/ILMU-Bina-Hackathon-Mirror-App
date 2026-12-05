class_name Node_
extends RefCounted

const MEANING_UNKNOWN: String = "unknown_state"
const MEANING_SITUATION: String = "situation"
const MEANING_THOUGHT: String = "thought"
const MEANING_FEELING: String = "feeling"
const MEANING_BODY_SENSATION: String = "body_sensation"
const MEANING_SOMETHING_I_DO: String = "something_i_do"
const MEANING_JUST_DRAWING: String = "just_drawing"

const SOURCE_STROKE_GROUP: String = "stroke_group"
const SOURCE_TEEN_LABEL: String = "teen_label"
const SOURCE_CLARIFICATION: String = "clarification"
const SOURCE_OVERRIDE: String = "override"

const MIN_IMPORTANCE: int = 1
const MAX_IMPORTANCE: int = 5
const DEFAULT_IMPORTANCE: int = 3
const MIN_SIZE_SCALE: float = 0.5
const MAX_SIZE_SCALE: float = 2.0
const MIN_STYLE_ID: int = 0
const MAX_STYLE_ID: int = 5

static var _id_counter: int = 0

var id: String = ""
var label: String = ""
var importance: int = DEFAULT_IMPORTANCE
var position: Vector2 = Vector2.ZERO
var size_scale: float = 1.0
var style_id: int = 0
var meaning_state: String = MEANING_UNKNOWN
var hidden: bool = false
var source: String = ""
var stroke_group_id: String = ""
var updated_at: String = ""
var overrides: Dictionary = {
	"position": false,
	"size": false,
	"style": false,
}
var extra_fields: Dictionary = {}


func _init(p_id: String = "") -> void:
	if p_id.is_empty():
		id = generate_stable_id("node")
	else:
		id = p_id
	updated_at = Time.get_datetime_string_from_system(true) + "Z"


static func generate_stable_id(prefix: String = "node") -> String:
	_id_counter += 1
	var ticks: int = Time.get_ticks_usec()
	return "%s-%08x-%06x" % [prefix, ticks & 0xffffffff, _id_counter]


func clone() -> RefCounted:
	var copy: RefCounted = new(id)
	copy.set("label", label)
	copy.set("importance", importance)
	copy.set("position", position)
	copy.set("size_scale", size_scale)
	copy.set("style_id", style_id)
	copy.set("meaning_state", meaning_state)
	copy.set("hidden", hidden)
	copy.set("source", source)
	copy.set("stroke_group_id", stroke_group_id)
	copy.set("updated_at", updated_at)
	copy.set("overrides", overrides.duplicate(true))
	copy.set("extra_fields", extra_fields.duplicate(true))
	return copy
