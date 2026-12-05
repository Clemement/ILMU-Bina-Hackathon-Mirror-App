class_name DecorShapes
extends RefCounted
## Original procedural low-poly decor (plants, garden props, small life, sky, local set).
## Geometry comes from MeshBuilder (flat normals, deterministic for an rng state) and is committed
## through SurfaceTool as ONE vertex-coloured surface per decor type, so a single shared material
## renders every type (one MultiMesh = one draw call per type).
##
## Vertex colour alpha is a small flag read by the shared decor shader (see DecorLayer):
##   1.0 plain colour, 0.75 flowing water (moving streaks), 0.5 sways in the wind (grass, flower
##   stems and heads, reeds), 0.0 emissive glow (lamp, lanterns, fireflies). Per-instance tints were dropped: MultiMesh custom data rendered black in the
##   Compatibility renderer here, so colour mixes are baked into the meshes instead.
## Decor colours come only from the variant preset; they never depend on user content or mood.

const FLAG_WATER: float = 0.75
const FLAG_GLOW: float = 0.0
const FLAG_SWAY: float = 0.5
## Parts that sway in the wind (shader flag). Decor only; user objects never use these names.
const SWAY_PARTS: Array[String] = ["stem", "petal_a", "petal_b", "petal_c", "petal_d", "petal_core", "tuft", "reed", "cattail"]

## Every decor type. Order is also the build order of the MultiMeshes.
const TYPES: Array[String] = [
	"flowers", "bushes", "grass", "mushrooms", "lily_pads", "reeds", "stepping_stones", "fence",
	"bench", "lamp_post", "swing", "waterfall", "clouds", "butterflies", "fireflies", "birds",
	"frangipani", "banana", "hibiscus", "lanterns",
]
const LOCAL_TYPES: Array[String] = ["frangipani", "banana", "hibiscus", "lanterns"]
const LIFE_TYPES: Array[String] = ["butterflies", "fireflies", "birds"]


