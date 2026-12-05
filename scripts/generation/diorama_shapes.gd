class_name DioramaShapes
extends RefCounted
## Original procedural low-poly shapes for the floating-island diorama. All geometry is generated
## from code with a seeded RNG: the same seed always gives the same mesh. No external meshes.

const GROUND_Y: float = 0.04


## Floating island: irregular radial top, cliff lip, tapered faceted underside.
## Parts: grass, grass2, dirt, rock, rock2 (top_part overrides the grass names if given).
## `outline`, when given, receives the top rim points (used to keep decor on the island).
static func island(b: MeshBuilder, rng: RandomNumberGenerator, radius: float, segments: int, top_part: String = "", outline: Array = []) -> void:
	var outer: Array[Vector3] = []
	var inner: Array[Vector3] = []
	var dirs: Array[Vector3] = []
	for i in segments:
		var ang := TAU * float(i) / float(segments) + rng.randf_range(-0.07, 0.07)
		var d := Vector3(cos(ang), 0, sin(ang))
		dirs.append(d)
		var r := radius * rng.randf_range(0.86, 1.07)
		outer.append(d * r + Vector3(0, rng.randf_range(-0.03, 0.02), 0))
		inner.append(d * r * rng.randf_range(0.5, 0.62) + Vector3(0, rng.randf_range(0.0, 0.035), 0))
	outline.append_array(outer)
	var center := Vector3(0, 0.03, 0)
	var g1 := top_part if top_part != "" else "grass"
	var g2 := top_part if top_part != "" else "grass2"
	for i in segments:
		var j := (i + 1) % segments
		b.tri(g1 if i % 2 == 0 else g2, center, inner[i], inner[j], Vector3.UP)
		b.tri(g2 if i % 2 == 0 else g1, inner[i], outer[i], outer[j], Vector3.UP)
		b.tri(g1 if i % 3 == 0 else g2, inner[i], outer[j], inner[j], Vector3.UP)
	var depth := clampf(radius / 3.0, 0.35, 1.2)
	var lip: Array[Vector3] = []
	for i in segments:
		lip.append(outer[i] * Vector3(0.97, 1, 0.97) + Vector3(0, -0.3 * depth - rng.randf_range(0.0, 0.08), 0))
	for i in segments:
		var j := (i + 1) % segments
		b.quad("dirt", outer[i], outer[j], lip[j], lip[i], dirs[i] + dirs[j])
	var rings: Array = [lip]
	var ys: Array[float] = [-1.0 * depth, -1.9 * depth]
	var scales: Array[float] = [0.76, 0.44]
	for k in ys.size():
		var ring: Array[Vector3] = []
		for i in segments:
			var r := Vector2(outer[i].x, outer[i].z).length() * scales[k] * rng.randf_range(0.85, 1.1)
			ring.append(dirs[i] * r + Vector3(0, ys[k] + rng.randf_range(-0.15, 0.15) * depth, 0))
		rings.append(ring)
	for k in rings.size() - 1:
		var ra: Array[Vector3] = rings[k]
		var rb: Array[Vector3] = rings[k + 1]
		for i in segments:
			var j := (i + 1) % segments
			var out := (dirs[i] + dirs[j]).normalized() + Vector3(0, -0.4, 0)
			var part := "rock" if (i + k) % 2 == 0 else "rock2"
			b.tri(part, ra[i], ra[j], rb[i], out)
			b.tri(part, ra[j], rb[j], rb[i], out)
	var tip := Vector3(rng.randf_range(-0.2, 0.2) * radius * 0.3, -2.9 * depth, rng.randf_range(-0.2, 0.2) * radius * 0.3)
	var last: Array[Vector3] = rings[rings.size() - 1]
	for i in segments:
		var j := (i + 1) % segments
		b.tri("rock2" if i % 2 == 0 else "rock", last[i], last[j], tip, (dirs[i] + dirs[j]).normalized() + Vector3(0, -0.8, 0))


