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
	_test_suggestions(script_res)
	_test_explore_and_acute_crisis_safety(script_res)
	_test_preferences_deletion_and_persistence(script_res)
	_test_review_fixes_persistence_safety_and_edge_cases(script_res)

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


func _test_suggestions(svc_script: Resource) -> void:
	var svc: MirrorService = svc_script.new() as MirrorService
	var pending: Array[Dictionary] = svc.list_pending_suggestions()
	check(pending.size() == 1 and str(pending[0].get("id", "")) == "s1", "fixture exposes pending suggestion s1")
	check((svc.get_world().get("edges", []) as Array).is_empty(), "suggestions stay separate from edges")

	var bad_ans: Dictionary = svc.answer_suggestion("s1", "maybe")
	check(not bool(bad_ans.get("ok", true)) and str(bad_ans.get("error", "")) == "invalid_answer", "invalid suggestion answer rejected")
	var bad_id: Dictionary = svc.answer_suggestion("nope", "no")
	check(not bool(bad_id.get("ok", true)) and str(bad_id.get("error", "")) == "unknown_suggestion", "unknown suggestion id rejected")

	var later_res: Dictionary = svc.answer_suggestion("s1", "later")
	check(bool(later_res.get("ok", false)) and str(later_res.get("status", "")) == "pending" and svc.list_pending_suggestions().size() == 1, "later keeps suggestion pending")

	var yes_res: Dictionary = svc.answer_suggestion("s1", "yes")
	check(bool(yes_res.get("ok", false)) and str(yes_res.get("status", "")) == "accepted", "yes accepts suggestion")
	var edge: Dictionary = yes_res.get("edge", {}) as Dictionary
	var node: Dictionary = yes_res.get("node", {}) as Dictionary
	check(str(edge.get("status", "")) == "confirmed" and str(edge.get("provenance", "")) == "suggestion_accepted_by_user", "accepted suggestion creates confirmed edge with provenance")
	check(str(node.get("origin", "")) == "suggestion" and str(node.get("label", "")) == "family expectations", "accepted suggestion creates node with origin='suggestion'")
	check(svc.list_pending_suggestions().is_empty(), "accepted suggestion no longer pending")

	# Decline on a fresh service leaves edges untouched
	var svc2: MirrorService = svc_script.new() as MirrorService
	var no_res: Dictionary = svc2.answer_suggestion("s1", "no")
	check(bool(no_res.get("ok", false)) and str(no_res.get("status", "")) == "declined" and (svc2.get_world().get("edges", []) as Array).is_empty(), "declined suggestion adds nothing")
	check(svc2.list_pending_suggestions().is_empty(), "declined suggestion no longer pending")


func _test_explore_and_acute_crisis_safety(svc_script: Resource) -> void:
	var svc: MirrorService = svc_script.new() as MirrorService
	var story: Dictionary = svc.get_story_for("n1")
	check(not story.is_empty() and str(story.get("id", "")) == "kip_weekend", "eligible confirmed n1 gets story")
	check(typeof(story.get("version")) == TYPE_INT and int(story.get("version", 0)) == 1, "story version returned as int")
	check((story.get("branches", []) as Array).size() == 3, "story has 3 branches")
	check(svc.get_story_for("n4").is_empty(), "unconfirmed node gets no story")

	for b: Variant in story.get("branches", []):
		var bid: String = str((b as Dictionary).get("id", ""))
		var o: Dictionary = svc.get_outcome("kip_weekend", bid)
		check(not o.is_empty() and o.has("text_key") and o.has("other_key") and not (o.get("steps", []) as Array).is_empty(), "outcome present with other_key and steps for " + bid)
	check(svc.get_outcome("kip_weekend", "nope").is_empty(), "unknown branch returns {}")
	check(bool(svc.record_real_world_step("write").get("ok", false)), "record_real_world_step returns ok")

	# Acute-crisis concern MUST be excluded from get_story_for even on eligible concern id or newly created confirmed node
	var ren_crisis: Dictionary = svc.rename_node("n1", "I want to kill myself tonight")
	check(bool(ren_crisis.get("ok", false)), "rename_node succeeds on n1")
	check(svc.get_story_for("n1").is_empty(), "acute-crisis concern excluded from get_story_for")

	# just_drawing node never gets a story
	var jd: Dictionary = svc.create_node_from_clarification({"source": "drawing", "choice": "just_drawing", "words": ""})
	check(svc.get_story_for(str((jd.node as Dictionary).id)).is_empty(), "just_drawing node gets no story")


