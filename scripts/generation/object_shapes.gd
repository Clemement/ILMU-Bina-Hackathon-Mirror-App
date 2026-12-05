class_name ObjectShapes
extends RefCounted
## World objects for user nodes, built from what the user actually made or chose. Never from
## inferred meaning or emotion (agent.md sections 4-6):
##   "sculpture"     the user's own drawing as a 3D sculpture on a small plinth (the default for pen strokes)
##   "shape:<id>"    star / rectangle / circle extruded in 3D
##   "symbol:<id>"   one of the 12 optional symbols the user placed or picked
##   "mark"          a neutral pastel pebble (the user's explicit "A simple mark")
##   "signpost"      a small wooden sign for typed words (the words show only in Focus)
## Colours: a sculpture keeps each stroke's own colour; shapes and symbols use the colour the
## user picked, otherwise a neutral pastel. Every object is normalised to the same default size
## (no size-from-drawing); the user resizes it. Output is one vertex-coloured MeshBuilder plus its
## palette, committed with DecorShapes.to_mesh on the shared decor material (one draw call).

const SHAPES: Array[String] = ["star", "rectangle", "circle"]
const SYMBOLS: Array[String] = ["rock", "cloud", "tangled_line", "wall", "container", "island", "bridge", "path", "loop", "plant", "door", "anchor"]
const DEFAULT_ASPECT: float = 0.46
const MAX_SCULPTURE_TRIS: int = 800
const MAX_ASSET_TRIS: int = 2000
const SIZE: float = 0.9  ## Largest dimension of every object at default scale.
const PLINTH_H: float = 0.08
const EXTRUDE_DEPTH: float = 0.15
const PLINTH: Color = Color("#EFE7F8")
const PLINTH_SIDE: Color = Color("#D8CDEB")
const NEUTRAL: Dictionary = {
	"star": Color("#FFE08A"), "rectangle": Color("#A8D8F0"), "circle": Color("#F7B8CF"),
	"rock": Color("#C9C1E6"), "cloud": Color("#FFFFFF"), "tangled_line": Color("#F4B6C8"), "wall": Color("#F6C9A8"),
	"container": Color("#BFE3F0"), "island": Color("#A8E2C4"), "bridge": Color("#E2B48C"), "path": Color("#DCD5EE"),
	"loop": Color("#B9E4C9"), "plant": Color("#F2A88A"), "door": Color("#C9B6F2"), "anchor": Color("#A8C8E8"),
	"mark": Color("#D8D2EA"), "signpost": Color("#F3DCC2"),
}


# --- asset ids ------------------------------------------------------------------------------

static func is_valid_asset(a: String) -> bool:
	if a in ["sculpture", "mark", "signpost"]:
		return true
	if a.begins_with("shape:"):
		return SHAPES.has(a.trim_prefix("shape:"))
	if a.begins_with("symbol:"):
		return SYMBOLS.has(a.trim_prefix("symbol:"))
	return false


## Older payloads used bare metaphor names and "abstract_mark".
static func normalise_asset(a: String) -> String:
	if is_valid_asset(a):
		return a
	if SYMBOLS.has(a):
		return "symbol:" + a
	return "mark"


## What a stroke group looks like by itself ("My drawing"): one placed shape or symbol keeps that
## form, one typed note becomes a sign, anything with pen strokes becomes a sculpture.
static func asset_for_group(group: Dictionary) -> String:
	var strokes: Array = group.get("strokes", [])
	if strokes.is_empty():
		return "mark"
	if strokes.size() == 1:
		var stamp := str((strokes[0] as Dictionary).get("stamp", ""))
		if stamp == "note":
			return "signpost"
		if SHAPES.has(stamp):
			return "shape:" + stamp
		if SYMBOLS.has(stamp):
			return "symbol:" + stamp
	var any_drawn := false
	for s: Dictionary in strokes:
		if str(s.get("stamp", "")) != "note":
			any_drawn = true
	return "sculpture" if any_drawn else "signpost"


