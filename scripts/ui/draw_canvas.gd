class_name DrawCanvas
extends Control
## 2D drawing surface for Express. Pen, eraser, lasso, and shapes/symbols dragged to size.
## No boxes or labels: a selection is shown by a soft glow under the selected paths themselves.
## Records normalized points and monotonic relative timestamps. Never infers meaning.

signal model_changed
signal touched  ## Any press on the canvas (the screen closes its popovers).
signal group_tapped(group: int)  ## Read-only view: the user tapped a part of the drawing.
signal shape_tapped  ## A shape tool tap (or tiny drag) that created nothing.
signal note_requested(at: Vector2)  ## "Aa" tool: the user tapped where a typed note should go (normalized).

const DASH: float = 7.0
const GLOW: Color = Color(0.62, 0.54, 1.0)
const GLOW_STRENGTH: float = 0.5
const MIN_SHAPE_PX: float = 12.0
const HANDLE_HIT_PX: float = 24.0
const TAP_PX: float = 10.0

var model: CanvasBuffer
var tool: String = "pen"  ## pen | eraser | lasso | stamp | text
var ink_picked: bool = false  ## The user chose the current ink from the palette.
var stamp_id: String = ""
var ink: Color = Color("#1F2240")
var width: float = 0.008
var read_only: bool = false
var highlight_group: int = -1
var paper: Color = Color("#FFFFFF")
var frame_color: Color = Color("#1F2240")
var move_armed: bool = false  ## "Move" pressed: the next drag moves the selection from anywhere.
var loop: PackedVector2Array = PackedVector2Array()  ## Normalized lasso loop.
var looping: bool = false
var moving: bool = false
## The shape just drawn: it has resize handles until the next press elsewhere or a tool change.
var active_shape: CanvasBuffer.Stroke = null
var shaping: bool = false

var _anchor: Vector2 = Vector2.ZERO  ## Pixels.
var _corner: Vector2 = Vector2.ZERO
var _resizing: bool = false
var _resized_any: bool = false
var _committed_now: bool = false
var _glow_count: int = 0  ## The first this-many vertices of the mesh are the selection glow.
var _current: CanvasBuffer.Stroke = null
var _start_ms: int = 0
var _erasing: bool = false
var _erased_any: bool = false
var _last: Vector2 = Vector2.ZERO
var _moved_any: bool = false
var _box: StyleBoxFlat
var _verts: PackedVector2Array = PackedVector2Array()
var _cols: PackedColorArray = PackedColorArray()
var _ids: PackedInt32Array = PackedInt32Array()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(120, 160)
	focus_mode = Control.FOCUS_NONE


func bind(p_model: CanvasBuffer) -> void:
	model = p_model
	model.changed.connect(_on_model_changed)
	queue_redraw()


func _exit_tree() -> void:
	if model != null and model.changed.is_connected(_on_model_changed):
		model.changed.disconnect(_on_model_changed)


func _on_model_changed() -> void:
	if active_shape != null and not model.strokes.has(active_shape):  # undone, erased or cleared
		active_shape = null
		_resizing = false
	queue_redraw()
	model_changed.emit()


## Only the editable canvas defines the drawing's shape; read-only views fit themselves to it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and not read_only and model != null and size.x > 0:
		model.aspect = size.y / size.x


## Where the whole canvas (0..1 coordinates) maps to inside this control. A read-only view zooms to
## what was drawn, keeping its shape.
func content_rect() -> Rect2:
	if not read_only or model == null or size.x <= 0:
		return Rect2(Vector2.ZERO, size)
	var used := Rect2(0, 0, 1, 1)
	var groups := model.groups()
	for i in groups.size():
		var b := model.group_bounds(groups[i])
		used = b if i == 0 else used.merge(b)
	used = used.grow(0.04)
	# Fit in canvas-shaped units (x, y * aspect); never magnify more than 2.5x the control width.
	var span := Vector2(used.size.x, used.size.y * model.aspect)
	var room := size - Vector2(24, 48)
	var w := minf(minf(room.x / maxf(span.x, 0.01), room.y / maxf(span.y, 0.01)), size.x * 2.5)
	var s := Vector2(w, w * model.aspect)
	return Rect2(size * 0.5 - used.get_center() * s, s)