## Variant D (pastel daytime) is the reference palette. The other variants borrow their own
## scenery colours where a decor part has an obvious counterpart, so decor sits in each look.
static func palette(p: VariantPreset) -> Dictionary:
	var c := {
		"stem": Color("#7FBF92"), "petal_core": Color("#FFF3C4"),
		"petal_a": Color("#FF8C7A"), "petal_b": Color("#FFE27A"), "petal_c": Color("#C6A6F6"), "petal_d": Color("#FFFFFF"),
		"wing_a": Color("#F7A8C4"), "wing_b": Color("#A8D8F0"),
		"bush": Color("#8FD0A6"), "bush2": Color("#A6DDB3"), "tuft": Color("#9AD8B2"),
		"mush_stem": Color("#FFF4E6"), "mush_cap": Color("#F2A38E"),
		"lily": Color("#8CCFA0"), "lily_flower": Color("#FFD1E0"), "reed": Color("#9CC79A"), "cattail": Color("#C79A7A"),
		"step": Color("#DCD5EE"), "fence": Color("#F3DCC2"), "wood": Color("#D9A57E"), "wood_dark": Color("#B8875F"),
		"metal": Color("#6E6A8E"), "glow_lamp": Color("#FFE19A"), "rope": Color("#E8D5B5"), "bug_body": Color("#4A4566"),
		"glow_firefly": Color("#FFF2A8"), "water_flow": Color("#A8E9E0"), "bird": Color("#6E6A8E"), "foam": Color("#F4FBFF"),
		"cloud": Color("#FFFFFF"), "cloud_shade": Color("#EEF0FA"),
		"frangi_trunk": Color("#B8957A"), "frangi_leaf": Color("#7DC69B"), "frangi_flower": Color("#FFFFFF"), "frangi_core": Color("#FFE07A"),
		"banana_trunk": Color("#A9C98A"), "banana_leaf": Color("#86CC8E"),
		"hibiscus_leaf": Color("#6FBF8C"), "hibiscus_flower": Color("#F58BA0"),
		"glow_lantern": Color("#FFC9A0"), "lantern_cap": Color("#C46F5E"),
		"mb_lavender": Color("#C9B6F2"), "mb_cream": Color("#FFF4E0"), "mb_pink": Color("#F7B8CF"),
		"mb_mint": Color("#A8DCC4"), "mb_gold": Color("#F2CF7E"), "mb_horse": Color("#FFF9F2"),
		"mb_mane": Color("#F7A8C4"), "glow_bulb": Color("#FFF0B8"),
	}
	if p == null or p.id == "d":
		return c
	var pal: Dictionary = p.palette
	var g := func(key: String, fallback: Color) -> Color: return pal.get(key, fallback)
	c.stem = g.call("foliage", c.stem)
	c.bush = g.call("foliage2", c.bush)
	c.bush2 = g.call("foliage", c.bush2)
	c.tuft = (g.call("grass2", c.tuft) as Color).lightened(0.08)
	c.lily = g.call("foliage2", c.lily)
	c.reed = g.call("foliage", c.reed)
	c.step = g.call("stone", c.step)
	c.fence = g.call("plank", c.fence)
	c.wood = g.call("plank", c.wood)
	c.wood_dark = g.call("trunk", c.wood_dark)
	c.rope = g.call("path", c.rope)
	c.frangi_trunk = g.call("trunk", c.frangi_trunk)
	c.frangi_leaf = g.call("foliage2", c.frangi_leaf)
	c.banana_trunk = (g.call("foliage2", c.banana_trunk) as Color).lightened(0.1)
	c.banana_leaf = g.call("foliage2", c.banana_leaf)
	c.hibiscus_leaf = g.call("foliage", c.hibiscus_leaf)
	c.water_flow = (g.call("water", c.water_flow) as Color).lightened(0.25)
	c.foam = (g.call("water", c.foam) as Color).lightened(0.6)
	c.cloud = p.sky_horizon.lightened(0.55)
	c.cloud_shade = p.sky_horizon.lightened(0.35)
	var dark := 0.0 if p.id == "b" else 0.28
	for k: String in ["petal_a", "petal_b", "petal_c", "petal_d", "wing_a", "wing_b", "petal_core", "mush_stem", "mush_cap", "lily_flower", "hibiscus_flower", "frangi_flower", "frangi_core", "mb_lavender", "mb_cream", "mb_pink", "mb_mint", "mb_horse", "mb_mane"]:
		c[k] = (c[k] as Color).darkened(dark)
	return c