## The words of the group's typed notes (shown only in Focus).
static func note_text(group: Dictionary) -> String:
	var parts: Array[String] = []
	for s: Dictionary in group.get("strokes", []):
		if str(s.get("stamp", "")) == "note" and str(s.get("text", "")).strip_edges() != "":
			parts.append(str(s.text).strip_edges())
	return " / ".join(parts)


## The colour the user picked on the canvas for a single shape/symbol group, else null.
static func picked_color(group: Dictionary) -> Variant:
	for s: Dictionary in group.get("strokes", []):
		if bool(s.get("picked", false)):
			return Color.from_string(str(s.get("color", "#B8B4C8")), Color("#B8B4C8"))
	return null


# --- build ----------------------------------------------------------------------------------

## {"builder": MeshBuilder, "palette": Dictionary, "floats": bool}
static func build(asset: String, group: Dictionary, color: Color, color_chosen: bool, seed_value: int) -> Dictionary:
	var b := MeshBuilder.new()
	var pal: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	asset = normalise_asset(asset)
	var floats := false
	if asset == "sculpture":
		if not _sculpture(b, pal, group):
			_mark(b, pal, NEUTRAL.mark, rng)
	elif asset.begins_with("shape:"):
		var id := asset.trim_prefix("shape:")
		_shape(b, pal, id, _main(color, color_chosen, NEUTRAL[id]))
	elif asset.begins_with("symbol:"):
		var sid := asset.trim_prefix("symbol:")
		var main := _main(color, color_chosen, NEUTRAL[sid])
		var content := MeshBuilder.new()
		_symbol(content, pal, sid, main, rng)
		_fit(content, 1.2 if sid == "island" else SIZE, 0.0, sid == "island")
		b.append(content, Transform3D.IDENTITY)
		floats = sid == "cloud"
	elif asset == "signpost":
		_signpost(b, pal, _main(color, color_chosen, NEUTRAL.signpost))
	else:
		_mark(b, pal, _main(color, color_chosen, NEUTRAL.mark), rng)
	return {"builder": b, "palette": pal, "floats": floats}


static func _main(color: Color, chosen: bool, neutral: Color) -> Color:
	return safe(color) if chosen else neutral


## Keeps a picked colour readable and soft (no colour meaning is applied, only a safe range).
static func safe(c: Color) -> Color:
	return Color.from_hsv(c.h, clampf(c.s, 0.0, 0.6), clampf(c.v, 0.5, 0.95))


## Part name for a colour (parts are coloured per vertex by DecorShapes.to_mesh).
static func _k(pal: Dictionary, c: Color) -> String:
	var key := "p" + c.to_html(false)
	pal[key] = c
	return key


## Scales every vertex so the largest dimension is `size`, centred in x/z, bottom at `base_y`
## (or with its TOP at `base_y` for `keep_top`: the island hangs below its grass).
static func _fit(b: MeshBuilder, size: float, base_y: float, keep_top: bool = false) -> void:
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for name: String in b._order:
		for v: Vector3 in (b._parts[name] as MeshBuilder.Part).v:
			lo = lo.min(v)
			hi = hi.max(v)
	if lo.x == INF:
		return
	var ext := hi - lo
	var s := size / maxf(0.0001, maxf(ext.x, maxf(ext.y, ext.z)))
	var pivot := Vector3((lo.x + hi.x) * 0.5, hi.y if keep_top else lo.y, (lo.z + hi.z) * 0.5)
	for name2: String in b._order:
		var part: MeshBuilder.Part = b._parts[name2]
		var out := PackedVector3Array()
		out.resize(part.v.size())
		for i in part.v.size():
			out[i] = (part.v[i] - pivot) * s + Vector3(0, base_y, 0)
		part.v = out


