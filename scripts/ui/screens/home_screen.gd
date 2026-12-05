extends MirrorScreen
## Start screen. The island fills the screen (the user's own world for returning users) and turns
## slowly; one action, "Draw your world", and the small "?" Help. No body text, no scores or streaks.
## The first time "Draw your world" is tapped a short "Before you start" sheet explains privacy;
## that it was seen is stored as a preference only. Tapping the island opens World Browse once
## there is a world to look at. Build with symbols and Tell live on the canvas (Shapes, "Aa").

var draw_button: Button
var help_button: Button
var privacy_sheet: Control
var got_it_button: Button
var data_link: Button
var _privacy_col: VBoxContainer


func camera_mode() -> String:
	return "start"


func handle_back() -> bool:
	if privacy_sheet != null and privacy_sheet.visible:
		privacy_sheet.visible = false
		return true
	return false


func _build() -> void:
	help_button = add_help_corner()
	draw_button = UiKit.button(Loc.t("home.draw_world"), "PillPrimary", _on_draw)
	draw_button.icon = InkIcons.texture("pencil")
	draw_button.autowrap_mode = TextServer.AUTOWRAP_OFF
	draw_button.custom_minimum_size = Vector2(220, 56)
	draw_button.anchor_left = 0.5
	draw_button.anchor_right = 0.5
	draw_button.anchor_top = 1.0
	draw_button.anchor_bottom = 1.0
	draw_button.offset_left = -110
	draw_button.offset_right = 110
	draw_button.offset_top = -76
	draw_button.offset_bottom = -20
	draw_button.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(draw_button)


func has_world() -> bool:
	return not (app.service.get_world().get("nodes", []) as Array).is_empty()


func on_world_tapped(id: String) -> void:
	if (privacy_sheet != null and privacy_sheet.visible) or id == "" or not has_world():
		return
	app.go("world")


func _on_draw() -> void:
	if not app.privacy_seen:
		show_privacy()
		return
	app.go("express", {"mode": "draw"})


# --- first-run privacy sheet -------------------------------------------------------------------

func show_privacy() -> void:
	if privacy_sheet == null:
		_build_sheet()
	_sheet_summary()
	privacy_sheet.visible = true


func _build_sheet() -> void:
	privacy_sheet = Control.new()
	privacy_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	privacy_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(privacy_sheet)
	var scrim := ColorRect.new()
	scrim.color = Color(ThemeFactory.INK, 0.35)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	privacy_sheet.add_child(scrim)
	var sheet := UiKit.panel("MenuPanel")
	sheet.anchor_left = 0.5
	sheet.anchor_right = 0.5
	sheet.anchor_top = 1.0
	sheet.anchor_bottom = 1.0
	sheet.offset_left = -230
	sheet.offset_right = 230
	sheet.offset_top = -40
	sheet.offset_bottom = 0
	sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	privacy_sheet.add_child(sheet)
	_privacy_col = UiKit.vbox(10)
	sheet.add_child(_privacy_col)


func _clear_sheet() -> void:
	for c: Node in _privacy_col.get_children():
		_privacy_col.remove_child(c)
		c.queue_free()


func _sheet_summary() -> void:
	_clear_sheet()
	_privacy_col.add_child(UiKit.label(Loc.t("home.before_start"), "TitleLabel"))
	_privacy_col.add_child(PrivacyInfo.rows())
	data_link = PrivacyInfo.link(_sheet_details)
	_privacy_col.add_child(data_link)
	got_it_button = UiKit.button(Loc.t("welcome.got_it"), "PrimaryButton", _got_it)
	_privacy_col.add_child(got_it_button)


func _sheet_details() -> void:
	_clear_sheet()
	_privacy_col.add_child(PrivacyInfo.details())
	var row := UiKit.hbox(12)
	row.add_child(UiKit.text_button(Loc.t("common.back"), _sheet_summary))
	got_it_button = UiKit.button(Loc.t("welcome.got_it"), "PrimaryButton", _got_it)
	row.add_child(got_it_button)
	_privacy_col.add_child(row)


func _got_it() -> void:
	privacy_sheet.visible = false
	app.set_pref("privacy_seen", true)
	app.go("express", {"mode": "draw"})
