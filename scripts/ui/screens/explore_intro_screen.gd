extends MirrorScreen
## 8. Explore intro: an imperfect, clearly fictional, non-human character. Not a friend or therapist.
## The story template comes from MirrorService.get_story_for(); this screen only presents it.


func camera_mode() -> String:
	return "story"


## Story for the selected concern if eligible, else the first confirmed concern with a story.
static func pick_story(app: AppState) -> Dictionary:
	var ids: Array[String] = []
	if app.story_concern_id != "":
		ids.append(app.story_concern_id)
	if app.selected_id != "":
		ids.append(app.selected_id)
	for raw: Variant in app.service.get_world().get("nodes", []):
		ids.append(str((raw as Dictionary).id))
	for id: String in ids:
		var s := app.service.get_story_for(id)
		if not s.is_empty():
			app.story_concern_id = id
			return s
	return {}


func _build() -> void:
	app.diorama.story.reset()
	var body := layout(Loc.t("explore.bar_title"), "back", true)
	var col := sheet(body)
	var story := pick_story(app)
	if story.is_empty():
		col.add_child(UiKit.label(Loc.t("explore.no_story"), "TitleLabel"))
		col.add_child(UiKit.label(Loc.t("explore.no_story_caption"), "CaptionLabel"))
		primary(Loc.t("suggestion.back_world"), func() -> void: app.go("world"))
		return
	var banner_key := "explore.fiction_banner" if str(story.get("reviewed_status", "")) != "reviewed" else "explore.fiction_banner_reviewed"
	col.add_child(UiKit.banner(Loc.t(banner_key)))
	var head := UiKit.vbox(6)
	head.add_child(UiKit.label(Loc.t(str(story.title_key)), "SectionLabel"))
	head.add_child(UiKit.label(Loc.t(str(story.setup_key))))
	col.add_child(head)
	var detail := Loc.t(str(story.character_key))
	var concern := app.service.get_node(app.story_concern_id)
	if not concern.is_empty():
		detail += "\n" + Loc.t("explore.linked_to", {"name": app.node_title(concern)})
	detail += "\n" + Loc.t("explore.stop_anytime")
	col.add_child(UiKit.more(detail, Loc.t("common.more"), Loc.t("common.less")))
	var actions := UiKit.hbox(12)
	actions.add_child(UiKit.text_button(Loc.t("explore.not_now"), func() -> void: app.go("world")))
	var start := UiKit.button(Loc.t("explore.start"), "PrimaryButton", func() -> void: app.go("branch"))
	start.icon = InkIcons.texture("book")
	start.size_flags_stretch_ratio = 1.8
	actions.add_child(start)
	dock.add_child(actions)
