extends SceneTree
## Headless checks for the frontend + the MirrorService contract.
## The contract section runs against MockMirrorService; the backend owner can point make_service()
## at their implementation to check it honours the same behaviour.
## Run: godot --headless --path . --script res://tests/run_tests.gd   (exit code 0 = all passed)

var _fails: int = 0
var _count: int = 0


func check(cond: bool, name: String) -> void:
	_count += 1
	if cond:
		print("PASS ", name)
	else:
		_fails += 1
		print("FAIL ", name)


func make_service() -> MirrorService:
	return BackendMirrorService.new()


func _initialize() -> void:
	_contract()
	_canvas()
	_generation()
	_objects()
	_locales()
	await _world_screen()
	print("RESULT %d/%d passed" % [_count - _fails, _count])
	quit(1 if _fails > 0 else 0)


func _contract() -> void:
	var svc := make_service()
	var changes := [0]
	svc.world_changed.connect(func() -> void: changes[0] += 1)
	var w := svc.get_world()
	var nodes: Array = w.get("nodes", [])
	check(nodes.size() == 4, "fixture world has 4 nodes")
	check((w.get("edges", []) as Array).is_empty(), "no confirmed edges in fixture")
	check(int((w.world as Dictionary).seed) == 42, "world seed exposed")
	var n4 := svc.get_node("n4")
	check(n4.get("label") == null and n4.status == "unconfirmed" and n4.visual.asset == "sculpture", "unlabeled group stays unconfirmed and shows as the drawing itself")
	check(bool(svc.get_node("n1").visual.detached), "n1 is detached")
	check(svc.get_node("nope").is_empty(), "unknown node -> {}")
	check(svc.list_pending_suggestions().size() == 1, "suggestion pending and separate from edges")

	var r := svc.answer_suggestion("s1", "no")
	check(r.ok and r.status == "declined" and (svc.get_world().edges as Array).is_empty(), "declining suggestion adds nothing")
	check(svc.list_pending_suggestions().is_empty(), "declined suggestion no longer pending")
	check(not bool(svc.answer_suggestion("s1", "maybe").ok), "invalid answer rejected")

	var c := svc.connect_nodes("n2", "n3", "related_to")
	check(c.ok and (c.edge as Dictionary).status == "confirmed", "user connect returns confirmed edge")
	check(svc.get_edges_of("n3").size() == 1, "get_edges_of finds edge")
	var rm := svc.remove_node("n3")
	check(rm.ok and (rm.removed_edges as Array).size() == 1 and svc.get_edges_of("n2").is_empty(), "remove_node removes dangling edges")

	var mv := svc.move_node("n2", [50, 0, 0])
	var pos: Array = (mv.node as Dictionary).visual.position
	check(Vector2(float(pos[0]), float(pos[2])).length() <= 2.61, "move clamped to bounds")
	check(not bool(svc.set_node_category("n2", "diagnosis").ok), "unknown category rejected")
	check(not bool(svc.set_node_style("n2", {"asset": "skull"}).ok), "unknown asset rejected")
	check(not bool(svc.set_bridge("n2", true, "x").ok), "bridge only for detached nodes")
	var br := svc.set_bridge("n1", true, "explore:kip_weekend:ask")
	check(br.ok and bool((br.node as Dictionary).visual.bridge_to_main), "bridge set after explicit choice")
	check(svc.get_provenance("n1").bridge_provenance == "explore:kip_weekend:ask", "bridge provenance recorded")

	var created := svc.create_node_from_clarification({"source": "drawing", "choice": "just_drawing", "words": "", "stroke_group": {"id": "g9", "strokes": []}})
	check(created.ok and (created.node as Dictionary).get("label") == null and created.node.category == "just_drawing", "just drawing creates unlabeled node")
	var unsure := svc.create_node_from_clarification({"source": "text", "choice": "unsure", "words": "", "text": "hmm"})
	check(unsure.ok and unsure.node.status == "unconfirmed" and unsure.node.category == "unknown", "unsure without words stays unconfirmed")
	check(not bool(svc.create_node_from_clarification({"source": "drawing", "choice": "skip"}).ok), "skip is never a node")
	var same_a := svc.create_node_from_clarification({"source": "drawing", "choice": "custom", "words": "home"})
	var same_b := svc.create_node_from_clarification({"source": "drawing", "choice": "custom", "words": "escape"})
	check(same_a.node.id != same_b.node.id and same_a.node.label != same_b.node.label, "identical shapes keep distinct meanings")

	check(not svc.get_story_for("n1").is_empty(), "story offered for confirmed n1")
	check(svc.get_story_for("n4").is_empty(), "no story for unconfirmed mark")
	var story := svc.get_story_for("n1")
	check((story.branches as Array).size() == 3, "story has three branches")
	for b: Variant in story.branches:
		var o := svc.get_outcome(str(story.id), str((b as Dictionary).id))
		check(not o.is_empty() and o.has("text_key") and o.has("other_key"), "outcome for branch " + str((b as Dictionary).id))
	check(svc.get_outcome(str(story.id), "nope").is_empty(), "unknown branch -> {}")

	check(svc.set_preference("reduced_motion", true).ok and bool(svc.get_preferences().reduced_motion), "preference round-trip")
	check(not bool(svc.set_preference("streaks", true).ok), "unknown preference rejected")
	var del := svc.delete_session()
	check(del.ok and svc.get_node(str(created.node.id)).is_empty() and not svc.get_node("n1").is_empty(), "delete_session removes only session nodes")
	check(svc.delete_all_data().ok and (svc.get_world().nodes as Array).is_empty() and svc.list_pending_suggestions().is_empty(), "delete_all clears everything")
	check(changes[0] > 0, "world_changed emitted")


func _canvas() -> void:
	var svc := make_service()
	var c := CanvasBuffer.new()
	c.grouper = func(s: Dictionary, g: Array, a: float) -> Dictionary: return svc.suggest_stroke_group(s, g, a)
	for x: float in [0.1, 0.8]:
		var s := CanvasBuffer.Stroke.new()
		s.points = PackedVector2Array([Vector2(x, 0.5), Vector2(x + 0.05, 0.55)])
		c.add_stroke(s)
	check(c.groups().size() == 2, "distant strokes form separate groups")
	var near := CanvasBuffer.Stroke.new()
	near.points = PackedVector2Array([Vector2(0.12, 0.52), Vector2(0.14, 0.56)])
	c.add_stroke(near)
	check(c.groups().size() == 2, "nearby stroke joins group via service hint")
	# Lasso: more than half the points inside the loop selects a stroke; group / ungroup change ids only.
	c.aspect = 0.5
	var everything := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var left := PackedVector2Array([Vector2(0, 0), Vector2(0.5, 0), Vector2(0.5, 1), Vector2(0, 1)])
	check(c.select_in_loop(left) == 2, "loop selects only what is inside it")
	var part := PackedVector2Array([Vector2(0.78, 0.4), Vector2(0.82, 0.4), Vector2(0.82, 0.6), Vector2(0.78, 0.6)])
	check(c.select_in_loop(part) == 0, "half or less inside is not selected")
	c.select_in_loop(everything)
	var before_points := c.strokes[0].points.duplicate()
	c.group_selection()
	check(c.groups().size() == 1 and c.strokes[0].points == before_points and not c.can_group() and c.can_ungroup(), "group joins parts and changes ids only")
	c.ungroup_selection()
	check(c.groups().size() == 3, "ungroup separates strokes")
	c.undo()
	check(c.groups().size() == 1 and c.selection.is_empty(), "undo restores the grouped state")
	c.redo()
	check(c.groups().size() == 3, "redo reapplies ungroup")

	c.select_in_loop(left)
	c.group_selection()
	var chosen := c.strokes[0].group
	check(c.groups().size() == 2 and (c.group_payload(chosen).strokes as Array).size() == 2, "payload holds exactly the lasso group")
	var close := CanvasBuffer.Stroke.new()
	close.points = PackedVector2Array([Vector2(0.11, 0.51), Vector2(0.13, 0.53)])
	c.add_stroke(close)
	check(close.group != chosen and (c.group_payload(chosen).strokes as Array).size() == 2, "later strokes do not join a user-made group")
	c.undo()

	c.select_in_loop(left)
	var x0 := c.selection_bounds().position.x
	c.snapshot()
	c.move_selection(Vector2(0.2, 0.0))
	check(is_equal_approx(c.selection_bounds().position.x, x0 + 0.2), "move shifts the selection")
	c.move_selection(Vector2(5, 5))
	check(c.selection_bounds().end.x <= 1.0001 and c.selection_bounds().end.y <= 1.0001, "move stays on the canvas")
	c.undo()
	check(is_equal_approx(c.strokes[0].bounds(c.aspect).position.x, x0), "move is undoable")
	c.select_in_loop(left)
	c.delete_selection()
	check(c.strokes.size() == 1, "delete removes the selection")
	c.undo()
	check(c.strokes.size() == 3, "delete is undoable")

	for id: String in CanvasBuffer.SHAPES:
		var sh := CanvasBuffer.Stroke.new()
		sh.stamp = id
		sh.extent = Vector2(0.12, 0.2)
		sh.points = PackedVector2Array([Vector2(0.5, 0.2)])
		c.add_stroke(sh)
		var loop := PackedVector2Array([Vector2(0.4, 0.0), Vector2(0.6, 0.0), Vector2(0.6, 0.4), Vector2(0.4, 0.4)])
		check(c.select_in_loop(loop) == 1, "lasso selects a placed " + id)
		c.undo()
	check(c.strokes.size() == 3, "shapes placed and undone")
	var dot := CanvasBuffer.Stroke.new()
	dot.points = PackedVector2Array([Vector2(0.4, 0.4)])
	c.add_stroke(dot)
	check(c.strokes.size() == 4, "zero-length stroke kept as dot")
	var payload := c.group_payload(c.groups()[0])
	check(str(payload.id).begins_with("g") and (payload.strokes as Array).size() >= 1 and ((payload.strokes as Array)[0] as Dictionary).has("t_ms"), "group payload matches contract")


func _generation() -> void:
	var a := _island_verts(42)
	check(a == _island_verts(42) and a.size() > 0, "island mesh deterministic for a seed")
	check(_island_verts(43) != a, "different seed gives different island")