## Commits a builder through SurfaceTool as one surface with flagged vertex colours.
static func to_mesh(b: MeshBuilder, pal: Dictionary, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for name: String in b._order:
		var part: MeshBuilder.Part = b._parts[name]
		var col: Color = pal.get(name, Color.MAGENTA)
		col.a = flag_for(name)
		for i in part.v.size():
			st.set_color(col)
			st.set_normal(part.n[i])
			st.add_vertex(part.v[i])
	st.set_material(mat)
	return st.commit()


static func flag_for(part: String) -> float:
	if part.begins_with("glow_"):
		return FLAG_GLOW
	if part == "water_flow":
		return FLAG_WATER
	if SWAY_PARTS.has(part):
		return FLAG_SWAY
	return 1.0


## Thin upright two-triangle strip (stems, leaves). The shared material draws both sides.
static func _blade(b: MeshBuilder, part: String, base: Vector3, tip: Vector3, width: float) -> void:
	var up := tip - base
	var side := up.cross(Vector3.FORWARD if absf(up.normalized().z) < 0.9 else Vector3.RIGHT).normalized() * width * 0.5
	var out := up.cross(side)
	b.quad(part, base - side, base + side, tip + side * 0.3, tip - side * 0.3, out)


static func _spike(b: MeshBuilder, part: String, base: Vector3, tip: Vector3, width: float) -> void:
	var up := tip - base
	var side := up.cross(Vector3.FORWARD if absf(up.normalized().z) < 0.9 else Vector3.RIGHT).normalized() * width * 0.5
	b.tri(part, base - side, base + side, tip, up.cross(side))


## Builds the mesh geometry for one type. Shapes that depend on the island (waterfall) take params.
static func build(type: String, rng: RandomNumberGenerator, params: Dictionary = {}) -> MeshBuilder:
	var b := MeshBuilder.new()
	match type:
		"flowers": _flowers(b, rng)
		"bushes": _bush(b, rng)
		"grass": _tuft(b, rng)
		"mushrooms": _mushrooms(b)
		"lily_pads": _lily(b)
		"reeds": _reeds(b, rng)
		"stepping_stones": b.blob("step", Vector3(0, 0.05, 0), Vector3(0.13, 0.03, 0.11), rng, 0.15, false)
		"fence": _fence(b)
		"bench": _bench(b)
		"lamp_post": _lamp(b)
		"swing": _swing(b)
		"waterfall": _waterfall(b, params)
		"clouds": _cloud(b, rng)
		"butterflies": _butterfly(b)
		"fireflies": _firefly(b)
		"birds": _bird(b)
		"frangipani": _frangipani(b, rng)
		"banana": _banana(b)
		"hibiscus": _hibiscus(b, rng)
		"lanterns": _lantern(b)
	return b


static func _flowers(b: MeshBuilder, rng: RandomNumberGenerator) -> void:
	for i in 5:
		var a := TAU * float(i) / 5.0 + rng.randf_range(-0.4, 0.4)
		var r := rng.randf_range(0.02, 0.11)
		var base := Vector3(cos(a) * r, -0.02, sin(a) * r)
		var top := base + Vector3(rng.randf_range(-0.02, 0.02), rng.randf_range(0.14, 0.24), rng.randf_range(-0.02, 0.02))
		_blade(b, "stem", base, top, 0.018)
		b.prism(["petal_a", "petal_b", "petal_c", "petal_d"][i % 4], top - Vector3(0, 0.012, 0), 0.016, 0.06, 0.03, 5, true, rng.randf())
		b.prism("petal_core", top + Vector3(0, 0.017, 0), 0.02, 0.0, 0.012, 4, false)
	for i in 2:
		var a2 := rng.randf_range(0, TAU)
		_spike(b, "stem", Vector3(0, -0.02, 0), Vector3(cos(a2) * 0.12, 0.08, sin(a2) * 0.12), 0.05)


static func _bush(b: MeshBuilder, rng: RandomNumberGenerator) -> void:
	b.blob("bush", Vector3(0, 0.12, 0), Vector3(0.2, 0.15, 0.18), rng, 0.15, false)
	b.blob("bush2", Vector3(0.13, 0.09, 0.06), Vector3(0.13, 0.1, 0.12), rng, 0.15, false)
	b.blob("bush", Vector3(-0.11, 0.08, -0.05), Vector3(0.12, 0.09, 0.11), rng, 0.15, false)


static func _tuft(b: MeshBuilder, rng: RandomNumberGenerator) -> void:
	for i in 5:
		var a := TAU * float(i) / 5.0 + rng.randf_range(-0.3, 0.3)
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.02, 0.05)
		_spike(b, "tuft", Vector3(cos(a) * 0.02, -0.02, sin(a) * 0.02), lean + Vector3(0, rng.randf_range(0.09, 0.15), 0), 0.035)


static func _mushrooms(b: MeshBuilder) -> void:
	b.prism("mush_stem", Vector3(0, -0.01, 0), 0.025, 0.02, 0.08, 5, false)
	b.prism("mush_cap", Vector3(0, 0.065, 0), 0.075, 0.0, 0.05, 6, true)
	b.prism("mush_stem", Vector3(0.08, -0.01, 0.04), 0.018, 0.015, 0.05, 5, false)
	b.prism("mush_cap", Vector3(0.08, 0.035, 0.04), 0.05, 0.0, 0.035, 6, true)


static func _lily(b: MeshBuilder) -> void:
	for pad: Array in [[Vector3.ZERO, 0.11], [Vector3(0.15, 0, 0.07), 0.07]]:
		var c: Vector3 = pad[0]
		var r: float = pad[1]
		for i in 7:  # 7 of 8 sectors: the notch makes it read as a lily pad
			var a0 := TAU * float(i) / 8.0
			var a1 := TAU * float(i + 1) / 8.0
			b.tri("lily", c, c + Vector3(cos(a0), 0, sin(a0)) * r, c + Vector3(cos(a1), 0, sin(a1)) * r, Vector3.UP)
	b.prism("lily_flower", Vector3(0.02, 0.0, 0.0), 0.012, 0.04, 0.03, 5, true)