static func _plinth(b: MeshBuilder, pal: Dictionary) -> void:
	b.prism(_k(pal, PLINTH_SIDE), Vector3.ZERO, 0.34, 0.32, PLINTH_H - 0.015, 10, true)
	b.prism(_k(pal, PLINTH), Vector3(0, PLINTH_H - 0.015, 0), 0.31, 0.3, 0.015, 10, true)


# --- "My drawing": sculpture ------------------------------------------------------------------

## Polylines of the group in drawing space (x right, y up), with their colour and line width.
static func _polylines(group: Dictionary) -> Array[Dictionary]:
	var aspect := float(group.get("aspect", DEFAULT_ASPECT))
	var out: Array[Dictionary] = []
	for s: Dictionary in group.get("strokes", []):
		var stamp := str(s.get("stamp", ""))
		if stamp == "note":
			continue
		var col := Color.from_string(str(s.get("color", "#2B2B33")), Color("#2B2B33"))
		var w := float(s.get("width", 0.012))
		var raw: Array = s.get("points", [])
		if raw.is_empty():
			continue
		var lines: Array[PackedVector2Array] = []
		if stamp == "":
			var line := PackedVector2Array()
			for p: Array in raw:
				line.append(Vector2(float(p[0]), float(p[1])))
			lines.append(line)
		else:
			var c := Vector2(float(raw[0][0]), float(raw[0][1]))
			var sz: Array = s.get("size", [0.1, 0.1])
			var ext := Vector2(float(sz[0]), float(sz[1]))
			for unit: PackedVector2Array in CanvasBuffer.box_lines(stamp):
				var l2 := PackedVector2Array()
				for u: Vector2 in unit:
					l2.append(c + u * ext)
				lines.append(l2)
		for line2: PackedVector2Array in lines:
			var pts := PackedVector2Array()
			for q: Vector2 in line2:
				pts.append(Vector2(q.x, -q.y * aspect))
			out.append({"pts": pts, "color": col, "width": w})
	return out


## Ramer-Douglas-Peucker simplification.
static func simplify(pts: PackedVector2Array, eps: float) -> PackedVector2Array:
	if pts.size() < 3:
		return pts
	var keep: Array[bool] = []
	keep.resize(pts.size())
	keep.fill(false)
	keep[0] = true
	keep[pts.size() - 1] = true
	var stack: Array[Vector2i] = [Vector2i(0, pts.size() - 1)]
	while not stack.is_empty():
		var seg: Vector2i = stack.pop_back()
		var best := -1.0
		var at := -1
		for i in range(seg.x + 1, seg.y):
			var d := pts[i].distance_to(Geometry2D.get_closest_point_to_segment(pts[i], pts[seg.x], pts[seg.y]))
			if d > best:
				best = d
				at = i
		if at >= 0 and best > eps:
			keep[at] = true
			stack.append(Vector2i(seg.x, at))
			stack.append(Vector2i(at, seg.y))
	var out := PackedVector2Array()
	for i2 in pts.size():
		if keep[i2]:
			out.append(pts[i2])
	return out


static func is_closed(pts: PackedVector2Array) -> bool:
	if pts.size() < 4:
		return false
	var r := Rect2(pts[0], Vector2.ZERO)
	for p: Vector2 in pts:
		r = r.expand(p)
	var diag := r.size.length()
	return diag > 0.0 and pts[0].distance_to(pts[pts.size() - 1]) < diag * 0.15


static func _estimate(lines: Array[Dictionary], eps: float) -> int:
	var n := 0
	for l: Dictionary in lines:
		var s := simplify(l.pts, eps)
		if is_closed(s):
			n += s.size() * 4
		else:
			n += maxi(0, s.size() - 1) * 10 + 6
	return n