func _locales() -> void:
	Loc.load_locale("pseudo_bm")
	var missing := 0
	for k: Variant in Loc.all_keys():
		if not Loc._strings.has(k):
			missing += 1
	check(missing == 0, "pseudo_bm covers all en keys")
	var story: Dictionary = MockMirrorService._read_json("res://content/scenarios/demo_story_kip.json")
	var keys: Array[String] = [str(story.title_key), str(story.character_key), str(story.setup_key)]
	for b: Variant in story.branches:
		for k: String in ["title_key", "help_key", "cost_key"]:
			keys.append(str((b as Dictionary)[k]))
	for o: Variant in (story.outcomes as Dictionary).values():
		keys.append(str((o as Dictionary).text_key))
		keys.append(str((o as Dictionary).other_key))
	var unknown := 0
	for k: String in keys:
		if not Loc.has(k):
			unknown += 1
	check(unknown == 0, "every story text key exists in locales")


func _island_verts(s: int) -> PackedVector3Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var mb := MeshBuilder.new()
	DioramaShapes.island(mb, rng, 3.2, 22)
	var m := mb.build()
	var out := PackedVector3Array()
	for i in m.get_surface_count():
		out.append_array(m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX])
	return out


# --- World screen: Browse <-> Focus, driven through the real design lab scene ----------------

var _lab: Node


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _fresh_world(reduced: bool) -> Control:
	_lab.app.reset_demo()
	_lab.app.set_pref("reduced_motion", reduced)
	_lab.go("home")
	_lab.go("world")
	await _frames()
	return _lab.current


func _count_visible(node: Node, type_name: String) -> int:
	var n := 0
	if node.is_class(type_name) and node is Node3D and (node as Node3D).is_visible_in_tree() and str(node.get("text")) != "":
		n += 1
	for c: Node in node.get_children():
		n += _count_visible(c, type_name)
	return n


func _view_matches(a: Dictionary, b: Dictionary) -> bool:
	return (a.target as Vector3).is_equal_approx(b.target) and is_equal_approx(a.yaw, b.yaw) and is_equal_approx(a.pitch, b.pitch) \
		and is_equal_approx(a.dist, b.dist) and is_equal_approx(a.v, b.v) and is_equal_approx(a.h, b.h)


func _world_screen() -> void:
	_lab = (load("res://scenes/design_lab/design_lab.tscn") as PackedScene).instantiate()
	root.add_child(_lab)
	await _frames()
	check(_lab.dev_bar == null or not _lab.dev_bar.visible, "dev bar hidden by default")
	check(int(ProjectSettings.get_setting("display/window/size/viewport_width")) == 780 and int(ProjectSettings.get_setting("display/window/size/viewport_height")) == 360 and int(ProjectSettings.get_setting("display/window/handheld/orientation")) == DisplayServer.SCREEN_SENSOR_LANDSCAPE, "landscape project settings")

	# Browse
	var w := await _fresh_world(true)
	var diorama: DioramaView = _lab.diorama
	var rig: OrbitCamera = diorama.rig
	check(w.state == w.State.BROWSE and w.pills.visible and not w.card.visible, "world starts in Browse with pills, no card")
	await _frames()
	check(w.help_button.is_visible_in_tree() and w.help_button.size.x >= 48 and w.help_button.position.x > 700 and not w.help_button.get_global_rect().intersects(w.explore_button.get_global_rect()), "Browse shows Help top right")
	check(_count_visible(diorama, "Label3D") == 0, "no floating 3D labels in Browse")
	for b: Button in [w.exit_button, w.draw_button, w.explore_button]:
		check(b.size.x >= 48 and b.size.y >= 48, "browse control is at least 48 dp (%s)" % str(b.size))

	var home_view := rig.current_view()
	w.on_world_tapped("n3")
	check(w.state == w.State.BROWSE and diorama.highlighted_id() == "n3" and not w.card.visible, "single tap only highlights")
	check(_view_matches(rig.current_view(), home_view), "single tap does not move the camera")
	check(w.toast.visible and w.toast_label.text == Loc.t("world.focus_hint"), "first tap shows the double-tap hint")
	w.toast.visible = false
	w.on_world_tapped("n2")
	check(not w.toast.visible, "double-tap hint is shown only once")

	# Reduced motion: instant cut, no pulse
	check(not diorama.is_pulsing(), "reduced motion: highlight does not pulse")
	w.on_world_double_tapped("n3")
	check(w.state == w.State.FOCUS and w.focus_target == "n3", "double tap enters Focus")
	check(not rig.is_tweening() and is_equal_approx(rig.distance, diorama.focus_view("n3").dist), "reduced motion: instant cut to close-up")
	check(w.card.visible and w.card_title.text == "Exam pressure" and w.card_tag.text == "situation", "card shows the user's words and category")
	check(w.card_name_button == null, "named object has no Name it action")
	check(not w.pills.visible and _count_visible(diorama, "Label3D") == 0, "no browse chrome or 3D labels in Focus")
	await _frames()
	check(w.help_button.visible and w.help_button.size.x >= 48 and w.help_button.size.y >= 48 and w.help_button.position.x > 700 and w.help_button.position.y < 20, "Help is top right in Focus, at least 48 dp")
	check(not w.help_button.get_global_rect().intersects(w.card.get_global_rect()), "Help is not covered by the card")
	check(rig.orbit_locked and diorama.focus_id() == "n3", "orbit locked and others faded in Focus")
	await _frames()
	check(w.card_edit_button.size.x >= 48 and w.card_edit_button.size.y >= 48, "pencil is at least 48 dp")
	w.on_world_tapped("n3")
	check(w.state == w.State.FOCUS, "single tap on the focused object stays in Focus")

	# Exit by empty tap: label gone, previous framing back
	w.on_world_tapped("")
	check(w.state == w.State.BROWSE and not w.card.visible and w.pills.visible, "empty tap leaves Focus and hides the card")
	check(w.help_button.visible and w.help_button.position.x > 700 and w.help_button.position.y < 20, "Help stays top right in Browse")
	await _frames()
	check(not w.card.visible, "card stays hidden after exit")
	check(_view_matches(rig.current_view(), home_view) and not rig.orbit_locked and diorama.focus_id() == "", "exit restores the previous framing")

	w.on_world_double_tapped("n3")
	w.on_world_double_tapped("n3")
	check(w.state == w.State.BROWSE and not w.card.visible, "double tap again leaves Focus")
	w.on_world_double_tapped("n3")
	w.exit_button.pressed.emit()
	check(w.state == w.State.BROWSE and w.menu == null, "< button leaves Focus without opening the menu")

	# Unknown object
	w.on_world_double_tapped("n4")
	check(w.card_title.text == "Not named yet" and w.card_tag == null, "unknown object: no invented label or category")
	check(w.card_name_button != null and w.card_name_button.text == Loc.t("world.name_it"), "unknown object offers Name it")
	w.card_name_button.pressed.emit()
	check(w.edit_layer != null and not w.card.visible and _lab.app.service.get_node("n4").get("label") == null, "Name it opens the editor and names nothing by itself")
	w.handle_back()
	_lab.app.service.rename_node("n4", "my word")
	check(w.card_title.text == "my word" and w.card_name_button == null, "card updates to the user's own words")

	# Back navigation, one level at a time
	w = await _fresh_world(true)
	w.on_world_double_tapped("n3")
	w.open_edit()
	check(w.edit_layer != null and not w.card.visible, "pencil opens the edit panel")
	_lab.request_back()
	check(w.edit_layer == null and w.state == w.State.FOCUS and w.card.visible, "back: edit panel -> Focus")
	_lab.request_back()
	check(w.state == w.State.BROWSE, "back: Focus -> Browse")
	_lab.request_back()
	check(w.menu != null, "back in Browse opens the Exit sheet")
	check(w.menu_buttons.size() == 5 and w.menu_buttons[0].text.begins_with(Loc.t("menu.help")), "Exit sheet has five entries, Help first")
	await _frames()
	var small := 0
	for b2: Button in w.menu_buttons:
		if b2.size.x < 48 or b2.size.y < 48:
			small += 1
	check(small == 0, "Exit sheet targets are at least 48 dp")
	_lab.request_back()
	check(w.menu == null and _lab.current_id == "world", "back closes the Exit sheet")
	w.open_menu()
	w.menu_buttons[1].pressed.emit()
	await _frames()
	check(_lab.current_id == "world_list", "Exit sheet opens List view")
	_lab.request_back()
	await _frames()
	check(_lab.current_id == "world" and _lab.current.state == _lab.current.State.BROWSE, "back from List view returns to Browse")

	# Help straight from Focus, and back again
	w = _lab.current
	w.on_world_double_tapped("n3")
	w.help_button.pressed.emit()
	await _frames()
	check(_lab.current_id == "safety", "Help opens in one tap from Focus")
	_lab.request_back()
	await _frames()
	check(_lab.current_id == "world", "back from Help returns to the world")
	_lab.current.exit_focus()

	# Editing in Focus
	w = _lab.current
	w.on_world_double_tapped("n3")
	_lab.app.service.set_node_hidden("n3", true)
	check(w.state == w.State.BROWSE and not w.card.visible, "hiding the focused object leaves Focus")

	# Explore availability
	w = await _fresh_world(true)
	check(w.explore_button.theme_type_variation == "PillGrey", "Explore available with a confirmed concern")
	for id: String in ["n1", "n2", "n3", "n4"]:
		_lab.app.service.remove_node(id)
	check(w.explore_button.theme_type_variation == "PillOff", "Explore greyed without a confirmed concern")
	w.explore_button.pressed.emit()
	await _frames()
	check(_lab.current_id == "world" and w.toast.visible and w.toast_label.text == Loc.t("world.explore_off"), "greyed Explore explains instead of navigating")

	# Motion allowed: tweened, ends on the same framing
	w = await _fresh_world(false)
	await create_timer(0.8).timeout
	var before := rig.current_view()
	w.on_world_tapped("n3")
	check(diorama.is_pulsing(), "with motion, highlight pulses")
	w.on_world_double_tapped("n3")
	check(rig.is_tweening() and not is_equal_approx(rig.distance, diorama.focus_view("n3").dist), "with motion, Focus is a tween")
	await create_timer(0.6).timeout
	check(is_equal_approx(rig.distance, diorama.focus_view("n3").dist), "tween reaches the close-up")
	w.exit_focus()
	await create_timer(0.6).timeout
	check(_view_matches(rig.current_view(), before), "tween returns to the previous framing")

	# Double-tap detection
	var counts := [0, 0]
	var on_tap := func(_p: Vector2) -> void: counts[0] += 1
	var on_double := func(_p: Vector2) -> void: counts[1] += 1
	rig.tapped.connect(on_tap)
	rig.double_tapped.connect(on_double)
	rig.forget_tap()
	rig.register_tap(Vector2(5, 5), 1000)
	rig.register_tap(Vector2(8, 5), 1200)
	rig.register_tap(Vector2(8, 5), 2000)
	rig.register_tap(Vector2(200, 5), 2100)
	check(counts[0] == 3 and counts[1] == 1, "double tap needs two taps close in time and place")

	await _express_screen()
	await _decor()
	await _music_box()
	await _start_screen()
	await _tell_and_show_as()

	_lab.queue_free()
	await _frames()


