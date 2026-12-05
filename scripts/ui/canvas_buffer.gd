class_name CanvasBuffer
extends RefCounted
## FRONTEND stroke buffer for the Express canvas: capture, undo/redo, lasso selection and the user's
## own move/group/ungroup/delete corrections. Grouping only changes `group` (the stroke_group_id). Coordinates are normalized (0..1 per axis); timestamps are monotonic ms
## relative to stroke start. Automatic grouping is NOT decided here: it asks `grouper`, which the
## screen wires to MirrorService.suggest_stroke_group(). No emotion is inferred from any of it.

signal changed

const MAX_UNDO: int = 60
const SHAPES: Array[String] = ["star", "rectangle", "circle"]
## Optional metaphor palette (agent.md section 5). No preset meanings.
const SYMBOLS: Array[String] = ["rock", "cloud", "tangled_line", "wall", "container", "island", "bridge", "path", "loop", "plant", "door", "anchor"]
## A short typed note ("Aa" tool): its own stroke group, no meaning assigned.
const NOTE: String = "note"
const NOTE_MAX_CHARS: int = 40


class Stroke:
	var points: PackedVector2Array = PackedVector2Array()
	var times: PackedFloat32Array = PackedFloat32Array()
	var color: Color = Color("#2B2B33")
	var width: float = 0.012  ## Fraction of canvas width.
	var group: int = 0
	var stamp: String = ""  ## One of SHAPES or SYMBOLS for a drag-drawn one, "" for freehand.
	var extent: Vector2 = Vector2.ZERO  ## Shape box size, normalized per axis; points[0] is its centre.
	var fixed: bool = false  ## The user grouped or ungrouped it: automatic grouping leaves its group alone.
	var text: String = ""  ## Note text (stamp == NOTE only).
	var picked: bool = false  ## The user chose this colour from the palette (else it is the default ink).

	func copy() -> Stroke:
		var s := Stroke.new()
		s.points = points.duplicate()
		s.times = times.duplicate()
		s.color = color
		s.width = width
		s.group = group
		s.stamp = stamp
		s.extent = extent
		s.fixed = fixed
		s.text = text
		s.picked = picked
		return s

	## The polylines on screen: the stroke itself, or those of a placed shape or symbol.
	func lines(aspect: float) -> Array[PackedVector2Array]:
		var out: Array[PackedVector2Array] = []
		if stamp == "":
			out.append(points)
			return out
		if stamp == NOTE:  # the note's card outline
			out.append(PackedVector2Array([points[0] + Vector2(-0.5, -0.5) * extent, points[0] + Vector2(0.5, -0.5) * extent,
				points[0] + Vector2(0.5, 0.5) * extent, points[0] + Vector2(-0.5, 0.5) * extent, points[0] + Vector2(-0.5, -0.5) * extent]))
			return out
		for unit: PackedVector2Array in CanvasBuffer.box_lines(stamp):
			var line := PackedVector2Array()
			for u: Vector2 in unit:
				line.append(points[0] + u * extent)
			out.append(line)
		return out

	## Points used to decide what a lasso holds: drawn points, or evenly spaced ones along a shape.
	func outline(aspect: float) -> PackedVector2Array:
		if stamp == "":
			return points
		var out := PackedVector2Array()
		for line: PackedVector2Array in lines(aspect):
			if line.size() == 1:
				out.append(line[0])
			for i in line.size() - 1:
				var d := line[i + 1] - line[i]
				var steps := maxi(1, int(ceil(Vector2(d.x, d.y * aspect).length() / 0.008)))
				for k in steps:
					out.append(line[i].lerp(line[i + 1], float(k) / float(steps)))
		return out

	func bounds(_aspect: float) -> Rect2:
		if points.is_empty():
			return Rect2()
		if stamp != "":
			return Rect2(points[0] - extent * 0.5, extent)
		var r := Rect2(points[0], Vector2.ZERO)
		for p: Vector2 in points:
			r = r.expand(p)
		return r


## Rectangle and circle follow the drag box freely; the others keep their proportions inside it.
const FREE_SHAPES: Array[String] = ["rectangle", "circle"]
static var _box_cache: Dictionary = {}


static func _extent_of(id: String) -> Rect2:
	var raw := unit_lines(id)
	var box := Rect2(raw[0][0], Vector2.ZERO)
	for line: PackedVector2Array in raw:
		for p: Vector2 in line:
			box = box.expand(p)
	return box


