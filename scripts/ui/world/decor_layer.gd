class_name DecorLayer
extends Node3D
## Decorative props on the world island. One MultiMeshInstance3D per decor type (one draw call
## each) and ONE shared material for all of them. Purely decorative: never pickable, never in
## Focus labels or the List view, never driven by user content or mood. User objects only take
## space away (clearance), see DecorPlacer.

const SHADER_CODE: String = """
shader_type spatial;
render_mode vertex_lighting, cull_disabled, specular_disabled;

uniform float anim_time = 0.0;
uniform float glow_energy = 1.0;
uniform float fade = 0.0;  // 1.0 on the twin material used for user objects faded by Focus
uniform float sway_all = 0.0;  // 1.0 on the twin material used for the island's trees
uniform float sway_amp = 0.08;  // wind lean per unit of height

varying vec3 v_col;
varying float v_kind;
varying float v_wy;

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void vertex() {
	vec3 c = COLOR.rgb;
	v_kind = COLOR.a;
	if (sway_all > 0.5 || abs(COLOR.a - 0.5) < 0.1) {
		// Wind: the higher a vertex, the further it leans. Zero at anim_time 0 (rest pose).
		vec3 o = MODEL_MATRIX[3].xyz;
		float ph = o.x * 1.7 + o.z * 1.3;
		float h = max(VERTEX.y, 0.0);
		VERTEX.x += (sin(anim_time * 1.3 + ph) - sin(ph)) * h * sway_amp;
		VERTEX.z += (cos(anim_time * 0.9 + ph) - cos(ph)) * h * sway_amp * 0.6;
	}
	if (!OUTPUT_IS_SRGB) {
		c = to_linear(c);
	}
	v_col = c;
	v_wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 c = v_col;
	if (v_kind > 0.65 && v_kind < 0.85) {  // flowing water: soft streaks moving down/along
		float s = fract(v_wy * 2.2 + anim_time * 0.7);
		c = mix(c, vec3(1.0), smoothstep(0.72, 0.95, s) * 0.5);
	}
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, mix(vec3(grey), vec3(1.0), 0.3), fade * 0.8);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	if (v_kind < 0.2) {
		EMISSION = c * glow_energy;
	}
}
"""

var placer: DecorPlacer
var preset: VariantPreset
var level: String = DecorPlacer.DEFAULT_LEVEL
var local_set: bool = false
var low_graphics: bool = false
var reduced_motion: bool = false
var focus_mode: bool = false

var material: ShaderMaterial
## Other decor materials that share the wind and water clock (trees, pond). Set by DioramaView.
var extra_materials: Array[ShaderMaterial] = []
var music_box: MusicBox
var _builders: Dictionary = {}  ## type -> MeshBuilder
var _mmis: Dictionary = {}  ## type -> MultiMeshInstance3D
var _shown: Dictionary = {}  ## type -> Array[Dictionary] (DecorPlacer candidates)
var _zones: Array[Dictionary] = []
var _time: float = 0.0


func setup(p_placer: DecorPlacer, p_preset: VariantPreset) -> void:
	placer = p_placer
	material = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_CODE
	material.shader = sh
	for type: String in DecorShapes.TYPES:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(hash("decor-mesh:" + type)) & 0x7FFFFFFF
		_builders[type] = DecorShapes.build(type, rng, placer.waterfall_params if type == "waterfall" else {})
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "decor_" + type
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_mmis[type] = mmi
	music_box = MusicBox.new()
	add_child(music_box)
	music_box.setup(material, DecorShapes.palette(p_preset))
	apply_preset(p_preset)


func apply_preset(p: VariantPreset) -> void:
	preset = p
	var pal := DecorShapes.palette(p)
	material.set_shader_parameter("glow_energy", maxf(0.45, p.window_emission_energy * 0.7))
	for type: String in DecorShapes.TYPES:
		(_mmis[type] as MultiMeshInstance3D).multimesh.mesh = DecorShapes.to_mesh(_builders[type], pal, material)
	music_box.apply_palette(material, pal)
	refresh(_zones)