func _pressed_keys(buttons: Dictionary) -> Array:
	return buttons.keys().filter(func(k: String) -> bool: return (buttons[k] as Button).button_pressed)


## Canvas pixel position of a normalized point.
func _at(e: Control, x: float, y: float) -> Vector2:
	return Vector2(x, y) * e.canvas.size


func _swipe(e: Control, pts: Array) -> void:
	e.canvas.press(_at(e, pts[0].x, pts[0].y))
	for i in range(1, pts.size()):
		e.canvas.drag(_at(e, pts[i].x, pts[i].y))
	e.canvas.release()


func _express_screen() -> void:
	root.size = Vector2i(780, 360)  # the headless window is square; check the phone shape
	_lab.app.reset_demo()
	_lab.go("home")
	_lab.go("express", {"mode": "draw"})
	await _frames()
	var e: Control = _lab.current
	var model: CanvasBuffer = _lab.app.canvas
	var screen := Rect2(Vector2.ZERO, Vector2(780, 360))
	var c: Rect2 = e.canvas.get_global_rect()
	check(c.position == Vector2(24, 24) and c.size.x >= 680 and c.size.y >= 310, "canvas fills the screen with 24 px margins (%s)" % str(c))
	var back: Rect2 = e.back_corner.get_global_rect()
	var helpr: Rect2 = e.help_corner.get_global_rect()
	check(back.position.y < 12 and back.size == Vector2(48, 48) and helpr.size == back.size and helpr.position.x == back.position.x and helpr.position.y >= back.end.y, "rail starts with a round Back, Help directly below")

	var buttons: Array = e.tool_buttons.values() + [e.back_corner, e.colour_button, e.width_button, e.undo_button, e.redo_button, e.clear_button, e.help_corner, e.next_button, e.skip_button]
	var bad: Array[String] = []
	for i in buttons.size():
		var b: Button = buttons[i]
		var r := b.get_global_rect()
		if r.size.x < 48 or r.size.y < 48 or not screen.encloses(r):
			bad.append("size/offscreen " + b.tooltip_text + " " + str(r))
		for j in range(i + 1, buttons.size()):
			if r.grow(-0.5).intersects((buttons[j] as Button).get_global_rect()):
				bad.append("overlap %s / %s" % [b.tooltip_text, (buttons[j] as Button).tooltip_text])
	check(bad.is_empty(), "all controls are 48 dp, on screen and apart " + str(bad))
	var intruders: Array[String] = []
	for b0: Button in buttons:
		if b0.get_global_rect().intersects(c.grow(-1.0)) and not (e.history_bar.is_ancestor_of(b0) or e.next_row.is_ancestor_of(b0)):
			intruders.append(b0.tooltip_text)
	check(intruders.is_empty(), "only the history bar and Skip / Next sit in the canvas " + str(intruders))
	var unnamed := 0
	for b2: Button in e.tool_buttons.values() + [e.colour_button, e.width_button, e.undo_button, e.redo_button, e.clear_button, e.move_button, e.group_button, e.ungroup_button, e.delete_button]:
		if b2.tooltip_text == "" or b2.text != "":
			unnamed += 1
	check(unnamed == 0, "tools are icon-only with accessible names")
	check(e.next_button.disabled and e.undo_button.disabled and e.redo_button.disabled, "nothing drawn: Next, Undo, Redo disabled")
	check(_pressed_keys(e.tool_buttons) == ["pen"], "pen starts highlighted, alone")

	_swipe(e, [Vector2(0.2, 0.3), Vector2(0.25, 0.4)])
	_swipe(e, [Vector2(0.6, 0.5), Vector2(0.65, 0.6)])
	check(model.strokes.size() == 2 and not e.next_button.disabled and not e.undo_button.disabled, "drawing enables Next and Undo")

	# Colour and width
	e.colour_button.pressed.emit()
	check(e.popovers.colour.visible and e.colour_dots.size() == 8, "colour opens a row of eight dots")
	await _frames()
	check(screen.encloses(e.popovers.colour.get_global_rect()) and e.colour_dots[0].size.x >= 48, "colour row fits, dots are 48 dp")
	e.colour_dots[3].pressed.emit()
	check(e.colour_button.colour == Color.html("#2F7A4F") and e.canvas.ink == e.colour_button.colour and e.colour_dots[3].ringed and not e.colour_dots[0].ringed, "swatch shows the current colour, selected dot ringed")
	e.width_button.pressed.emit()
	await _frames()
	check(screen.encloses(e.popovers.width.get_global_rect()) and not e.popovers.width.get_global_rect().intersects(e.history_bar.get_global_rect()), "width popover opens above the history bar")
	e.width_slider.value = 0.0215
	check(is_equal_approx(e.canvas.width, 0.0215) and e.width_preview.colour == e.canvas.ink, "slider sets width continuously, preview follows")

	# Shapes
	e.tool_buttons.stamp.pressed.emit()
	check(e.popovers.shapes.visible and e.shape_buttons.keys() == ["star", "rectangle", "circle"] and (e.shape_buttons.star as Button).is_visible_in_tree(), "Shapes tab has star, rectangle, circle")
	check(not (e.symbol_buttons.rock as Button).is_visible_in_tree(), "symbols wait behind their own tab")
	check(_pressed_keys(e.tool_buttons) == ["stamp"], "only the tool in use is highlighted")
	e.stamp_tabs.symbols.pressed.emit()
	await _frames()
	check(_pressed_keys(e.stamp_tabs) == ["symbols"], "only the open tab is highlighted")
	check(e.symbol_buttons.keys() == CanvasBuffer.SYMBOLS and e.symbol_buttons.size() == 12, "Symbols tab has the twelve agent.md symbols")
	var off := 0
	for sb: Button in e.symbol_buttons.values():
		if not screen.encloses(sb.get_global_rect()) or sb.size.x < 48 or sb.size.y < 48 or sb.tooltip_text == "" or sb.icon == null:
			off += 1
	check(off == 0 and screen.encloses(e.popovers.shapes.get_global_rect()), "symbol buttons are 48 dp, named and on screen")
	e.symbol_buttons.anchor.button_pressed = true
	e.symbol_buttons.anchor.pressed.emit()
	check(e.canvas.stamp_id == "anchor" and not e.popovers.shapes.visible, "choosing a symbol arms it and closes the popover")

	# Lasso
	e.tool_buttons.lasso.pressed.emit()
	check(not e.popovers.shapes.visible and not e.action_bar.visible, "picking lasso closes popovers")
	_swipe(e, [Vector2(0.1, 0.1), Vector2(0.9, 0.1), Vector2(0.9, 0.8), Vector2(0.1, 0.8)])
	await _frames()
	check(model.selection.size() == 2 and e.action_bar.visible, "loop selects strokes and shows the action bar")
	check(screen.encloses(e.action_bar.get_global_rect()) and e.move_button.size.x >= 48, "action bar is on screen, 48 dp")
	e.group_button.pressed.emit()
	check(model.groups().size() == 1 and e.group_button.disabled and not e.ungroup_button.disabled, "Group merges the selection")
	var start := model.selection_bounds().position
	e.move_button.button_pressed = true
	e.move_button.pressed.emit()
	_swipe(e, [Vector2(0.05, 0.9), Vector2(0.15, 0.9)])
	check(model.selection_bounds().position.x > start.x + 0.05 and model.selection.size() == 2, "Move drags the selection")
	e.canvas.press(_at(e, 0.95, 0.9))
	e.canvas.release()
	await _frames()
	check(model.selection.is_empty() and not e.action_bar.visible, "tapping empty canvas deselects")
	_swipe(e, [Vector2(0.1, 0.1), Vector2(0.9, 0.1), Vector2(0.9, 0.8), Vector2(0.1, 0.8)])
	e.tool_buttons.pen.pressed.emit()
	check(model.selection.is_empty(), "picking another tool deselects")

	# Clear asks first
	e.clear_button.pressed.emit()
	check(e.confirm_sheet.visible and model.strokes.size() == 2, "clear asks before removing anything")
	e.keep_button.pressed.emit()
	check(not e.confirm_sheet.visible and model.strokes.size() == 2, "Keep leaves the drawing")
	e.clear_button.pressed.emit()
	_lab.request_back()
	check(not e.confirm_sheet.visible and _lab.current_id == "express", "back closes the confirmation first")

	# Clarify receives the lasso group exactly
	e.next_button.pressed.emit()
	await _frames()
	check(_lab.current_id == "clarify", "Next goes to Clarify")
	check((model.group_payload(_lab.app.clarify_group).strokes as Array).size() == 2, "Clarify gets the lasso group exactly")
	check(is_equal_approx(model.aspect, c.size.y / c.size.x), "read-only preview keeps the drawing's shape")
	_lab.request_back()
	await _frames()
	e = _lab.current
	e.clear_button.pressed.emit()
	e.confirm_clear_button.pressed.emit()
	check(model.strokes.is_empty() and e.next_button.disabled and not e.undo_button.disabled, "Clear empties the drawing and can be undone")

	await _symbols_and_lasso()
	await _drag_shapes()
	await _glow()
	await _clarify_parts()


