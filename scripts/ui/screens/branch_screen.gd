extends MirrorScreen
## 9. Branch choice. Every option shows a possible upside and a possible cost; none is "correct",
## so no option is styled as primary. Branches come from MirrorService.get_story_for.

const CARD_FILLS: Array[String] = ["CardLavender", "CardMint", "CardPeach"]


func camera_mode() -> String:
	return "story"


func covers_world() -> bool:
	return true


func _build() -> void:
	app.diorama.story.reset()
	var body := layout(Loc.t("branch.bar_title"), "explore_intro", true)
	var col := page(body)
	var story := preload("res://scripts/ui/screens/explore_intro_screen.gd").pick_story(app)
	if story.is_empty():
		col.add_child(UiKit.label(Loc.t("explore.no_story"), "TitleLabel"))
		primary(Loc.t("suggestion.back_world"), func() -> void: app.go("world"))
		return
	var head := UiKit.vbox(4)
	head.add_child(UiKit.label(Loc.t("branch.question"), "SectionLabel"))
	head.add_child(UiKit.label(Loc.t("branch.caption"), "CaptionLabel"))
	col.add_child(head)
	var story_id := str(story.id)
	var cards := UiKit.hbox(12)
	col.add_child(cards)
	var i := 0
	for raw: Variant in story.get("branches", []):
		var b: Dictionary = raw
		var bid := str(b.id)
		var card := UiKit.panel(CARD_FILLS[i % CARD_FILLS.size()])
		i += 1
		var c := UiKit.vbox(8)
		card.add_child(c)
		var pick := UiKit.button(Loc.t(str(b.title_key)), "", func() -> void:
			app.story_branch = bid
			app.bridge_choice = ""
			app.go("outcome", {"story_id": story_id, "branch": bid}))
		pick.theme_type_variation = "ToolButton"
		c.add_child(pick)
		c.add_child(UiKit.label(Loc.t("branch.might_help", {"text": Loc.t(str(b.help_key))}), "CaptionLabel"))
		c.add_child(UiKit.label(Loc.t("branch.might_cost", {"text": Loc.t(str(b.cost_key))}), "CaptionLabel"))
		cards.add_child(card)
	secondary(Loc.t("branch.stop"), func() -> void: app.go("world"))
