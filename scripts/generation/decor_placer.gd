class_name DecorPlacer
extends RefCounted
## Seeded, deterministic decor placement. Pure data: no nodes, no rendering, testable headless.
##
## 1. generate() lays out every decor candidate ONCE from the world seed and the fixed scenery
##    (island rim, cottage, pond, path, trees, stones). User objects play no part in this step.
## 2. select() thins the candidates by level (rank threshold) and then only REMOVES candidates
##    inside a user object's clearance. Adding or moving an object therefore never reshuffles
##    other decor; moving it away brings the same decor back.
## Decor never depends on labels, categories, colours or mood: only on seed + settings + where
## objects stand.

const LEVELS: Array[String] = ["none", "light", "cozy"]
const DEFAULT_LEVEL: String = "light"
const PATH_HALF: float = 0.16
const MAX_FIREFLIES: int = 12
const MAX_CLOUDS: int = 4
const MAX_BIRDS: int = 4  ## low graphics shows half
## Music box carousel: footprint radius, and how many seeded fallback spots are reserved.
const MUSIC_BOX_R: float = 0.34
const MUSIC_BOX_SPOTS: int = 16

## light: fraction of candidates kept at "light" (cozy keeps all). r: footprint radius.
const RULES: Dictionary = {
	"waterfall": {"light": 1.0, "r": 0.1},
	"bench": {"light": 1.0, "r": 0.3},
	"stepping_stones": {"light": 1.0, "r": 0.13},
	"lamp_post": {"light": 1.0, "r": 0.12},
	"lanterns": {"light": 0.5, "r": 0.12},
	"fence": {"light": 1.0, "r": 0.27},
	"swing": {"light": 0.0, "r": 0.22},
	"frangipani": {"light": 0.75, "r": 0.34},
	"banana": {"light": 0.75, "r": 0.32},
	"hibiscus": {"light": 0.8, "r": 0.26},
	"bushes": {"light": 0.5, "r": 0.24},
	"mushrooms": {"light": 0.0, "r": 0.1},
	"flowers": {"light": 0.5, "r": 0.14},
	"grass": {"light": 0.5, "r": 0.08},
	"reeds": {"light": 0.5, "r": 0.1},
	"lily_pads": {"light": 0.67, "r": 0.13},
	"butterflies": {"light": 0.67, "r": 0.45},
	"fireflies": {"light": 0.5, "r": 0.3},
	"clouds": {"light": 0.8, "r": 0.0},
	"birds": {"light": 1.0, "r": 0.0},
}

var world_seed: int = 42
var outline: Array[Vector2] = []
var path: Array[Vector2] = []
var pond_center: Vector2 = Vector2.ZERO
var pond_radius: float = 0.6
var scenery: Array[Dictionary] = []  ## {c: Vector2, r: float}
var leaf_trees: Array[Transform3D] = []
var tree_bases: Array[Transform3D] = []
var front_angle: float = deg_to_rad(59.0)  ## direction the default camera looks from

var candidates: Dictionary = {}  ## type -> Array[Dictionary]
var music_box_spots: Array[Dictionary] = []  ## {p, xf, r}, best first; see music_box_spot()
var waterfall_params: Dictionary = {}
var _occ: Array[Dictionary] = []


func setup(p_seed: int, p_outline: Array, p_path: Array, p_pond_center: Vector3, p_pond_radius: float, p_scenery: Array[Dictionary], p_trees: Array[Transform3D], p_leaf_trees: Array[Transform3D]) -> void:
	world_seed = p_seed
	outline.clear()
	for v: Vector3 in p_outline:
		outline.append(Vector2(v.x, v.z))
	path.clear()
	for v2: Vector3 in p_path:
		path.append(Vector2(v2.x, v2.z))
	pond_center = Vector2(p_pond_center.x, p_pond_center.z)
	pond_radius = p_pond_radius
	scenery = p_scenery
	tree_bases = p_trees
	leaf_trees = p_leaf_trees
	generate()