## Builds the sculpture: tubes along simplified strokes, closed loops as flat extruded solids with
## a darker rim, standing upright on a plinth. Returns false when there is nothing to build.
static func _sculpture(b: MeshBuilder, pal: Dictionary, group: Dictionary) -> bool:
	var lines := _polylines(group)
	if lines.is_empty():
		return false
	var box := Rect2((lines[0].pts as PackedVector2Array)[0], Vector2.ZERO)
	for l: Dictionary in lines:
		for p: Vector2 in l.pts:
			box = box.expand(p)
	var span := maxf(box.size.x, box.size.y)
	var s := (SIZE * 0.92) / maxf(span, 0.02)
	var centre := box.get_center()
	# Into object units, centred, then simplify until the triangle budget holds.
	var scaled: Array[Dictionary] = []
	for l2: Dictionary in lines:
		var pts := PackedVector2Array()
		for p2: Vector2 in l2.pts:
			pts.append((p2 - centre) * s)
		scaled.append({"pts": pts, "color": l2.color, "r": clampf(float(l2.width) * s * 0.5, 0.018, 0.07)})
	var eps := 0.012
	var budget := MAX_SCULPTURE_TRIS - 80
	while _estimate(scaled, eps) > budget and eps < 1.0:
		eps *= 1.5
	var content := MeshBuilder.new()
	for l3: Dictionary in scaled:
		var simple := simplify(l3.pts, eps)
		var col: Color = l3.color
		if simple.size() == 1 or (simple.size() == 2 and simple[0].distance_to(simple[1]) < 0.001):
			content.prism(_k(pal, col), Vector3(simple[0].x, simple[0].y - float(l3.r), 0), float(l3.r) * 1.4, float(l3.r) * 1.4, float(l3.r) * 2.0, 6, true)
			continue
		if is_closed(simple) and _extrude(content, pal, simple, col):
			continue
		_tube(content, _k(pal, col), simple, float(l3.r))
	# Same default size for every drawing (tube thickness included), standing on the plinth with
	# the drawing plane facing +Z (the default camera side).
	_fit(content, SIZE, PLINTH_H)
	_plinth(b, pal)
	b.append(content, Transform3D.IDENTITY)
	return true


## Flat solid from a closed outline (front and back in the stroke colour, darker rim).
static func _extrude(b: MeshBuilder, pal: Dictionary, outline: PackedVector2Array, col: Color) -> bool:
	var poly := outline.slice(0, outline.size() - 1) if outline[0].distance_to(outline[outline.size() - 1]) < 0.0001 else outline
	if poly.size() < 3:
		return false
	var idx := Geometry2D.triangulate_polygon(poly)
	if idx.is_empty():
		return false
	var front := _k(pal, col)
	var rim := _k(pal, col.darkened(0.22))
	var hz := EXTRUDE_DEPTH * 0.5
	for i in range(0, idx.size(), 3):
		var a := poly[idx[i]]
		var c := poly[idx[i + 1]]
		var d := poly[idx[i + 2]]
		b.tri(front, Vector3(a.x, a.y, hz), Vector3(c.x, c.y, hz), Vector3(d.x, d.y, hz), Vector3.BACK)
		b.tri(front, Vector3(a.x, a.y, -hz), Vector3(c.x, c.y, -hz), Vector3(d.x, d.y, -hz), Vector3.FORWARD)
	var mid := Vector2.ZERO
	for p: Vector2 in poly:
		mid += p
	mid /= float(poly.size())
	for i2 in poly.size():
		var p0 := poly[i2]
		var p1 := poly[(i2 + 1) % poly.size()]
		var out2 := ((p0 + p1) * 0.5 - mid)
		b.quad(rim, Vector3(p0.x, p0.y, hz), Vector3(p1.x, p1.y, hz), Vector3(p1.x, p1.y, -hz), Vector3(p0.x, p0.y, -hz), Vector3(out2.x, out2.y, 0))
	return true