func _norm(p: Vector2) -> Vector2:
	var r := content_rect()
	return Vector2(clampf((p.x - r.position.x) / maxf(r.size.x, 1.0), 0, 1), clampf((p.y - r.position.y) / maxf(r.size.y, 1.0), 0, 1))


func _px(p: Vector2) -> Vector2:
	var r := content_rect()
	return r.position + p * r.size


## Selection bounds in this control's pixels (empty rect when nothing is selected).
func selection_rect() -> Rect2:
	if model == null or model.selection.is_empty():
		return Rect2()
	var b := model.selection_bounds()
	return Rect2(_px(b.position), b.size * content_rect().size)


func set_tool(t: String) -> void:
	tool = t
	move_armed = false
	shaping = false
	active_shape = null
	loop.clear()
	if model != null:
		model.clear_selection()
	queue_redraw()


## The part under a point: the one whose drawn line is nearest (within 24 px), so a part that surrounds
## another stays tappable. Otherwise the smallest part box (at least 48 px) holding the point.
func group_at(pos: Vector2) -> int:
	var best := -1
	var near := 24.0
	for s: CanvasBuffer.Stroke in model.strokes:
		for line: PackedVector2Array in s.lines(model.aspect):
			for i in line.size():
				var a := _px(line[i])
				var b := _px(line[mini(i + 1, line.size() - 1)])
				var d := pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, a, b))
				if d < near:
					near = d
					best = s.group
	if best >= 0:
		return best
	var best_area := INF
	for g: int in model.groups():
		var b := model.group_bounds(g)
		var r := Rect2(_px(b.position), b.size * content_rect().size)
		var grown := r.grow_individual(maxf(4.0, (48.0 - r.size.x) * 0.5), maxf(4.0, (48.0 - r.size.y) * 0.5),
			maxf(4.0, (48.0 - r.size.x) * 0.5), maxf(4.0, (48.0 - r.size.y) * 0.5))
		if grown.has_point(pos) and grown.get_area() < best_area:
			best = g
			best_area = grown.get_area()
	return best


func _gui_input(event: InputEvent) -> void:
	if model == null:
		return
	if read_only:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and (event as InputEventMouseButton).pressed:
			var g := group_at((event as InputEventMouseButton).position)
			if g >= 0:
				group_tapped.emit(g)
				accept_event()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			press(mb.position)
		else:
			release()
		accept_event()
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		drag((event as InputEventMouseMotion).position)
		accept_event()


func press(pos: Vector2) -> void:
	touched.emit()
	var n := _norm(pos)
	match tool:
		"pen":
			_current = CanvasBuffer.Stroke.new()
			_current.color = ink
			_current.picked = ink_picked
			_current.width = width
			_start_ms = Time.get_ticks_msec()
			_current.points.append(n)
			_current.times.append(0.0)
		"eraser":
			model.snapshot()
			_erasing = true
			_erased_any = model.erase_near(n, 18.0 / maxf(size.x, 1.0))
		"lasso":
			if not model.selection.is_empty() and (move_armed or selection_rect().grow(12.0).has_point(pos)):
				moving = true
				_moved_any = false
				_last = n
				model.snapshot()
			else:
				model.clear_selection()
				looping = true
				loop = PackedVector2Array([n])
		"text":
			note_requested.emit(n)
		"stamp":
			_committed_now = false
			if active_shape != null:
				var handle := _handle_at(pos)
				if handle >= 0:
					var corners := handle_points()
					_anchor = corners[(handle + 2) % 4]  # the opposite corner stays put
					_corner = corners[handle]
					_resizing = true
					_resized_any = false
					model.snapshot()
					queue_redraw()
					return
				active_shape = null  # a press elsewhere keeps the shape as it is
				_committed_now = true
			if stamp_id != "":
				shaping = true
				_anchor = _clamped(pos)
				_corner = _anchor
	queue_redraw()