func _rng(type: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = int(hash("decor:%s:%d" % [type, world_seed])) & 0x7FFFFFFF
	return r


# --- geometry helpers ----------------------------------------------------------------------

func on_island(p: Vector2, margin: float) -> bool:
	if outline.size() < 3 or not Geometry2D.is_point_in_polygon(p, PackedVector2Array(outline)):
		return false
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < margin:
			return false
	return true


func path_distance(p: Vector2) -> float:
	var best := INF
	for i in path.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, path[i], path[i + 1])))
	return best


## Free of scenery, path, pond and decor placed so far.
func is_free(p: Vector2, r: float, allow_path: bool = false, allow_pond: bool = false) -> bool:
	for z: Dictionary in scenery:
		if p.distance_to(z.c) < float(z.r) + r:
			return false
	if not allow_path and path_distance(p) < PATH_HALF + r + 0.04:
		return false
	if not allow_pond and p.distance_to(pond_center) < pond_radius * 1.22 + r:
		return false
	for o: Dictionary in _occ:
		if p.distance_to(o.c) < float(o.r) + r:
			return false
	return true


func _xf(p: Vector2, yaw: float, s: float = 1.0, y: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), Vector3(p.x, y, p.y))


func _add(type: String, p: Vector2, xf: Transform3D, rank: float, extra: Dictionary = {}) -> void:
	var r: float = RULES[type].r
	var c := {"type": type, "p": p, "xf": xf, "rank": rank, "r": r * xf.basis.get_scale().x}
	c.merge(extra)
	(candidates[type] as Array).append(c)
	if r > 0.0 and not extra.has("air"):
		_occ.append({"c": p, "r": float(c.r)})


func _rim_point(from: Vector2, dir: Vector2) -> Vector2:
	var far := from + dir * 20.0
	var best := from
	var best_d := INF
	for i in outline.size():
		var hit: Variant = Geometry2D.segment_intersects_segment(from, far, outline[i], outline[(i + 1) % outline.size()])
		if hit != null and from.distance_to(hit) < best_d:
			best_d = from.distance_to(hit)
			best = hit
	return best


# --- candidate layout (independent of user objects and settings) ---------------------------

func generate() -> void:
	candidates.clear()
	_occ.clear()
	for t: String in DecorShapes.TYPES:
		candidates[t] = []
	_place_waterfall()
	_place_bench_and_stones()
	_place_path_props()
	_place_fence()
	_place_swing()
	_place_music_box()
	_scatter("frangipani", 4, 0.9, 2.45, 0.35)
	_scatter("banana", 4, 0.9, 2.45, 0.35)
	_scatter("hibiscus", 5, 0.8, 2.5, 0.3)
	_scatter("bushes", 8, 0.9, 2.55, 0.28)
	_place_mushrooms()
	_scatter("flowers", 18, 0.5, 2.6, 0.22)
	_scatter("grass", 26, 0.3, 2.7, 0.18)
	_place_pond_life()
	_place_air()


func _place_waterfall() -> void:
	var dir := pond_center.normalized() if pond_center.length() > 0.1 else Vector2(cos(front_angle), sin(front_angle))
	var from := pond_center + dir * pond_radius * 0.92
	var lip := _rim_point(pond_center, dir)
	var lip_in := lip - dir * 0.04
	waterfall_params = {"from": Vector3(from.x, 0, from.y), "lip": Vector3(lip_in.x, 0, lip_in.y), "out": Vector3(dir.x, 0, dir.y)}
	_add("waterfall", lip_in, Transform3D.IDENTITY, 0.0, {"seg": [from, lip_in]})
	for i in 5:
		_occ.append({"c": from.lerp(lip_in, float(i) / 4.0), "r": 0.14})