func is_dusk() -> bool:
	return preset != null and preset.star_alpha > 0.01


func configure(p_level: String, p_local: bool, p_low: bool, p_reduced: bool) -> void:
	level = p_level if DecorPlacer.LEVELS.has(p_level) else DecorPlacer.DEFAULT_LEVEL
	local_set = p_local
	low_graphics = p_low
	reduced_motion = p_reduced
	music_box.set_available(level != "none")
	music_box.set_reduced_motion(p_reduced)
	refresh(_zones)


## Re-applies clearance for the current user objects. Only removes decor; never moves any.
func refresh(zones: Array[Dictionary]) -> void:
	_zones = zones
	if placer == null:
		return
	_shown = placer.select(level, local_set, low_graphics, zones)
	if not is_dusk():
		_shown["fireflies"] = [] as Array[Dictionary]
	var spot := placer.music_box_spot(zones)
	if not spot.is_empty() and spot != placer.music_box_spots[0]:
		for type: String in DecorShapes.TYPES:
			var kept: Array[Dictionary] = []
			for c: Dictionary in _shown[type]:
				if not placer.under_music_box(c, spot):
					kept.append(c)
			_shown[type] = kept
	for type: String in DecorShapes.TYPES:
		var list: Array = _shown[type]
		var mm := (_mmis[type] as MultiMeshInstance3D).multimesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, (list[i] as Dictionary).xf)
	music_box.place(spot)
	_apply_visibility()
	_animate(true)


func set_focus_mode(on: bool) -> void:
	focus_mode = on
	_apply_visibility()


func type_visible(type: String) -> bool:
	if (_shown.get(type, []) as Array).is_empty():
		return false
	if type == "birds" and reduced_motion:
		return false  # still birds would hang in the sky; with reduced motion they are simply absent
	if focus_mode and (DecorShapes.LIFE_TYPES.has(type) or type == "clouds"):
		return false  # nothing moving or floating near a close-up
	return true


func _apply_visibility() -> void:
	for type: String in DecorShapes.TYPES:
		(_mmis[type] as MultiMeshInstance3D).visible = type_visible(type)
	set_process(not reduced_motion)


func motion_active() -> bool:
	return is_processing()


func _process(delta: float) -> void:
	_time += delta
	_animate(false)