## Five-sided tube along a polyline in the z = 0 plane, with end caps. Returns triangles added.
static func _tube(b: MeshBuilder, part: String, pts: PackedVector2Array, r: float, sides: int = 5) -> int:
	var rings: Array[PackedVector3Array] = []
	for i in pts.size():
		var t := Vector2.ZERO
		if i > 0:
			t += (pts[i] - pts[i - 1]).normalized()
		if i < pts.size() - 1:
			t += (pts[i + 1] - pts[i]).normalized()
		if t.length() < 0.0001:
			t = Vector2.RIGHT
		t = t.normalized()
		var n := Vector3(-t.y, t.x, 0)
		var ring := PackedVector3Array()
		for k in sides:
			var a := TAU * float(k) / float(sides)
			ring.append(Vector3(pts[i].x, pts[i].y, 0) + (n * cos(a) + Vector3.BACK * sin(a)) * r)
		rings.append(ring)
	var tris := 0
	for i2 in rings.size() - 1:
		var c := (Vector3(pts[i2].x, pts[i2].y, 0) + Vector3(pts[i2 + 1].x, pts[i2 + 1].y, 0)) * 0.5
		for k2 in sides:
			var k3 := (k2 + 1) % sides
			var q := [rings[i2][k2], rings[i2][k3], rings[i2 + 1][k3], rings[i2 + 1][k2]]
			b.quad(part, q[0], q[1], q[2], q[3], (q[0] + q[1] + q[2] + q[3]) * 0.25 - c)
			tris += 2
	for end: int in [0, rings.size() - 1]:
		var e := Vector3(pts[end].x, pts[end].y, 0)
		var dir := (e - Vector3(pts[1 if end == 0 else end - 1].x, pts[1 if end == 0 else end - 1].y, 0)).normalized()
		for k4 in sides:
			b.tri(part, e, rings[end][k4], rings[end][(k4 + 1) % sides], dir)
			tris += 1
	return tris


# --- shapes -----------------------------------------------------------------------------------

static func _shape(b: MeshBuilder, pal: Dictionary, id: String, col: Color) -> void:
	var raw: PackedVector2Array = CanvasBuffer.unit_lines(id)[0]
	var outline := PackedVector2Array()
	for p: Vector2 in raw:
		outline.append(Vector2(p.x, -p.y))
	var content := MeshBuilder.new()
	if not _extrude(content, pal, outline, col):
		content.box(_k(pal, col), Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.15))
	_fit(content, SIZE * 0.85, PLINTH_H)
	_plinth(b, pal)
	b.append(content, Transform3D.IDENTITY)


# --- symbols ----------------------------------------------------------------------------------