func _place_bench_and_stones() -> void:
	var rng := _rng("bench")
	var start := rng.randf_range(0, TAU)
	for k in 12:
		var a := start + TAU * float(k) / 12.0
		var p := pond_center + Vector2(cos(a), sin(a)) * (pond_radius + 0.62)
		if not on_island(p, 0.35) or not is_free(p, 0.3):
			continue
		var to_pond := (pond_center - p).normalized()
		# Bench's +Z faces the pond. Basis(UP, yaw) maps +Z to (sin yaw, 0, cos yaw).
		_add("bench", p, _xf(p, atan2(to_pond.x, to_pond.y)), 0.0)
		# Stepping stones from the path to the bench.
		var best := Vector2.ZERO
		var best_d := INF
		for i in path.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, path[i], path[i + 1])
			if q.distance_to(p) < best_d:
				best_d = q.distance_to(p)
				best = q
		var n := clampi(int(best_d / 0.3), 1, 4)
		for s in n:
			var t := (float(s) + 1.0) / (float(n) + 1.0)
			var sp := best.lerp(p, t)
			if sp.distance_to(best) < PATH_HALF + 0.12 or sp.distance_to(p) < 0.3:
				continue
			if is_free(sp, 0.1, true):
				_add("stepping_stones", sp, _xf(sp, rng.randf_range(0, TAU)), 0.0)
		return


## Seeded spots near the bench and the cottage, nearest first. Only one is ever shown: the first
## outside every user object's clearance ring. The first spot is reserved here, so the default
## layout has nothing on it; a fallback spot clears the small decor under it when used
## (DecorLayer.refresh), which only ever removes decor, never moves it.
func _place_music_box() -> void:
	music_box_spots.clear()
	var rng := _rng("music_box")
	var anchors: Array[Vector2] = []
	var dists: Array[float] = []
	if not (candidates["bench"] as Array).is_empty():
		var bp: Vector2 = (candidates["bench"][0] as Dictionary).p
		anchors.append_array([bp, bp])
		dists.append_array([0.68, 1.05])
	if not scenery.is_empty():
		var cp: Vector2 = scenery[0].c  # the cottage is the first scenery zone
		var cr := float(scenery[0].r) + MUSIC_BOX_R + 0.08
		anchors.append_array([cp, cp])
		dists.append_array([cr, cr + 0.4])
	var found: Array[Dictionary] = []
	for k in anchors.size():
		var start := rng.randf_range(0, TAU)
		for i in 14:
			var a := start + TAU * float(i) / 14.0
			var p := anchors[k] + Vector2(cos(a), sin(a)) * dists[k]
			if on_island(p, 0.38) and is_free(p, MUSIC_BOX_R):
				found.append({"p": p, "r": MUSIC_BOX_R, "xf": _xf(p, rng.randf_range(0, TAU)), "rank": dists[k] + rng.randf() * 0.2})
	# Further fallbacks anywhere on the island, ranked by how close they are to bench or cottage,
	# so a crowded island still has a free spot.
	var off := Vector2(rng.randf(), rng.randf()) * 0.25
	for gx in range(-14, 15):
		for gz in range(-14, 15):
			var g := Vector2(gx, gz) * 0.25 + off
			if not on_island(g, 0.38) or not is_free(g, MUSIC_BOX_R):
				continue
			var near := INF
			for k2 in anchors.size():
				near = minf(near, g.distance_to(anchors[k2]))
			found.append({"p": g, "r": MUSIC_BOX_R, "xf": _xf(g, rng.randf_range(0, TAU)), "rank": 2.0 + near})
	found.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.rank) < float(y.rank))
	for c: Dictionary in found:
		if music_box_spots.size() >= MUSIC_BOX_SPOTS:
			break
		var spaced := true
		for o: Dictionary in music_box_spots:
			if (c.p as Vector2).distance_to(o.p) < 0.6:
				spaced = false
		if spaced:
			music_box_spots.append(c)
	if not music_box_spots.is_empty():
		_occ.append({"c": music_box_spots[0].p, "r": MUSIC_BOX_R})


