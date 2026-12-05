class_name MeshBuilder
extends RefCounted
## Builds flat-shaded multi-surface ArrayMeshes. Each named "part" becomes one surface so a
## shared palette material can be assigned per part (keeps draw calls and materials low).
## Godot treats clockwise triangles as front faces; tri() orients each face using an outward hint.

class Part:
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()

var xf: Transform3D = Transform3D.IDENTITY
var _parts: Dictionary = {}
var _order: Array[String] = []


func _part(name: String) -> Part:
	if not _parts.has(name):
		_parts[name] = Part.new()
		_order.append(name)
	return _parts[name]


func tri(part: String, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	a = xf * a
	b = xf * b
	c = xf * c
	outward = xf.basis * outward
	var nrm := (b - a).cross(c - a)
	if nrm.length_squared() < 1e-14:
		return
	if nrm.dot(outward) < 0.0:
		var t := b
		b = c
		c = t
		nrm = -nrm
	nrm = nrm.normalized()
	var p := _part(part)
	p.v.append(a)
	p.v.append(c)
	p.v.append(b)
	p.n.append(nrm)
	p.n.append(nrm)
	p.n.append(nrm)


func quad(part: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
	tri(part, a, b, c, outward)
	tri(part, a, c, d, outward)


func box(part: String, center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	var c := [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, -h.y, h.z), center + Vector3(-h.x, -h.y, h.z),
		center + Vector3(-h.x, h.y, -h.z), center + Vector3(h.x, h.y, -h.z),
		center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z),
	]
	quad(part, c[4], c[5], c[6], c[7], Vector3.UP)
	quad(part, c[0], c[1], c[2], c[3], Vector3.DOWN)
	quad(part, c[0], c[1], c[5], c[4], Vector3.FORWARD)
	quad(part, c[3], c[2], c[6], c[7], Vector3.BACK)
	quad(part, c[0], c[3], c[7], c[4], Vector3.LEFT)
	quad(part, c[1], c[2], c[6], c[5], Vector3.RIGHT)


## Frustum / cylinder / cone along +Y.
func prism(part: String, base: Vector3, r_bottom: float, r_top: float, height: float, sides: int, caps: bool = true, phase: float = 0.0) -> void:
	var top := base + Vector3(0, height, 0)
	for i in sides:
		var a0 := phase + TAU * float(i) / float(sides)
		var a1 := phase + TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var out := (d0 + d1).normalized()
		var b0 := base + d0 * r_bottom
		var b1 := base + d1 * r_bottom
		var t0 := top + d0 * r_top
		var t1 := top + d1 * r_top
		if r_top > 0.001:
			quad(part, b0, b1, t1, t0, out + Vector3(0, (r_bottom - r_top) / maxf(height, 0.01), 0))
			if caps:
				tri(part, top, t0, t1, Vector3.UP)
		else:
			tri(part, b0, b1, top, out + Vector3(0, r_bottom / maxf(height, 0.01), 0))
		if caps:
			tri(part, base, b0, b1, Vector3.DOWN)


## Thin 4-sided beam from a to b.
func segment(part: String, a: Vector3, b: Vector3, thickness: float) -> void:
	var dir := b - a
	if dir.length() < 0.0001:
		return
	var fwd := dir.normalized()
	var side := fwd.cross(Vector3.UP)
	if side.length() < 0.01:
		side = fwd.cross(Vector3.RIGHT)
	side = side.normalized() * thickness * 0.5
	var up := side.cross(fwd).normalized() * thickness * 0.5
	var mid := (a + b) * 0.5
	var ring_a := [a + side + up, a - side + up, a - side - up, a + side - up]
	var ring_b := [b + side + up, b - side + up, b - side - up, b + side - up]
	for i in 4:
		var j := (i + 1) % 4
		var face_mid: Vector3 = (ring_a[i] + ring_a[j] + ring_b[i] + ring_b[j]) * 0.25
		quad(part, ring_a[i], ring_a[j], ring_b[j], ring_b[i], face_mid - mid)
	quad(part, ring_a[0], ring_a[1], ring_a[2], ring_a[3], -fwd)
	quad(part, ring_b[0], ring_b[1], ring_b[2], ring_b[3], fwd)


const _ICO_FACES: Array[Vector3i] = [
	Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
	Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
	Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
	Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
]


## Jittered icosahedron (20 faces, or 80 with subdivide). Deterministic for a given rng state.
func blob(part: String, center: Vector3, radius: Vector3, rng: RandomNumberGenerator, jitter: float, subdivide: bool = false) -> void:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var verts: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	for i in verts.size():
		verts[i] = verts[i].normalized()
	var faces: Array[Vector3i] = _ICO_FACES.duplicate()
	if subdivide:
		var cache: Dictionary = {}
		var nf: Array[Vector3i] = []
		for f: Vector3i in faces:
			var ab := _mid(verts, cache, f.x, f.y)
			var bc := _mid(verts, cache, f.y, f.z)
			var ca := _mid(verts, cache, f.z, f.x)
			nf.append(Vector3i(f.x, ab, ca))
			nf.append(Vector3i(f.y, bc, ab))
			nf.append(Vector3i(f.z, ca, bc))
			nf.append(Vector3i(ab, bc, ca))
		faces = nf
	var placed: Array[Vector3] = []
	for v: Vector3 in verts:
		var s := 1.0 + rng.randf_range(-jitter, jitter)
		placed.append(center + Vector3(v.x * radius.x, v.y * radius.y, v.z * radius.z) * s)
	for f: Vector3i in faces:
		var a := placed[f.x]
		var b := placed[f.y]
		var c := placed[f.z]
		tri(part, a, b, c, (a + b + c) / 3.0 - center)


func _mid(verts: Array[Vector3], cache: Dictionary, i: int, j: int) -> int:
	var key := Vector2i(mini(i, j), maxi(i, j))
	if cache.has(key):
		return cache[key]
	verts.append(((verts[i] + verts[j]) * 0.5).normalized())
	cache[key] = verts.size() - 1
	return verts.size() - 1


## Copies another builder's triangles into this one under a transform (static mesh merging).
func append(other: MeshBuilder, by: Transform3D) -> void:
	for name: String in other._order:
		var src: Part = other._parts[name]
		var dst := _part(name)
		var basis := by.basis.orthonormalized()
		for i in src.v.size():
			dst.v.append(by * src.v[i])
			dst.n.append(basis * src.n[i])


## All parts in ONE surface with palette colours baked per vertex (one draw call), except parts
## in `own_surface`, which keep their own material (e.g. the emissive windows).
func build_colored(palette: Dictionary, shared: Material, own_surface: Dictionary = {}) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	for name: String in _order:
		if own_surface.has(name):
			continue
		var p: Part = _parts[name]
		v.append_array(p.v)
		n.append_array(p.n)
		var col: Color = palette.get(name, Color.WHITE)
		for i in p.v.size():
			c.append(col)
	_add_surface(mesh, v, n, c, shared)
	for name: String in own_surface.keys():
		if _parts.has(name):
			var p2: Part = _parts[name]
			_add_surface(mesh, p2.v, p2.n, PackedColorArray(), own_surface[name])
	return mesh


static func _add_surface(mesh: ArrayMesh, v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, mat: Material) -> void:
	if v.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	if not c.is_empty():
		arrays[Mesh.ARRAY_COLOR] = c
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)


func triangle_count() -> int:
	var total := 0
	for name: String in _order:
		total += (_parts[name] as Part).v.size() / 3
	return total


func build(materials: Dictionary = {}) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for name: String in _order:
		var p: Part = _parts[name]
		if p.v.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = p.v
		arrays[Mesh.ARRAY_NORMAL] = p.n
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var idx := mesh.get_surface_count() - 1
		mesh.surface_set_name(idx, name)
		if materials.has(name):
			mesh.surface_set_material(idx, materials[name])
	return mesh