static func _symbol(b: MeshBuilder, pal: Dictionary, id: String, c: Color, rng: RandomNumberGenerator) -> void:
	var dark := c.darkened(0.14)
	var light := c.lightened(0.25)
	match id:
		"rock":
			b.blob(_k(pal, c), Vector3(0, 0.32, 0), Vector3(0.5, 0.36, 0.42), rng, 0.16, true)
			b.blob(_k(pal, dark), Vector3(0.46, 0.1, 0.22), Vector3(0.16, 0.12, 0.14), rng, 0.2, false)
			b.blob(_k(pal, light), Vector3(-0.42, 0.06, 0.28), Vector3(0.12, 0.07, 0.1), rng, 0.2, false)
		"cloud":
			var white := c if c.v > 0.9 and c.s < 0.15 else c.lightened(0.55)  # always light: never a dark cloud
			var shade := white.darkened(0.06)
			b.blob(_k(pal, white), Vector3(0, 0.3, 0), Vector3(0.42, 0.3, 0.32), rng, 0.1, true)
			b.blob(_k(pal, white), Vector3(-0.38, 0.22, 0.05), Vector3(0.3, 0.22, 0.26), rng, 0.1, true)
			b.blob(_k(pal, white), Vector3(0.38, 0.24, -0.03), Vector3(0.32, 0.24, 0.26), rng, 0.1, true)
			b.blob(_k(pal, shade), Vector3(-0.12, 0.1, 0.06), Vector3(0.5, 0.12, 0.28), rng, 0.08, false)
			b.blob(_k(pal, shade), Vector3(0.62, 0.12, 0.0), Vector3(0.18, 0.12, 0.16), rng, 0.1, false)
		"tangled_line":
			# A knot of tubes: a (2,3) torus knot plus a looser second loop.
			for pass_i in 2:
				var ring := PackedVector3Array()
				var steps := 54 if pass_i == 0 else 30
				for i in steps + 1:
					var t := TAU * float(i) / float(steps)
					var p: Vector3
					if pass_i == 0:
						var rr := 0.32 + 0.14 * cos(3.0 * t)
						p = Vector3(rr * cos(2.0 * t), 0.45 + 0.14 * sin(3.0 * t) + rr * sin(2.0 * t) * 0.5, rr * sin(2.0 * t) * 0.7)
					else:
						p = Vector3(cos(t) * 0.4, 0.45 + sin(t * 2.0) * 0.12, sin(t) * 0.25)
					ring.append(p)
				_tube3(b, _k(pal, c if pass_i == 0 else dark), ring, 0.045)
		"wall":
			for row in 4:
				for col in 4:
					var off := 0.0 if row % 2 == 0 else 0.12
					var x := -0.36 + col * 0.24 + off
					if x > 0.48:
						continue
					b.box(_k(pal, c if (row + col) % 2 == 0 else dark), Vector3(x, 0.1 + row * 0.15, 0), Vector3(0.22, 0.13, 0.2))
			b.box(_k(pal, c.darkened(0.3)), Vector3(0.06, 0.015, 0), Vector3(1.05, 0.03, 0.26))
		"container":
			b.prism(_k(pal, c), Vector3(0, 0, 0), 0.3, 0.33, 0.42, 12, true)
			b.prism(_k(pal, c), Vector3(0, 0.42, 0), 0.33, 0.21, 0.1, 12, false)
			b.prism(_k(pal, light), Vector3(0, 0.52, 0), 0.21, 0.21, 0.05, 12, false)
			b.prism(_k(pal, Color("#F2D08A") if c.h > 0.4 or c.s < 0.1 else c.darkened(0.25)), Vector3(0, 0.57, 0), 0.24, 0.24, 0.07, 12, true)
			b.prism(_k(pal, dark), Vector3(0, 0.12, 0), 0.315, 0.32, 0.06, 12, false)  # label band
		"island":
			var irng := RandomNumberGenerator.new()
			irng.seed = rng.seed
			var isl := MeshBuilder.new()
			DioramaShapes.island(isl, irng, 0.6, 9)
			for part: String in isl._order:
				var col2: Color = {"grass": c, "grass2": c.darkened(0.08), "dirt": Color("#E9CDB4"), "rock": Color("#C4BAF0"), "rock2": Color("#AFA3E4")}.get(part, c)
				var p2: MeshBuilder.Part = isl._parts[part]
				var dst := b._part(_k(pal, col2))
				dst.v.append_array(p2.v)
				dst.n.append_array(p2.n)
			var tree := MeshBuilder.new()
			DioramaShapes.conifer(tree, irng)
			for part3: String in tree._order:
				var col3: Color = Color("#7FCBA0") if part3 == "foliage" else Color("#B88E6E")
				var p3: MeshBuilder.Part = tree._parts[part3]
				var dst3 := b._part(_k(pal, col3))
				for i3 in p3.v.size():
					dst3.v.append(p3.v[i3] * 0.45 + Vector3(0.15, 0.03, -0.1))
					dst3.n.append(p3.n[i3])
		"bridge":
			var br := MeshBuilder.new()
			DioramaShapes.bridge(br, Vector3(-0.55, 0.12, 0), Vector3(0.55, 0.12, 0))
			for part4: String in br._order:
				var p4: MeshBuilder.Part = br._parts[part4]
				var dst4 := b._part(_k(pal, c if part4 == "plank" else c.darkened(0.3)))
				dst4.v.append_array(p4.v)
				dst4.n.append_array(p4.n)
			for x: float in [-0.55, 0.55]:
				b.box(_k(pal, Color("#D3CDEB")), Vector3(x, 0.05, 0), Vector3(0.2, 0.1, 0.62))
		"path":
			for i in 5:
				var t2 := float(i) / 4.0
				b.blob(_k(pal, c if i % 2 == 0 else dark), Vector3(-0.5 + t2, 0.03, sin(t2 * TAU) * 0.18), Vector3(0.13, 0.04, 0.11), rng, 0.15, false)
			b.prism(_k(pal, Color("#BDE8CF")), Vector3(0, -0.01, 0), 0.62, 0.6, 0.02, 10, true)
		"loop":
			var ring2 := PackedVector3Array()
			for i in 25:
				var a := TAU * float(i) / 24.0
				ring2.append(Vector3(cos(a) * 0.38, 0.46 + sin(a) * 0.38, 0))
			_tube3(b, _k(pal, c), ring2, 0.08, 6)
			b.box(_k(pal, dark), Vector3(0, 0.03, 0), Vector3(0.3, 0.06, 0.2))
		"plant":
			b.prism(_k(pal, c), Vector3(0, 0, 0), 0.18, 0.24, 0.3, 8, true)
			b.prism(_k(pal, c.darkened(0.12)), Vector3(0, 0.28, 0), 0.25, 0.25, 0.05, 8, true)
			b.prism(_k(pal, Color("#9C7458")), Vector3(0, 0.33, 0), 0.22, 0.22, 0.01, 8, true)
			var green := Color("#7FCBA0")
			b.segment(_k(pal, green), Vector3(0, 0.32, 0), Vector3(0.02, 0.78, 0), 0.035)
			b.blob(_k(pal, green), Vector3(-0.15, 0.55, 0), Vector3(0.16, 0.05, 0.09), rng, 0.08, false)
			b.blob(_k(pal, green.lightened(0.15)), Vector3(0.16, 0.66, 0.02), Vector3(0.16, 0.05, 0.09), rng, 0.08, false)
			b.blob(_k(pal, green.lightened(0.25)), Vector3(0.02, 0.82, 0), Vector3(0.08, 0.1, 0.08), rng, 0.08, false)
		"door":
			var frame := Color("#F7E3C4")
			b.box(_k(pal, frame), Vector3(-0.3, 0.46, 0), Vector3(0.09, 0.92, 0.14))
			b.box(_k(pal, frame), Vector3(0.3, 0.46, 0), Vector3(0.09, 0.92, 0.14))
			b.box(_k(pal, frame), Vector3(0, 0.95, 0), Vector3(0.69, 0.09, 0.14))
			b.box(_k(pal, c), Vector3(0, 0.45, 0.0), Vector3(0.5, 0.86, 0.06))
			b.box(_k(pal, dark), Vector3(0, 0.66, 0.035), Vector3(0.36, 0.3, 0.02))
			b.box(_k(pal, dark), Vector3(0, 0.25, 0.035), Vector3(0.36, 0.3, 0.02))
			b.box(_k(pal, Color("#F2CF7E")), Vector3(0.17, 0.46, 0.05), Vector3(0.05, 0.05, 0.05))
			b.box(_k(pal, Color("#D3CDEB")), Vector3(0, 0.02, 0.1), Vector3(0.8, 0.04, 0.34))
		"anchor":
			b.segment(_k(pal, c), Vector3(0, 0.14, 0), Vector3(0, 0.82, 0), 0.08)
			b.segment(_k(pal, c), Vector3(-0.24, 0.66, 0), Vector3(0.24, 0.66, 0), 0.07)
			var ring3 := PackedVector3Array()
			for i in 13:
				var a2 := TAU * float(i) / 12.0
				ring3.append(Vector3(cos(a2) * 0.08, 0.92 + sin(a2) * 0.08, 0))
			_tube3(b, _k(pal, dark), ring3, 0.03)
			var arm := PackedVector3Array()
			for i in 9:
				var a3 := PI + PI * float(i) / 8.0
				arm.append(Vector3(cos(a3) * 0.38, 0.34 + sin(a3) * 0.24, 0))
			_tube3(b, _k(pal, c), arm, 0.05, 6)
			for sx: float in [-1.0, 1.0]:
				b.tri(_k(pal, dark), Vector3(sx * 0.38, 0.32, -0.03), Vector3(sx * 0.48, 0.42, 0), Vector3(sx * 0.3, 0.46, 0), Vector3.BACK)
				b.tri(_k(pal, dark), Vector3(sx * 0.38, 0.32, 0.03), Vector3(sx * 0.48, 0.42, 0), Vector3(sx * 0.3, 0.46, 0), Vector3.FORWARD)