## Decor that would sit under the music box at `spot` (fallback spots are not reserved).
func under_music_box(c: Dictionary, spot: Dictionary) -> bool:
	if spot.is_empty() or c.has("air") or c.has("seg"):
		return false
	return (c.p as Vector2).distance_to(spot.p) < float(c.r) * 0.6 + MUSIC_BOX_R


## The music box spot for the current user objects, or {} when every spot is taken.
func music_box_spot(zones: Array[Dictionary]) -> Dictionary:
	for c: Dictionary in music_box_spots:
		if not blocked(c, zones):
			return c
	return {}


func _path_point(t: float) -> Array:
	var total := 0.0
	for i in path.size() - 1:
		total += path[i].distance_to(path[i + 1])
	var want := total * t
	for i in path.size() - 1:
		var seg := path[i].distance_to(path[i + 1])
		if want <= seg or i == path.size() - 2:
			var d := (path[i + 1] - path[i]).normalized()
			return [path[i].lerp(path[i + 1], clampf(want / maxf(seg, 0.001), 0, 1)), d]
		want -= seg
	return [path[0], Vector2.RIGHT]


func _place_path_props() -> void:
	if path.size() < 2:
		return
	var spots: Array[Array] = [["lamp_post", 0.42, 1.0, 0.0], ["lanterns", 0.18, -1.0, 0.1], ["lanterns", 0.68, -1.0, 0.6], ["lanterns", 0.88, 1.0, 0.85]]
	for s: Array in spots:
		var pp: Array = _path_point(float(s[1]))
		var p0: Vector2 = pp[0]
		var d: Vector2 = pp[1]
		for side: float in [float(s[2]), -float(s[2])]:
			var p := p0 + Vector2(-d.y, d.x) * side * (PATH_HALF + 0.17)
			if on_island(p, 0.3) and is_free(p, 0.1, true):
				var yaw := atan2(d.x * side, d.y * side)  # lantern arm (+X) leans over the path
				_add(str(s[0]), p, _xf(p, yaw), float(s[3]))
				break


func _place_fence() -> void:
	var a0 := front_angle + deg_to_rad(3.0)
	for k in 6:
		var a := a0 + deg_to_rad(11.0) * float(k)
		var dir := Vector2(cos(a), sin(a))
		var p := _rim_point(Vector2.ZERO, dir) - dir * 0.34
		if not is_free(p, 0.27):
			continue
		# Segment's +X runs along the rim tangent (-sin a, cos a).
		_add("fence", p, _xf(p, atan2(-cos(a), -sin(a))), 0.0)


func _place_swing() -> void:
	var best_i := -1
	var best := INF
	for i in leaf_trees.size():
		var o := leaf_trees[i].origin
		var diff := absf(angle_difference(atan2(o.z, o.x), front_angle))
		if diff < best:
			best = diff
			best_i = i
	if best_i < 0:
		return
	var t := leaf_trees[best_i]
	var s := t.basis.get_scale().y
	var inward := -Vector2(t.origin.x, t.origin.z).normalized()
	var seat := Vector2(t.origin.x, t.origin.z) + inward * 0.38 * s
	if is_free(seat, 0.18, false):
		# Local +X (bough) points inward: Basis(UP, yaw) maps +X to (cos yaw, 0, -sin yaw).
		var yaw := atan2(-inward.y, inward.x)
		_add("swing", seat, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s)), t.origin), 0.5)


func _scatter(type: String, count: int, r_min: float, r_max: float, margin: float) -> void:
	var rng := _rng(type)
	var r: float = RULES[type].r
	for i in count:
		var rank := (float(i) + rng.randf_range(0.0, 0.999)) / float(count)  # stratified: light keeps an even half
		for attempt in 14:
			var a := rng.randf_range(0, TAU)
			var d := sqrt(rng.randf_range(r_min * r_min, r_max * r_max))
			var p := Vector2(cos(a), sin(a)) * d
			var s := rng.randf_range(0.85, 1.2)
			if on_island(p, margin) and is_free(p, r * s):
				_add(type, p, _xf(p, rng.randf_range(0, TAU), s), rank, {"tint": i % 3})
				break


