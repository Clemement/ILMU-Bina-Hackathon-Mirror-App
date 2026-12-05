class_name DomainStroke
extends RefCounted

const StrokePointScript := preload("res://scripts/domain/stroke_point.gd")

static var _stroke_counter: int = 0

var id: String = ""
var points: Array[StrokePointScript] = []
var color: Color = Color.WHITE
var width_normalized: float = 0.01
var started_at_ms: int = 0


func _init(p_id: String = "") -> void:
	if p_id.is_empty():
		_stroke_counter += 1
		id = "stroke-%08x-%06x" % [Time.get_ticks_usec() & 0xffffffff, _stroke_counter]
	else:
		id = p_id


func end_time_ms() -> int:
	if points.is_empty():
		return started_at_ms
	return started_at_ms + points[points.size() - 1].timestamp_ms


func bounding_box_px(canvas_size: Vector2) -> Rect2:
	if points.is_empty():
		return Rect2(Vector2.ZERO, Vector2.ZERO)
	var min_x: float = INF
	var min_y: float = INF
	var max_x: float = -INF
	var max_y: float = -INF
	for sp: StrokePointScript in points:
		var px: float = sp.x * canvas_size.x
		var py: float = sp.y * canvas_size.y
		if px < min_x:
			min_x = px
		if py < min_y:
			min_y = py
		if px > max_x:
			max_x = px
		if py > max_y:
			max_y = py
	return Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))


func to_dict() -> Dictionary:
	var pts: Array[Dictionary] = []
	for sp: StrokePointScript in points:
		pts.append(sp.to_dict())
	return {
		"id": id,
		"points": pts,
		"color": "#" + color.to_html(true),
		"width_normalized": width_normalized,
		"started_at_ms": started_at_ms,
	}


static func from_dict(data: Dictionary) -> RefCounted:
	var s: RefCounted = new(str(data.get("id", "")))
	s.set("color", Color.html(str(data.get("color", "#ffffffff"))))
	s.set("width_normalized", maxf(float(data.get("width_normalized", 0.01)), 0.0))
	s.set("started_at_ms", maxi(int(data.get("started_at_ms", 0)), 0))
	var parsed_pts: Array[StrokePointScript] = []
	var raw_pts: Variant = data.get("points", [])
	if raw_pts is Array:
		for item: Variant in (raw_pts as Array):
			if item is Dictionary:
				parsed_pts.append(StrokePointScript.from_dict(item as Dictionary) as StrokePointScript)
	s.set("points", parsed_pts)
	return s


func clone() -> RefCounted:
	var copy: RefCounted = new(id)
	copy.set("color", color)
	copy.set("width_normalized", width_normalized)
	copy.set("started_at_ms", started_at_ms)
	var copied_pts: Array[StrokePointScript] = []
	for sp: StrokePointScript in points:
		copied_pts.append(sp.clone() as StrokePointScript)
	copy.set("points", copied_pts)
	return copy