static func cottage(b: MeshBuilder) -> void:
	var y := GROUND_Y
	b.box("stone", Vector3(0, y + 0.04, 0), Vector3(1.12, 0.08, 0.86))
	b.box("wall", Vector3(0, y + 0.38, 0), Vector3(1.0, 0.6, 0.74))
	# Gable roof with overhang.
	var hw := 0.62
	var hd := 0.48
	var eave := y + 0.66
	var ridge := y + 1.06
	var a := Vector3(-hw, eave, -hd)
	var bb := Vector3(hw, eave, -hd)
	var c := Vector3(hw, eave, hd)
	var d := Vector3(-hw, eave, hd)
	var r0 := Vector3(-hw, ridge, 0)
	var r1 := Vector3(hw, ridge, 0)
	b.quad("roof", a, bb, r1, r0, Vector3(0, 1, -1))
	b.quad("roof", d, c, r1, r0, Vector3(0, 1, 1))
	b.quad("roof_under", a, bb, c, d, Vector3.DOWN)
	# Gable ends.
	b.tri("wall", Vector3(-0.5, eave, -0.37), Vector3(-0.5, eave, 0.37), Vector3(-0.5, ridge - 0.06, 0), Vector3.LEFT)
	b.tri("wall", Vector3(0.5, eave, -0.37), Vector3(0.5, eave, 0.37), Vector3(0.5, ridge - 0.06, 0), Vector3.RIGHT)
	b.box("stone", Vector3(0.3, ridge - 0.02, -0.18), Vector3(0.14, 0.36, 0.14))
	b.box("door", Vector3(-0.18, y + 0.26, 0.375), Vector3(0.2, 0.38, 0.03))
	b.box("window", Vector3(0.22, y + 0.42, 0.375), Vector3(0.2, 0.18, 0.03))
	b.box("window", Vector3(0.505, y + 0.42, 0.0), Vector3(0.03, 0.18, 0.22))
	b.box("window", Vector3(-0.505, y + 0.42, 0.0), Vector3(0.03, 0.18, 0.22))
	b.box("window", Vector3(0.0, y + 0.82, 0.0), Vector3(0.12, 0.1, 0.12))  # gable glow (hidden under roof mostly)


static func conifer(b: MeshBuilder, rng: RandomNumberGenerator) -> void:
	b.prism("trunk", Vector3(0, GROUND_Y, 0), 0.07, 0.05, 0.3, 5)
	var y := GROUND_Y + 0.22
	var r := 0.42
	for i in 3:
		b.prism("foliage", Vector3(0, y, 0), r, 0.0, 0.55, 6, true, rng.randf_range(0, 1))
		y += 0.3
		r *= 0.74


static func broadleaf(b: MeshBuilder, rng: RandomNumberGenerator) -> void:
	b.prism("trunk", Vector3(0, GROUND_Y, 0), 0.08, 0.06, 0.45, 5)
	b.blob("foliage2", Vector3(0, GROUND_Y + 0.75, 0), Vector3(0.42, 0.38, 0.42), rng, 0.14, false)
	b.blob("foliage2", Vector3(0.18, GROUND_Y + 0.62, 0.1), Vector3(0.26, 0.24, 0.26), rng, 0.12, false)


static func stone(b: MeshBuilder, rng: RandomNumberGenerator, scale: float) -> void:
	b.blob("stone", Vector3(0, GROUND_Y + 0.05 * scale, 0), Vector3(0.18, 0.12, 0.15) * scale, rng, 0.2, false)


static func pond(b: MeshBuilder, rng: RandomNumberGenerator, radius: float) -> void:
	var n := 9
	var pts: Array[Vector3] = []
	for i in n:
		var a := TAU * float(i) / float(n)
		pts.append(Vector3(cos(a), 0, sin(a) * 0.75) * radius * rng.randf_range(0.82, 1.08) + Vector3(0, GROUND_Y + 0.03, 0))
	var c := Vector3(0, GROUND_Y + 0.03, 0)
	for i in n:
		b.tri("water", c, pts[i], pts[(i + 1) % n], Vector3.UP)
		var rim := pts[i] * Vector3(1.12, 1, 1.12)
		b.blob("stone", Vector3(rim.x, GROUND_Y + 0.03, rim.z), Vector3(0.09, 0.06, 0.08), rng, 0.2, false)


