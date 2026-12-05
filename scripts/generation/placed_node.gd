class_name PlacedNode
extends RefCounted

var node_id: String = ""
var node_seed: int = 0
var label: String = ""
var position: Vector2 = Vector2.ZERO
var radius: float = 0.85
var size_scale: float = 1.0
var style_id: int = 0
var asset_id: String = "neutral_stone"
var color_hex: String = "#9aa5b1"
var meaning_state: String = "unknown_state"
var position_overridden: bool = false


func to_canonical_dict() -> Dictionary:
	return {
		"node_id": node_id,
		"node_seed": node_seed,
		"label": label,
		"x": snappedf(position.x, 0.0001),
		"y": snappedf(position.y, 0.0001),
		"radius": snappedf(radius, 0.0001),
		"size_scale": snappedf(size_scale, 0.0001),
		"style_id": style_id,
		"asset_id": asset_id,
		"color_hex": color_hex,
		"meaning_state": meaning_state,
		"position_overridden": position_overridden,
	}
