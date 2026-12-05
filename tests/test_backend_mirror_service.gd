extends SceneTree

var _fails: int = 0
var _count: int = 0


func check(cond: bool, label: String) -> void:
	_count += 1
	if cond:
		print("PASS ", label)
	else:
		_fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	var script_res: Resource = ResourceLoader.load("res://scripts/domain/backend_mirror_service.gd")
	check(script_res != null, "BackendMirrorService script exists")
	if script_res == null:
		print("RESULT %d/%d passed" % [_count - _fails, _count])
		quit(1)
		return

	_test_world_read_write(script_res)
	_test_style_and_drawing_restore(script_res)
	_test_bounds_malformed_inputs_and_bridge(script_res)
	_test_edges_cascade_and_grouping_hint(script_res)

	print("RESULT %d/%d passed" % [_count - _fails, _count])
	quit(1 if _fails > 0 else 0)


func _test_world_read_write(svc_script: Resource) -> void:
	var svc: MirrorService = svc_script.new() as MirrorService
	var changes: Array[int] = [0]
	svc.world_changed.connect(func() -> void: changes[0] += 1)

	var w: Dictionary = svc.get_world()
	check((w.get("nodes", []) as Array).size() == 4, "fixture loads 4 nodes")
	check((w.get("edges", []) as Array).is_empty(), "fixture has 0 confirmed edges")
	check(int((w.get("world", {}) as Dictionary).get("seed", 0)) == 42, "world seed is 42")
	check(svc.get_node("missing_id").is_empty(), "unknown node returns {}")
	check(svc.get_provenance("missing_id").is_empty(), "unknown provenance returns {}")
	check(svc.get_categories().size() == 8, "8 allowed categories returned")
	check(svc.get_metaphor_palette().size() == 12, "12 metaphor palette ids returned")

	# Clarification creation rules
	var skip_res: Dictionary = svc.create_node_from_clarification({"source": "drawing", "choice": "skip"})
	check(not bool(skip_res.get("ok", true)) and str(skip_res.get("error", "")) == "invalid_choice", "skip rejected with invalid_choice")

	var jd_res: Dictionary = svc.create_node_from_clarification({
		"source": "drawing",
		"choice": "just_drawing",
		"words": "",
		"stroke_group": {"id": "g-jd", "strokes": [], "aspect": 0.46}
	})
	check(bool(jd_res.get("ok", false)), "just_drawing accepted")
	var jd_node: Dictionary = jd_res.get("node", {}) as Dictionary
	check(jd_node.get("label") == null and str(jd_node.get("category", "")) == "just_drawing", "just_drawing creates unlabeled node")

	var unsure_res: Dictionary = svc.create_node_from_clarification({"source": "text", "choice": "unsure", "words": "", "text": "hmm"})
	var unsure_node: Dictionary = unsure_res.get("node", {}) as Dictionary
	check(bool(unsure_res.get("ok", false)) and str(unsure_node.get("status", "")) == "unconfirmed" and str(unsure_node.get("category", "")) == "unknown", "unsure without words stays unconfirmed")

	# Renaming unconfirmed node confirms it
	var ren_res: Dictionary = svc.rename_node(str(unsure_node.get("id", "")), "Quiet pause")
	var ren_node: Dictionary = ren_res.get("node", {}) as Dictionary
	check(bool(ren_res.get("ok", false)) and str(ren_node.get("status", "")) == "confirmed" and str(ren_node.get("label", "")) == "Quiet pause", "renaming unconfirmed node confirms it")

	# Identical shapes keep distinct ids and meanings
	var s_a: Dictionary = svc.create_node_from_clarification({"source": "drawing", "choice": "custom", "words": "home"})
	var s_b: Dictionary = svc.create_node_from_clarification({"source": "drawing", "choice": "custom", "words": "escape"})
	check(str((s_a.node as Dictionary).id) != str((s_b.node as Dictionary).id) and str((s_a.node as Dictionary).label) != str((s_b.node as Dictionary).label), "identical shapes keep distinct ids and labels")

	# Category validation
	check(not bool(svc.set_node_category("n2", "diagnosis").get("ok", true)) and str(svc.set_node_category("n2", "diagnosis").get("error", "")) == "invalid_category", "unknown category rejected")
	var cat_ok: Dictionary = svc.set_node_category("n2", "thought")
	check(bool(cat_ok.get("ok", false)) and str((cat_ok.node as Dictionary).category) == "thought", "valid category updated")

	# Hide keeps node in get_world() with visual.hidden == true
	var hide_res: Dictionary = svc.set_node_hidden("n2", true)
	check(bool(hide_res.get("ok", false)) and bool(((hide_res.node as Dictionary).visual as Dictionary).hidden), "set_node_hidden updates visual.hidden")
	check(changes[0] > 0, "world_changed emitted on mutations")