static func path_strip(b: MeshBuilder, pts: Array[Vector3], width: float) -> void:
	for i in pts.size() - 1:
		var a := pts[i]
		var c := pts[i + 1]
		var side := (c - a).cross(Vector3.UP).normalized() * width * 0.5
		var y := Vector3(0, GROUND_Y + 0.035, 0)
		b.quad("path", a - side + y, a + side + y, c + side + y, c - side + y, Vector3.UP)


static func bridge(b: MeshBuilder, from: Vector3, to: Vector3, part: String = "plank", rail_part: String = "trunk", gap_every: int = 0) -> void:
	var span := to - from
	var flat := Vector3(span.x, 0, span.z)
	var count := maxi(4, int(flat.length() / 0.22))
	var side := flat.cross(Vector3.UP).normalized() * 0.28
	for i in count:
		if gap_every > 0 and i % gap_every == gap_every - 1:
			continue
		var t := (float(i) + 0.5) / float(count)
		var p := from.lerp(to, t) + Vector3(0, -sin(t * PI) * 0.18, 0)
		var basis_x := side.normalized()
		var basis_z := flat.normalized()
		var hw := 0.3
		var hd := 0.08
		var y := 0.03
		var c0 := p - basis_x * hw - basis_z * hd
		var c1 := p + basis_x * hw - basis_z * hd
		var c2 := p + basis_x * hw + basis_z * hd
		var c3 := p - basis_x * hw + basis_z * hd
		b.quad(part, c0 + Vector3(0, y, 0), c1 + Vector3(0, y, 0), c2 + Vector3(0, y, 0), c3 + Vector3(0, y, 0), Vector3.UP)
		b.quad(part, c0, c1, c1 + Vector3(0, y, 0), c0 + Vector3(0, y, 0), -basis_z)
		b.quad(part, c3, c2, c2 + Vector3(0, y, 0), c3 + Vector3(0, y, 0), basis_z)
	if rail_part != "":
		for s: float in [-1.0, 1.0]:
			var prev := from + side * s + Vector3(0, 0.25, 0)
			for i in range(1, 7):
				var t := float(i) / 6.0
				var p := from.lerp(to, t) + side * s + Vector3(0, 0.25 - sin(t * PI) * 0.18, 0)
				b.segment(rail_part, prev, p, 0.035)
				prev = p


static func ring(b: MeshBuilder, part: String, radius: float, width: float, sides: int, y: float) -> void:
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var yy := Vector3(0, y, 0)
		b.quad(part, d0 * radius + yy, d1 * radius + yy, d1 * (radius + width) + yy, d0 * (radius + width) + yy, Vector3.UP)


## Small round sprite creature used in the fictional story stage. Not human.
static func sprite(b: MeshBuilder, rng: RandomNumberGenerator, body_part: String, scale: float) -> void:
	b.blob(body_part, Vector3(0, GROUND_Y + 0.28 * scale, 0), Vector3(0.26, 0.28, 0.24) * scale, rng, 0.06, true)
	b.box("eye", Vector3(-0.08 * scale, GROUND_Y + 0.36 * scale, 0.22 * scale), Vector3(0.05, 0.07, 0.03) * scale)
	b.box("eye", Vector3(0.08 * scale, GROUND_Y + 0.36 * scale, 0.22 * scale), Vector3(0.05, 0.07, 0.03) * scale)
	b.blob(body_part, Vector3(-0.12 * scale, GROUND_Y + 0.04, 0.05 * scale), Vector3(0.08, 0.05, 0.1) * scale, rng, 0.05, false)
	b.blob(body_part, Vector3(0.12 * scale, GROUND_Y + 0.04, 0.05 * scale), Vector3(0.08, 0.05, 0.1) * scale, rng, 0.05, false)


## User object meshes now come from ObjectShapes (scripts/generation/object_shapes.gd).