func _symbols_and_lasso() -> void:
	_lab.app.reset_demo()
	_lab.go("home")
	_lab.go("express", {"mode": "symbols"})
	await _frames()
	var e: Control = _lab.current
	var model: CanvasBuffer = _lab.app.canvas
	check(e.popovers.shapes.visible and (e.symbol_buttons.rock as Button).is_visible_in_tree() and e.canvas.tool == "stamp", "Build with symbols opens on the Symbols tab")
	check(e.canvas.stamp_id == "", "no symbol is chosen for the user")
	var missed: Array[String] = []
	for id: String in CanvasBuffer.SYMBOLS:
		model.reset()
		e.canvas.stamp_id = id
		_swipe(e, [Vector2(0.45, 0.4), Vector2(0.55, 0.6)])
		var loop := PackedVector2Array([Vector2(0.4, 0.3), Vector2(0.6, 0.3), Vector2(0.6, 0.7), Vector2(0.4, 0.7)])
		if model.strokes.size() != 1 or model.strokes[0].stamp != id or model.strokes[0].lines(model.aspect).is_empty() or model.select_in_loop(loop) != 1:
			missed.append(id)
	check(missed.is_empty(), "every symbol can be dragged out and lassoed " + str(missed))


## A shape's drawn box in canvas pixels.
func _shape_px(e: Control, s: CanvasBuffer.Stroke) -> Rect2:
	var r := Rect2(s.lines(_lab.app.canvas.aspect)[0][0], Vector2.ZERO)
	for line: PackedVector2Array in s.lines(_lab.app.canvas.aspect):
		for p: Vector2 in line:
			r = r.expand(p)
	return Rect2(r.position * e.canvas.size, r.size * e.canvas.size)


func _drag_px(e: Control, from: Vector2, to: Vector2) -> void:
	e.canvas.press(from)
	e.canvas.drag(from.lerp(to, 0.5))
	e.canvas.drag(to)
	e.canvas.release()


func _drag_shapes() -> void:
	_lab.app.reset_demo()
	_lab.go("home")
	_lab.go("express", {"mode": "draw"})
	await _frames()
	var e: Control = _lab.current
	var model: CanvasBuffer = _lab.app.canvas
	e._set_tool("stamp")

	# Tap and tiny drag
	_drag_px(e, Vector2(300, 150), Vector2(300, 150))
	check(model.strokes.is_empty() and not model.can_undo() and e.hint.visible, "tap with a shape creates nothing and shows the hint")
	check((e.hint.get_child(0) as Label).text == "Drag to draw a shape.", "hint text")
	e.hint.visible = false
	_drag_px(e, Vector2(300, 150), Vector2(308, 156))
	check(model.strokes.is_empty() and not e.hint.visible, "tiny drag creates nothing; hint only the first time")

	# Live preview, then free rectangle / ellipse
	e.canvas.stamp_id = "rectangle"
	e.canvas.press(Vector2(100, 80))
	e.canvas.drag(Vector2(300, 120))
	check(e.canvas.shaping and model.strokes.is_empty(), "while dragging there is only a preview")
	e.canvas.release()
	var box := _shape_px(e, model.strokes[0])
	check(box.position.is_equal_approx(Vector2(100, 80)) and box.size.is_equal_approx(Vector2(200, 40)), "rectangle follows the drag box (%s)" % str(box))
	check(is_equal_approx(model.strokes[0].width, e.canvas.width) and not e.next_button.disabled, "shape uses the current line width and enables Next")
	e.canvas.stamp_id = "circle"
	_drag_px(e, Vector2(500, 260), Vector2(380, 160))
	var oval := _shape_px(e, model.strokes[1])
	check(oval.position.distance_to(Vector2(380, 160)) < 1.0 and oval.size.distance_to(Vector2(120, 100)) < 1.0, "ellipse follows a drag in any direction (%s)" % str(oval))

	# Star fits inside the drag box without stretching
	model.reset()
	e.canvas.stamp_id = "star"
	var native := CanvasBuffer.native_size("star")
	for to: Vector2 in [Vector2(400, 130), Vector2(160, 280)]:
		_drag_px(e, Vector2(100, 80), to)
		var star := _shape_px(e, model.strokes[-1])
		var drag_box := Rect2(Vector2(100, 80), to - Vector2(100, 80)).grow(0.5)
		check(drag_box.encloses(star) and absf(star.size.x / star.size.y - native.x / native.y) < 0.01 \
			and (absf(star.size.x - (to.x - 100)) < 1.0 or absf(star.size.y - (to.y - 80)) < 1.0), "star fits its drag box, undistorted (%s)" % str(star))
		e.canvas.set_tool("stamp")

	# Handles: resize, commit by pressing elsewhere, undo
	model.reset()
	e.canvas.stamp_id = "rectangle"
	_drag_px(e, Vector2(100, 80), Vector2(200, 160))
	check(e.canvas.active_shape == model.strokes[0] and e.canvas.handle_points().size() == 4, "new shape stays active with four handles")
	_drag_px(e, Vector2(200, 160), Vector2(260, 220))
	check(model.strokes.size() == 1 and _shape_px(e, model.strokes[0]).size.distance_to(Vector2(160, 140)) < 1.0, "dragging a handle resizes from the opposite corner")
	model.undo()
	check(_shape_px(e, model.strokes[0]).size.distance_to(Vector2(100, 80)) < 1.0 and e.canvas.active_shape == null, "resize is undoable")
	model.undo()
	check(model.strokes.is_empty(), "drawing a shape is undoable")
	_drag_px(e, Vector2(100, 80), Vector2(200, 160))
	e.hint.visible = false
	_drag_px(e, Vector2(400, 200), Vector2(400, 200))
	check(e.canvas.active_shape == null and model.strokes.size() == 1 and not e.hint.visible, "pressing elsewhere commits the shape")
	_drag_px(e, Vector2(300, 80), Vector2(380, 140))
	e.tool_buttons.pen.pressed.emit()
	check(e.canvas.active_shape == null and model.strokes.size() == 2, "choosing another tool commits too")


## Distance from a point to the nearest drawn path among `strokes`, in canvas pixels.
func _path_distance(e: Control, p: Vector2, strokes: Array) -> float:
	var best := INF
	for s: CanvasBuffer.Stroke in strokes:
		for line: PackedVector2Array in s.lines(_lab.app.canvas.aspect):
			for i in line.size():
				var a: Vector2 = e.canvas._px(line[i])
				var b: Vector2 = e.canvas._px(line[mini(i + 1, line.size() - 1)])
				best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