func _test_style_and_drawing_restore(svc_script: Resource) -> void:
	var svc: MirrorService = svc_script.new() as MirrorService
	var pen_group: Dictionary = {
		"id": "g-pen-1",
		"aspect": 0.46,
		"strokes": [
			{"points": [[0.2, 0.2], [0.3, 0.3], [0.4, 0.25]], "t_ms": [0, 16, 32], "color": "#2B2B33", "width": 0.013, "pressure": null, "stamp": "", "size": [0, 0]}
		]
	}
	var made: Dictionary = svc.create_node_from_clarification({
		"source": "drawing",
		"choice": "feeling",
		"words": "Tired",
		"stroke_group": pen_group,
		"show_as": "drawing"
	})
	var nid: String = str((made.node as Dictionary).id)
	check(str(((made.node as Dictionary).visual as Dictionary).asset) == "sculpture", "pen drawing defaults to sculpture")
	check(not svc.get_stroke_group("g-pen-1").is_empty(), "stroke group kept for node")

	# Override style to symbol + color -> color_chosen true
	var styled: Dictionary = svc.set_node_style(nid, {"asset": "symbol:wall", "color": "#A9C2A0"})
	var s_vis: Dictionary = (styled.node as Dictionary).visual as Dictionary
	check(bool(styled.get("ok", false)) and str(s_vis.asset) == "symbol:wall" and bool(s_vis.color_chosen), "set_node_style applies symbol and color_chosen")

	# Restore "My drawing" from kept stroke group
	var restored: Dictionary = svc.set_node_style(nid, {"asset": "drawing"})
	check(bool(restored.get("ok", false)) and str(((restored.node as Dictionary).visual as Dictionary).asset) == "sculpture", "asset='drawing' restores original sculpture from kept stroke_group")

	# Invalid asset leaves state unchanged
	var bad_asset: Dictionary = svc.set_node_style(nid, {"asset": "skull"})
	check(not bool(bad_asset.get("ok", true)) and str(bad_asset.get("error", "")) == "invalid_asset", "invalid asset rejected")
	check(str((svc.get_node(nid).visual as Dictionary).asset) == "sculpture", "failed style edit mutates nothing")


