class_name PrivacyInfo
extends RefCounted
## The short privacy summary ("Before you start") and its detail page. Shared by the first-run
## sheet on the start screen and the Help screen, so both always say the same thing.

const ROWS: Array[Array] = [["phone", "welcome.row_device"], ["not_test", "welcome.row_not_test"], ["trash", "welcome.row_delete"]]
const DETAILS: Array[Array] = [["phone", "welcome.point_device_body"], ["not_test", "welcome.point_not_diagnosis_body"],
	["trash", "welcome.point_delete_body"], ["info", "welcome.point_limits_body"]]


## Three icon rows: stays on this phone / not a test or diagnosis / delete anytime.
static func rows() -> VBoxContainer:
	var box := UiKit.vbox(6)
	for r: Array in ROWS:
		box.add_child(UiKit.icon_row(str(r[0]), Loc.t(str(r[1]))))
	return box


## "How Mirror handles your data" link.
static func link(cb: Callable) -> Button:
	var l := UiKit.text_button(Loc.t("welcome.data_link"), cb)
	l.alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.icon = InkIcons.texture("chevron")
	l.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return l


## The honest detail: what stays where, what Mirror is not, deletion and real limits.
static func details() -> VBoxContainer:
	var box := UiKit.vbox(8)
	box.add_child(UiKit.label(Loc.t("welcome.data_title"), "SectionLabel"))
	for r: Array in DETAILS:
		var row := UiKit.icon_row(str(r[0]), Loc.t(str(r[1])))
		for c: Node in row.get_children():
			if c is Label:
				(c as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				(c as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(row)
	return box
