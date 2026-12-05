class_name StoryStage
extends Node3D
## Separate fictional stage for Explore. It is placed far from the user's world so nothing here
## can be mistaken for, or change, the real world record. The bridge shown here is hypothetical.

var kip: Node3D
var friends: Array[Node3D] = []
var gran: Node3D
var ghost_bridge: MeshInstance3D
var bubble: Label3D
var _bubble2: Label3D
var _tween: Tween
var _view: DioramaView
var _kip_home: Vector3 = Vector3(-2.0, 0.0, 0.3)


func build(mats: Dictionary, view: DioramaView) -> void:
	_view = view
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var ia := MeshBuilder.new()
	DioramaShapes.island(ia, rng, 1.35, 14)
	_add(ia, mats, Vector3(-2.2, 0, 0.2))
	var ib := MeshBuilder.new()
	DioramaShapes.island(ib, rng, 1.7, 16)
	_add(ib, mats, Vector3(2.3, 0, -0.2))
	var blanket := MeshBuilder.new()
	blanket.box("blanket", Vector3(0, 0.05, 0), Vector3(1.0, 0.03, 0.7))
	_add(blanket, mats, Vector3(2.3, 0, -0.2), 12.0)
	var tree := MeshBuilder.new()
	DioramaShapes.conifer(tree, rng)
	_add(tree, mats, Vector3(3.3, 0, -0.9))
	var small_tree := _add(tree, mats, Vector3(-2.9, 0, -0.4))
	small_tree.scale = Vector3.ONE * 0.8

	kip = _sprite(mats, rng, "kip", 1.0, _kip_home, 70.0)
	for i in 3:
		var pos := Vector3(2.3, 0, -0.2) + Vector3(cos(float(i) * 2.1) * 0.6, 0, sin(float(i) * 2.1) * 0.45)
		friends.append(_sprite(mats, rng, "friend", 0.9, pos, rad_to_deg(atan2(-pos.x + 2.3, -pos.z - 0.2))))
	gran = _sprite(mats, rng, "gran", 1.35, Vector3(-2.6, 0, -0.2), 40.0)
	gran.visible = false

	var bb := MeshBuilder.new()
	DioramaShapes.bridge(bb, Vector3(-0.95, 0.02, 0.2), Vector3(0.75, 0.02, -0.1), "ghost", "ghost", 3)
	ghost_bridge = _add(bb, {"ghost": mats["ghost"]}, Vector3.ZERO)
	ghost_bridge.visible = false

	bubble = _label(Vector3(-2.2, 1.3, 0.3))
	_bubble2 = _label(Vector3(1.8, 2.3, -0.2))


func _add(b: MeshBuilder, mats: Dictionary, pos: Vector3, yaw: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = b.build(mats)
	mi.position = pos
	mi.rotation_degrees.y = yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _sprite(mats: Dictionary, rng: RandomNumberGenerator, part: String, s: float, pos: Vector3, yaw: float) -> Node3D:
	var b := MeshBuilder.new()
	DioramaShapes.sprite(b, rng, part, s)
	var root := Node3D.new()
	root.position = pos
	root.rotation_degrees.y = yaw
	add_child(root)
	var mi := MeshInstance3D.new()
	mi.mesh = b.build(mats)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return root


func _label(pos: Vector3) -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.00095
	l.font_size = 26
	l.outline_size = 10
	l.width = 240
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = pos
	l.text = ""
	add_child(l)
	return l


func apply_preset(p: VariantPreset) -> void:
	for l: Label3D in [bubble, _bubble2]:
		if l != null:
			l.modulate = p.label_color
			l.outline_modulate = p.label_outline


func reset() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	kip.position = _kip_home
	kip.scale = Vector3.ONE
	kip.rotation_degrees.y = 70.0
	gran.visible = false
	ghost_bridge.visible = false
	bubble.text = ""
	_bubble2.text = ""


## Plays a short vignette. Returns a Tween (or null with reduced motion, where the end state is set at once).
func play(branch: String, reduced: bool) -> Tween:
	reset()
	if reduced:
		_end_state(branch)
		return null
	_tween = create_tween()
	match branch:
		"pause":
			_tween.tween_property(kip, "scale", Vector3(1.0, 0.85, 1.0), 0.5)
			_tween.tween_callback(func() -> void: bubble.text = Loc.t("story.vignette_pause_1"))
			_tween.tween_interval(1.4)
			_tween.tween_callback(func() -> void: bubble.text = Loc.t("story.vignette_pause_2"))
			_tween.tween_property(kip, "scale", Vector3.ONE, 0.6)
		"ask":
			_tween.tween_callback(func() -> void: ghost_bridge.visible = true)
			_tween.tween_callback(func() -> void: _bubble2.text = Loc.t("story.vignette_bridge_label"))
			_tween.tween_property(kip, "position", Vector3(-0.3, 0.0, 0.1), 1.6).set_trans(Tween.TRANS_SINE)
			_tween.tween_callback(func() -> void: bubble.text = Loc.t("story.vignette_ask_1"))
			_tween.tween_interval(1.4)
			_tween.tween_callback(func() -> void: _bubble2.text = Loc.t("story.vignette_ask_2"))
		"trusted":
			_tween.tween_callback(func() -> void: gran.visible = true)
			_tween.tween_property(kip, "position", Vector3(-1.9, 0.0, 0.1), 0.8)
			_tween.tween_callback(func() -> void: bubble.text = Loc.t("story.vignette_trusted_1"))
			_tween.tween_interval(1.6)
			_tween.tween_callback(func() -> void: bubble.text = Loc.t("story.vignette_trusted_2"))
	return _tween


func _end_state(branch: String) -> void:
	match branch:
		"pause":
			bubble.text = Loc.t("story.vignette_pause_2")
		"ask":
			ghost_bridge.visible = true
			kip.position = Vector3(-0.3, 0.0, 0.1)
			bubble.text = Loc.t("story.vignette_ask_1")
			_bubble2.text = Loc.t("story.vignette_ask_2")
		"trusted":
			gran.visible = true
			kip.position = Vector3(-1.9, 0.0, 0.1)
			bubble.text = Loc.t("story.vignette_trusted_2")
