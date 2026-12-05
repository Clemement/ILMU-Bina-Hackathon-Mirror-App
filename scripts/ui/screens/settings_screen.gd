extends MirrorScreen
## 12. Settings: delete session, delete all (incl. personal vocabulary), reduced motion, low graphics, text size.

const TEXT_SCALES: Array[float] = [1.0, 1.15, 1.3]

var _confirm_box: VBoxContainer
var decor_buttons: Array[Node] = []


func camera_mode() -> String:
	return "top"


func covers_world() -> bool:
	return true


func _build() -> void:
	var body := layout(Loc.t("settings.title"), "back", true)
	var columns := UiKit.hbox(16)
	page(body).add_child(columns)
	var col := UiKit.vbox(12)
	columns.add_child(col)
	var right := UiKit.vbox(8)
	columns.add_child(right)

	var comfort := UiKit.vbox(4)
	comfort.add_child(UiKit.label(Loc.t("settings.comfort"), "SectionLabel"))
	comfort.add_child(UiKit.toggle(Loc.t("settings.reduced_motion"), app.reduced_motion, func(on: bool) -> void: app.set_pref("reduced_motion", on)))
	comfort.add_child(UiKit.toggle(Loc.t("settings.low_graphics"), app.low_graphics, func(on: bool) -> void: app.set_pref("low_graphics", on)))
	col.add_child(comfort)

	var size_box := UiKit.vbox(8)
	size_box.add_child(UiKit.label(Loc.t("settings.text_size"), "SectionLabel"))
	var sizes := UiKit.hbox(10)
	for i in TEXT_SCALES.size():
		var s := TEXT_SCALES[i]
		var b := UiKit.button(Loc.t("settings.text_" + str(i)), "ToolButton", func() -> void: app.set_pref("text_scale", s))
		if is_equal_approx(app.text_scale, s):
			b.text = "✓ " + b.text
		sizes.add_child(b)
	size_box.add_child(sizes)
	col.add_child(size_box)

	# Decorations: scenery only. The selected level is marked with a tick, not colour alone.
	var decor_box := UiKit.vbox(8)
	decor_box.add_child(UiKit.label(Loc.t("settings.decor"), "SectionLabel"))
	var levels := UiKit.hbox(10)
	for lvl: String in DecorPlacer.LEVELS:
		var lb := UiKit.button(Loc.t("settings.decor_" + lvl), "ToolButton", func() -> void: app.set_pref("decorations", lvl))
		if app.decorations == lvl:
			lb.text = "✓ " + lb.text
		lb.toggle_mode = false
		levels.add_child(lb)
	decor_box.add_child(levels)
	decor_box.add_child(UiKit.toggle(Loc.t("settings.local_set"), app.local_set, func(on: bool) -> void: app.set_pref("local_set", on)))
	decor_box.add_child(UiKit.toggle(Loc.t("settings.music_box_sound"), app.music_box_sound, func(on: bool) -> void: app.set_pref("music_box_sound", on)))
	decor_box.add_child(UiKit.label(Loc.t("settings.decor_caption"), "CaptionLabel"))
	decor_buttons = levels.get_children()

	var data := UiKit.vbox(8)
	data.add_child(UiKit.label(Loc.t("settings.data"), "SectionLabel"))
	data.add_child(UiKit.label(Loc.t("settings.data_caption"), "CaptionLabel"))
	for w: String in ["session", "all"]:
		var del := UiKit.icon_button("trash", Loc.t("settings.delete_" + w), "", _ask.bind(w))
		del.alignment = HORIZONTAL_ALIGNMENT_LEFT
		data.add_child(del)
	right.add_child(data)
	_confirm_box = UiKit.vbox(8)
	right.add_child(_confirm_box)
	right.add_child(decor_box)
	primary(Loc.t("common.done"), func() -> void: app.back())


func _ask(what: String) -> void:
	for c: Node in _confirm_box.get_children():
		c.queue_free()
	var p := UiKit.panel("BannerPanel")
	var c := UiKit.vbox(6)
	p.add_child(c)
	c.add_child(UiKit.label(Loc.t("settings.confirm_" + what)))
	var row := UiKit.hbox()
	row.add_child(UiKit.button(Loc.t("common.cancel"), "", func() -> void: p.queue_free()))
	row.add_child(UiKit.button(Loc.t("settings.confirm_yes"), "PrimaryButton", func() -> void:
		var res := app.service.delete_all_data() if what == "all" else app.service.delete_session()
		app.canvas.reset()
		app.tell_text = ""
		app.selected_id = ""
		app.real_world_step = ""
		app.story_branch = ""
		for k: Node in c.get_children():
			k.queue_free()
		var ok := bool(res.get("ok", false))
		c.add_child(UiKit.label(Loc.t("settings.deleted_" + what) if ok else Loc.t("common.error_generic")))))
	c.add_child(row)
	_confirm_box.add_child(p)
