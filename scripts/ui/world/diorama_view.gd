class_name DioramaView
extends Node3D
## The low-poly floating island diorama. Decorative geometry is generated once from the world seed
## and is identical for every variant; a VariantPreset only recolours shared materials and lights.
## User objects come only from MirrorService.get_world() payloads. Unconfirmed links are never drawn.

signal object_tapped(id: String)
signal object_double_tapped(id: String)

const STORY_OFFSET: Vector3 = Vector3(90, 0, 0)

## Backdrop: a soft three-stop gradient over view height (sky_top -> sky_horizon -> ground_bottom).
## The stops sit below the horizon because the diorama camera looks down: the whole visible
## background then reads as sky, light blue at the top of the screen to peach at the bottom.
const SKY_SHADER: String = """
shader_type sky;
uniform vec3 top_color : source_color;
uniform vec3 mid_color : source_color;
uniform vec3 bottom_color : source_color;

void sky() {
	float y = clamp((0.05 - EYEDIR.y) / 0.75, 0.0, 1.0);
	vec3 c = mix(top_color, mid_color, smoothstep(0.0, 0.5, y));
	COLOR = mix(c, bottom_color, smoothstep(0.45, 1.0, y));
}
"""

## The pond: its own surface with a soft moving shimmer (still with reduced motion).
const WATER_SHADER: String = """
shader_type spatial;
render_mode vertex_lighting, cull_disabled, specular_disabled;
uniform vec3 water_color : source_color;
uniform float anim_time = 0.0;
varying vec3 v_wp;

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float s = sin(v_wp.x * 9.0 + anim_time * 1.1) * sin(v_wp.z * 7.0 - anim_time * 0.8);
	ALBEDO = mix(water_color, vec3(1.0), smoothstep(0.6, 1.0, s) * 0.32);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""

var preset: VariantPreset
var service: MirrorService
var _world_seed: int = 42
var reduced_motion: bool = false
var low_graphics: bool = false
var calm: bool = false

var rig: OrbitCamera
var story: StoryStage
var mats: Dictionary = {}
var _env: Environment
var _sky_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _tree_mat: ShaderMaterial
var _sun: DirectionalLight3D
var _stars: MeshInstance3D
var _decor_root: Node3D
var _nodes_root: Node3D
var _links_root: Node3D
var _tree_mms: Array[MultiMeshInstance3D] = []
var _tree_builders: Array[MeshBuilder] = []
var _static_builder: MeshBuilder
var _static_mi: MeshInstance3D
var _vc_mat: StandardMaterial3D
var _visuals: Dictionary = {}  ## id -> {root, mesh, mat, color, scale, center, radius, top, bob, base_y}
var _decor_picks: Array[Dictionary] = []
var _occluders: Array[Dictionary] = []  ## {center, radius} of tall scenery, for Focus framing
var _selected: String = ""
var _focus: String = ""
var _pulse: Tween
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _time: float = 0.0
var _tri_estimate: int = 0
var decor_placer: DecorPlacer
var decor: DecorLayer
var _faded_mat: ShaderMaterial
var mode: String = ""  ## camera framing of the current screen (see frame())
## Start screen: one slow turn per TURNTABLE_SECONDS plus a gentle float bob; none with reduced motion.
const TURNTABLE_SECONDS: float = 60.0
const START_TARGET: Vector3 = Vector3(0.0, 0.1, 0.1)
var _start_time: float = 0.0


func setup(p_service: MirrorService, p_preset: VariantPreset) -> void:
	service = p_service
	preset = p_preset
	_world_seed = int((service.get_world().get("world", {}) as Dictionary).get("seed", 42))
	_make_materials()
	_make_environment()
	rig = OrbitCamera.new()
	add_child(rig)
	rig.tapped.connect(_on_tap)
	rig.double_tapped.connect(_on_double_tap)
	_build_stars()
	_build_base()
	_nodes_root = Node3D.new()
	add_child(_nodes_root)
	_links_root = Node3D.new()
	add_child(_links_root)
	_ring = MeshInstance3D.new()
	# Soft highlight: accent band with a thin ink edge, so it reads on pale grass without colour alone.
	var rb := MeshBuilder.new()
	DioramaShapes.ring(rb, "ring", 0.62, 0.09, 24, 0.0)
	DioramaShapes.ring(rb, "edge", 0.71, 0.055, 24, 0.0)
	_ring_mat = _flat_mat(Color.WHITE, true)
	_ring.mesh = rb.build({"ring": _ring_mat, "edge": _flat_mat(Color("#1F2240"), true)})
	_ring.visible = false
	add_child(_ring)
	story = StoryStage.new()
	story.position = STORY_OFFSET
	add_child(story)
	story.build(mats, self)
	apply_preset(preset)
	rebuild_nodes()
	service.world_changed.connect(rebuild_nodes)


# --- materials / environment -------------------------------------------------------------

func _flat_mat(c: Color, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.metallic_specular = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_VERTEX
	return m


func _make_materials() -> void:
	for part: String in preset.palette.keys():
		mats[part] = _flat_mat(preset.palette[part])
	var star: StandardMaterial3D = mats["star"]
	star.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var win: StandardMaterial3D = mats["window"]
	win.emission_enabled = true
	var ghost := _flat_mat(Color(1, 1, 1, 0.45), true)
	ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mats["ghost"] = ghost


func _make_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_sky_mat = ShaderMaterial.new()
	var sky_sh := Shader.new()
	sky_sh.code = SKY_SHADER
	_sky_mat.shader = sky_sh
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.process_mode = Sky.PROCESS_MODE_QUALITY  # sky is static; radiance not used for lighting
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = false
	add_child(_sun)


func apply_preset(p: VariantPreset) -> void:
	preset = p
	for part: String in p.palette.keys():
		if mats.has(part):
			(mats[part] as StandardMaterial3D).albedo_color = p.palette[part]
	var star: StandardMaterial3D = mats["star"]
	star.albedo_color = Color(p.palette.get("star", Color.WHITE), p.star_alpha)
	_stars.visible = p.star_alpha > 0.01 and not low_graphics
	var win: StandardMaterial3D = mats["window"]
	win.emission = p.window_emission
	win.emission_energy_multiplier = p.window_emission_energy
	_sky_mat.set_shader_parameter("top_color", p.sky_top)
	_sky_mat.set_shader_parameter("mid_color", p.sky_horizon)
	_sky_mat.set_shader_parameter("bottom_color", p.ground_bottom)
	_env.ambient_light_color = p.ambient
	_env.ambient_light_energy = p.ambient_energy
	_sun.light_color = p.sun_color
	_sun.light_energy = p.sun_energy
	_sun.rotation_degrees = p.sun_rotation_deg
	_ring_mat.albedo_color = p.accent
	_recolor_static()
	decor.apply_preset(p)
	story.apply_preset(p)
	rebuild_nodes()


func set_low_graphics(on: bool) -> void:
	low_graphics = on
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if on else Viewport.MSAA_2X
	for mm: MultiMeshInstance3D in _tree_mms:
		mm.multimesh.visible_instance_count = int(mm.multimesh.instance_count * 0.5) if on else -1
	_stars.visible = preset.star_alpha > 0.01 and not on
	decor.configure(decor.level, decor.local_set, on, reduced_motion)


## Decorations: "none" / "light" / "cozy", plus the optional local set. Never tied to user content.
func set_decor(level: String, local_set: bool) -> void:
	decor.configure(level, local_set, low_graphics, reduced_motion)


func set_reduced_motion(on: bool) -> void:
	reduced_motion = on
	decor.configure(decor.level, decor.local_set, low_graphics, on)


func set_music_box_sound(on: bool) -> void:
	decor.music_box.set_sound_enabled(on)


func decor_triangles() -> int:
	return decor.triangle_count()


func set_calm(on: bool) -> void:
	calm = on
	rebuild_nodes()


# --- static scenery ----------------------------------------------------------------------

func _build_stars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var b := MeshBuilder.new()
	for i in 260:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.05, 1.0), rng.randf_range(-1, 1)).normalized()
		var p := dir * 70.0
		var s := rng.randf_range(0.12, 0.3)
		var side := dir.cross(Vector3.UP).normalized() * s
		var up := side.cross(dir).normalized() * s
		b.tri("star", p + up, p - up + side * 0.8, p - up - side * 0.8, -dir)
	_stars = MeshInstance3D.new()
	_stars.mesh = b.build(mats)
	_stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_stars)
	_tri_estimate += b.triangle_count()


func _instance(b: MeshBuilder, parent: Node3D, pos: Vector3 = Vector3.ZERO, yaw_deg: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = b.build(mats)
	mi.position = pos
	mi.rotation_degrees.y = yaw_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	_tri_estimate += b.triangle_count()
	return mi


## Island, cottage, pond, path and stones are one merged vertex-coloured mesh (plus the emissive
## windows) to keep draw calls low. Trees stay instanced. Geometry and RNG order are unchanged.
func _build_base() -> void:
	_decor_root = Node3D.new()
	add_child(_decor_root)
	_vc_mat = _flat_mat(Color.WHITE)
	_vc_mat.vertex_color_use_as_albedo = true
	_vc_mat.vertex_color_is_srgb = true
	_static_builder = MeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = _world_seed
	var ib := MeshBuilder.new()
	var outline: Array = []
	DioramaShapes.island(ib, rng, 3.2, 22, "", outline)
	_static_builder.append(ib, Transform3D.IDENTITY)
	var scenery: Array[Dictionary] = []  # keep-out zones for decor props (xz)

	var cb := MeshBuilder.new()
	DioramaShapes.cottage(cb)
	var cottage_pos := Vector3(-0.45, 0, -1.35)
	_static_builder.append(cb, Transform3D(Basis(Vector3.UP, deg_to_rad(18.0)), cottage_pos))
	_decor_picks.append({"id": "decor:cottage", "center": cottage_pos + Vector3(0, 0.5, 0), "radius": 0.75})
	scenery.append({"c": Vector2(cottage_pos.x, cottage_pos.z), "r": 0.82})

	var pb := MeshBuilder.new()
	DioramaShapes.pond(pb, rng, 0.6)
	var pond_pos := Vector3(1.05, 0, 1.15)
	_static_builder.append(pb, Transform3D(Basis.IDENTITY, pond_pos))
	_decor_picks.append({"id": "decor:pond", "center": pond_pos, "radius": 0.7})

	var path_pts: Array[Vector3] = []
	var a := cottage_pos + Vector3(-0.1, 0, 0.55)
	var c := pond_pos + Vector3(-0.55, 0, -0.2)
	for i in 7:
		var t := float(i) / 6.0
		path_pts.append(a.lerp(c, t) + Vector3(sin(t * PI) * 0.45, 0, 0))
	var pathb := MeshBuilder.new()
	DioramaShapes.path_strip(pathb, path_pts, 0.32)
	_static_builder.append(pathb, Transform3D.IDENTITY)

	# Trees: MultiMesh instancing (one draw call for all trees of a kind).
	var conifer_b := MeshBuilder.new()
	DioramaShapes.conifer(conifer_b, rng)
	var leaf_b := MeshBuilder.new()
	DioramaShapes.broadleaf(leaf_b, rng)
	var conifer_xf: Array[Transform3D] = []
	var leaf_xf: Array[Transform3D] = []
	var angles: Array[float] = [200, 222, 245, 262, 285, 300, 318, 150, 128, 105, 340, 172]
	for i in angles.size():
		var ang := deg_to_rad(angles[i] + rng.randf_range(-6, 6))
		var r := rng.randf_range(2.15, 2.55)
		var s := rng.randf_range(0.75, 1.15)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(s, s, s)), Vector3(cos(ang) * r, 0, sin(ang) * r))
		if i % 4 == 3:
			leaf_xf.append(xf)
		else:
			conifer_xf.append(xf)
	for xf2: Transform3D in conifer_xf + leaf_xf:
		var h := xf2.basis.get_scale().y
		_occluders.append({"center": xf2.origin + Vector3(0, 0.65 * h, 0), "radius": 0.48 * h})
		scenery.append({"c": Vector2(xf2.origin.x, xf2.origin.z), "r": 0.3 * h})
	_occluders.append({"center": cottage_pos + Vector3(0, 0.55, 0), "radius": 0.7})
	_tree_mms.append(_multimesh(conifer_b, conifer_xf))
	_tree_mms.append(_multimesh(leaf_b, leaf_xf))

	var stone_b := MeshBuilder.new()
	DioramaShapes.stone(stone_b, rng, 1.0)
	for i in 7:
		var ang2 := rng.randf_range(0, TAU)
		var r2 := rng.randf_range(1.2, 2.4)
		var s2 := rng.randf_range(0.7, 1.6)
		_static_builder.append(stone_b, Transform3D(Basis(Vector3.UP, ang2).scaled(Vector3(s2, s2, s2)), Vector3(cos(ang2) * r2, 0, sin(ang2) * r2)))
		scenery.append({"c": Vector2(cos(ang2) * r2, sin(ang2) * r2), "r": 0.2 * s2})

	_static_mi = MeshInstance3D.new()
	_static_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_decor_root.add_child(_static_mi)
	_tri_estimate += _static_builder.triangle_count()

	# Decorative props: their own seeded layout, never part of the RNG stream above.
	decor_placer = DecorPlacer.new()
	var all_trees: Array[Transform3D] = []
	all_trees.append_array(conifer_xf)
	all_trees.append_array(leaf_xf)
	decor_placer.setup(_world_seed, outline, path_pts, pond_pos, 0.6, scenery, all_trees, leaf_xf)
	decor = DecorLayer.new()
	decor.name = "decor"
	_decor_root.add_child(decor)
	decor.setup(decor_placer, preset)


func _recolor_static() -> void:
	if _water_mat == null:
		_water_mat = ShaderMaterial.new()
		var wsh := Shader.new()
		wsh.code = WATER_SHADER
		_water_mat.shader = wsh
		# Trees sway with the same wind as the grass: a twin of the shared decor material.
		_tree_mat = decor.material.duplicate() as ShaderMaterial
		_tree_mat.set_shader_parameter("sway_all", 1.0)
		_tree_mat.set_shader_parameter("sway_amp", 0.018)
		decor.extra_materials.append(_water_mat)
		decor.extra_materials.append(_tree_mat)
	_water_mat.set_shader_parameter("water_color", preset.palette.get("water", Color("#6DD3C6")))
	_static_mi.mesh = _static_builder.build_colored(preset.palette, _vc_mat, {"window": mats["window"], "water": _water_mat})
	for i in _tree_mms.size():
		_tree_mms[i].multimesh.mesh = _tree_builders[i].build_colored(preset.palette, _tree_mat)


func _multimesh(b: MeshBuilder, xfs: Array[Transform3D]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = b.build_colored(preset.palette, _vc_mat)
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_decor_root.add_child(mmi)
	_tree_builders.append(b)
	_tri_estimate += b.triangle_count() * xfs.size()
	return mmi


# --- user objects ------------------------------------------------------------------------

## Keep user-chosen colours inside a safe, readable range. Never maps meaning to colour.
static func safe_color(c: Color) -> Color:
	var h := c.h
	var s := clampf(c.s, 0.0, 0.6)
	var v := clampf(c.v, 0.5, 0.95)
	return Color.from_hsv(h, s, v)


func rebuild_nodes() -> void:
	if _nodes_root == null:
		return
	for child: Node in _nodes_root.get_children():
		child.queue_free()
	for child: Node in _links_root.get_children():
		child.queue_free()
	_visuals.clear()
	var world := service.get_world()
	var positions: Dictionary = {}
	for raw: Variant in world.get("nodes", []):
		var n := _view_node(raw as Dictionary)
		positions[n.id] = n.position
		if n.hidden or calm:
			continue
		_build_node(n)
	if not calm:
		_build_links(world.get("edges", []), positions)
	# Clearance uses every object, hidden ones too, so hiding never lets decor grow into its spot.
	decor.refresh(DecorPlacer.zones_for(world.get("nodes", [])))
	_update_ring()
	_apply_focus_dim()


func _seed_for(id: String) -> int:
	return int(hash(id + ":" + str(_world_seed))) & 0x7FFFFFFF


## Render-side view of a node payload (see MirrorService). Read-only; never written back.
class ViewNode:
	var id: String = ""
	var label: String = ""
	var category: String = "unknown"
	var status: String = "unconfirmed"
	var asset: String = "mark"
	var size: float = 0.5
	var color: Color = Color("#B8B4C8")
	var color_chosen: bool = false
	var stroke_group_id: String = ""
	var position: Vector3 = Vector3.ZERO
	var detached: bool = false
	var hidden: bool = false
	var bridge_to_main: bool = false

	func has_label() -> bool:
		return label.strip_edges() != ""


static func _view_node(d: Dictionary) -> ViewNode:
	var n := ViewNode.new()
	n.id = str(d.get("id", ""))
	n.label = str(d.get("label")) if d.get("label") != null else ""
	n.category = str(d.get("category", "unknown"))
	n.status = str(d.get("status", "unconfirmed"))
	var v: Dictionary = d.get("visual", {})
	n.asset = ObjectShapes.normalise_asset(str(v.get("asset", "mark")))
	n.color_chosen = bool(v.get("color_chosen", false))
	n.stroke_group_id = str(d.get("stroke_group_id")) if d.get("stroke_group_id") != null else ""
	n.size = float(v.get("size", 0.5))
	n.color = Color.from_string(str(v.get("color", "#B8B4C8")), Color("#B8B4C8"))
	var p: Array = v.get("position", [0, 0, 0])
	if p.size() == 3:
		n.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	n.detached = bool(v.get("detached", false))
	n.hidden = bool(v.get("hidden", false))
	n.bridge_to_main = bool(v.get("bridge_to_main", false))
	return n


## User objects come from ObjectShapes: the user's drawing, a shape or symbol they chose, a neutral
## mark or a sign. One vertex-coloured surface on the shared decor material per object (one draw
## call); Focus swaps in the faded twin material for the other objects.
func _build_node(n: ViewNode) -> void:
	var group: Dictionary = {}
	if n.asset == "sculpture" and n.stroke_group_id != "":
		group = service.get_stroke_group(n.stroke_group_id)
	var res := ObjectShapes.build(n.asset, group, n.color, n.color_chosen, _seed_for(n.id))
	var b: MeshBuilder = res.builder
	var root := Node3D.new()
	root.position = n.position
	_nodes_root.add_child(root)
	var mi := MeshInstance3D.new()
	mi.name = "object_" + n.id
	mi.mesh = DecorShapes.to_mesh(b, res.palette, decor.material)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var obj_scale := 0.6 + n.size
	if n.detached and n.asset == "symbol:island":
		obj_scale = 1.4 + n.size * 1.2
	mi.scale = Vector3.ONE * obj_scale
	# Flat pieces (the drawing, shapes, signs) turn their face toward the default camera direction.
	var flat := is_flat_asset(n.asset)
	if flat:
		mi.rotation.y = deg_to_rad(float(rig.home.get("yaw", rig.yaw)))
	root.add_child(mi)
	var box := mi.mesh.get_aabb()
	var center := n.position + box.get_center() * obj_scale
	var radius := maxf(0.45, obj_scale * 0.55)
	# No floating 3D labels: names appear only on the Focus card (2D), so nothing is always on.
	_visuals[n.id] = {"root": root, "mesh": mi, "asset": n.asset, "tris": b.triangle_count(),
		"scale": obj_scale, "center": center, "radius": radius, "top": maxf(box.end.y, 0.2) * obj_scale,
		"bob": bool(res.floats), "base_y": n.position.y, "flat": flat}
	_tri_estimate += b.triangle_count()
	if n.bridge_to_main:
		var dir := Vector3(n.position.x, 0, n.position.z).normalized()
		var from := dir * 2.75 + Vector3(0, 0.02, 0)
		var to := n.position - dir * obj_scale * 0.55 + Vector3(0, 0.02, 0)
		var bb := MeshBuilder.new()
		DioramaShapes.bridge(bb, from, to)
		_instance(bb, _links_root)


func _build_links(edges: Array, positions: Dictionary) -> void:
	for raw: Variant in edges:
		var e: Dictionary = raw
		var from_id := str(e.get("from", ""))
		var to_id := str(e.get("to", ""))
		if str(e.get("status", "")) != "confirmed" or not _visuals.has(from_id) or not _visuals.has(to_id):
			continue
		var a: Vector3 = positions[from_id]
		var c: Vector3 = positions[to_id]
		var relation := str(e.get("relation", "related_to"))
		var b := MeshBuilder.new()
		var steps := maxi(3, int(a.distance_to(c) / 0.35))
		var rng := RandomNumberGenerator.new()
		rng.seed = _seed_for(str(e.get("id", "")))
		for i in range(1, steps):
			var t := float(i) / float(steps)
			var p := a.lerp(c, t) + Vector3(0, 0.03 + sin(t * PI) * 0.12, 0)
			b.blob("plank", p, Vector3(0.11, 0.04, 0.11), rng, 0.15, false)
		_instance(b, _links_root)


## Soft highlight: ring under the object. No camera move, no label.
func select(id: String) -> void:
	_selected = id
	_update_ring()


## Single-tap feedback: highlight plus one gentle scale pulse (skipped with reduced motion).
func highlight(id: String) -> void:
	select(id)
	_stop_pulse()
	if reduced_motion or not _visuals.has(id):
		return
	var v: Dictionary = _visuals[id]
	var mi: MeshInstance3D = v.mesh
	var base := Vector3.ONE * float(v.scale)
	_pulse = create_tween().set_trans(Tween.TRANS_SINE)
	_pulse.tween_property(mi, "scale", base * 1.09, 0.16)
	_pulse.tween_property(mi, "scale", base, 0.24)


func is_pulsing() -> bool:
	return _pulse != null and _pulse.is_valid() and _pulse.is_running()


func highlighted_id() -> String:
	return _selected if _visuals.has(_selected) else ""


func _stop_pulse() -> void:
	if _pulse != null and _pulse.is_valid():
		_pulse.kill()
		for id: String in _visuals.keys():
			var v: Dictionary = _visuals[id]
			(v.mesh as MeshInstance3D).scale = Vector3.ONE * float(v.scale)
	_pulse = null


## Focus: only the OTHER user objects fade (greyer and paler). Island, sky and lights are untouched,
## so the world as a whole never darkens.
func set_focus(id: String) -> void:
	_focus = id
	_apply_focus_dim()
	decor.set_focus_mode(id != "")


func focus_id() -> String:
	return _focus


static func faded(c: Color) -> Color:
	var grey := c.get_luminance()
	return c.lerp(Color(grey, grey, grey), 0.8).lerp(Color.WHITE, 0.3)


func _apply_focus_dim() -> void:
	if _faded_mat == null:
		_faded_mat = decor.material.duplicate() as ShaderMaterial
		_faded_mat.set_shader_parameter("fade", 1.0)
	for id: String in _visuals.keys():
		var v: Dictionary = _visuals[id]
		var dim := _focus != "" and id != _focus
		(v.mesh as MeshInstance3D).material_override = _faded_mat if dim else null


func is_faded(id: String) -> bool:
	return _visuals.has(id) and ((_visuals[id] as Dictionary).mesh as MeshInstance3D).material_override != null


## Triangles of one user object's mesh (per-object budget).
func object_triangles(id: String) -> int:
	return int((_visuals[id] as Dictionary).tris) if _visuals.has(id) else 0


func object_asset(id: String) -> String:
	return str((_visuals[id] as Dictionary).asset) if _visuals.has(id) else ""


func has_object(id: String) -> bool:
	return _visuals.has(id)


## Close-up framing for one object, leaving room above for the card. Keeps the current compass
## direction unless scenery would hide the object; then turns as little as needed.
func focus_view(id: String) -> Dictionary:
	var v: Dictionary = _visuals[id]
	var dist := clampf(float(v.radius) * 5.0 + 3.6, 5.5, 8.5)
	var pitch := 24.0 if bool(v.get("flat", false)) else 40.0  # look at a flat piece from the front
	var base: float = rig.home.get("yaw", rig.yaw)
	var best_yaw := base
	var best_hits := 1000
	for turn: float in [0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0, 120.0, -120.0, 150.0, -150.0, 180.0]:
		var hits := _blockers(id, base + turn, pitch, dist)
		if hits < best_hits:
			best_hits = hits
			best_yaw = base + turn
		if hits == 0:
			break
	return {"target": v.center, "yaw": best_yaw, "pitch": pitch, "dist": dist, "v": dist * 0.11, "h": 0.0}


## Objects that have a front: the user's drawing, extruded shapes and the signpost.
static func is_flat_asset(asset: String) -> bool:
	return asset == "sculpture" or asset == "signpost" or asset.begins_with("shape:")


## How many pieces of tall scenery or other objects sit between the camera and this object.
func _blockers(id: String, yaw: float, pitch: float, dist: float) -> int:
	var v: Dictionary = _visuals[id]
	var rot := Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(-pitch))
	var target: Vector3 = v.center
	var eye := target + rot * Vector3(0, 0, dist)
	var others: Array[Dictionary] = _occluders.duplicate()
	others.append_array(decor.tall_items())
	for other_id: String in _visuals.keys():
		if other_id != id:
			others.append(_visuals[other_id])
	var hits := 0
	for o: Dictionary in others:
		var c: Vector3 = o.center
		var near := Geometry3D.get_closest_point_to_segment(c, eye, target)
		if near.distance_to(target) > float(v.radius) * 0.6 and near.distance_to(c) < float(o.radius) + float(v.radius) * 0.45:
			hits += 1
	return hits


## World point just above the object, used to place the Focus card.
func top_anchor(id: String) -> Vector3:
	if not _visuals.has(id):
		return Vector3.ZERO
	var v: Dictionary = _visuals[id]
	return (v.root as Node3D).position + Vector3(0, float(v.top), 0)


func _update_ring() -> void:
	if _ring == null:
		return
	if _visuals.has(_selected):
		var v: Dictionary = _visuals[_selected]
		var root: Node3D = v.root
		_ring.position = root.position + Vector3(0, 0.07, 0)
		_ring.scale = Vector3.ONE * (float(v.radius) / 0.55)
		_ring.visible = true
	else:
		_ring.visible = false


func node_screen_center(id: String) -> Vector3:
	if _visuals.has(id):
		return (_visuals[id] as Dictionary).center
	return Vector3.ZERO


# --- picking -----------------------------------------------------------------------------

func pick(screen_pos: Vector2) -> String:
	var cam := rig.camera
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var best := ""
	var best_t := INF
	for id: String in _visuals.keys():
		var v: Dictionary = _visuals[id]
		var t := _ray_sphere(origin, dir, v.center, float(v.radius) + 0.15)
		if t >= 0.0 and t < best_t:
			best_t = t
			best = id
	if best == "" and mode == "start" and island_hit(screen_pos):
		return "island"  # the start screen opens the world from anywhere on the island
	if best == "" and decor.music_box.is_shown():
		var tm := _ray_sphere(origin, dir, decor.music_box.pick_center(), MusicBox.PICK_RADIUS)
		if tm >= 0.0:
			best_t = tm
			best = MusicBox.PICK_ID
	if best == "":
		for d: Dictionary in _decor_picks:
			var t2 := _ray_sphere(origin, dir, d.center, d.radius)
			if t2 >= 0.0 and t2 < best_t:
				best_t = t2
				best = d.id
	return best


## True when a screen point lands on the main island (its top, within the rim).
func island_hit(screen_pos: Vector2) -> bool:
	var cam := rig.camera
	var o := cam.project_ray_origin(screen_pos)
	var d := cam.project_ray_normal(screen_pos)
	for h: float in [0.0, -0.6, -1.2]:  # top, then the rocky underside
		if absf(d.y) < 0.0001:
			continue
		var t := (h - o.y) / d.y
		if t > 0.0 and Vector2(o.x + d.x * t, o.z + d.z * t).length() < 3.0 + h * 0.6:
			return true
	return false


static func _ray_sphere(o: Vector3, d: Vector3, c: Vector3, r: float) -> float:
	var oc := o - c
	var b := oc.dot(d)
	var cc := oc.dot(oc) - r * r
	var disc := b * b - cc
	if disc < 0.0:
		return -1.0
	var t := -b - sqrt(disc)
	return t if t >= 0.0 else -1.0


func _on_tap(pos: Vector2) -> void:
	object_tapped.emit(pick(pos))


func _on_double_tap(pos: Vector2) -> void:
	object_double_tapped.emit(pick(pos))


# --- per-frame -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	if reduced_motion:
		return
	if mode == "start" and not rig.is_tweening():
		_start_time += delta
		rig.yaw = wrapf(rig.yaw + delta * 360.0 / TURNTABLE_SECONDS, -180.0, 180.0)
		rig.target = START_TARGET + Vector3(0, sin(_start_time * TAU / 6.0) * 0.07, 0)
		rig.apply_now()
	_time += delta
	for id: String in _visuals.keys():
		var v: Dictionary = _visuals[id]
		if v.bob:
			var root: Node3D = v.root
			root.position.y = float(v.base_y) + sin(_time * 0.8) * 0.06
	if _ring.visible:
		_ring.rotation.y = _time * 0.4


func reset_motion() -> void:
	for id: String in _visuals.keys():
		var v: Dictionary = _visuals[id]
		(v.root as Node3D).position.y = float(v.base_y)


func triangle_estimate() -> int:
	return _tri_estimate


# --- camera framings ---------------------------------------------------------------------

## Landscape. Screens with a right-hand panel shift the scene left (h offset ~0.34 x distance).
const PANEL_SHIFT: float = 0.34


## Every screen change goes through here, which also drops any highlight or Focus fade.
func frame(p_mode: String, animate: bool) -> void:
	if p_mode != "world":
		decor.music_box.stop()  # leaving the World screen (Draw, Explore, menus...) ends the tune
	mode = p_mode
	_start_time = 0.0
	# The start screen takes taps (to open the world) but cannot be orbited.
	rig.input_enabled = p_mode in ["world", "start"]
	rig.orbit_locked = p_mode == "start"
	rig.forget_tap()
	_stop_pulse()
	set_focus("")
	select("")
	match p_mode:
		"world":
			rig.set_view(Vector3(1.0, -0.2, 0.5), 2.0, 31.0, 11.0, 0.55, animate)
		"start":  # island centred, filling most of the screen above the one button
			rig.set_view(START_TARGET, 20.0, 24.0, 10.5, -0.45, animate)
		"story":
			rig.set_view(STORY_OFFSET + Vector3(0, 0.0, 0), 0.0, 24.0, 15.0, 0.0, animate, 15.0 * PANEL_SHIFT)
		_:
			rig.set_view(Vector3(0.9, -0.4, 0.3), 22.0, 28.0, 15.5, 0.0, animate, 15.5 * PANEL_SHIFT)