## Tube along a 3D polyline (closed loops repeat their first point).
static func _tube3(b: MeshBuilder, part: String, pts: PackedVector3Array, r: float, sides: int = 6) -> void:
	var rings: Array[PackedVector3Array] = []
	for i in pts.size():
		var t := Vector3.ZERO
		if i > 0:
			t += (pts[i] - pts[i - 1]).normalized()
		if i < pts.size() - 1:
			t += (pts[i + 1] - pts[i]).normalized()
		t = t.normalized() if t.length() > 0.0001 else Vector3.RIGHT
		var n := t.cross(Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT).normalized()
		var bn := t.cross(n).normalized()
		var ring := PackedVector3Array()
		for k in sides:
			var a := TAU * float(k) / float(sides)
			ring.append(pts[i] + (n * cos(a) + bn * sin(a)) * r)
		rings.append(ring)
	for i2 in rings.size() - 1:
		var c := (pts[i2] + pts[i2 + 1]) * 0.5
		for k2 in sides:
			var k3 := (k2 + 1) % sides
			var q0 := rings[i2][k2]
			var q1 := rings[i2][k3]
			var q2 := rings[i2 + 1][k3]
			var q3 := rings[i2 + 1][k2]
			b.quad(part, q0, q1, q2, q3, (q0 + q1 + q2 + q3) * 0.25 - c)