func _test_bounds_malformed_inputs_and_bridge(svc_script: Resource) -> void:
	var svc: MirrorService = svc_script.new() as MirrorService
	var pos_before: Array = (svc.get_node("n2").visual as Dictionary).position

	# Malformed move delta rejected cleanly
	var bad_d1: Dictionary = svc.move_node("n2", [1.0, 2.0])
	check(not bool(bad_d1.get("ok", true)) and str(bad_d1.get("error", "")) == "invalid_delta", "wrong-length delta rejected")
	var bad_d2: Dictionary = svc.move_node("n2", [NAN, 0.0, 0.0])
	check(not bool(bad_d2.get("ok", true)) and str(bad_d2.get("error", "")) == "invalid_delta", "NaN delta rejected")
	check((svc.get_node("n2").visual as Dictionary).position == pos_before, "rejected move changes nothing")

	# Valid move clamped to main island radius 2.6 and sets placed_by='user'
	var mv: Dictionary = svc.move_node("n2", [50.0, 0.0, 0.0])
	var mv_vis: Dictionary = (mv.node as Dictionary).visual as Dictionary
	var p: Array = mv_vis.position as Array
	check(bool(mv.get("ok", false)) and Vector2(float(p[0]), float(p[2])).length() <= 2.61 and str(mv_vis.placed_by) == "user", "main-island move clamped to 2.6 and marks user placement")

	# Resize clamps to 0.3..1.3 and rejects NaN
	var bad_rz: Dictionary = svc.resize_node("n2", NAN)
	check(not bool(bad_rz.get("ok", true)) and str(bad_rz.get("error", "")) == "invalid_delta", "NaN resize rejected")
	var rz_hi: Dictionary = svc.resize_node("n2", 5.0)
	check(is_equal_approx(float(((rz_hi.node as Dictionary).visual as Dictionary).size), 1.3), "resize clamped at 1.3")
	var rz_lo: Dictionary = svc.resize_node("n2", -5.0)
	check(is_equal_approx(float(((rz_lo.node as Dictionary).visual as Dictionary).size), 0.3), "resize clamped at 0.3")

	# Bridge allowed only on detached nodes
	var bad_br: Dictionary = svc.set_bridge("n2", true, "explore:kip_weekend:ask")
	check(not bool(bad_br.get("ok", true)) and str(bad_br.get("error", "")) == "not_detached", "bridge rejected on non-detached node")
	var ok_br: Dictionary = svc.set_bridge("n1", true, "explore:kip_weekend:ask")
	check(bool(ok_br.get("ok", false)) and bool(((ok_br.node as Dictionary).visual as Dictionary).bridge_to_main), "bridge set on detached n1")
	check(str(svc.get_provenance("n1").get("bridge_provenance", "")) == "explore:kip_weekend:ask", "bridge provenance recorded")


func _test_edges_cascade_and_grouping_hint(svc_script: Resource) -> void:
	var svc: MirrorService = svc_script.new() as MirrorService
	# Self-loop & duplicate rejected with not_connected
	check(not bool(svc.connect_nodes("n2", "n2", "related_to").get("ok", true)), "self-loop rejected")
	var c1: Dictionary = svc.connect_nodes("n2", "n3", "related_to")
	check(bool(c1.get("ok", false)) and str((c1.edge as Dictionary).status) == "confirmed", "connect_nodes returns confirmed edge")
	check(not bool(svc.connect_nodes("n3", "n2", "related_to").get("ok", true)), "reverse duplicate rejected")
	check(svc.get_edges_of("n3").size() == 1, "get_edges_of finds confirmed edge")

	# Remove node cascades edges
	var rm: Dictionary = svc.remove_node("n3")
	check(bool(rm.get("ok", false)) and (rm.get("removed_edges", []) as Array).size() == 1 and svc.get_edges_of("n2").is_empty(), "remove_node cascades edges")
	check(not bool(svc.remove_node("n3").get("ok", true)) and str(svc.remove_node("n3").get("error", "")) == "unknown_node", "removing unknown node returns unknown_node")

	# Stroke grouping hint (geometry only)
	var groups: Array = [{"id": 2, "bounds": [0.1, 0.5, 0.05, 0.05]}]
	var near_stroke: Dictionary = {"points": [[0.12, 0.52], [0.14, 0.56]], "t_ms": [0, 16], "color": "#2B2B33", "width": 0.013, "pressure": null, "stamp": "", "size": [0, 0]}
	var far_stroke: Dictionary = {"points": [[0.8, 0.8], [0.85, 0.85]], "t_ms": [0, 16], "color": "#2B2B33", "width": 0.013, "pressure": null, "stamp": "", "size": [0, 0]}
	var stamp_stroke: Dictionary = {"points": [[0.12, 0.52]], "t_ms": [0], "color": "#2B2B33", "width": 0.013, "pressure": null, "stamp": "star", "size": [0.1, 0.1]}
	check(int(svc.suggest_stroke_group(near_stroke, groups, 1.0).get("group_id", -99)) == 2, "nearby stroke joins existing group")
	check(int(svc.suggest_stroke_group(far_stroke, groups, 1.0).get("group_id", -99)) == -1, "distant stroke starts new group")
	check(int(svc.suggest_stroke_group(stamp_stroke, groups, 1.0).get("group_id", -99)) == -1, "placed stamp starts its own group")