## Moves life, wind and sky. With reduced motion everything holds its rest pose: butterflies sit
## by their flowers with open wings, clouds stay put, grass and trees stand straight, water is
## still and birds are absent. Low graphics keeps motion but shows half the life (DecorPlacer).
func _animate(rest: bool) -> void:
	var still := rest and reduced_motion
	var t := 0.0 if still else _time
	material.set_shader_parameter("anim_time", t)
	for m: ShaderMaterial in extra_materials:
		m.set_shader_parameter("anim_time", t)
	var bf: Array = _shown.get("butterflies", [])
	var mm_b := (_mmis["butterflies"] as MultiMeshInstance3D).multimesh
	for i in bf.size():
		var c: Dictionary = bf[i]
		var ph: float = c.phase
		var loop: float = c.loop
		var base: Vector3 = (c.xf as Transform3D).origin
		if reduced_motion:
			mm_b.set_instance_transform(i, Transform3D(Basis(Vector3.UP, ph), base + Vector3(0.08, -0.22, 0)))
			continue
		var p := base + Vector3(cos(t * 0.7 + ph) * loop, sin(t * 1.6 + ph) * 0.08, sin(t * 1.1 + ph) * loop * 0.8)
		var v := Vector3(-sin(t * 0.7 + ph) * 0.7 * loop, 0, cos(t * 1.1 + ph) * 1.1 * loop * 0.8)
		var flap := 0.3 + 0.7 * absf(sin(t * 13.0 + ph))
		mm_b.set_instance_transform(i, Transform3D(Basis(Vector3.UP, atan2(v.x, v.z)) * Basis.from_scale(Vector3(flap, 1, 1)), p))
	var ff: Array = _shown.get("fireflies", [])
	var mm_f := (_mmis["fireflies"] as MultiMeshInstance3D).multimesh
	for i in ff.size():
		var c2: Dictionary = ff[i]
		var ph2: float = c2.phase
		var o: Vector3 = (c2.xf as Transform3D).origin
		var s := 1.0 if still else 0.7 + 0.3 * sin(t * 2.3 + ph2)
		var off := Vector3.ZERO if still else Vector3(sin(t * 0.5 + ph2) * 0.2, sin(t * 0.8 + ph2 * 2.0) * 0.08, cos(t * 0.4 + ph2) * 0.2)
		mm_f.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), o + off))
	var cl: Array = _shown.get("clouds", [])
	var mm_c := (_mmis["clouds"] as MultiMeshInstance3D).multimesh
	for i in cl.size():
		var c3: Dictionary = cl[i]
		var rest_xf: Transform3D = c3.xf
		var a: float = float(c3.angle) + sin(t * float(c3.get("drift", 0.02)) + float(i)) * 0.35  # drifts to and fro behind the island
		var orbit: float = c3.orbit
		var pos := Vector3(cos(a) * orbit, rest_xf.origin.y + (0.0 if still else sin(t * 0.3 + float(i)) * 0.05), sin(a) * orbit)
		mm_c.set_instance_transform(i, Transform3D(rest_xf.basis, pos))
	var bd: Array = _shown.get("birds", [])
	var mm_d := (_mmis["birds"] as MultiMeshInstance3D).multimesh
	for i in bd.size():
		var c4: Dictionary = bd[i]
		var ang: float = float(c4.angle) + t * float(c4.speed)
		var r: float = c4.orbit
		var y4: float = (c4.xf as Transform3D).origin.y + sin(t * 0.4 + float(c4.phase)) * 0.15
		var flap := sin(t * 6.0 + float(c4.phase))
		# Tangent heading (counter-clockwise when seen from above), a slight bank into the turn.
		var basis := Basis(Vector3.UP, -ang) * Basis(Vector3.FORWARD, 0.25) * Basis.from_scale(Vector3(1.0, flap, 1.0))
		mm_d.set_instance_transform(i, Transform3D(basis, Vector3(cos(ang) * r, y4, sin(ang) * r)))


# --- inspection (tests, budget report) ---------------------------------------------------

func shown() -> Dictionary:
	return _shown


func instance_count(type: String) -> int:
	return (_shown.get(type, []) as Array).size()


func visible_types() -> Array[String]:
	var out: Array[String] = []
	for type: String in DecorShapes.TYPES:
		if type_visible(type):
			out.append(type)
	return out


func triangle_count() -> int:
	var n := 0
	for type: String in visible_types():
		n += (_builders[type] as MeshBuilder).triangle_count() * instance_count(type)
	return n + music_box.triangle_count()


func draw_calls() -> int:
	return visible_types().size() + music_box.draw_calls()


## Tall decor (local trees) that can stand between the camera and an object; used by Focus framing.
func tall_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for type: String in ["frangipani", "banana"]:
		if type_visible(type):
			for c: Dictionary in _shown[type]:
				out.append({"center": (c.xf as Transform3D).origin + Vector3(0, 0.45, 0), "radius": 0.38})
	if music_box.is_shown():
		out.append({"center": music_box.pick_center(), "radius": 0.34})
	return out


## World positions of every visible decor instance (rest pose).
func instance_positions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for type: String in visible_types():
		var mm := (_mmis[type] as MultiMeshInstance3D).multimesh
		for i in mm.instance_count:
			out.append({"type": type, "pos": mm.get_instance_transform(i).origin})
	return out