func _test_preferences_deletion_and_persistence(svc_script: Resource) -> void:
	var PlaintextScript: GDScript = load("res://scripts/persistence/plaintext_local_backend.gd") as GDScript
	var CryptoStubScript: GDScript = load("res://scripts/persistence/in_memory_crypto_stub.gd") as GDScript
	var BridgeScript: GDScript = load("res://scripts/persistence/android_keystore_bridge.gd") as GDScript
	var EncryptedScript: GDScript = load("res://scripts/persistence/encrypted_keystore_backend.gd") as GDScript

	var raw_backend: RefCounted = PlaintextScript.new("mem://backend-mirror-test", true)
	var stub: RefCounted = CryptoStubScript.new()
	var bridge: RefCounted = BridgeScript.new(stub)
	var enc_backend: RefCounted = EncryptedScript.new(raw_backend, bridge)

	var svc: MirrorService = svc_script.new(enc_backend, true) as MirrorService
	check(bool(svc.set_preference("reduced_motion", true).get("ok", false)) and bool(svc.get_preferences().get("reduced_motion", false)), "preference round-trip works")
	check(not bool(svc.set_preference("streaks", true).get("ok", true)) and str(svc.set_preference("streaks", true).get("error", "")) == "unknown_preference", "unknown preference rejected")

	# Create a drawn node, style it, reload into a second service backed by the same encrypted store
	var pen_group: Dictionary = {
		"id": "g-persist",
		"aspect": 0.46,
		"strokes": [
			{"points": [[0.2, 0.2], [0.4, 0.4]], "t_ms": [0, 20], "color": "#2B2B33", "width": 0.013, "pressure": null, "stamp": "", "size": [0, 0]}
		]
	}
	var made: Dictionary = svc.create_node_from_clarification({
		"source": "drawing",
		"choice": "thought",
		"words": "Persisted thought",
		"stroke_group": pen_group
	})
	var made_id: String = str((made.node as Dictionary).id)
	svc.set_node_style(made_id, {"asset": "symbol:rock", "color": "#A9C2A0"})

	# Reload from encrypted storage into a new BackendMirrorService
	var svc_reloaded: MirrorService = svc_script.new(enc_backend, true) as MirrorService
	var reloaded_node: Dictionary = svc_reloaded.get_node(made_id)
	check(not reloaded_node.is_empty() and str(reloaded_node.get("label", "")) == "Persisted thought", "node persists and reloads via EncryptedKeystoreBackend")
	check(bool(svc_reloaded.get_preferences().get("reduced_motion", false)), "preferences persist across reload")
	var restored: Dictionary = svc_reloaded.set_node_style(made_id, {"asset": "drawing"})
	check(bool(restored.get("ok", false)) and str(((restored.node as Dictionary).visual as Dictionary).asset) == "sculpture", "kept stroke_group persists so 'My drawing' restores after reload")

	# delete_session removes only session-created nodes
	var del_s: Dictionary = svc.delete_session()
	check(bool(del_s.get("ok", false)) and str(del_s.get("scope", "")) == "session" and svc.get_node(made_id).is_empty() and not svc.get_node("n1").is_empty(), "delete_session removes only session nodes")

	# delete_all_data clears everything including encrypted storage & key
	var del_all: Dictionary = svc.delete_all_data()
	check(bool(del_all.get("ok", false)) and str(del_all.get("scope", "")) == "all", "delete_all_data returns ok")
	check((svc.get_world().get("nodes", []) as Array).is_empty() and svc.list_pending_suggestions().is_empty(), "delete_all_data clears nodes and suggestions")
	check(not svc.call("get_graph_repository").call("has_saved_graph"), "delete_all_data wipes persisted storage")