func drag(pos: Vector2) -> void:
	var n := _norm(pos)
	if shaping:
		_corner = _clamped(pos)
		queue_redraw()
	elif _resizing:
		_corner = _clamped(pos)
		_fit_shape(active_shape, shape_box(active_shape.stamp, _anchor, _corner))
		_resized_any = true
		model.changed.emit()
	elif _current != null:
		if _current.points[_current.points.size() - 1].distance_to(n) * size.x >= 2.0:
			_current.points.append(n)
			_current.times.append(float(Time.get_ticks_msec() - _start_ms))
			queue_redraw()
	elif _erasing:
		if model.erase_near(n, 18.0 / maxf(size.x, 1.0)):
			_erased_any = true
	elif looping:
		if _px(loop[loop.size() - 1]).distance_to(pos) >= 4.0:
			loop.append(n)
			queue_redraw()
	elif moving:
		var used := model.move_selection(n - _last)
		_last += used
		if used != Vector2.ZERO:
			_moved_any = true
			for i in loop.size():
				loop[i] += used


func release() -> void:
	if shaping:
		shaping = false
		var span2 := (_corner - _anchor).abs()
		if maxf(span2.x, span2.y) >= MIN_SHAPE_PX:
			var shape := CanvasBuffer.Stroke.new()
			shape.stamp = stamp_id
			shape.color = ink
			shape.picked = ink_picked
			shape.width = width
			shape.points = PackedVector2Array([Vector2.ZERO])
			shape.times = PackedFloat32Array([0.0])
			_fit_shape(shape, shape_box(stamp_id, _anchor, _corner))
			model.add_stroke(shape)
			active_shape = shape
		elif not _committed_now:
			shape_tapped.emit()
	if _resizing:
		_resizing = false
		if not _resized_any:
			model.drop_last_snapshot()
		model.changed.emit()
	if _current != null:
		var s := _current
		_current = null
		model.add_stroke(s)  # zero-length strokes are kept as dots
	if _erasing:
		_erasing = false
		if not _erased_any:
			model.drop_last_snapshot()
	if looping:
		looping = false
		var span := Rect2(_px(loop[0]), Vector2.ZERO)
		for p: Vector2 in loop:
			span = span.expand(_px(p))
		# A tap (no real loop) simply leaves nothing selected.
		if maxf(span.size.x, span.size.y) < TAP_PX or model.select_in_loop(loop) == 0:
			loop.clear()
			model.changed.emit()
	if moving:
		moving = false
		move_armed = false
		if not _moved_any:
			model.drop_last_snapshot()
		model.changed.emit()
	queue_redraw()


func _clamped(pos: Vector2) -> Vector2:
	var r := content_rect()
	return pos.clamp(r.position, r.end)


## The box a shape takes for a drag from `from` to `to` (pixels).
func shape_box(id: String, from: Vector2, to: Vector2) -> Rect2:
	var d := to - from
	var box := Vector2(maxf(absf(d.x), MIN_SHAPE_PX), maxf(absf(d.y), MIN_SHAPE_PX))
	if not CanvasBuffer.FREE_SHAPES.has(id):
		var native := CanvasBuffer.native_size(id)
		box = native * minf(box.x / native.x, box.y / native.y)
	var toward := Vector2(-1.0 if d.x < 0.0 else 1.0, -1.0 if d.y < 0.0 else 1.0)
	return Rect2(from, Vector2.ZERO).expand(from + box * toward)


func _fit_shape(s: CanvasBuffer.Stroke, box: Rect2) -> void:
	var r := content_rect()
	s.points = PackedVector2Array([(box.get_center() - r.position) / r.size])
	s.extent = box.size / r.size


## Corners of the active shape in pixels, clockwise from top left.
func handle_points() -> PackedVector2Array:
	if active_shape == null:
		return PackedVector2Array()
	var b := active_shape.bounds(model.aspect)
	var r := Rect2(_px(b.position), b.size * content_rect().size)
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


func _handle_at(pos: Vector2) -> int:
	var best := -1
	var near := HANDLE_HIT_PX
	var corners := handle_points()
	for i in corners.size():
		if pos.distance_to(corners[i]) <= near:
			near = pos.distance_to(corners[i])
			best = i
	return best