static func _reeds(b: MeshBuilder, rng: RandomNumberGenerator) -> void:
	for i in 5:
		var a := TAU * float(i) / 5.0
		var base := Vector3(cos(a) * 0.04, -0.02, sin(a) * 0.04)
		_spike(b, "reed", base, base + Vector3(rng.randf_range(-0.04, 0.04), rng.randf_range(0.26, 0.4), rng.randf_range(-0.04, 0.04)), 0.03)
	for t: Vector3 in [Vector3(0.01, 0.0, 0.0), Vector3(-0.04, 0.0, 0.03)]:
		b.segment("reed", t, t + Vector3(0, 0.34, 0), 0.012)
		b.prism("cattail", t + Vector3(0, 0.3, 0), 0.02, 0.02, 0.08, 4, true)


static func _fence(b: MeshBuilder) -> void:
	for x: float in [-0.23, 0.23]:
		b.box("fence", Vector3(x, 0.1, 0), Vector3(0.05, 0.22, 0.05))
	b.box("fence", Vector3(0, 0.16, 0), Vector3(0.52, 0.035, 0.025))
	b.box("fence", Vector3(0, 0.08, 0), Vector3(0.52, 0.035, 0.025))


static func _bench(b: MeshBuilder) -> void:
	b.box("wood", Vector3(0, 0.16, 0), Vector3(0.5, 0.04, 0.16))
	b.box("wood", Vector3(0, 0.3, -0.07), Vector3(0.5, 0.11, 0.03))
	for x: float in [-0.21, 0.21]:
		for z: float in [-0.06, 0.06]:
			b.box("wood_dark", Vector3(x, 0.07, z), Vector3(0.04, 0.15, 0.04))


static func _lamp(b: MeshBuilder) -> void:
	b.prism("metal", Vector3(0, 0, 0), 0.06, 0.05, 0.05, 6, true)
	b.prism("metal", Vector3(0, 0.05, 0), 0.025, 0.022, 0.55, 6, false)
	b.box("glow_lamp", Vector3(0, 0.66, 0), Vector3(0.09, 0.11, 0.09))
	b.prism("metal", Vector3(0, 0.715, 0), 0.08, 0.0, 0.06, 4, true, PI / 4.0)


## Local frame: tree trunk at the origin, the bough reaches along +X (placer aims it inward).
static func _swing(b: MeshBuilder) -> void:
	b.segment("wood_dark", Vector3(0.03, 0.5, 0), Vector3(0.52, 0.6, 0), 0.045)
	for z: float in [-0.09, 0.09]:
		b.segment("rope", Vector3(0.38, 0.58, z), Vector3(0.38, 0.16, z), 0.012)
	b.box("wood", Vector3(0.38, 0.15, 0), Vector3(0.09, 0.025, 0.24))


## params: from (pond edge), lip (island rim), out (unit outward). Built in world space.
static func _waterfall(b: MeshBuilder, params: Dictionary) -> void:
	if not params.has("from"):
		return
	var from: Vector3 = params.from
	var lip: Vector3 = params.lip
	var out: Vector3 = params.out
	var side := out.cross(Vector3.UP).normalized()
	var y := Vector3(0, 0.085, 0)
	var steps := 4
	var prev_l := from - side * 0.07 + y
	var prev_r := from + side * 0.07 + y
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var p := from.lerp(lip, t) + side * sin(t * PI) * 0.06 + y
		var w := lerpf(0.07, 0.085, t)
		b.quad("water_flow", prev_l, prev_r, p + side * w, p - side * w, Vector3.UP)
		prev_l = p - side * w
		prev_r = p + side * w
	# Falling ribbon down the cliff face, narrowing to nothing.
	var drop: Array[Array] = [[0.1, -0.3, 0.085], [0.17, -0.85, 0.07], [0.21, -1.45, 0.04], [0.23, -1.9, 0.0]]
	var top := lip + y
	for d: Array in drop:
		var p2 := lip + out * float(d[0]) + Vector3(0, float(d[1]), 0)
		var w2: float = d[2]
		b.quad("water_flow", prev_l, prev_r, p2 + side * maxf(w2, 0.005), p2 - side * maxf(w2, 0.005), out)
		prev_l = p2 - side * maxf(w2, 0.005)
		prev_r = p2 + side * maxf(w2, 0.005)
	b.blob("foam", top + out * 0.04, Vector3(0.1, 0.03, 0.06), RandomNumberGenerator.new(), 0.0, false)