# --- mark and signpost -------------------------------------------------------------------------

## "A simple mark": a neutral pastel pebble on a thin ring. Deliberately meaning-free.
static func _mark(b: MeshBuilder, pal: Dictionary, c: Color, rng: RandomNumberGenerator) -> void:
	b.blob(_k(pal, c), Vector3(0, 0.26, 0), Vector3(0.3, 0.26, 0.3), rng, 0.08, false)
	var rim := _k(pal, c.darkened(0.18))
	for i in 10:
		var a0 := TAU * float(i) / 10.0
		var a1 := TAU * float(i + 1) / 10.0
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		b.quad(rim, d0 * 0.38 + Vector3(0, 0.02, 0), d1 * 0.38 + Vector3(0, 0.02, 0), d1 * 0.44 + Vector3(0, 0.02, 0), d0 * 0.44 + Vector3(0, 0.02, 0), Vector3.UP)


## Typed words: a small wooden sign. The words are not written on it; they show only in Focus.
static func _signpost(b: MeshBuilder, pal: Dictionary, board: Color) -> void:
	var wood := Color("#C99A72")
	b.box(_k(pal, wood), Vector3(0, 0.36, 0), Vector3(0.07, 0.72, 0.07))
	b.box(_k(pal, board), Vector3(0, 0.58, 0.05), Vector3(0.62, 0.26, 0.05))
	b.box(_k(pal, board.darkened(0.15)), Vector3(0, 0.58, 0.02), Vector3(0.66, 0.3, 0.02))
	for y: float in [0.62, 0.55]:
		b.box(_k(pal, board.darkened(0.25)), Vector3(-0.04, y, 0.078), Vector3(0.4, 0.012, 0.004))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	b.blob(_k(pal, Color("#BDE8CF")), Vector3(0, 0.02, 0), Vector3(0.2, 0.04, 0.16), rng, 0.1, false)