func _draw() -> void:
	if _box == null:
		_box = StyleBoxFlat.new()
		_box.set_corner_radius_all(22)
		_box.set_border_width_all(2)
		_box.anti_aliasing_size = 1.0
	_box.bg_color = paper
	_box.border_color = frame_color
	draw_style_box(_box, Rect2(Vector2.ZERO, size))
	if model == null:
		return
	build_mesh()
	if not _ids.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _ids, _verts, _cols)
	if shaping:
		_draw_preview()
	_draw_notes()
	_draw_loop()


## Typed notes: plain text on a light card, in the note's ink.
func _draw_notes() -> void:
	var font := get_theme_default_font()
	for s: CanvasBuffer.Stroke in model.strokes:
		if s.stamp != CanvasBuffer.NOTE:
			continue
		var b := s.bounds(model.aspect)
		var r := Rect2(_px(b.position), b.size * content_rect().size)
		var fs := clampi(int(r.size.y * 0.5), 10, 22)
		var w := font.get_string_size(s.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var base := Vector2(r.get_center().x - minf(w, r.size.x - 8.0) * 0.5, r.get_center().y + fs * 0.35)
		draw_string(font, base, s.text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 8.0, fs, s.color)


## Strokes that glow: the lasso selection, or the part Clarify is asking about.
func glowing() -> Array[CanvasBuffer.Stroke]:
	if highlight_group < 0:
		return model.selection
	var out: Array[CanvasBuffer.Stroke] = []
	for s: CanvasBuffer.Stroke in model.strokes:
		if s.group == highlight_group:
			out.append(s)
	return out


## Glow, strokes, line in progress and resize handles in one mesh: one draw call however much is drawn.
func build_mesh() -> void:
	_verts.clear()
	_cols.clear()
	_ids.clear()
	# Opaque, pre-mixed with the paper: it reads as translucent but crossing paths don't darken it.
	var glow := paper.lerp(GLOW, GLOW_STRENGTH)
	for s: CanvasBuffer.Stroke in glowing():
		var w := _line_px(s)
		_add_stroke_mesh(s, glow, maxf(w * 3.0, w + 8.0))
	_glow_count = _verts.size()
	for s: CanvasBuffer.Stroke in model.strokes:
		_add_stroke_mesh(s, s.color, _line_px(s))
	if _current != null:
		_add_stroke_mesh(_current, _current.color, _line_px(_current))
	for corner: Vector2 in handle_points():  # dots only, no outline box
		_ribbon(PackedVector2Array([corner]), 8.0, frame_color)
		_ribbon(PackedVector2Array([corner]), 5.5, Color.WHITE)


## Vertices of the glow part of the mesh (for tests).
func glow_vertices() -> PackedVector2Array:
	return _verts.slice(0, _glow_count)


func _line_px(s: CanvasBuffer.Stroke) -> float:
	return maxf(1.5, s.width * content_rect().size.x)


func _add_stroke_mesh(s: CanvasBuffer.Stroke, col: Color, w: float) -> void:
	if s.stamp == CanvasBuffer.NOTE and col == s.color:
		w = 1.5  # a thin card edge; the text itself is drawn in _draw_notes()
	for line: PackedVector2Array in s.lines(model.aspect):
		var pts := PackedVector2Array()
		for p: Vector2 in line:
			var q := _px(p)
			if pts.is_empty() or pts[pts.size() - 1].distance_squared_to(q) > 0.25:
				pts.append(q)
		_ribbon(pts, w * 0.5, col)


## A line drawn as strips broken at sharp turns, so corners get round joins instead of a pinched miter.
func _ribbon(pts: PackedVector2Array, half: float, col: Color) -> void:
	var from := 0
	for i in range(1, pts.size() - 1):
		if (pts[i] - pts[i - 1]).normalized().dot((pts[i + 1] - pts[i]).normalized()) < 0.5:
			_strip(pts.slice(from, i + 1), half, col)
			from = i
	_strip(pts.slice(from) if from > 0 else pts, half, col)


## Anti-aliased line with round ends: a solid core with a 1 px feather on each side.
func _strip(pts: PackedVector2Array, half: float, col: Color) -> void:
	if pts.is_empty():
		return
	var core := maxf(half - 0.5, 0.25)
	var edge := half + 0.5
	var clear := Color(col, 0.0)
	var n := pts.size()
	var base := _verts.size()
	for i in n:
		var before := (pts[i] - pts[i - 1]).normalized() if i > 0 else Vector2.ZERO
		var after := (pts[i + 1] - pts[i]).normalized() if i < n - 1 else Vector2.ZERO
		var along := before + after
		along = along.normalized() if along.length_squared() > 0.0001 else (before if before != Vector2.ZERO else Vector2.RIGHT)
		var normal := along.orthogonal()
		var seg := (after if after != Vector2.ZERO else before).orthogonal()
		var miter := 1.0 / maxf(absf(normal.dot(seg)), 0.6) if seg != Vector2.ZERO else 1.0
		for offset: float in [edge, core, -core, -edge]:
			_verts.append(pts[i] + normal * offset * miter)
			_cols.append(col if absf(offset) == core else clear)
	for i in n - 1:
		var a := base + i * 4
		for k in 3:
			_ids.append_array(PackedInt32Array([a + k, a + k + 1, a + k + 4, a + k + 1, a + k + 5, a + k + 4]))
	var first := (pts[1] - pts[0]).angle() if n > 1 else 0.0
	var last := (pts[n - 1] - pts[n - 2]).angle() if n > 1 else 0.0
	_cap(pts[0], first + PI * 0.5, core, edge, col)
	_cap(pts[n - 1], last - PI * 0.5, core, edge, col)


## Half disc starting at angle `from`.
func _cap(c: Vector2, from: float, core: float, edge: float, col: Color) -> void:
	const STEPS: int = 6
	var base := _verts.size()
	_verts.append(c)
	_cols.append(col)
	for i in STEPS + 1:
		var dir := Vector2.from_angle(from + PI * float(i) / float(STEPS))
		_verts.append(c + dir * core)
		_cols.append(col)
		_verts.append(c + dir * edge)
		_cols.append(Color(col, 0.0))
	for i in STEPS:
		var a := base + 1 + i * 2
		_ids.append_array(PackedInt32Array([base, a, a + 2, a, a + 1, a + 2, a + 1, a + 3, a + 2]))


## Thin dashed outline of the shape being dragged out.
func _draw_preview() -> void:
	var span := (_corner - _anchor).abs()
	if maxf(span.x, span.y) < MIN_SHAPE_PX:
		return
	var box := shape_box(stamp_id, _anchor, _corner)
	var dashes := PackedVector2Array()
	for unit: PackedVector2Array in CanvasBuffer.box_lines(stamp_id):
		var line := PackedVector2Array()
		for u: Vector2 in unit:
			line.append(box.get_center() + u * box.size)
		dashes.append_array(_dashed(line, false))
	if dashes.size() >= 2:
		draw_multiline(dashes, ink, 1.0, true)


## Dashed ink loop; closed once the finger lifts, and kept while its contents stay selected.
func _draw_loop() -> void:
	if loop.size() < 2 or (not looping and model.selection.is_empty()):
		return
	var line := PackedVector2Array()
	for p: Vector2 in loop:
		line.append(_px(p))
	var dashes := _dashed(line, not looping)  # drawn together: one draw call
	if dashes.size() >= 2:
		draw_multiline(dashes, frame_color, 2.0, true)


static func _dashed(line: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var dashes := PackedVector2Array()
	var count := line.size() if closed else line.size() - 1
	var run := 0.0
	for i in count:
		var a := line[i]
		var b := line[(i + 1) % line.size()]
		var length := a.distance_to(b)
		var at := 0.0
		while at < length - 0.01:
			var on := fmod(run + at, DASH * 2.0) < DASH
			var step := maxf(minf(DASH - fmod(run + at, DASH), length - at), 0.5)
			if on:
				dashes.append(a.lerp(b, at / length))
				dashes.append(a.lerp(b, minf(1.0, (at + step) / length)))
			at += step
		run += length
	return dashes