static func _cloud(b: MeshBuilder, rng: RandomNumberGenerator) -> void:
	b.blob("cloud", Vector3(0, 0, 0), Vector3(0.6, 0.16, 0.38), rng, 0.1, false)
	b.blob("cloud", Vector3(0.42, 0.05, 0.05), Vector3(0.36, 0.14, 0.28), rng, 0.1, false)
	b.blob("cloud_shade", Vector3(-0.4, -0.02, -0.04), Vector3(0.34, 0.12, 0.26), rng, 0.1, false)


static func _butterfly(b: MeshBuilder) -> void:
	b.box("bug_body", Vector3.ZERO, Vector3(0.014, 0.014, 0.06))
	for s: float in [-1.0, 1.0]:
		b.quad("wing_a", Vector3(0, 0, -0.02), Vector3(0.075 * s, 0.01, -0.045), Vector3(0.085 * s, 0.01, 0.015), Vector3(0, 0, 0.012), Vector3.UP)
		b.tri("wing_b", Vector3(0, 0, 0.012), Vector3(0.06 * s, 0.0, 0.02), Vector3(0.035 * s, 0.0, 0.055), Vector3.UP)


## A far-off bird: a small body and two swept wing triangles (a soft "V"). Flapping is a scale on Y.
static func _bird(b: MeshBuilder) -> void:
	b.box("bird", Vector3.ZERO, Vector3(0.04, 0.03, 0.12))
	for s: float in [-1.0, 1.0]:
		b.tri("bird", Vector3(0, 0, -0.03), Vector3(0, 0, 0.04), Vector3(0.22 * s, 0.07, -0.02), Vector3.UP)


static func _firefly(b: MeshBuilder) -> void:
	var r := 0.022
	var pts: Array[Vector3] = [Vector3(r, 0, 0), Vector3(0, 0, r), Vector3(-r, 0, 0), Vector3(0, 0, -r)]
	for i in 4:
		var j := (i + 1) % 4
		b.tri("glow_firefly", pts[i], pts[j], Vector3(0, r, 0), pts[i] + pts[j] + Vector3(0, r, 0))
		b.tri("glow_firefly", pts[i], pts[j], Vector3(0, -r, 0), pts[i] + pts[j] - Vector3(0, r, 0))


static func _frangipani(b: MeshBuilder, rng: RandomNumberGenerator) -> void:
	b.segment("frangi_trunk", Vector3(0, -0.02, 0), Vector3(0.02, 0.45, 0), 0.07)
	for i in 3:
		var a := TAU * float(i) / 3.0 + 0.4
		var tip := Vector3(cos(a) * 0.24, 0.74 + float(i) * 0.04, sin(a) * 0.24)
		b.segment("frangi_trunk", Vector3(0.02, 0.43, 0), tip, 0.045)
		b.blob("frangi_leaf", tip + Vector3(0, 0.05, 0), Vector3(0.17, 0.07, 0.17), rng, 0.15, false)
		for k in 2:
			var fp := tip + Vector3(rng.randf_range(-0.09, 0.09), 0.11, rng.randf_range(-0.09, 0.09))
			b.prism("frangi_flower", fp, 0.012, 0.045, 0.02, 5, true, rng.randf())
			b.prism("frangi_core", fp + Vector3(0, 0.021, 0), 0.015, 0.0, 0.008, 4, false)