## Width and height of the drawing as designed.
static func native_size(id: String) -> Vector2:
	return _extent_of(id).size


## The drawing stretched to exactly fill a -0.5..0.5 box.
static func box_lines(id: String) -> Array:
	if not _box_cache.has(id):
		var box := _extent_of(id)
		var out: Array = []
		for line: PackedVector2Array in unit_lines(id):
			var fitted := PackedVector2Array()
			for p: Vector2 in line:
				fitted.append((p - box.get_center()) / box.size)
			out.append(fitted)
		_box_cache[id] = out
	return _box_cache[id]


## Shape or symbol drawing around (0, 0), y down. Objects only, no faces.
static func unit_lines(id: String) -> Array[PackedVector2Array]:
	var v := func(a: Array) -> PackedVector2Array: return PackedVector2Array(a)
	var out: Array[PackedVector2Array] = []
	match id:
		"star":
			var star := PackedVector2Array()
			for i in 11:
				star.append(Vector2.from_angle(-PI * 0.5 + PI * float(i) / 5.0) * (0.5 if i % 2 == 0 else 0.22))
			out.append(star)
		"rectangle":
			out.append(_box_line(-0.5, -0.35, 0.5, 0.35))
		"circle":
			out.append(_arc(Vector2.ZERO, 0.5, 0.0, TAU, 32))
		"rock":
			out.append(v.call([Vector2(-0.45, 0.3), Vector2(-0.3, -0.15), Vector2(0.0, -0.3), Vector2(0.35, -0.12), Vector2(0.45, 0.3), Vector2(-0.45, 0.3)]))
		"cloud":
			out.append(_arc(Vector2(-0.225, 0.05), 0.175, PI * 0.5, PI * 1.6, 12))
			out.append(_arc(Vector2(0.0, -0.075), 0.225, PI * 1.1, PI * 1.95, 12))
			out.append(_arc(Vector2(0.25, 0.05), 0.16, PI * 1.4, PI * 2.5, 12))
			out.append(v.call([Vector2(-0.225, 0.225), Vector2(0.25, 0.21)]))
		"tangled_line":
			var knot := PackedVector2Array()
			for i in 40:
				var t := float(i) / 39.0 * TAU * 1.6
				knot.append(Vector2(cos(t * 1.3) * 0.4 * (0.5 + 0.5 * sin(t * 0.7)), sin(t * 2.1) * 0.3))
			out.append(knot)
		"wall":
			out.append(_box_line(-0.5, -0.3, 0.5, 0.3))
			for seg: Array in [[Vector2(-0.5, 0), Vector2(0.5, 0)], [Vector2(0, -0.3), Vector2(0, 0)], [Vector2(-0.25, 0), Vector2(-0.25, 0.3)], [Vector2(0.25, 0), Vector2(0.25, 0.3)]]:
				out.append(v.call(seg))
		"container":
			out.append(v.call([Vector2(-0.4, -0.3), Vector2(-0.3, 0.35), Vector2(0.3, 0.35), Vector2(0.4, -0.3)]))
			out.append(v.call([Vector2(-0.45, -0.3), Vector2(0.45, -0.3)]))
		"island":
			out.append(v.call([Vector2(-0.45, 0), Vector2(0.45, 0), Vector2(0.1, 0.4), Vector2(-0.05, 0.42), Vector2(-0.45, 0)]))
			out.append(_arc(Vector2.ZERO, 0.45, PI, TAU, 16))
		"bridge":
			out.append(v.call([Vector2(-0.5, -0.1), Vector2(0.5, -0.1)]))
			out.append(_arc(Vector2(0, 0.35), 0.45, PI * 1.12, PI * 1.88, 14))
			for x: float in [-0.5, 0.5]:
				out.append(v.call([Vector2(x, -0.25), Vector2(x, 0.25)]))
		"path":
			for i in range(0, 15, 2):
				var from := float(i) / 15.0
				var to := float(i + 1) / 15.0
				out.append(v.call([Vector2(from - 0.5, sin(from * TAU) * 0.18), Vector2(to - 0.5, sin(to * TAU) * 0.18)]))
		"loop":
			out.append(_arc(Vector2.ZERO, 0.35, 0.3, TAU - 0.2, 24))
			out.append(v.call([Vector2(0.475, -0.1), Vector2(0.35, 0.0), Vector2(0.25, -0.125)]))
		"plant":
			out.append(v.call([Vector2(0, 0.4), Vector2(0, -0.25)]))
			out.append(v.call([Vector2(0.1, 0.0), Vector2(-0.15, -0.15), Vector2(-0.4, 0.0), Vector2(-0.15, 0.1), Vector2(0.1, 0.0)]))
			out.append(v.call([Vector2(-0.1, -0.15), Vector2(0.15, -0.3), Vector2(0.4, -0.15), Vector2(0.15, -0.05), Vector2(-0.1, -0.15)]))
		"door":
			out.append(_box_line(-0.225, -0.4, 0.225, 0.4))
			out.append(v.call([Vector2(0.12, 0.0)]))
		"anchor":
			out.append(v.call([Vector2(0, -0.4), Vector2(0, 0.375)]))
			out.append(v.call([Vector2(-0.175, -0.225), Vector2(0.175, -0.225)]))
			out.append(_arc(Vector2(0, 0.1), 0.275, 0.1, PI - 0.1, 14))
			out.append(_arc(Vector2(0, -0.45), 0.06, 0.0, TAU, 10))
		_:
			out.append(_arc(Vector2.ZERO, 0.2, 0.0, TAU, 20))
	return out