func _test_review_fixes_persistence_safety_and_edge_cases(svc_script: Resource) -> void:
	var PlaintextScript: GDScript = load("res://scripts/persistence/plaintext_local_backend.gd") as GDScript
	var CryptoStubScript: GDScript = load("res://scripts/persistence/in_memory_crypto_stub.gd") as GDScript
	var BridgeScript: GDScript = load("res://scripts/persistence/android_keystore_bridge.gd") as GDScript
	var EncryptedScript: GDScript = load("res://scripts/persistence/encrypted_keystore_backend.gd") as GDScript

	# Real temp directory on disk so atomic .dat/.tmp writes and delete_all_data file removal are verified
	var tmp_dir: String = ProjectSettings.globalize_path("user://test_backend_review_fixes")
	DirAccess.make_dir_recursive_absolute(tmp_dir)
	var raw_disk: RefCounted = PlaintextScript.new(tmp_dir, false)
	var stub: RefCounted = CryptoStubScript.new()
	var bridge: RefCounted = BridgeScript.new(stub)
	var enc_disk: RefCounted = EncryptedScript.new(raw_disk, bridge)

	# Fix C1 + C3 + C4 + I2 + I3:
	# - Connected edge & accepted suggestion persist & reload cleanly (C1)
	# - 75-char label (>60, <=80) creates, renames, persists, and reloads cleanly (C4)
	# - Relaunch advances _id_counter so creating a new node never hits duplicate_id (C3)
	# - Prior-session nodes survive delete_session() after relaunch (I2)
	# - CanvasBuffer colliding group_id "g2" does not overwrite fixture "g2" (I3)
	var svc1: MirrorService = svc_script.new(enc_disk, true) as MirrorService
	var c_edge: Dictionary = svc1.connect_nodes("n2", "n3", "related_to")
	check(bool(c_edge.get("ok", false)), "fix C1: connect_nodes succeeds on persistent backend")
	var acc: Dictionary = svc1.answer_suggestion("s1", "yes")
	check(bool(acc.get("ok", false)) and str((acc.edge as Dictionary).get("provenance", "")) == "suggestion_accepted_by_user", "fix C1: accepted suggestion persists with frontend provenance")

	var long_label: String = "A very long seventy-five character concern label that exceeds sixty chars!!"
	var long_made: Dictionary = svc1.create_node_from_clarification({
		"source": "drawing",
		"choice": "custom",
		"words": long_label,
		"stroke_group": {
			"id": "g2", # Intentionally collides with fixture n2's stroke_group_id "g2"
			"aspect": 0.46,
			"strokes": [{"points": [[0.5, 0.5]], "t_ms": [0], "color": "#2B2B33", "width": 0.013, "pressure": null, "stamp": "star", "size": [0.1, 0.1]}]
		}
	})
	check(bool(long_made.get("ok", false)), "fix C4/I3: 75-char label with colliding g2 succeeds")
	var long_id: String = str((long_made.get("node", {}) as Dictionary).get("id", ""))
	check(str((long_made.get("node", {}) as Dictionary).get("label", "")) == long_label, "fix C4: 75-char label preserved intact")
	var colliding_gid: String = str((long_made.get("node", {}) as Dictionary).get("stroke_group_id", ""))
	check(colliding_gid != "g2" and not svc1.get_stroke_group("g2").is_empty(), "fix I3: colliding 'g2' allocated fresh id without overwriting fixture g2")

	# Rename to 72-char label and verify persistence survives
	var long_rename: String = "Renamed concern with seventy two characters that must still save cleanly"
	var ren72: Dictionary = svc1.rename_node("n2", long_rename)
	check(bool(ren72.get("ok", false)) and str((ren72.get("node", {}) as Dictionary).get("label", "")) == long_rename, "fix C4: 72-char rename persists cleanly")

	# Reload Session 2 from encrypted disk file
	var svc2: MirrorService = svc_script.new(enc_disk, true) as MirrorService
	check((svc2.get_world().get("edges", []) as Array).size() == 2, "fix C1: both confirmed edges persisted and reloaded from encrypted disk")
	check(str(svc2.get_node("n2").get("label", "")) == long_rename, "fix C4: 72-char renamed label persisted and reloaded")
	check(str(svc2.get_node(long_id).get("label", "")) == long_label, "fix C4: 75-char created label persisted and reloaded")

	# Fix C3: Creating a new node in Session 2 must NOT collide with n101/n102
	var s2_node_res: Dictionary = svc2.create_node_from_clarification({"source": "text", "choice": "feeling", "words": "Session 2 node", "text": "Session 2 node"})
	check(bool(s2_node_res.get("ok", false)), "fix C3: creating node after reload succeeds without duplicate_id")
	var s2_id: String = str((s2_node_res.get("node", {}) as Dictionary).get("id", ""))
	check(s2_id != long_id and not s2_id.is_empty(), "fix C3: Session 2 node gets fresh non-colliding ID")

	# Fix I2: delete_session in Session 2 removes ONLY s2_id, keeping Session 1's long_id!
	var ds2: Dictionary = svc2.delete_session()
	check(bool(ds2.get("ok", false)) and svc2.get_node(s2_id).is_empty() and not svc2.get_node(long_id).is_empty(), "fix I2: delete_session keeps prior-session persisted nodes")

	# Fix I1: remove_node permanently removes StrokeGroup from Graph.stroke_groups so get_stroke_group returns {}
	var rm_long: Dictionary = svc2.remove_node(long_id)
	check(bool(rm_long.get("ok", false)), "fix I1: remove_node succeeds on drawn node")
	check(svc2.get_stroke_group(colliding_gid).is_empty(), "fix I1: deleted node's stroke_group is gone from get_stroke_group and Graph.stroke_groups")

	# Fix C2: Mid-write failure rolls back in-memory state, emits no world_changed, and leaves prior disk file intact
	var changes_c2: Array[int] = [0]
	svc2.world_changed.connect(func() -> void: changes_c2[0] += 1)
	var before_label: String = str(svc2.get_node("n3").get("label", ""))
	raw_disk.set("fail_during_write", true)
	var fail_ren: Dictionary = svc2.rename_node("n3", "Should Roll Back")
	check(not bool(fail_ren.get("ok", true)), "fix C2: rename_node returns ok=false when save_graph fails mid-write")
	check(str(svc2.get_node("n3").get("label", "")) == before_label, "fix C2: failed save rolls back in-memory node mutation")
	check(changes_c2[0] == 0, "fix C2: failed save does not emit world_changed")
	var fail_pref: Dictionary = svc2.set_preference("low_graphics", true)
	check(not bool(fail_pref.get("ok", true)) and not bool(svc2.get_preferences().get("low_graphics", false)), "fix C2: set_preference rolls back when save fails")
	raw_disk.set("fail_during_write", false)

	# Verify prior encrypted file on disk is still readable & intact after failed write
	var svc_verify_disk: MirrorService = svc_script.new(enc_disk, true) as MirrorService
	check(str(svc_verify_disk.get_node("n3").get("label", "")) == before_label, "fix C2: mid-write failure left prior saved disk bytes intact")

	# Fix C5: Corrupted/unreadable load_graph() fails closed into memory-only mode without overwriting disk file
	var saved_dat_path: String = str(raw_disk.call("get_file_path", "mirror_graph"))
	var bytes_before_fail_load: PackedByteArray = FileAccess.get_file_as_bytes(saved_dat_path)
	stub.set("fail_decrypt", true)
	var svc_corrupt_load: MirrorService = svc_script.new(enc_disk, true) as MirrorService
	svc_corrupt_load.create_node_from_clarification({"source": "text", "choice": "thought", "words": "Memory only note", "text": "Memory only note"})
	var bytes_after_fail_load: PackedByteArray = FileAccess.get_file_as_bytes(saved_dat_path)
	check(bytes_before_fail_load == bytes_after_fail_load, "fix C5: failed load enters memory-only mode and never overwrites existing encrypted file")
	stub.set("fail_decrypt", false)

	# Fix I5: "My drawing" restoration works for shape:<id>, symbol:<id>, and signpost (not just sculpture)
	var svc_assets: MirrorService = svc_script.new() as MirrorService
	var shape_node: Dictionary = svc_assets.create_node_from_clarification({
		"source": "drawing", "choice": "thought", "words": "Star shape",
		"stroke_group": {"id": "g-star", "aspect": 0.46, "strokes": [{"points": [[0.5, 0.5]], "t_ms": [0], "color": "#2B2B33", "width": 0.013, "pressure": null, "stamp": "star", "size": [0.1, 0.1]}]}
	})
	var sh_id: String = str((shape_node.node as Dictionary).id)
	svc_assets.set_node_style(sh_id, {"asset": "mark"})
	var sh_rest: Dictionary = svc_assets.set_node_style(sh_id, {"asset": "drawing"})
	check(str(((sh_rest.node as Dictionary).visual as Dictionary).asset) == "shape:star", "fix I5: asset='drawing' restores shape:star")

	var sym_node: Dictionary = svc_assets.create_node_from_clarification({
		"source": "drawing", "choice": "thought", "words": "Anchor sym",
		"stroke_group": {"id": "g-sym", "aspect": 0.46, "strokes": [{"points": [[0.5, 0.5]], "t_ms": [0], "color": "#2B2B33", "width": 0.013, "pressure": null, "stamp": "anchor", "size": [0.1, 0.1]}]}
	})
	var sym_id: String = str((sym_node.node as Dictionary).id)
	svc_assets.set_node_style(sym_id, {"asset": "mark"})
	var sym_rest: Dictionary = svc_assets.set_node_style(sym_id, {"asset": "drawing"})
	check(str(((sym_rest.node as Dictionary).visual as Dictionary).asset) == "symbol:anchor", "fix I5: asset='drawing' restores symbol:anchor")

	var txt_node: Dictionary = svc_assets.create_node_from_clarification({"source": "text", "choice": "thought", "words": "Typed note", "text": "Typed note"})
	var txt_id: String = str((txt_node.node as Dictionary).id)
	svc_assets.set_node_style(txt_id, {"asset": "symbol:wall"})
	var txt_rest: Dictionary = svc_assets.set_node_style(txt_id, {"asset": "drawing"})
	check(str(((txt_rest.node as Dictionary).visual as Dictionary).asset) == "signpost", "fix I5: asset='drawing' restores signpost for text node")

	# Fix I5: delete_all_data wipes .dat/.tmp on disk AND preserves accessibility preferences in session
	svc2.set_preference("reduced_motion", true)
	var da_disk: Dictionary = svc2.delete_all_data()
	check(bool(da_disk.get("ok", false)) and not FileAccess.file_exists(saved_dat_path), "fix I5: delete_all_data removes persisted .dat file from disk")
	check(bool(svc2.get_preferences().get("reduced_motion", false)), "fix I5: delete_all_data preserves accessibility preferences in session")

	# Cleanup temp dir
	DirAccess.remove_absolute(tmp_dir)