static func _banana(b: MeshBuilder) -> void:
	b.prism("banana_trunk", Vector3(0, -0.02, 0), 0.06, 0.045, 0.52, 6, false)
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.3
		var d := Vector3(cos(a), 0, sin(a))
		var side := d.cross(Vector3.UP) * 0.07
		var p0 := Vector3(0, 0.5, 0)
		var p1 := p0 + d * 0.24 + Vector3(0, 0.16, 0)
		var p2 := p0 + d * 0.5 + Vector3(0, 0.02, 0)
		b.quad("banana_leaf", p0 - side * 0.3, p0 + side * 0.3, p1 + side, p1 - side, Vector3.UP)
		b.quad("banana_leaf", p1 - side, p1 + side, p2 + side * 0.2, p2 - side * 0.2, Vector3.UP)


static func _hibiscus(b: MeshBuilder, rng: RandomNumberGenerator) -> void:
	b.blob("hibiscus_leaf", Vector3(0, 0.15, 0), Vector3(0.22, 0.17, 0.2), rng, 0.15, false)
	b.blob("hibiscus_leaf", Vector3(0.14, 0.1, 0.08), Vector3(0.14, 0.11, 0.13), rng, 0.15, false)
	for i in 5:
		var a := TAU * float(i) / 5.0 + rng.randf_range(-0.3, 0.3)
		var p := Vector3(cos(a) * 0.2, 0.12 + rng.randf_range(0.0, 0.14), sin(a) * 0.18)
		b.prism("hibiscus_flower", p, 0.012, 0.05, 0.03, 5, true, rng.randf())


static func _lantern(b: MeshBuilder) -> void:
	b.segment("wood_dark", Vector3(0, -0.02, 0), Vector3(0, 0.44, 0), 0.02)
	b.segment("wood_dark", Vector3(0, 0.43, 0), Vector3(0.13, 0.43, 0), 0.016)
	b.segment("rope", Vector3(0.12, 0.43, 0), Vector3(0.12, 0.34, 0), 0.006)
	b.prism("glow_lantern", Vector3(0.12, 0.22, 0), 0.05, 0.05, 0.12, 6, true)
	b.prism("lantern_cap", Vector3(0.12, 0.335, 0), 0.035, 0.035, 0.012, 6, true)
	b.prism("lantern_cap", Vector3(0.12, 0.21, 0), 0.035, 0.035, 0.012, 6, true)


# --- music box carousel (the one interactive decor item, see MusicBox) ----------------------

const MB_RADIUS: float = 0.3
const MB_HORSE_RING: float = 0.19
const MB_DECK_Y: float = 0.08
const MB_ROOF_Y: float = 0.5


