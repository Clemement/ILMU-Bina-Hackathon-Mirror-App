class_name CanvasModel
extends RefCounted
## TEMP, backend owner to replace. Superseded on the frontend by scripts/ui/canvas_buffer.gd
## (CanvasBuffer); not referenced by any UI code. Kept only for reference per the scope change.
## Stroke data for the Express canvas. Coordinates are normalized to the canvas (0..1 on each axis),
## timestamps are monotonic milliseconds relative to stroke start. No emotion is inferred from any of it.

signal changed

const MAX_UNDO: int = 60
const GROUP_MARGIN: float = 0.05


class Stroke:
	var points: PackedVector2Array = PackedVector2Array()
	var times: PackedFloat32Array = PackedFloat32Array()
	var color: Color = Color("#2B2B33")
	var width: float = 0.012  ## Fraction of canvas width.
	var group: int = 0
	var stamp: String = ""  ## Metaphor palette id for a placed shape, "" for freehand.

	func copy() -> Stroke:
		var s := Stroke.new()
		s.points = points.duplicate()
		s.times = times.duplicate()
		s.color = color
		s.width = width
		s.group = group
		s.stamp = stamp
		return s

	func bounds(aspect: float) -> Rect2:
		if points.is_empty():
			return Rect2()
		if stamp != "":
			var half := Vector2(width * 0.5, width * 0.5 / maxf(aspect, 0.01))
			return Rect2(points[0] - half, half * 2.0)
		var r := Rect2(points[0], Vector2.ZERO)
		for p: Vector2 in points:
			r = r.expand(p)
		return r


var strokes: Array[Stroke] = []
var selected_groups: Array[int] = []
var aspect: float = 1.0  ## canvas height / width, set by the view.
var _undo: Array = []
var _redo: Array = []
var _next_group: int = 1


func _clone(src: Array[Stroke]) -> Array[Stroke]:
	var out: Array[Stroke] = []
	for s: Stroke in src:
		out.append(s.copy())
	return out


func snapshot() -> void:
	_undo.push_back(_clone(strokes))
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()


func drop_last_snapshot() -> void:
	if not _undo.is_empty():
		_undo.pop_back()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> void:
	if _undo.is_empty():
		return
	_redo.push_back(_clone(strokes))
	var prev: Array[Stroke] = []
	prev.assign(_undo.pop_back())
	strokes = prev
	_prune_selection()
	changed.emit()


func redo() -> void:
	if _redo.is_empty():
		return
	_undo.push_back(_clone(strokes))
	var nxt: Array[Stroke] = []
	nxt.assign(_redo.pop_back())
	strokes = nxt
	_prune_selection()
	changed.emit()


func add_stroke(s: Stroke) -> void:
	snapshot()
	s.group = _assign_group(s)
	strokes.append(s)
	changed.emit()


func _assign_group(s: Stroke) -> int:
	if s.stamp != "":
		_next_group += 1
		return _next_group
	var b := s.bounds(aspect).grow(GROUP_MARGIN)
	for g: int in groups():
		if group_bounds(g).grow(GROUP_MARGIN).intersects(b):
			return g
	_next_group += 1
	return _next_group


func erase_near(p: Vector2, radius: float) -> bool:
	var keep: Array[Stroke] = []
	var hit := false
	for s: Stroke in strokes:
		var touched := false
		if s.stamp != "":
			touched = s.bounds(aspect).grow(radius).has_point(p)
		else:
			for q: Vector2 in s.points:
				if q.distance_to(p) <= radius:
					touched = true
					break
		if touched:
			hit = true
		else:
			keep.append(s)
	if hit:
		strokes = keep
		_prune_selection()
		changed.emit()
	return hit


func clear() -> void:
	if strokes.is_empty():
		return
	snapshot()
	strokes.clear()
	selected_groups.clear()
	changed.emit()


func groups() -> Array[int]:
	var out: Array[int] = []
	for s: Stroke in strokes:
		if not out.has(s.group):
			out.append(s.group)
	out.sort()
	return out


func group_number(g: int) -> int:
	return groups().find(g) + 1


func group_bounds(g: int) -> Rect2:
	var r := Rect2()
	var first := true
	for s: Stroke in strokes:
		if s.group != g:
			continue
		var b := s.bounds(aspect)
		r = b if first else r.merge(b)
		first = false
	return r


func group_at(p: Vector2) -> int:
	var best := -1
	var best_area := INF
	for g: int in groups():
		var b := group_bounds(g).grow(0.02)
		if b.has_point(p) and b.get_area() < best_area:
			best = g
			best_area = b.get_area()
	return best


func toggle_select(g: int) -> void:
	if g < 0:
		return
	if selected_groups.has(g):
		selected_groups.erase(g)
	else:
		selected_groups.append(g)
	changed.emit()


func merge_selected() -> void:
	if selected_groups.size() < 2:
		return
	snapshot()
	var target: int = selected_groups.min()
	for s: Stroke in strokes:
		if selected_groups.has(s.group):
			s.group = target
	selected_groups = [target]
	changed.emit()


func split_selected() -> void:
	if selected_groups.is_empty():
		return
	snapshot()
	var new_sel: Array[int] = []
	for g: int in selected_groups:
		var first := true
		for s: Stroke in strokes:
			if s.group != g:
				continue
			if first:
				first = false
				new_sel.append(g)
				continue
			_next_group += 1
			s.group = _next_group
			new_sel.append(_next_group)
	selected_groups = new_sel
	changed.emit()


func _prune_selection() -> void:
	var gs := groups()
	var keep: Array[int] = []
	for g: int in selected_groups:
		if gs.has(g):
			keep.append(g)
	selected_groups = keep


func reset() -> void:
	strokes.clear()
	selected_groups.clear()
	_undo.clear()
	_redo.clear()
	changed.emit()
