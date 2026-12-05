extends MirrorScreen
## 11. Safety / help. Reachable from every screen via the top-bar Help button.
## Helpline entries are placeholders and MUST be verified before any release.

const HELPLINES: Array[String] = ["talian_kasih", "befrienders", "heal", "emergency"]

var data_link: Button


func camera_mode() -> String:
	return "top"


func covers_world() -> bool:
	return true


func _build() -> void:
	var body := layout(Loc.t("safety.title"), "back", false)
	# Two columns: what you can do right now (left), who can help (right).
	var columns := UiKit.hbox(16)
	page(body).add_child(columns)
	var col := UiKit.vbox(12)
	columns.add_child(col)
	var right := UiKit.vbox(12)
	columns.add_child(right)
	col.add_child(UiKit.label(Loc.t("safety.stop_title"), "SectionLabel"))
	var neutral := UiKit.icon_button("pencil", Loc.t("safety.neutral_mode"), "", func() -> void: app.go("express", {"mode": "neutral"}))
	neutral.alignment = HORIZONTAL_ALIGNMENT_LEFT
	col.add_child(neutral)
	var calm := UiKit.vbox(2)
	calm.add_child(UiKit.toggle(Loc.t("safety.hide_intense"), app.hide_intense, func(on: bool) -> void: app.set_pref("hide_intense", on)))
	calm.add_child(UiKit.label(Loc.t("safety.hide_intense_caption"), "CaptionLabel"))
	col.add_child(calm)

	var trusted := UiKit.panel("CardLavender")
	var t := UiKit.vbox(6)
	trusted.add_child(t)
	t.add_child(UiKit.icon_row("people", Loc.t("safety.trusted_title"), "SectionLabel"))
	t.add_child(UiKit.more(Loc.t("safety.trusted_body"), Loc.t("common.more"), Loc.t("common.less")))
	col.add_child(trusted)

	# The same privacy summary as the first-run "Before you start" sheet.
	var data := UiKit.vbox(6)
	data.add_child(UiKit.label(Loc.t("safety.data_title"), "SectionLabel"))
	data.add_child(PrivacyInfo.rows())
	var detail := PrivacyInfo.details()
	detail.visible = false
	data_link = PrivacyInfo.link(func() -> void: detail.visible = not detail.visible)
	data.add_child(data_link)
	data.add_child(detail)
	col.add_child(data)

	right.add_child(UiKit.label(Loc.t("safety.pro_title"), "SectionLabel"))
	right.add_child(UiKit.banner(Loc.t("safety.placeholder_banner")))
	for h: String in HELPLINES:
		var card := UiKit.panel("CardPanel")
		var c := UiKit.vbox(2)
		card.add_child(c)
		c.add_child(UiKit.icon_row("phone", Loc.t("safety.line_" + h + "_name"), "SectionLabel"))
		c.add_child(UiKit.label(Loc.t("safety.line_" + h + "_detail")))
		c.add_child(UiKit.label(Loc.t("safety.placeholder_tag"), "CaptionLabel"))
		right.add_child(card)
	right.add_child(UiKit.label(Loc.t("safety.limits"), "CaptionLabel"))
	var exit := primary(Loc.t("safety.exit"), func() -> void: app.quit_requested.emit())
	exit.icon = InkIcons.texture("door")