## Static part: scalloped base, centre drum and pole, horse poles, striped cone roof with a
## scalloped valance, rim bulbs and a finial. Horses are a separate mesh (one MultiMesh).
static func music_box_body(b: MeshBuilder) -> void:
	# Scalloped deck: 20 rounded bumps around the edge, extruded.
	var rim: Array[Vector3] = []
	var bumps := 20
	for i in bumps:
		for k in 3:
			var a := TAU * (float(i) + float(k) / 3.0) / float(bumps)
			var r := MB_RADIUS * (0.93 + 0.07 * sin(PI * float(k) / 3.0 + PI / 6.0))
			rim.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
	var top := Vector3(0, MB_DECK_Y, 0)
	var low := Vector3(0, 0.035, 0)
	for i in rim.size():
		var p0: Vector3 = rim[i]
		var p1: Vector3 = rim[(i + 1) % rim.size()]
		b.tri("mb_cream", top, top + p0, top + p1, Vector3.UP)
		b.quad("mb_lavender" if int(i / 3.0) % 2 == 0 else "mb_pink", low + p0, low + p1, top + p1, top + p0, (p0 + p1).normalized())
	b.prism("mb_mint", Vector3(0, -0.01, 0), MB_RADIUS * 0.88, MB_RADIUS * 0.9, 0.045, 16, true)
	# Centre drum and pole.
	b.prism("mb_pink", top, 0.085, 0.075, 0.22, 10, true)
	b.prism("mb_gold", top + Vector3(0, 0.22, 0), 0.03, 0.03, MB_ROOF_Y - MB_DECK_Y - 0.22, 8, false)
	# Horse poles (static; the horses slide along them).
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI / 4.0
		var hp := Vector3(cos(a), 0, sin(a)) * MB_HORSE_RING
		b.segment("mb_gold", hp + Vector3(0, MB_DECK_Y, 0), hp + Vector3(0, MB_ROOF_Y, 0), 0.014)
	# Striped cone roof (16 slices, lavender / cream), underside and valance.
	var slices := 16
	var rr := MB_RADIUS * 1.08
	var apex := Vector3(0, MB_ROOF_Y + 0.2, 0)
	var base_y := Vector3(0, MB_ROOF_Y, 0)
	for i in slices:
		var a0 := TAU * float(i) / float(slices)
		var a1 := TAU * float(i + 1) / float(slices)
		var d0 := Vector3(cos(a0), 0, sin(a0)) * rr
		var d1 := Vector3(cos(a1), 0, sin(a1)) * rr
		var stripe := "mb_lavender" if i % 2 == 0 else "mb_cream"
		b.tri(stripe, apex, base_y + d0, base_y + d1, (d0 + d1).normalized() + Vector3(0, 0.9, 0))
		b.tri("mb_cream", base_y, base_y + d0, base_y + d1, Vector3.DOWN)
		var mid := (d0 + d1) * 0.5
		var drop := Vector3(0, -0.045, 0)
		var out := mid.normalized()
		var flap := "mb_pink" if i % 2 == 0 else "mb_cream"
		b.quad(flap, base_y + d0, base_y + d1, base_y + d1 + drop, base_y + d0 + drop, out)
		b.tri(flap, base_y + d0 + drop, base_y + d1 + drop, base_y + mid + drop * 1.7, out)
		b.box("glow_bulb", base_y + d0 + Vector3(0, 0.005, 0) + d0.normalized() * 0.006, Vector3(0.018, 0.018, 0.018))
	b.prism("mb_gold", apex - Vector3(0, 0.02, 0), 0.012, 0.012, 0.07, 6, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	b.blob("mb_gold", apex + Vector3(0, 0.07, 0), Vector3(0.028, 0.028, 0.028), rng, 0.0, true)


## One carousel horse facing +X, centred on its pole at the origin, standing on the deck.
static func music_box_horse(b: MeshBuilder) -> void:
	var y := 0.24
	b.box("mb_horse", Vector3(0, y, 0), Vector3(0.13, 0.06, 0.05))
	b.box("mb_lavender", Vector3(0, y + 0.034, 0), Vector3(0.05, 0.012, 0.056))  # saddle
	var t := 0.018
	for z: float in [-0.016, 0.016]:
		b.segment("mb_horse", Vector3(0.045, y - 0.02, z), Vector3(0.09, y - 0.085, z), t)  # front legs reach forward
		b.segment("mb_horse", Vector3(-0.045, y - 0.02, z), Vector3(-0.085, y - 0.095, z), t)  # back legs reach back
	b.segment("mb_horse", Vector3(0.05, y + 0.01, 0), Vector3(0.08, y + 0.075, 0), 0.04)  # neck
	b.segment("mb_horse", Vector3(0.07, y + 0.08, 0), Vector3(0.125, y + 0.06, 0), 0.034)  # head
	b.segment("mb_mane", Vector3(0.038, y + 0.035, 0), Vector3(0.068, y + 0.1, 0), 0.02)
	b.segment("mb_mane", Vector3(-0.064, y + 0.012, 0), Vector3(-0.1, y - 0.05, 0), 0.02)  # tail
	b.tri("mb_horse", Vector3(0.07, y + 0.095, -0.01), Vector3(0.08, y + 0.095, -0.01), Vector3(0.072, y + 0.12, -0.01), Vector3.BACK)
	b.tri("mb_horse", Vector3(0.07, y + 0.095, 0.01), Vector3(0.08, y + 0.095, 0.01), Vector3(0.072, y + 0.12, 0.01), Vector3.FORWARD)