static func _arc(c: Vector2, r: float, a0: float, a1: float, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps + 1:
		out.append(c + Vector2.from_angle(lerpf(a0, a1, float(i) / float(steps))) * r)
	return out


static func _box_line(l: float, t: float, r: float, b: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(l, t), Vector2(r, t), Vector2(r, b), Vector2(l, b), Vector2(l, t)])


var strokes: Array[Stroke] = []
var selection: Array[Stroke] = []  ## Lasso selection (references into `strokes`).
var aspect: float = 0.46  ## canvas height / width, set by the editable view.
var _undo: Array = []
var _redo: Array = []
var _next_group: int = 1
## Clarify progress per group id: the node id it became, or "" if skipped.
var resolved: Dictionary = {}
var _lasso_groups: Array[int] = []  ## Groups made with the lasso, oldest first.
## Callable(stroke: Dictionary, groups: Array, aspect: float) -> Dictionary {"group_id": int}
var grouper: Callable = Callable()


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
	selection.clear()
	changed.emit()


func redo() -> void:
	if _redo.is_empty():
		return
	_undo.push_back(_clone(strokes))
	var nxt: Array[Stroke] = []
	nxt.assign(_redo.pop_back())
	strokes = nxt
	selection.clear()
	changed.emit()


func add_stroke(s: Stroke) -> void:
	snapshot()
	selection.clear()
	s.group = _assign_group(s)
	strokes.append(s)
	changed.emit()


func _assign_group(s: Stroke) -> int:
	if s.stamp == "" and grouper.is_valid():
		var gs: Array = []
		for g: int in groups():
			if _is_fixed(g):
				continue
			var r := group_bounds(g)
			gs.append({"id": g, "bounds": [r.position.x, r.position.y, r.size.x, r.size.y]})
		var res: Variant = grouper.call(stroke_to_dict(s), gs, aspect)
		var gid := int((res as Dictionary).get("group_id", -1)) if res is Dictionary else -1
		if gid >= 0 and groups().has(gid) and not _is_fixed(gid):
			return gid
	_next_group += 1
	return _next_group


## Groups the user made, or was already asked about, are left alone by automatic grouping.
func _is_fixed(g: int) -> bool:
	if resolved.has(g):
		return true
	for s: Stroke in strokes:
		if s.group == g and s.fixed:
			return true
	return false


## Plain payload for the service boundary (see docs/frontend-backend-contract.md).
static func stroke_to_dict(s: Stroke) -> Dictionary:
	var pts: Array = []
	for p: Vector2 in s.points:
		pts.append([snappedf(p.x, 0.0001), snappedf(p.y, 0.0001)])
	return {"points": pts, "t_ms": Array(s.times), "color": "#" + s.color.to_html(false), "width": s.width, "pressure": null, "stamp": s.stamp,
		"size": [snappedf(s.extent.x, 0.0001), snappedf(s.extent.y, 0.0001)], "text": s.text, "picked": s.picked}


func group_payload(g: int) -> Dictionary:
	var out: Array = []
	for s: Stroke in strokes:
		if s.group == g:
			out.append(stroke_to_dict(s))
	return {"id": "g%d" % g, "strokes": out, "aspect": aspect}