func _place_mushrooms() -> void:
	var rng := _rng("mushrooms")
	var count := 5
	for i in count:
		if tree_bases.is_empty():
			return
		var t := tree_bases[(i * 3 + 1) % tree_bases.size()]
		for attempt in 8:
			var a := rng.randf_range(0, TAU)
			var p := Vector2(t.origin.x, t.origin.z) + Vector2(cos(a), sin(a)) * rng.randf_range(0.4, 0.6) * t.basis.get_scale().x
			if on_island(p, 0.2) and is_free(p, 0.1):
				_add("mushrooms", p, _xf(p, rng.randf_range(0, TAU)), float(i) / float(count))
				break


func _place_pond_life() -> void:
	var rng := _rng("pond")
	var path_end := path[path.size() - 1] if not path.is_empty() else pond_center
	var wf_dir := pond_center.normalized()
	for i in 6:
		var a := TAU * float(i) / 6.0 + rng.randf_range(-0.25, 0.25)
		var dir := Vector2(cos(a), sin(a))
		var p := pond_center + Vector2(dir.x, dir.y * 0.75) * pond_radius * 1.38
		if dir.dot(wf_dir) > 0.8 or p.distance_to(path_end) < 0.45:
			continue
		if on_island(p, 0.2) and is_free(p, 0.1, false, true):
			_add("reeds", p, _xf(p, rng.randf_range(0, TAU), rng.randf_range(0.85, 1.15)), float(i) / 6.0)
	for i in 3:
		var a2 := TAU * float(i) / 3.0 + rng.randf_range(-0.4, 0.4)
		var p2 := pond_center + Vector2(cos(a2), sin(a2) * 0.7) * pond_radius * rng.randf_range(0.25, 0.5)
		_add("lily_pads", p2, _xf(p2, rng.randf_range(0, TAU), rng.randf_range(0.8, 1.15), DioramaShapes.GROUND_Y + 0.038), float(i) / 3.0, {"water": true})


func _place_air() -> void:
	var rng := _rng("air")
	# Butterflies loop around flower spots (first flower candidates, fixed by seed).
	var flowers: Array = candidates["flowers"]
	for i in 3:
		var anchor: Vector2 = (flowers[i * 2] as Dictionary).p if flowers.size() > i * 2 else Vector2(cos(front_angle), sin(front_angle)) * 1.4
		_add("butterflies", anchor, _xf(anchor, 0.0, 1.0, 0.45), float(i) / 3.0, {"air": true, "phase": rng.randf_range(0, TAU), "loop": rng.randf_range(0.25, 0.4), "tint": i % 3})
	for i in MAX_FIREFLIES:
		var a := front_angle + rng.randf_range(-1.6, 1.6)
		var p := Vector2(cos(a), sin(a)) * rng.randf_range(0.8, 2.4)
		_add("fireflies", p, _xf(p, 0.0, 1.0, rng.randf_range(0.25, 0.7)), float(i) / float(MAX_FIREFLIES), {"air": true, "phase": rng.randf_range(0, TAU), "loop": 0.25})
	# Clouds sit low and behind the island (away from the default camera), below its rim, so they
	# frame the underside and never pass in front of objects or look like the user's own cloud.
	# Two near and low, two farther, higher and bigger: different depths drifting at different speeds.
	for i in MAX_CLOUDS:
		var a3 := front_angle + PI + (float(i % 2) - 0.5) * 1.5 + rng.randf_range(-0.15, 0.15) + (0.4 if i >= 2 else 0.0)
		var far := i >= 2
		var orbit := rng.randf_range(7.5, 9.0) if far else rng.randf_range(4.6, 5.6)
		var p3 := Vector2(cos(a3), sin(a3)) * orbit
		var y := rng.randf_range(0.6, 1.4) if far else rng.randf_range(-1.8, -1.1)
		var s := rng.randf_range(1.5, 1.9) if far else rng.randf_range(0.9, 1.3)
		_add("clouds", p3, _xf(p3, rng.randf_range(0, TAU), s, y), float(i) / float(MAX_CLOUDS),
			{"air": true, "sky": true, "angle": a3, "orbit": orbit, "drift": 0.02 if far else 0.035})
	# Birds circle far off, high above and behind the island: never near objects.
	for i in MAX_BIRDS:
		var orbit2 := rng.randf_range(6.0, 7.5)
		var a4 := rng.randf_range(0, TAU)
		var p4 := Vector2(cos(a4), sin(a4)) * orbit2
		_add("birds", p4, _xf(p4, 0.0, 1.0, rng.randf_range(2.6, 3.4)), float(i) / float(MAX_BIRDS),
			{"air": true, "sky": true, "angle": a4, "orbit": orbit2, "phase": rng.randf_range(0, TAU), "speed": rng.randf_range(0.16, 0.24)})