func _glow() -> void:
	_lab.app.reset_demo()
	_lab.go("home")
	_lab.go("express", {"mode": "draw"})
	await _frames()
	var e: Control = _lab.current
	var model: CanvasBuffer = _lab.app.canvas
	_swipe(e, [Vector2(0.15, 0.3), Vector2(0.3, 0.6), Vector2(0.18, 0.65), Vector2(0.32, 0.35)])  # a scribble
	_swipe(e, [Vector2(0.7, 0.3), Vector2(0.8, 0.6)])
	e.tool_buttons.lasso.pressed.emit()
	e.canvas.build_mesh()
	check(e.canvas.glow_vertices().is_empty(), "nothing selected: no decoration at all")
	_swipe(e, [Vector2(0.08, 0.15), Vector2(0.45, 0.15), Vector2(0.45, 0.85), Vector2(0.08, 0.85)])
	check(model.selection.size() == 1, "scribble selected")
	await _frames()
	check(not e.action_bar.get_global_rect().intersects(Rect2(e.canvas.position + e.canvas.selection_rect().position, e.canvas.selection_rect().size)), "action bar sits beside the selection, not on it")
	e.canvas.build_mesh()
	var verts: PackedVector2Array = e.canvas.glow_vertices()
	var half: float = e.canvas.width * e.canvas.size.x * 1.5
	var reach := maxf(half, e.canvas.width * e.canvas.size.x * 0.5 + 4.0)
	var strays := 0
	for v: Vector2 in verts:
		if _path_distance(e, v, model.selection) > reach / 0.6 + 1.0:  # mitred corners reach a little further
			strays += 1
	check(not verts.is_empty() and strays == 0, "glow hugs the selected path only (%d stray)" % strays)
	var uncovered := 0
	for p: Vector2 in model.selection[0].points:
		var px: Vector2 = e.canvas._px(p)
		var near := INF
		for v2: Vector2 in verts:
			near = minf(near, px.distance_to(v2))
		if near > reach / 0.6 + 1.0:
			uncovered += 1
	check(uncovered == 0, "glow follows the whole selected path")
	var all_near := true
	for v3: Vector2 in e.canvas._verts:  # the whole mesh: nothing is drawn away from a stroke
		if _path_distance(e, v3, model.strokes) > reach / 0.6 + 1.0:
			all_near = false
	var source: String = (e.canvas.get_script() as GDScript).source_code
	check(all_near and source.count("draw_string(") == 1 and source.contains("if s.stamp != CanvasBuffer.NOTE:
			continue") and not source.contains("draw_rect") and not Loc.has("express.part_n"), "no bounding boxes or Part labels are drawn")
	var x0: Vector2 = e.canvas.glow_vertices()[0]
	model.snapshot()
	model.move_selection(Vector2(0.1, 0.0))
	e.canvas.build_mesh()
	check(e.canvas.glow_vertices()[0].x > x0.x + 10.0, "glow moves with the selection")
	e.tool_buttons.pen.pressed.emit()
	e.canvas.build_mesh()
	check(e.canvas.glow_vertices().is_empty(), "deselecting removes the glow")


## Four strokes far apart, so each is its own part.
func _parts(model: CanvasBuffer) -> void:
	for x: float in [0.1, 0.35, 0.6, 0.85]:
		var st := CanvasBuffer.Stroke.new()
		st.points = PackedVector2Array([Vector2(x, 0.4), Vector2(x + 0.05, 0.55)])
		model.add_stroke(st)


func _tap_part(c: Control, g: int) -> void:
	var model: CanvasBuffer = _lab.app.canvas
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	for st: CanvasBuffer.Stroke in model.strokes:  # tap on one of the part's own lines
		if st.group == g:
			ev.position = c.canvas._px(st.points[0])
			break
	c.canvas._gui_input(ev)


func _clarify_parts() -> void:
	_lab.app.reset_demo()
	var model: CanvasBuffer = _lab.app.canvas
	_parts(model)
	var first: int = model.groups()[0]
	_lab.go("home")
	_lab.go("clarify", {"source": "drawing"})
	await _frames()
	check(_lab.app.clarify_group == first and _lab.current.canvas.highlight_group == first, "no lasso group: the first part is preselected")

	# Two lasso groups: the later one wins, and undoing it falls back to the earlier one
	model.select_in_loop(PackedVector2Array([Vector2(0.3, 0), Vector2(0.45, 0), Vector2(0.7, 1), Vector2(0.3, 1)]))
	model.selection.assign([model.strokes[1], model.strokes[2]])
	model.group_selection()
	var early := model.strokes[1].group
	model.selection.assign([model.strokes[0], model.strokes[3]])
	model.group_selection()
	var late := model.strokes[0].group
	check(model.last_lasso_group() == late, "last lasso group is remembered")
	model.undo()
	check(model.last_lasso_group() == early, "undone group falls back to the previous one")
	model.redo()
	model.clear_selection()
	_lab.go("clarify", {"source": "drawing"})
	await _frames()
	var c: Control = _lab.current
	check(_lab.app.clarify_group == late and c.canvas.highlight_group == late, "last lasso group is preselected, even with nothing selected")

	_tap_part(c, early)
	check(_lab.app.clarify_group == early and c.canvas.highlight_group == early, "tapping another part switches to it")
	_tap_part(c, late)
	var nodes_before: int = (_lab.app.service.get_world().nodes as Array).size()

	# Skip, then Another part?
	c.skip_button.pressed.emit()
	check(c.another_button != null and c.done_button != null and c.another_button.text == Loc.t("clarify.another_part"), "after skip: Another part? or Done")
	check((_lab.app.service.get_world().nodes as Array).size() == nodes_before, "skip adds nothing")
	c.another_button.pressed.emit()
	check(_lab.app.clarify_group == early and c.skip_button != null and c.another_button == null, "Another part? asks one question about the next open part")

	# Answer: offered nothing more once every part is dealt with
	c._on_option("feeling")
	c._commit("mine")
	check((_lab.app.service.get_world().nodes as Array).size() == nodes_before + 1, "answer adds one object")
	check(c.another_button == null and c.done_button != null, "no open part left: only Done")
	_tap_part(c, early)
	check(c.skip_button == null and c.done_button != null, "an added part is not asked twice")
	_tap_part(c, late)
	check(c.skip_button != null, "a skipped part can still be tapped and answered")
	await _frames()
	c.done_button = null
	c.skip_button.pressed.emit()
	c.done_button.pressed.emit()
	await _frames()
	check(_lab.current_id == "world", "Done leaves at any point")
	_lab.current.exit_focus()

	# Done is available with parts still open
	_lab.app.reset_demo()
	_parts(model)
	_lab.go("clarify", {"source": "drawing"})
	await _frames()
	c = _lab.current
	c.skip_button.pressed.emit()
	check(c.another_button != null and c.done_button != null, "never required to go through every part")
	var added := model.strokes[0].group
	var near := CanvasBuffer.Stroke.new()
	near.points = PackedVector2Array([Vector2(0.11, 0.42), Vector2(0.13, 0.45)])
	model.add_stroke(near)
	check(near.group != added, "new strokes do not join a part already dealt with")


# --- Music box ----------------------------------------------------------------------------

func _tap_at(d: DioramaView, pos: Vector2, at_ms: int) -> void:
	d.rig.forget_tap()
	d.rig.register_tap(pos, at_ms)


func _ui_texts(node: Node) -> String:
	var t := ""
	if node is Button or node is Label:
		t += str(node.get("text")) + "\n"
	for c: Node in node.get_children():
		t += _ui_texts(c)
	return t


func _count_class(node: Node, cls: String) -> int:
	var n := 1 if node.get_script() != null and (node.get_script() as Script).get_global_name() == cls else 0
	for c: Node in node.get_children():
		n += _count_class(c, cls)
	return n


## Starts the music box from the World screen and waits for the fade-in.
func _mb_start(mb: MusicBox) -> void:
	mb.play()
	await create_timer(0.7).timeout


func _music_box() -> void:
	check(_tune_is_looping(), "music box: tune imported with a forward loop")
	check(bool(MockMirrorService.new().get_preferences().music_box_sound), "music box: sound is on by default")
	await _fresh_world(false)
	_set_decor("light", false)
	await _frames()
	var w: Control = _lab.current  # prefs changes rebuild the screen, so take it after them
	var d: DioramaView = _lab.diorama
	var svc: MirrorService = _lab.app.service
	var p := d.decor_placer
	var mb := d.decor.music_box
	var zones := DecorPlacer.zones_for(svc.get_world().nodes)

	# One per island, seeded, near the cottage or bench, outside every clearance ring
	check(_count_class(d, "MusicBox") == 1 and mb.is_shown(), "music box: exactly one on the island")
	var spot := Vector2(mb.position.x, mb.position.z)
	var inside := 0
	for z: Dictionary in zones:
		if spot.distance_to(z.c) < float(z.clear) + DecorPlacer.MUSIC_BOX_R:
			inside += 1
	check(inside == 0, "music box: outside every object's clearance ring")
	var bench: Vector2 = (p.candidates["bench"][0] as Dictionary).p
	var cottage: Vector2 = p.scenery[0].c
	var first_free := -1
	for i in p.music_box_spots.size():
		if not p.blocked(p.music_box_spots[i], zones):
			first_free = i
			break
	check(first_free >= 0 and mb.transform == (p.music_box_spots[first_free].xf as Transform3D), "music box: takes the free spot nearest the bench / cottage (#%d, %.2f from bench, %.2f from cottage)" % [first_free, spot.distance_to(bench), spot.distance_to(cottage)])
	var empty_zones: Array[Dictionary] = []
	var home: Vector2 = p.music_box_spot(empty_zones).p
	check(minf(home.distance_to(bench), home.distance_to(cottage)) < 1.4, "music box: on an empty island it sits by the bench or cottage")
	var spots_a := p.music_box_spots.map(func(c: Dictionary) -> String: return str(c.xf))
	check(spots_a == _clone_placer(p).music_box_spots.map(func(c: Dictionary) -> String: return str(c.xf)), "music box: same seed, same spot")
	var block_first: Array[Dictionary] = zones.duplicate()
	block_first.append({"id": "x", "c": spot, "r": 0.5, "clear": 1.0})
	var moved := p.music_box_spot(block_first)
	check(moved.is_empty() or (moved.p as Vector2).distance_to(spot) > 1.0 + DecorPlacer.MUSIC_BOX_R, "music box: an object on its spot moves it to a free fallback spot or hides it")
	var overlaps := 0
	for item: Dictionary in d.decor.instance_positions():
		if item.type in ["clouds", "butterflies", "fireflies", "birds"]:
			continue
		if Vector2((item.pos as Vector3).x, (item.pos as Vector3).z).distance_to(spot) < DecorPlacer.MUSIC_BOX_R:
			overlaps += 1
	check(overlaps == 0, "music box: no other decor on its spot (%d)" % overlaps)

	# A single tap toggles play / pause: no toast, no highlight, no Focus
	var cam := d.rig.camera
	var pt := cam.unproject_position(mb.pick_center())
	check(d.pick(pt) == MusicBox.PICK_ID, "music box: tappable")
	_tap_at(d, pt, 100000)
	check(mb.playing and mb.audio_active() and mb.gain() < 0.5, "music box: tap starts it, fading in")
	check(not w.toast.visible and d.highlighted_id() == "" and d.focus_id() == "" and w.state == w.State.BROWSE, "music box: no toast, highlight or Focus")
	await create_timer(0.7).timeout
	check(is_equal_approx(mb.gain(), 1.0), "music box: full volume after ~0.5 s")
	var a0 := mb.spin_angle()
	var bob0 := mb.horse_offsets()
	await create_timer(0.2).timeout
	var bobbing := false
	for i in 4:
		if absf(mb.horse_offsets()[i] - bob0[i]) > 0.0001:
			bobbing = true
	check(not is_equal_approx(mb.spin_angle(), a0) and bobbing, "music box: playing spins and bobs the horses (%.3f -> %.3f, reduced %s, %s)" % [a0, mb.spin_angle(), mb.reduced_motion, str(mb.horse_offsets())])
	_tap_at(d, pt, 200000)
	check(not mb.playing and mb.audio_active(), "music box: second tap pauses, fading out")
	await create_timer(0.7).timeout
	check(not mb.audio_active() and mb.gain() == 0.0, "music box: silent after the fade")
	var a1 := mb.spin_angle()
	await create_timer(0.2).timeout
	check(is_equal_approx(mb.spin_angle(), a1), "music box: paused means still")
	_tap_at(d, pt, 300000)
	d.rig.register_tap(pt, 300150)  # quick second tap = double tap
	check(mb.playing and d.focus_id() == "" and w.state == w.State.BROWSE, "music box: a double tap toggles once and never opens Focus")
	mb.stop(true)

	# Reduced motion: sound only
	_lab.app.set_pref("reduced_motion", true)
	await _mb_start(mb)
	var a2 := mb.spin_angle()
	await create_timer(0.2).timeout
	var rest := mb.horse_offsets().all(func(y: float) -> bool: return y == 0.0)
	check(mb.audio_active() and is_equal_approx(mb.spin_angle(), a2) and rest and not mb.motion_active(), "music box: reduced motion plays sound without spin or bob")
	mb.stop(true)
	_lab.app.set_pref("reduced_motion", false)

	# Sound setting
	_lab.app.set_pref("music_box_sound", false)
	await _mb_start(mb)
	check(mb.playing and not mb.audio_active() and mb.motion_active(), "music box: sound off still turns, silently")
	_lab.app.set_pref("music_box_sound", true)
	await create_timer(0.1).timeout
	check(mb.audio_active(), "music box: turning sound back on while playing resumes the tune")
	mb.stop(true)

	# Every auto-stop path
	await _mb_start(mb)
	_lab.go("home")
	check(not mb.playing, "music box: stops on leaving World")
	await create_timer(0.7).timeout
	check(not mb.audio_active(), "music box: leaving World fades to silence")
	_lab.go("world")
	await _frames()
	w = _lab.current
	await _mb_start(mb)
	w.draw_button.pressed.emit()
	await _frames()
	check(_lab.current_id == "express" and not mb.playing, "music box: stops on entering Draw")
	_lab.go("world")
	await _frames()
	w = _lab.current
	await _mb_start(mb)
	w.explore_button.pressed.emit()
	await _frames()
	check(_lab.current_id == "explore_intro" and not mb.playing, "music box: stops on entering Explore (%s)" % _lab.current_id)
	_lab.go("world")
	await _frames()
	w = _lab.current
	await _mb_start(mb)
	w.open_menu()
	check(not mb.playing, "music box: stops when the Exit sheet opens")
	w.close_menu()
	await _mb_start(mb)
	mb.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(not mb.playing and not mb.audio_active(), "music box: stops at once when the app is backgrounded")
	await _mb_start(mb)
	_set_decor("none", false)
	check(not mb.is_shown() and not mb.playing and not mb.audio_active(), "music box: Decorations None hides and silences it")
	_set_decor("light", false)

	# Not a user object: not in the world data, the List view or prefs beyond its sound switch
	var world_text := JSON.stringify(svc.get_world())
	check(world_text.findn("music") < 0 and world_text.findn("carousel") < 0, "music box: not in saved world data")
	_lab.go("world_list")
	await _frames()
	var list_text := _ui_texts(_lab.current)
	check(list_text.findn("music") < 0 and list_text.findn("carousel") < 0, "music box: not in the List view")
	_lab.go("settings")
	await _frames()
	check(_ui_texts(_lab.current).contains(Loc.t("settings.music_box_sound")), "music box: Settings has the sound switch")
	_lab.go("world")
	await _frames()

	# Budget
	var tris := mb.triangle_count()
	check(tris >= 1000 and tris <= 1800 and mb.draw_calls() == 2, "music box: %d triangles, %d draw calls" % [tris, mb.draw_calls()])
	var with_mb := _scene_budget(d, d.story)
	mb.visible = false
	var without_mb := _scene_budget(d, d.story)
	mb.visible = true
	check(with_mb.y - without_mb.y == 2 and with_mb.x - without_mb.x == tris, "music box: measured in the scene, +%d triangles, +%d draw calls" % [with_mb.x - without_mb.x, with_mb.y - without_mb.y])
	_set_decor("cozy", true)
	var heavy := _scene_budget(d, d.story)
	check(heavy.x <= 30000 and heavy.y <= 60, "music box: world within budget at Cozy + local (%d triangles, %d 3D draw calls)" % [heavy.x, heavy.y])
	_set_decor("light", false)


func _tune_is_looping() -> bool:
	var st := MusicBox.TUNE as AudioStreamWAV
	return st != null and st.loop_mode == AudioStreamWAV.LOOP_FORWARD


# --- Decor props ----------------------------------------------------------------------------

func _set_decor(level: String, local: bool, low: bool = false) -> void:
	_lab.app.set_pref("decorations", level)
	_lab.app.set_pref("local_set", local)
	_lab.app.set_pref("low_graphics", low)


func _clone_placer(p: DecorPlacer, seed_override: int = -1) -> DecorPlacer:
	var q := DecorPlacer.new()
	q.world_seed = p.world_seed if seed_override < 0 else seed_override
	q.outline = p.outline.duplicate()
	q.path = p.path.duplicate()
	q.pond_center = p.pond_center
	q.pond_radius = p.pond_radius
	q.scenery = p.scenery.duplicate()
	q.tree_bases = p.tree_bases.duplicate()
	q.leaf_trees = p.leaf_trees.duplicate()
	q.generate()
	return q


func _layout_keys(sel: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for t: String in DecorShapes.TYPES:
		for c: Dictionary in sel.get(t, []):
			out.append("%s %s" % [t, str(c.xf)])
	return out


func _total(sel: Dictionary, types: Array = DecorShapes.TYPES) -> int:
	var n := 0
	for t: String in types:
		n += (sel.get(t, []) as Array).size()
	return n


func _count_buttons(node: Node) -> int:
	var n := 1 if node is Button else 0
	for c: Node in node.get_children():
		n += _count_buttons(c)
	return n


## Triangles and draw calls of what the 3D world view renders (story stage excluded).
func _scene_budget(node: Node, skip: Node) -> Vector2i:
	var out := Vector2i.ZERO
	if node == skip:
		return out
	if node is MeshInstance3D and (node as MeshInstance3D).is_visible_in_tree() and (node as MeshInstance3D).mesh != null:
		var m := (node as MeshInstance3D).mesh
		for s in m.get_surface_count():
			out += Vector2i((m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3, 1)
	elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).is_visible_in_tree():
		var mm := (node as MultiMeshInstance3D).multimesh
		var count := mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count
		if count > 0 and mm.mesh != null:
			for s2 in mm.mesh.get_surface_count():
				out += Vector2i((mm.mesh.surface_get_arrays(s2)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3 * count, 1)
	for c: Node in node.get_children():
		out += _scene_budget(c, skip)
	return out


func _decor() -> void:
	check(bool(MockMirrorService.new().get_preferences().decorations == "light") and not bool(MockMirrorService.new().get_preferences().local_set), "decor: default is Light, local set off")
	await _fresh_world(true)
	var d: DioramaView = _lab.diorama
	var svc: MirrorService = _lab.app.service
	var p := d.decor_placer
	var zones := DecorPlacer.zones_for(svc.get_world().nodes)
	var empty: Array[Dictionary] = []

	# Deterministic placement
	var full := p.select("cozy", true, false, zones)
	check(not _layout_keys(full).is_empty() and _layout_keys(_clone_placer(p).select("cozy", true, false, zones)) == _layout_keys(full), "decor: same seed gives the same layout")
	check(_layout_keys(_clone_placer(p, 43).select("cozy", true, false, empty)) != _layout_keys(p.select("cozy", true, false, empty)), "decor: another seed gives another layout")

	# Adding an object only removes decor in its clearance; nothing else moves
	var extra: Array[Dictionary] = zones.duplicate()
	var new_zone := {"id": "new", "c": Vector2(0.2, 0.9), "r": 0.5, "clear": 1.0}
	extra.append(new_zone)
	var before := _layout_keys(full)
	var after_sel := p.select("cozy", true, false, extra)
	var after := _layout_keys(after_sel)
	var appeared := after.filter(func(k: String) -> bool: return not before.has(k))
	var wrongly_removed := 0
	for t: String in DecorShapes.TYPES:
		for c: Dictionary in full[t]:
			if not after.has("%s %s" % [t, str(c.xf)]) and not p.blocked(c, [new_zone] as Array[Dictionary]):
				wrongly_removed += 1
	check(appeared.is_empty() and wrongly_removed == 0 and after.size() < before.size(), "decor: a new object removes only overlapping decor (%d -> %d)" % [before.size(), after.size()])
	check(_layout_keys(p.select("cozy", true, false, zones)) == before, "decor: moving the object away restores the same decor")

	# Through the real service: add then remove an object
	_set_decor("cozy", true)
	var shown_before := _layout_keys(d.decor.shown())
	var made := svc.create_node_from_clarification({"source": "drawing", "choice": "custom", "words": "test"})
	svc.move_node(str(made.node.id), [0.2, 0, 0.9])
	var shown_after := _layout_keys(d.decor.shown())
	check(shown_after.filter(func(k: String) -> bool: return not shown_before.has(k)).is_empty(), "decor: adding a user object never reshuffles decor")
	svc.remove_node(str(made.node.id))
	check(_layout_keys(d.decor.shown()) == shown_before, "decor: removing it brings the same decor back")

	# Clear ring around every object, walkable path
	var near_obj := 0
	var on_path := 0
	for item: Dictionary in d.decor.instance_positions():
		var t2: String = item.type
		if t2 in ["clouds", "waterfall", "birds"]:
			continue
		var p2 := Vector2((item.pos as Vector3).x, (item.pos as Vector3).z)
		for z: Dictionary in zones:
			if p2.distance_to(z.c) < float(z.clear):
				near_obj += 1
		if not (t2 in ["stepping_stones", "lily_pads", "butterflies", "fireflies"]) and p.path_distance(p2) < DecorPlacer.PATH_HALF:
			on_path += 1
	check(near_obj == 0, "decor: clear ring around every user object (%d inside)" % near_obj)
	check(on_path == 0, "decor: the path stays walkable (%d on it)" % on_path)

	# Taps pass through decor to user objects
	var cam := d.rig.camera
	var odd := 0
	var probed := 0
	for item2: Dictionary in d.decor.instance_positions():
		var wp: Vector3 = (item2.pos as Vector3) + Vector3(0, 0.08, 0)
		if item2.type in ["clouds", "birds"] or cam.is_position_behind(wp):
			continue
		probed += 1
		var hit := d.pick(cam.unproject_position(wp))
		if not (hit == "" or not svc.get_node(hit).is_empty() or hit in ["decor:cottage", "decor:pond", MusicBox.PICK_ID]):
			odd += 1
	check(probed > 5 and odd == 0, "decor: taps on decor never select decor (%d probed)" % probed)
	var missed := 0
	for nid: String in ["n2", "n3", "n4"]:
		if d.pick(cam.unproject_position(d.node_screen_center(nid))) != nid:
			missed += 1
	check(missed == 0, "decor: user objects stay tappable with Cozy + local set")

	# Not in List view or Focus labels; never driven by content
	check(_count_visible(d, "Label3D") == 0, "decor: no 3D labels")
	var keys_cozy := _layout_keys(d.decor.shown())
	svc.rename_node("n3", "a different word")
	svc.set_node_category("n3", "feeling")
	_lab.app.set_pref("hide_intense", true)
	check(_layout_keys(d.decor.shown()) == keys_cozy, "decor: unchanged by labels, categories or hiding intense visuals")
	_lab.app.set_pref("hide_intense", false)
	_lab.go("world_list")
	await _frames()
	var list_cozy := _count_buttons(_lab.current)
	_set_decor("none", false)
	_lab.go("world_list")
	await _frames()
	check(_count_buttons(_lab.current) == list_cozy, "decor: List view is the same with or without decor")
	_lab.go("world")
	await _frames()

	# Settings levels
	_set_decor("none", false)
	check(d.decor.draw_calls() == 0 and d.decor.triangle_count() == 0, "decor: None adds nothing")
	var n_none := _total(d.decor.shown())
	_set_decor("light", false)
	var light_keys := _layout_keys(d.decor.shown())
	var light_local := DecorShapes.LOCAL_TYPES.filter(func(t: String) -> bool: return d.decor.type_visible(t))
	_set_decor("cozy", false)
	var cozy_keys := _layout_keys(d.decor.shown())
	check(n_none == 0 and light_keys.size() > 0 and cozy_keys.size() > light_keys.size() and light_keys.filter(func(k: String) -> bool: return not cozy_keys.has(k)).is_empty(), "decor: None < Light < Cozy, Light is a subset of Cozy (%d / %d)" % [light_keys.size(), cozy_keys.size()])
	_set_decor("light", true)
	var with_local := _layout_keys(d.decor.shown())
	var local_shown := DecorShapes.LOCAL_TYPES.filter(func(t: String) -> bool: return d.decor.type_visible(t))
	check(light_local.is_empty() and not local_shown.is_empty() and light_keys.filter(func(k: String) -> bool: return not with_local.has(k)).is_empty(), "decor: Local set only adds its own props " + str(local_shown))
	_set_decor("cozy", true)
	var hi := d.decor.shown().duplicate()
	var hi_motion := d.decor.motion_active()
	_set_decor("cozy", true, true)
	var lo := d.decor.shown()
	var scattered: Array = ["flowers", "grass", "bushes", "hibiscus", "frangipani", "banana", "reeds", "mushrooms"]
	var life: Array = ["butterflies", "birds", "clouds"]
	var life_halved := _total(lo, life) > 0 and _total(lo, life) <= ceili(_total(hi, life) * 0.6)
	check(_total(lo, scattered) <= ceili(_total(hi, scattered) * 0.6) and _total(lo, scattered) > 0 and life_halved, "decor: low graphics halves density (%d -> %d) and life (%d -> %d)" % [_total(hi, scattered), _total(lo, scattered), _total(hi, life), _total(lo, life)])
	check(d.decor.instance_count("birds") <= DecorPlacer.MAX_BIRDS / 2 and d.decor.instance_count("clouds") <= DecorPlacer.MAX_CLOUDS / 2, "decor: low graphics caps birds and clouds at half")
	_set_decor("cozy", true, false)
	check(not hi_motion, "decor: reduced motion keeps decor still")
	_lab.app.set_pref("reduced_motion", false)
	check(d.decor.motion_active(), "decor: motion allowed animates life")
	_lab.app.set_pref("reduced_motion", true)
	d.set_focus("n3")
	check(not d.decor.type_visible("clouds") and not d.decor.type_visible("butterflies"), "decor: Focus hides floating and moving decor")
	d.set_focus("")
	check(d.decor.instance_count("fireflies") == 0, "decor: no fireflies in daytime Variant D")
	_lab.set_variant("a")
	var ff := d.decor.instance_count("fireflies")
	check(ff > 0 and ff <= DecorPlacer.MAX_FIREFLIES, "decor: dusk fireflies, capped (%d)" % ff)

	# Budget at the heaviest setting (Variant A: stars + fireflies; Cozy + local set)
	_lab.go("world")
	await _frames()
	var budget := _scene_budget(d, d.story)
	check(budget.x <= 30000 and budget.y <= 60, "decor: world within budget at Cozy + local (%d triangles, %d 3D draw calls)" % [budget.x, budget.y])
	_lab.set_variant("d")

	# Settings screen controls
	_set_decor("light", false)
	_lab.go("settings")
	await _frames()
	var s: Control = _lab.current
	var small := 0
	for b: Node in s.decor_buttons:
		if (b as Button).size.x < 48 or (b as Button).size.y < 48:
			small += 1
	check(s.decor_buttons.size() == 3 and (s.decor_buttons[1] as Button).text.begins_with("✓") and small == 0, "decor: Settings offers None / Light / Cozy, current one ticked, 48 dp " + str(s.decor_buttons.map(func(x: Button) -> String: return "%s %s" % [x.text, str(x.size)])))
	(s.decor_buttons[2] as Button).pressed.emit()
	check(_lab.app.decorations == "cozy" and str(svc.get_preferences().decorations) == "cozy" and d.decor.level == "cozy", "decor: choosing Cozy applies it")
	_set_decor("light", false)


# --- Drawings become world objects (agent.md 4-6) -------------------------------------------

func _tris(asset: String, group: Dictionary = {}, color: Color = Color("#B8B4C8"), chosen: bool = false) -> Dictionary:
	var r := ObjectShapes.build(asset, group, color, chosen, 7)
	return {"tris": (r.builder as MeshBuilder).triangle_count(), "palette": r.palette, "builder": r.builder}


func _stroke(pts: Array, color: String, width: float = 0.012) -> Dictionary:
	return {"points": pts, "color": color, "width": width, "stamp": "", "size": [0, 0], "text": "", "picked": false}


func _lum(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114


func _objects() -> void:
	# Scribble -> sculpture in its own colours
	var zig: Array = []
	for i in 30:
		zig.append([0.2 + i * 0.015, 0.4 + (0.08 if i % 2 == 0 else -0.08)])
	var wave: Array = []
	for i in 25:
		wave.append([0.25 + i * 0.012, 0.6 + sin(i * 0.6) * 0.05])
	var scribble := {"id": "gs", "aspect": 0.46, "strokes": [_stroke(zig, "#E07A5F", 0.02), _stroke(wave, "#3D5A80")]}
	check(ObjectShapes.asset_for_group(scribble) == "sculpture", "objects: pen strokes default to a drawing sculpture")
	var sc := _tris("sculpture", scribble)
	var keys: Array = (sc.palette as Dictionary).keys()
	check(keys.has("p" + Color("#E07A5F").to_html(false)) and keys.has("p" + Color("#3D5A80").to_html(false)), "objects: sculpture keeps each stroke's own colour")
	check(sc.tris > 0 and sc.tris <= ObjectShapes.MAX_SCULPTURE_TRIS, "objects: scribble sculpture within %d tris (%d)" % [ObjectShapes.MAX_SCULPTURE_TRIS, sc.tris])
	check(not keys.has("p" + Color("#E07A5F").darkened(0.22).to_html(false)), "objects: open strokes are tubes (no extruded rim)")
	# Size is normalised: a tiny and a huge copy of the same drawing come out the same height
	var tiny: Array = zig.map(func(p: Array) -> Array: return [0.5 + (float(p[0]) - 0.5) * 0.1, 0.5 + (float(p[1]) - 0.5) * 0.1])
	var h_big := (sc.builder as MeshBuilder).build().get_aabb().size
	var h_small := (_tris("sculpture", {"strokes": [_stroke(tiny, "#E07A5F", 0.02), _stroke(wave.map(func(p: Array) -> Array: return [0.5 + (float(p[0]) - 0.5) * 0.1, 0.5 + (float(p[1]) - 0.5) * 0.1]), "#3D5A80")]}).builder as MeshBuilder).build().get_aabb().size
	check(absf(maxf(h_big.x, h_big.y) - maxf(h_small.x, h_small.y)) < 0.08, "objects: every sculpture normalised to the default size (%s vs %s)" % [str(h_big), str(h_small)])
	# Dense drawing still within budget
	var many: Array = []
	for k in 12:
		var line: Array = []
		for i in 120:
			line.append([0.05 + i * 0.0075, 0.1 + k * 0.07 + sin(i * 0.9 + k) * 0.03])
		many.append(_stroke(line, "#81B29A"))
	var dense := _tris("sculpture", {"strokes": many})
	check(dense.tris <= ObjectShapes.MAX_SCULPTURE_TRIS, "objects: a dense drawing is simplified to the budget (%d tris)" % dense.tris)
	# Closed loop -> extruded solid with a darker rim
	var loop: Array = []
	for i in 25:
		var a := TAU * float(i) / 24.0
		loop.append([0.5 + cos(a) * 0.2, 0.5 + sin(a) * 0.3])
	var solid := _tris("sculpture", {"strokes": [_stroke(loop, "#81B29A")]})
	check((solid.palette as Dictionary).has("p" + Color("#81B29A").darkened(0.22).to_html(false)) and solid.tris <= ObjectShapes.MAX_SCULPTURE_TRIS, "objects: a closed loop becomes an extruded solid with a darker rim (%d tris)" % solid.tris)
	# Star shape -> 3D star in the picked colour
	var star := {"strokes": [{"points": [[0.5, 0.5]], "color": "#F2CC8F", "width": 0.01, "stamp": "star", "size": [0.2, 0.2], "text": "", "picked": true}]}
	check(ObjectShapes.asset_for_group(star) == "shape:star", "objects: a placed star stays a star")
	var st := _tris("shape:star", star, Color("#F2CC8F"), true)
	check(st.tris > 0 and st.tris <= ObjectShapes.MAX_ASSET_TRIS and (st.palette as Dictionary).has("p" + ObjectShapes.safe(Color("#F2CC8F")).to_html(false)), "objects: star extruded in the chosen colour (%d tris)" % st.tris)
	for sh: String in ["rectangle", "circle"]:
		var r := _tris("shape:" + sh)
		check(r.tris > 0 and r.tris <= ObjectShapes.MAX_ASSET_TRIS, "objects: shape %s extruded (%d tris)" % [sh, r.tris])
	# Every symbol: distinct, within budget, neutral pastel by default
	var sigs: Dictionary = {}
	var report: Array[String] = []
	var over := 0
	var dark := 0
	for sid: String in ObjectShapes.SYMBOLS:
		var r2 := _tris("symbol:" + sid)
		var aabb := (r2.builder as MeshBuilder).build().get_aabb()
		sigs["%d|%s" % [r2.tris, str(aabb.size.snapped(Vector3.ONE * 0.01))]] = sid
		report.append("%s %d" % [sid, r2.tris])
		if r2.tris <= 0 or r2.tris > ObjectShapes.MAX_ASSET_TRIS:
			over += 1
		var mean := 0.0
		for c: Color in (r2.palette as Dictionary).values():
			mean += _lum(c)
		if mean / float((r2.palette as Dictionary).size()) < 0.55:
			dark += 1
	check(sigs.size() == ObjectShapes.SYMBOLS.size() and over == 0, "objects: 12 distinct symbol assets within %d tris (%s)" % [ObjectShapes.MAX_ASSET_TRIS, ", ".join(report)])
	check(dark == 0, "objects: symbols default to light neutral pastels (%d dark)" % dark)
	# No dark default anywhere; the cloud is light even with a dark picked colour
	var cloud_min := 1.0
	for c2: Color in (_tris("symbol:cloud", {}, Color("#1F2240"), true).palette as Dictionary).values():
		cloud_min = minf(cloud_min, _lum(c2))
	check(cloud_min > 0.6, "objects: the cloud is never dark (min luminance %.2f)" % cloud_min)
	var unknown := _tris("sculpture", {"strokes": []})
	var mean2 := 0.0
	for c3: Color in (unknown.palette as Dictionary).values():
		mean2 += _lum(c3)
	check(unknown.tris > 0 and mean2 / float((unknown.palette as Dictionary).size()) > 0.6, "objects: an empty or unknown drawing falls back to a light pastel mark, not a dark cloud")
	check(ObjectShapes.normalise_asset("abstract_mark") == "mark" and ObjectShapes.normalise_asset("rock") == "symbol:rock" and ObjectShapes.normalise_asset("nonsense") == "mark", "objects: old asset ids map to the new ones")
	var mk := _tris("mark")
	var sp := _tris("signpost")
	check(mk.tris > 0 and mk.tris <= ObjectShapes.MAX_ASSET_TRIS and sp.tris > 0 and sp.tris <= ObjectShapes.MAX_ASSET_TRIS, "objects: simple mark and signpost within budget")
	# Show it as: switching and restoring "My drawing" (the strokes are kept)
	var svc := make_service()
	var made := svc.create_node_from_clarification({"source": "drawing", "choice": "unsure", "stroke_group": scribble})
	var nid := str(made.node.id)
	check(str(svc.get_provenance(nid).asset) == "sculpture", "show as: My drawing is the default")
	svc.set_node_style(nid, {"asset": "symbol:rock"})
	check(str(svc.get_provenance(nid).asset) == "symbol:rock", "show as: A symbol switches to the picked symbol")
	svc.set_node_style(nid, {"asset": "mark"})
	check(str(svc.get_provenance(nid).asset) == "mark", "show as: A simple mark")
	svc.set_node_style(nid, {"asset": "drawing"})
	check(str(svc.get_provenance(nid).asset) == "sculpture" and not svc.get_stroke_group("gs").is_empty(), "show as: My drawing restores the sculpture from the kept strokes")
	var bad := svc.set_node_style(nid, {"asset": "symbol:dragon"})
	check(not bool(bad.get("ok", true)) and str(svc.get_provenance(nid).asset) == "sculpture", "show as: unknown assets are refused")
	var chosen := svc.create_node_from_clarification({"source": "drawing", "choice": "feeling", "words": "storm", "stroke_group": scribble, "show_as": "symbol:cloud"})
	check(str(svc.get_provenance(str(chosen.node.id)).asset) == "symbol:cloud", "show as: Clarify passes the user's choice through")
	var worded := svc.create_node_from_clarification({"source": "drawing", "choice": "feeling", "words": "a dark heavy storm cloud", "stroke_group": scribble})
	check(str(svc.get_provenance(str(worded.node.id)).asset) == "sculpture", "show as: never picked from the words or category")


# --- Start screen, first-run privacy, Help ---------------------------------------------------

func _visible_buttons(node: Node) -> Array[Button]:
	var out: Array[Button] = []
	if node is Button and (node as Button).is_visible_in_tree():
		out.append(node)
	for c: Node in node.get_children():
		out.append_array(_visible_buttons(c))
	return out


func _visible_text(node: Node) -> int:
	var n := 0
	if node is Label and (node as Label).is_visible_in_tree() and (node as Label).text.strip_edges() != "":
		n += 1
	for c: Node in node.get_children():
		n += _visible_text(c)
	return n


func _start_screen() -> void:
	root.size = Vector2i(780, 360)
	_lab.app.reset_demo()
	_lab.app.set_pref("reduced_motion", true)
	_lab.app.set_pref("privacy_seen", false)
	_lab.go("home")
	await _frames()
	var h: Control = _lab.current
	var d: DioramaView = _lab.diorama
	var buttons := _visible_buttons(h)
	check(buttons.size() == 2 and buttons.has(h.draw_button) and buttons.has(h.help_button), "start: exactly one button plus Help (%d)" % buttons.size())
	check(_visible_text(h) == 0, "start: no body text")
	var br: Rect2 = h.draw_button.get_global_rect()
	check(absf(br.get_center().x - 390.0) < 2.0 and br.end.y <= 360 and br.position.y > 250 and br.size.y >= 48, "start: Draw your world centred at the bottom (%s)" % str(br))
	check(d.mode == "start" and d.pick(Vector2(390, 170)) == "island", "start: the island fills the middle and is tappable")
	# Reduced motion: still
	var y0 := d.rig.yaw
	await create_timer(0.3).timeout
	check(is_equal_approx(d.rig.yaw, y0), "start: reduced motion keeps the island still")
	_lab.app.set_pref("reduced_motion", false)
	await create_timer(0.5).timeout
	var turned := wrapf(d.rig.yaw - y0, -180.0, 180.0)
	check(turned > 0.5 and turned < 8.0, "start: slow turntable when motion is allowed (%.2f deg in 0.5 s)" % turned)
	_lab.app.set_pref("reduced_motion", true)
	await _frames()
	h = _lab.current  # changing a preference rebuilds the current screen
	# First run: the privacy sheet once
	h.draw_button.pressed.emit()
	await _frames()
	check(_lab.current == h and h.privacy_sheet.visible and h.got_it_button.is_visible_in_tree() and h.data_link.is_visible_in_tree(), "start: first Draw shows Before you start with the data link and Got it")
	var rows := 0
	for c: Node in h.privacy_sheet.find_children("*", "HBoxContainer", true, false):
		if (c as Control).is_visible_in_tree() and c.get_child_count() >= 2:
			rows += 1
	check(rows >= 3, "start: three icon rows (%d)" % rows)
	h.data_link.pressed.emit()
	await _frames()
	check(h.privacy_sheet.visible and h.got_it_button.is_visible_in_tree(), "start: How Mirror handles your data opens in the sheet")
	h.got_it_button.pressed.emit()
	await _frames()
	check(_lab.app.privacy_seen and bool(_lab.app.service.get_preferences().get("privacy_seen", false)) and _lab.current.camera_mode() != "start", "start: Got it stores a preference and opens the canvas")
	_lab.go("home")
	await _frames()
	h = _lab.current
	h.draw_button.pressed.emit()
	await _frames()
	check(_lab.current.camera_mode() != "start", "start: the sheet shows only once (Draw goes straight to the canvas)")
	# Reachable from Help
	_lab.go("safety")
	await _frames()
	var s: Control = _lab.current
	check(s.data_link != null and s.data_link.is_visible_in_tree(), "start: the same privacy content is in Help")
	# Returning user: tapping the island opens Browse
	_lab.go("home")
	await _frames()
	h = _lab.current
	h.on_world_tapped("island")
	await _frames()
	check(_lab.current.camera_mode() == "world", "start: tapping the island opens World Browse for a returning user")
	# New user with nothing in the world: the island just turns, Draw still goes to the canvas
	_lab.app.service.delete_all_data()
	_lab.go("home")
	await _frames()
	h = _lab.current
	check(not h.has_world(), "start: empty world after delete")
	h.on_world_tapped("island")
	await _frames()
	check(_lab.current == h, "start: no Browse jump when there is nothing to browse yet")
	# Budget on the start screen (Variant D, Cozy)
	_set_decor("cozy", true)
	await _frames()
	var budget := _scene_budget(d, d.story)
	check(budget.x <= 30000 and budget.y <= 60, "start: within budget at Cozy + local (%d triangles, %d 3D draw calls)" % [budget.x, budget.y])
	_set_decor("light", false)
	# Reduced motion and low graphics: life
	check(not d.decor.motion_active() and not d.decor.type_visible("birds"), "life: reduced motion stops all motion and removes the birds")
	_lab.app.set_pref("reduced_motion", false)
	check(d.decor.motion_active() and d.decor.type_visible("birds") and d.decor.instance_count("birds") <= DecorPlacer.MAX_BIRDS, "life: birds circle when motion is allowed (%d)" % d.decor.instance_count("birds"))
	_lab.app.set_pref("reduced_motion", true)


# --- Tell ("Aa") and signposts --------------------------------------------------------------

func _tell_and_show_as() -> void:
	_lab.app.reset_demo()
	_lab.app.set_pref("privacy_seen", true)
	_lab.go("home")
	_lab.go("express", {"mode": "draw"})
	await _frames()
	var e: Control = _lab.current
	var model: CanvasBuffer = _lab.app.canvas
	check(e.tool_buttons.has("text") and e.tool_buttons["text"].tooltip_text != "", "tell: the rail has an Aa text tool")
	_swipe(e, [Vector2(0.2, 0.3), Vector2(0.3, 0.4)])
	e._set_tool("text")
	e.canvas.press(_at(e, 0.6, 0.5))
	e.canvas.release()
	await _frames()
	check(e.note_popover.visible, "tell: tapping the canvas asks for a short note")
	e.note_edit.text = "tired"
	e.add_note()
	await _frames()
	var last: CanvasBuffer.Stroke = model.strokes[model.strokes.size() - 1]
	check(model.strokes.size() == 2 and last.stamp == CanvasBuffer.NOTE and last.text == "tired" and last.group != model.strokes[0].group, "tell: the note is its own stroke group")
	var g := model.group_payload(last.group)
	check(ObjectShapes.asset_for_group(g) == "signpost", "tell: a note group shows as a small signpost")
	var svc: MirrorService = _lab.app.service
	var made := svc.create_node_from_clarification({"source": "drawing", "choice": "unsure", "stroke_group": g})
	var nid := str(made.node.id)
	check(str(svc.get_provenance(nid).asset) == "signpost", "tell: no meaning assigned, it becomes a signpost")
	_lab.go("world")
	await _frames()
	var w: Control = _lab.current
	check(_count_visible(_lab.diorama, "Label3D") == 0, "tell: the words are not shown in the world")
	w.enter_focus(nid)
	await _frames()
	check(w.card_note != null and w.card_note.is_visible_in_tree() and w.card_note.text.contains("tired"), "tell: the words show in Focus")
	var tris: int = _lab.diorama.object_triangles(nid)
	check(tris > 0 and tris <= ObjectShapes.MAX_ASSET_TRIS, "tell: signpost within budget (%d)" % tris)
	w.enter_focus("n4")
	await _frames()
	check(_lab.diorama.object_asset("n4") == "sculpture" and _lab.diorama.object_triangles("n4") <= ObjectShapes.MAX_SCULPTURE_TRIS, "objects: the demo drawing renders as a sculpture (%d tris)" % _lab.diorama.object_triangles("n4"))
