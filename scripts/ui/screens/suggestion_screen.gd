extends MirrorScreen
## 7. Optional suggestion card. The suggested link is never drawn unless the user says yes.
## The three answers are deliberately equal-weight (no yellow "Yes"): Mirror must not nudge.

var _col: VBoxContainer


func camera_mode() -> String:
	return "suggest"


func _build() -> void:
	var body := layout(Loc.t("suggestion.bar_title"), "back", true)
	_col = sheet(body)
	var pending := app.service.list_pending_suggestions()
	if pending.is_empty():
		_col.add_child(UiKit.label(Loc.t("suggestion.none"), "TitleLabel"))
		primary(Loc.t("suggestion.back_world"), func() -> void: app.go("world"))
		return
	var s: Dictionary = pending[0]
	var from := app.service.get_node(str(s.get("from", "")))
	var key := str(s.get("to_label_key", ""))
	var to_label := Loc.t(key) if key != "" and Loc.has(key) else str(s.get("to_label", ""))
	var card := UiKit.panel("CardLavender")
	var c := UiKit.vbox(8)
	card.add_child(c)
	c.add_child(UiKit.icon_row("info", Loc.t("suggestion.banner"), "CaptionLabel"))
	c.add_child(UiKit.label(Loc.t("suggestion.question", {"a": app.node_title(from), "b": to_label}), "SectionLabel"))
	_col.add_child(card)
	_col.add_child(UiKit.more(Loc.t("suggestion.caption"), Loc.t("common.more"), Loc.t("common.less")))
	var sid := str(s.get("id", ""))
	var row := UiKit.hbox(10)
	for a: Array in [["suggestion.yes", "yes"], ["suggestion.no", "no"], ["suggestion.not_now", "later"]]:
		row.add_child(UiKit.button(Loc.t(str(a[0])), "", _answer.bind(sid, str(a[1]))))
	dock.add_child(row)


func _answer(sid: String, answer: String) -> void:
	var res := app.service.answer_suggestion(sid, answer)
	clear_sheet()
	var ok := bool(res.get("ok", false))
	_col.add_child(UiKit.label(Loc.t("suggestion.result_" + answer) if ok else Loc.t("common.error_generic"), "TitleLabel"))
	primary(Loc.t("suggestion.back_world"), func() -> void: app.go("world"))