# --- selection ----------------------------------------------------------------------------

## Keep-out area of a user object payload (MirrorService node). Same radius the diorama uses,
## doubled: the object itself plus a clear ring of about one object radius.
static func concern_zone(node: Dictionary) -> Dictionary:
	var v: Dictionary = node.get("visual", {})
	var size := float(v.get("size", 0.5))
	var scale := 0.6 + size
	if bool(v.get("detached", false)) and str(v.get("asset", "")) == "island":
		scale = 1.4 + size * 1.2
	var radius := maxf(0.45, scale * 0.55)
	var p: Array = v.get("position", [0, 0, 0])
	var pos := Vector2(float(p[0]), float(p[2])) if p.size() == 3 else Vector2.ZERO
	# Objects floating well above the ground (e.g. a cloud) only keep their own footprint clear
	# below them: low decor cannot hide them, and a full ring would empty half the island.
	var floating := p.size() == 3 and float(p[1]) > 1.0
	return {"id": str(node.get("id", "")), "c": pos, "r": radius, "clear": radius * (1.0 if floating else 2.0)}


static func zones_for(nodes: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for n: Variant in nodes:
		out.append(concern_zone(n as Dictionary))
	return out


func keep_fraction(type: String, level: String, low_graphics: bool) -> float:
	if level == "none":
		return 0.0
	var f: float = 1.0 if level == "cozy" else float(RULES[type].light)
	return f * (0.5 if low_graphics else 1.0)


func blocked(c: Dictionary, zones: Array[Dictionary]) -> bool:
	if c.has("sky"):
		return false
	var r := float(c.r)
	for z: Dictionary in zones:
		var d: float
		if c.has("seg"):
			d = (z.c as Vector2).distance_to(Geometry2D.get_closest_point_to_segment(z.c, c.seg[0], c.seg[1]))
		else:
			d = (z.c as Vector2).distance_to(c.p)
		if d < float(z.clear) + r:
			return true
	return false


## type -> Array of candidate dictionaries to show. Order inside a type is stable.
func select(level: String, local_set: bool, low_graphics: bool, zones: Array[Dictionary]) -> Dictionary:
	var out: Dictionary = {}
	for type: String in DecorShapes.TYPES:
		var keep: Array[Dictionary] = []
		if not local_set and DecorShapes.LOCAL_TYPES.has(type):
			out[type] = keep
			continue
		var f := keep_fraction(type, level, low_graphics)
		for c: Dictionary in candidates.get(type, []):
			if float(c.rank) < f:
				if not blocked(c, zones):
					keep.append(c)
		out[type] = keep
	return out
