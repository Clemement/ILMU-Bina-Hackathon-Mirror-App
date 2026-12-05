class_name StrokePoint
extends RefCounted

var x: float = 0.0
var y: float = 0.0
var timestamp_ms: int = 0
var has_pressure: bool = false
var pressure: float = 0.0


func _init(
	p_x: float = 0.0,
	p_y: float = 0.0,
	p_timestamp_ms: int = 0,
	p_has_pressure: bool = false,
	p_pressure: float = 0.0
) -> void:
	x = clampf(p_x, 0.0, 1.0)
	y = clampf(p_y, 0.0, 1.0)
	timestamp_ms = maxi(p_timestamp_ms, 0)
	has_pressure = p_has_pressure
	pressure = clampf(p_pressure, 0.0, 1.0) if has_pressure else 0.0


func to_dict() -> Dictionary:
	var out: Dictionary = {
		"x": x,
		"y": y,
		"t": timestamp_ms,
	}
	# Requirement 3.5: omit pressure when device does not report touch pressure
	if has_pressure:
		out["pressure"] = pressure
	return out


static func from_dict(data: Dictionary) -> RefCounted:
	var has_p: bool = data.has("pressure") and data["pressure"] != null
	var p_val: float = float(data["pressure"]) if has_p else 0.0
	return new(
		float(data.get("x", 0.0)),
		float(data.get("y", 0.0)),
		int(data.get("t", 0)),
		has_p,
		p_val
	)


func clone() -> RefCounted:
	return new(x, y, timestamp_ms, has_pressure, pressure)