## Places a typed note centred at `at` (normalized). Always a new group; returns the stroke.
func add_note(text: String, at: Vector2, color: Color, picked: bool) -> Stroke:
	var t := text.strip_edges().left(NOTE_MAX_CHARS)
	if t == "":
		return null
	var s := Stroke.new()
	s.stamp = NOTE
	s.text = t
	s.color = color
	s.picked = picked
	s.width = 0.004
	s.extent = Vector2(clampf(0.05 + 0.016 * t.length(), 0.1, 0.6), 0.1)
	var half := s.extent * 0.5
	s.points = PackedVector2Array([Vector2(clampf(at.x, half.x, 1.0 - half.x), clampf(at.y, half.y, 1.0 - half.y))])
	s.times = PackedFloat32Array([0.0])
	add_stroke(s)
	return s


func erase_near(p: Vector2, radius: float) -> bool:
	var keep: Array[Stroke] = []
	var hit := false
	for s: Stroke in strokes:
		var touched := false
		if s.stamp != "":
			for q2: Vector2 in s.outline(aspect):
				if q2.distance_to(p) <= radius:
					touched = true
					break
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
		selection.clear()
		changed.emit()
	return hit


func clear() -> void:
	if strokes.is_empty():
		return
	snapshot()
	strokes.clear()
	selection.clear()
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


# --- lasso -----------------------------------------------------------------------------------

## Selects every stroke or shape with more than half of its points inside the closed loop.
func select_in_loop(loop: PackedVector2Array) -> int:
	selection.clear()
	if loop.size() >= 3:
		for s: Stroke in strokes:
			var pts := s.outline(aspect)
			var inside := 0
			for p: Vector2 in pts:
				if Geometry2D.is_point_in_polygon(p, loop):
					inside += 1
			if inside * 2 > pts.size():
				selection.append(s)
	changed.emit()
	return selection.size()


func clear_selection() -> void:
	if selection.is_empty():
		return
	selection.clear()
	changed.emit()


func selection_bounds() -> Rect2:
	var r := Rect2()
	for i in selection.size():
		var b := selection[i].bounds(aspect)
		r = b if i == 0 else r.merge(b)
	return r


## Grouping is possible unless the selection already is exactly one whole group.
func can_group() -> bool:
	if selection.size() < 2:
		return false
	var g := selection[0].group
	for s: Stroke in selection:
		if s.group != g:
			return true
	return _group_size(g) != selection.size()


func can_ungroup() -> bool:
	for s: Stroke in selection:
		if _group_size(s.group) > 1:
			return true
	return false


func _group_size(g: int) -> int:
	var n := 0
	for s: Stroke in strokes:
		if s.group == g:
			n += 1
	return n


## Puts the selection into one new group. Only group ids change; nothing is named or interpreted.
func group_selection() -> void:
	if not can_group():
		return
	snapshot()
	_next_group += 1
	for s: Stroke in selection:
		s.group = _next_group
		s.fixed = true
	_lasso_groups.append(_next_group)
	changed.emit()


## The most recent lasso group that still exists (undo or regrouping may have removed later ones).
func last_lasso_group() -> int:
	var present := groups()
	for i in range(_lasso_groups.size() - 1, -1, -1):
		if present.has(_lasso_groups[i]):
			return _lasso_groups[i]
	return -1


## Gives each selected stroke its own group.
func ungroup_selection() -> void:
	if not can_ungroup():
		return
	snapshot()
	for s: Stroke in selection:
		_next_group += 1
		s.group = _next_group
		s.fixed = true
	changed.emit()


func delete_selection() -> void:
	if selection.is_empty():
		return
	snapshot()
	var keep: Array[Stroke] = []
	for s: Stroke in strokes:
		if not selection.has(s):
			keep.append(s)
	strokes = keep
	selection.clear()
	changed.emit()


## Moves the selection, kept on the canvas. Call snapshot() once before a drag. Returns the delta used.
func move_selection(delta: Vector2) -> Vector2:
	if selection.is_empty():
		return Vector2.ZERO
	var r := selection_bounds()
	var d := Vector2(
		clampf(delta.x, minf(0.0, -r.position.x), maxf(0.0, 1.0 - r.end.x)),
		clampf(delta.y, minf(0.0, -r.position.y), maxf(0.0, 1.0 - r.end.y)))
	if d == Vector2.ZERO:
		return d
	for s: Stroke in selection:
		var pts := s.points.duplicate()
		for i in pts.size():
			pts[i] += d
		s.points = pts
	changed.emit()
	return d


func reset() -> void:
	strokes.clear()
	selection.clear()
	_undo.clear()
	_redo.clear()
	resolved.clear()
	_lasso_groups.clear()
	changed.emit()
