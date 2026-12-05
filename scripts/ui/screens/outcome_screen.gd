extends MirrorScreen
## 10. Outcome vignette. Uncertain, non-guaranteed outcome from MirrorService.get_outcome().
## The story's bridge is hypothetical; the real world only changes if the user explicitly
## chooses "Add a bridge to my world" (MirrorService.set_bridge).

var _col: VBoxContainer
var _outcome: Dictionary = {}


func camera_mode() -> String:
	return "story"


func _build() -> void:
	var story_id := str(args.get("story_id", ""))
	var branch := str(args.get("branch", app.story_branch))
	if story_id == "":
		var story := preload("res://scripts/ui/screens/explore_intro_screen.gd").pick_story(app)
		story_id = str(story.get("id", ""))
		if branch == "":
			var branches: Array = story.get("branches", [])
			branch = str((branches[0] as Dictionary).id) if not branches.is_empty() else ""
	app.story_branch = branch
	_outcome = app.service.get_outcome(story_id, branch)
	var body := layout(Loc.t("outcome.bar_title"), "branch", true)
	_col = sheet(body)
	if _outcome.is_empty():
		_col.add_child(UiKit.label(Loc.t("common.error_generic"), "TitleLabel"))
		primary(Loc.t("outcome.back_home"), func() -> void: app.go("home"))
		return
	_col.add_child(UiKit.label(Loc.t("outcome.playing"), "CaptionLabel"))
	secondary(Loc.t("outcome.leave"), _leave)
	if app.hide_intense:
		app.diorama.story.reset()
		_show_text()
		return
	var tw := app.diorama.story.play(str(_outcome.get("vignette", "")), app.reduced_motion)
	if tw == null:
		_show_text()
	else:
		tw.finished.connect(_show_text)


func _leave() -> void:
	app.diorama.story.reset()
	app.go("home")


func _show_text() -> void:
	if not is_inside_tree():
		return
	clear_sheet()
	_col.add_child(UiKit.banner(Loc.t("outcome.possible_banner")))
	_col.add_child(UiKit.label(Loc.t(str(_outcome.text_key))))
	_col.add_child(UiKit.more(Loc.t(str(_outcome.other_key)), Loc.t("common.more"), Loc.t("common.less")))
	if bool(_outcome.get("offers_bridge", false)):
		_bridge_offer()
	var step := primary(Loc.t("outcome.pick_step"), _steps)
	step.icon = InkIcons.texture("steps")
	var row := UiKit.hbox(8)
	row.add_child(UiKit.text_button(Loc.t("outcome.replay"), func() -> void: app.go("branch")))
	row.add_child(UiKit.text_button(Loc.t("outcome.leave_short"), _leave))
	dock.add_child(row)


func _bridge_offer() -> void:
	var concern := app.service.get_node(app.story_concern_id)
	if concern.is_empty() or not bool(AppState.visual(concern, "detached", false)):
		return
	var card := UiKit.panel("CardMint")
	var c := UiKit.vbox(8)
	card.add_child(c)
	if bool(AppState.visual(concern, "bridge_to_main", false)):
		c.add_child(UiKit.icon_row("bridge", Loc.t("outcome.bridge_exists")))
	elif app.bridge_choice == "declined":
		c.add_child(UiKit.icon_row("bridge", Loc.t("outcome.bridge_declined")))
	else:
		c.add_child(UiKit.icon_row("bridge", Loc.t("outcome.bridge_question", {"name": app.node_title(concern)}), "SectionLabel"))
		c.add_child(UiKit.label(Loc.t("outcome.bridge_caption"), "CaptionLabel"))
		var row := UiKit.hbox(10)
		var concern_id := str(concern.id)
		var provenance := "explore:%s:%s" % [str(_outcome.story_id), str(_outcome.branch_id)]
		# Equal weight: neither answer is pushed.
		row.add_child(UiKit.button(Loc.t("outcome.bridge_no"), "", func() -> void:
			app.bridge_choice = "declined"
			_show_text()))
		row.add_child(UiKit.button(Loc.t("outcome.bridge_yes"), "", func() -> void:
			app.service.set_bridge(concern_id, true, provenance)
			app.bridge_choice = "added"
			_show_text()))
		c.add_child(row)
	_col.add_child(card)


func _steps() -> void:
	clear_sheet()
	var head := UiKit.vbox(4)
	head.add_child(UiKit.label(Loc.t("outcome.steps_title"), "TitleLabel"))
	head.add_child(UiKit.label(Loc.t("outcome.steps_caption"), "CaptionLabel"))
	_col.add_child(head)
	for raw: Variant in _outcome.get("steps", []):
		var step: Dictionary = raw
		var sid := str(step.id)
		var label := Loc.t(str(step.label_key))
		var b := UiKit.button(label, "", func() -> void:
			app.service.record_real_world_step(sid)
			app.real_world_step = sid
			clear_sheet()
			_col.add_child(UiKit.label(Loc.t("outcome.step_saved", {"step": label}), "TitleLabel"))
			_col.add_child(UiKit.label(Loc.t("outcome.step_saved_caption"), "CaptionLabel"))
			primary(Loc.t("outcome.back_home"), func() -> void: app.go("home")))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_col.add_child(b)
	secondary(Loc.t("outcome.leave"), _leave)
