extends MirrorScreen
## 5. World (3D). The island fills the screen; the only persistent UI is "<", Draw, Explore and "?".
## Two states: BROWSE (orbit, tap highlights, no labels) and FOCUS (close-up of one object with a
## card showing the user's own words). The Exit sheet and the edit panel are overlays on top.
## Edits only what the user chooses, via MirrorService. Never invents a label or meaning.

enum State { BROWSE, FOCUS }

const STYLE_COLOURS: Array[Array] = [
	["colour.stone", "#B8B4C8"], ["colour.sand", "#D9C7A3"], ["colour.sage", "#A9C2A0"],
	["colour.sky", "#A7C1DE"], ["colour.rose", "#D9A9A9"], ["colour.lilac", "#BFA9D6"],
]
const STEP: float = 0.35
const FOCUS_SECONDS: float = 0.4
const CARD_W: float = 300.0
const EDIT_W: int = 390
const TOAST_SECONDS: float = 6.0

var state: State = State.BROWSE
var focus_target: String = ""

var exit_button: Button
var help_button: Button  ## The shared top-right "?", in Browse and Focus.
var pills: Control
var draw_button: Button
var explore_button: Button
var card: PanelContainer
var card_title: Label
var card_tag: Label
var card_name_button: Button
var card_edit_button: Button
var menu: Control
var menu_buttons: Array[Button] = []
var edit_layer: HBoxContainer
var toast: Control
var card_note: Label
var toast_label: Label

var _saved_view: Dictionary = {}
var _toast_timer: Timer


func camera_mode() -> String:
	return "world"


func _build() -> void:
	_build_pills()
	_build_card()
	_build_toast()
	exit_button = _icon_only("chevron_left", Loc.t("world.exit"), func() -> void: handle_back())
	exit_button.position = Vector2(16, 12)
	add_child(exit_button)
	help_button = add_help_corner()
	_svc().world_changed.connect(_on_world_changed)
	_refresh_pills()


func after_framing() -> void:
	# Arriving from "Show in 3D" or from adding something: look closer at that object.
	if app.selected_id != "" and app.diorama.has_object(app.selected_id):
		enter_focus(app.selected_id)
	else:
		app.selected_id = ""


func _exit_tree() -> void:
	if _svc().world_changed.is_connected(_on_world_changed):
		_svc().world_changed.disconnect(_on_world_changed)


func _svc() -> MirrorService:
	return app.service


func _icon_only(kind: String, name_text: String, cb: Callable) -> Button:
	var b := UiKit.button("", "IconButton", cb)
	b.icon = InkIcons.texture(kind)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(52, 52)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	name_button(b, name_text)
	return b


# --- browse chrome ---------------------------------------------------------------------------

func _build_pills() -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	row.offset_top = 12
	row.offset_bottom = 64
	draw_button = UiKit.button(Loc.t("world.draw"), "PillPrimary", func() -> void: app.go("express", {"mode": "draw"}))
	draw_button.icon = InkIcons.texture("pencil")
	explore_button = UiKit.button(Loc.t("world.explore"), "PillGrey", _on_explore)
	explore_button.icon = InkIcons.texture("book")
	for b: Button in [draw_button, explore_button]:
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.custom_minimum_size = Vector2(128, 52)
		row.add_child(b)
	pills = row
	add_child(row)


## Explore needs something the user has named or described. "Just drawing" and unnamed marks don't count.
func has_confirmed_concern() -> bool:
	for raw: Variant in _svc().get_world().get("nodes", []):
		var n: Dictionary = raw
		if str(n.get("status", "")) == "confirmed" and str(n.get("category", "")) != "just_drawing" and not bool(AppState.visual(n, "hidden", false)):
			return true
	return false


## Kept pressable when unavailable, so a tap can say why (a disabled Button would stay silent).
func _refresh_pills() -> void:
	var on := has_confirmed_concern()
	explore_button.theme_type_variation = "PillGrey" if on else "PillOff"
	explore_button.tooltip_text = "" if on else Loc.t("world.explore_off")
	if "accessibility_description" in explore_button:
		explore_button.set("accessibility_description", explore_button.tooltip_text)


func _on_explore() -> void:
	if not has_confirmed_concern():
		show_toast(Loc.t("world.explore_off"))
		return
	app.story_concern_id = ""
	app.go("explore_intro")


func _build_toast() -> void:
	var holder := VBoxContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.offset_bottom = -16
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(UiKit.spacer())
	var p := UiKit.panel("ToastPanel")
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label = Label.new()
	toast_label.theme_type_variation = "SectionLabel"
	p.add_child(toast_label)
	holder.add_child(p)
	toast = holder
	toast.visible = false
	add_child(holder)
	_toast_timer = Timer.new()
	_toast_timer.one_shot = true
	_toast_timer.timeout.connect(func() -> void: toast.visible = false)
	add_child(_toast_timer)


func show_toast(text: String) -> void:
	toast_label.text = text
	toast.visible = true
	_toast_timer.start(TOAST_SECONDS)


# --- state machine ---------------------------------------------------------------------------

func on_world_tapped(id: String) -> void:
	if menu != null:
		return
	if state == State.FOCUS:
		# Tapping anything that is not a user object counts as empty space.
		if id == "" or id.begins_with("decor:"):
			exit_focus()
		return
	if id == MusicBox.PICK_ID:
		app.diorama.decor.music_box.toggle()  # no toast, no highlight, no Focus
	elif id.begins_with("decor:"):
		app.diorama.select("")
		_decor_toast(id)
	elif id == "":
		app.diorama.select("")
	else:
		app.diorama.highlight(id)
		if not app.focus_hint_shown:
			app.focus_hint_shown = true
			show_toast(Loc.t("world.focus_hint"))


func on_world_double_tapped(id: String) -> void:
	if menu != null:
		return
	if id == MusicBox.PICK_ID:
		return  # its first tap already toggled it; a double tap is not a second toggle
	if id.begins_with("decor:"):
		on_world_tapped(id)
	elif id == "":
		if state == State.FOCUS:
			exit_focus()
		else:
			app.diorama.rig.recenter()
	elif state == State.FOCUS and id == focus_target:
		exit_focus()
	else:
		enter_focus(id)


func _decor_toast(id: String) -> void:
	show_toast(Loc.t("world.decor_toast", {"name": Loc.t("world." + id.trim_prefix("decor:"))}))


func enter_focus(id: String) -> void:
	if not app.diorama.has_object(id):
		return
	var rig := app.diorama.rig
	if state == State.BROWSE:
		_saved_view = rig.home.duplicate() if rig.is_tweening() else rig.current_view()
	_close_edit_layer()
	state = State.FOCUS
	focus_target = id
	app.selected_id = id
	app.focus_hint_shown = true
	toast.visible = false
	pills.visible = false
	name_button(exit_button, Loc.t("world.back_to_world"))
	app.diorama.select(id)
	app.diorama.set_focus(id)
	rig.orbit_locked = true
	rig.forget_tap()
	_move_camera(app.diorama.focus_view(id))
	_fill_card()
	card.visible = true
	_place_card()


func exit_focus() -> void:
	if state != State.FOCUS:
		return
	_close_edit_layer()
	state = State.BROWSE
	focus_target = ""
	app.selected_id = ""
	card.visible = false
	pills.visible = true
	name_button(exit_button, Loc.t("world.exit"))
	app.diorama.set_focus("")
	app.diorama.select("")
	var rig := app.diorama.rig
	rig.orbit_locked = false
	rig.forget_tap()
	_move_camera(_saved_view)


func _move_camera(view: Dictionary) -> void:
	app.diorama.rig.go_to(view, true, FOCUS_SECONDS, Tween.TRANS_CUBIC, Tween.EASE_OUT)


## "<", Android back and Esc all step back one level.
func handle_back() -> bool:
	if menu != null:
		close_menu()
	elif edit_layer != null:
		close_edit()
	elif state == State.FOCUS:
		exit_focus()
	else:
		open_menu()
	return true


func _on_world_changed() -> void:
	_refresh_pills()
	if state != State.FOCUS:
		return
	if not app.diorama.has_object(focus_target):  # removed or hidden
		exit_focus()
		return
	_fill_card()
	_move_camera(_edit_view() if edit_layer != null else app.diorama.focus_view(focus_target))


# --- focus card ------------------------------------------------------------------------------

func _build_card() -> void:
	card = UiKit.panel("FocusCard")
	card.custom_minimum_size.x = CARD_W
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card.visible = false
	add_child(card)


func _fill_card() -> void:
	for c: Node in card.get_children():
		card.remove_child(c)
		c.queue_free()
	var n := _svc().get_node(focus_target)
	var named := AppState.has_label(n)
	card_note = null
	var col := UiKit.vbox(10)
	card.add_child(col)
	var head := UiKit.hbox(10)
	col.add_child(head)
	var words := UiKit.vbox(4)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(words)
	card_title = UiKit.label(str(n.label) if named else Loc.t("world.unnamed_title"), "SectionLabel")
	card_title.custom_minimum_size.x = CARD_W - 100.0
	words.add_child(card_title)
	card_tag = null
	var category := str(n.get("category", "unknown"))
	if category != "unknown":  # only a category the user chose
		var tag := UiKit.panel("TagPanel")
		tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		card_tag = Label.new()
		card_tag.theme_type_variation = "CaptionLabel"
		card_tag.add_theme_color_override("font_color", UiKit.ink)
		card_tag.text = app.category_text(category)
		tag.add_child(card_tag)
		words.add_child(tag)
	# Typed words on a sign show only here, in Focus.
	if str(AppState.visual(n, "asset", "")) == "signpost":
		var note := ""
		if n.get("stroke_group_id") != null:
			note = ObjectShapes.note_text(_svc().get_stroke_group(str(n.stroke_group_id)))
		if note != "" and note != str(n.get("label", "")):
			card_note = UiKit.label("“" + note + "”", "CaptionLabel")
			words.add_child(card_note)
	card_edit_button = _icon_only("pencil", Loc.t("world.edit"), open_edit)
	head.add_child(card_edit_button)
	card_name_button = null
	if not named:
		card_name_button = UiKit.button(Loc.t("world.name_it"), "ChipButton", func() -> void:
			open_edit()
			_rename(focus_target))
		col.add_child(card_name_button)
	card.reset_size()


func _process(_delta: float) -> void:
	if card != null and card.visible:
		_place_card()


## Sits above the focused object, clamped to the screen and clear of the "<" button.
func _place_card() -> void:
	if not is_inside_tree() or not app.diorama.has_object(focus_target):
		return
	if card.size.y > card.get_combined_minimum_size().y + 0.5:
		card.reset_size()
	var anchor := app.diorama.rig.camera.unproject_position(app.diorama.top_anchor(focus_target))
	var vp := get_viewport_rect().size
	var s := card.size
	card.position = Vector2(
		clampf(anchor.x - s.x * 0.5, 80.0, maxf(80.0, vp.x - s.x - 72.0)),
		clampf(anchor.y - s.y - 14.0, 10.0, maxf(10.0, vp.y - s.y - 10.0))).round()


# --- exit sheet ------------------------------------------------------------------------------

func open_menu() -> void:
	if menu != null:
		return
	app.diorama.decor.music_box.stop()
	toast.visible = false
	app.diorama.rig.input_enabled = false
	var catcher := Control.new()
	catcher.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	catcher.gui_input.connect(func(e: InputEvent) -> void:
		var click := e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and not e.is_pressed()
		var touch := e is InputEventScreenTouch and not e.is_pressed()
		if click or touch:
			close_menu())
	var holder := VBoxContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	catcher.add_child(holder)
	holder.add_child(UiKit.spacer())
	var panel := UiKit.panel("MenuPanel")
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.custom_minimum_size.x = 620
	holder.add_child(panel)
	var col := UiKit.vbox(12)
	panel.add_child(col)

	menu_buttons = []
	var top := UiKit.hbox(12)
	col.add_child(top)
	var help := UiKit.button("%s  ·  %s" % [Loc.t("menu.help"), Loc.t("menu.help_caption")], "HelpTile", func() -> void: app.go("safety"))
	help.icon = InkIcons.texture("help")
	help.alignment = HORIZONTAL_ALIGNMENT_LEFT
	help.custom_minimum_size.y = 60
	top.add_child(help)
	menu_buttons.append(help)
	var close := _icon_only("close", Loc.t("menu.close"), close_menu)
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(close)
	var row := UiKit.hbox(10)
	col.add_child(row)
	var items: Array[Array] = [
		["list", "menu.list", func() -> void: app.go("world_list")],
		["pencil", "menu.neutral", func() -> void: app.go("express", {"mode": "neutral"})],
		["sliders", "menu.settings", func() -> void: app.go("settings")],
		["door", "menu.leave", func() -> void: app.go("home")],
	]
	for item: Array in items:
		var b := UiKit.button(Loc.t(str(item[1])), "ToolButton", item[2] as Callable)
		b.icon = InkIcons.texture(str(item[0]))
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.custom_minimum_size.y = 64
		row.add_child(b)
		menu_buttons.append(b)
	menu = catcher
	add_child(catcher)
	move_child(exit_button, -1)


func close_menu() -> void:
	if menu == null:
		return
	menu.queue_free()
	menu = null
	menu_buttons = []
	app.diorama.rig.input_enabled = true
	app.diorama.rig.forget_tap()


# --- edit panel (opened by the pencil) -------------------------------------------------------

func _edit_view() -> Dictionary:
	var view := app.diorama.focus_view(focus_target)
	view.h = float(view.dist) * 0.35  # keep the object visible left of the panel
	return view


func open_edit() -> void:
	if state != State.FOCUS or edit_layer != null:
		return
	card.visible = false
	edit_layer = HBoxContainer.new()
	edit_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	edit_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edit_layer.add_child(gap)
	add_child(edit_layer)
	sheet(edit_layer, EDIT_W)
	_actions(focus_target)
	help_button.move_to_front()  # stays reachable over the edit panel
	_move_camera(_edit_view())


func close_edit() -> void:
	if edit_layer == null:
		return
	_close_edit_layer()
	card.visible = true
	_move_camera(app.diorama.focus_view(focus_target))


func _close_edit_layer() -> void:
	if edit_layer != null:
		edit_layer.queue_free()
		edit_layer = null
		_sheet_col = null
		dock = null


func _header(n: Dictionary) -> void:
	var t := UiKit.vbox(2)
	t.add_child(UiKit.label(app.node_title(n), "SectionLabel"))
	t.add_child(UiKit.label(Loc.t("world.meta", {"category": app.category_text(str(n.category)), "status": app.status_text(n)}), "CaptionLabel"))
	_sheet_col.add_child(t)


func _actions(id: String) -> void:
	clear_sheet()
	_header(_svc().get_node(id))
	var grid := UiKit.grid(3)
	grid.add_theme_constant_override("v_separation", 10)
	var acts: Array[Array] = [
		["rename", _rename], ["category", _category], ["move", _move],
		["resize", _resize], ["style", _style], ["connect", _connect],
		["disconnect", _disconnect], ["hide", _hide], ["remove", _remove],
	]
	for a: Array in acts:
		var b := UiKit.button(Loc.t("world.act_" + str(a[0])), "ToolButton", (a[1] as Callable).bind(id))
		if str(a[0]) == "disconnect" and _svc().get_edges_of(id).is_empty():
			b.disabled = true
		grid.add_child(b)
	_sheet_col.add_child(grid)
	var row := UiKit.hbox(10)
	row.add_child(UiKit.button(Loc.t("world.act_source"), "ChipButton", _provenance.bind(id)))
	row.add_child(UiKit.button(Loc.t("common.done"), "PrimaryButton", close_edit))
	dock.add_child(row)


func _sub(id: String, title_key: String) -> VBoxContainer:
	clear_sheet()
	_header(_svc().get_node(id))
	_sheet_col.add_child(UiKit.label(Loc.t(title_key), "SectionLabel"))
	var box := UiKit.vbox(10)
	_sheet_col.add_child(box)
	secondary(Loc.t("world.back_to_actions"), func() -> void: _actions(id))
	return box


func _rename(id: String) -> void:
	var box := _sub(id, "world.act_rename")
	var n := _svc().get_node(id)
	var edit := LineEdit.new()
	edit.text = str(n.label) if AppState.has_label(n) else ""
	edit.placeholder_text = Loc.t("clarify.words_placeholder")
	edit.max_length = 80
	edit.custom_minimum_size.y = UiKit.button_min_h
	box.add_child(edit)
	box.add_child(UiKit.button(Loc.t("common.save"), "PrimaryButton", func() -> void:
		_svc().rename_node(id, edit.text)
		close_edit()))


func _category(id: String) -> void:
	var box := _sub(id, "world.act_category")
	var current_cat := str(_svc().get_node(id).category)
	var grid := UiKit.grid(2)
	for cat: String in _svc().get_categories():
		var b := UiKit.button(("✓ " if current_cat == cat else "") + app.category_text(cat), "ToolButton", func() -> void:
			_svc().set_node_category(id, cat)
			_actions(id))
		grid.add_child(b)
	box.add_child(grid)


func _move(id: String) -> void:
	var box := _sub(id, "world.act_move")
	box.add_child(UiKit.label(Loc.t("world.move_caption"), "CaptionLabel"))
	var grid := UiKit.grid(3)
	var dirs: Array[Array] = [
		["", []], ["world.move_back", [0, 0, -STEP]], ["", []],
		["world.move_left", [-STEP, 0, 0]], ["world.move_up", [0, STEP, 0]], ["world.move_right", [STEP, 0, 0]],
		["", []], ["world.move_front", [0, 0, STEP]], ["world.move_down", [0, -STEP, 0]],
	]
	for d: Array in dirs:
		if str(d[0]) == "":
			var c := Control.new()
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(c)
			continue
		var delta: Array = d[1]
		grid.add_child(UiKit.button(Loc.t(str(d[0])), "ToolButton", func() -> void: _svc().move_node(id, delta)))
	box.add_child(grid)


func _resize(id: String) -> void:
	var box := _sub(id, "world.act_resize")
	box.add_child(UiKit.label(Loc.t("world.resize_caption"), "CaptionLabel"))
	var row := UiKit.hbox()
	row.add_child(UiKit.button(Loc.t("world.smaller"), "", func() -> void: _svc().resize_node(id, -0.1)))
	row.add_child(UiKit.button(Loc.t("world.bigger"), "", func() -> void: _svc().resize_node(id, 0.1)))
	box.add_child(row)


func _style(id: String, picking_symbol: bool = false) -> void:
	var box := _sub(id, "world.act_style")
	var n := _svc().get_node(id)
	var current := str(AppState.visual(n, "asset", "mark"))
	box.add_child(UiKit.label(Loc.t("show.title"), "SectionLabel"))
	var row := ShowAs.row(current, n.get("stroke_group_id") != null or str(n.get("origin", "")) == "text", picking_symbol, func(choice: String) -> void:
		if choice == "symbol":
			_style(id, true)
			return
		_svc().set_node_style(id, {"asset": choice})
		_style(id))
	box.add_child(row)
	if picking_symbol or current.begins_with("symbol:"):
		box.add_child(ShowAs.symbol_grid(_svc().get_metaphor_palette(), current, func(sym: String) -> void:
			_svc().set_node_style(id, {"asset": "symbol:" + sym})
			_style(id)))
	box.add_child(UiKit.label(Loc.t("world.style_caption"), "CaptionLabel"))
	box.add_child(UiKit.label(Loc.t("world.colour"), "SectionLabel"))
	var cgrid := UiKit.grid(3)
	for c: Array in STYLE_COLOURS:
		var hex := str(c[1])
		var b2 := UiKit.button(Loc.t(str(c[0])), "ToolButton", func() -> void: _svc().set_node_style(id, {"color": hex}))
		b2.icon = UiKit.swatch_icon(Color.html(hex))
		UiKit.keep_icon_colour(b2)
		cgrid.add_child(b2)
	box.add_child(cgrid)


func _connect(id: String) -> void:
	var box := _sub(id, "world.act_connect")
	box.add_child(UiKit.label(Loc.t("world.connect_caption"), "CaptionLabel"))
	var any := false
	for raw: Variant in _svc().get_world().get("nodes", []):
		var other: Dictionary = raw
		var oid := str(other.id)
		if oid == id:
			continue
		any = true
		box.add_child(UiKit.button(app.node_title(other), "", func() -> void:
			_svc().connect_nodes(id, oid, "related_to")
			_actions(id)))
	if not any:
		box.add_child(UiKit.label(Loc.t("world.nothing_to_connect")))


func _disconnect(id: String) -> void:
	var box := _sub(id, "world.act_disconnect")
	for e: Dictionary in _svc().get_edges_of(id):
		var other := _svc().get_node(str(e.to) if str(e.from) == id else str(e.from))
		var eid := str(e.id)
		box.add_child(UiKit.button(Loc.t("world.disconnect_from", {"name": app.node_title(other)}), "", func() -> void:
			_svc().disconnect_edge(eid)
			_actions(id)))


func _hide(id: String) -> void:
	_svc().set_node_hidden(id, true)  # world_changed leaves Focus
	show_toast(Loc.t("world.hidden_note"))


func _remove(id: String) -> void:
	var box := _sub(id, "world.act_remove")
	box.add_child(UiKit.label(Loc.t("world.remove_confirm")))
	box.add_child(UiKit.button(Loc.t("world.remove_yes"), "PrimaryButton", func() -> void: _svc().remove_node(id)))


func _provenance(id: String) -> void:
	var p := _svc().get_provenance(id)
	var box := _sub(id, "world.act_provenance")
	var words: String = str(p.user_words) if p.get("user_words") != null and str(p.user_words).strip_edges() != "" else Loc.t("world.prov_no_words")
	var origin := str(p.get("origin", "drawing"))
	box.add_child(UiKit.label(Loc.t("world.prov_words", {"words": words})))
	box.add_child(UiKit.label(Loc.t("world.prov_origin_" + (origin if Loc.has("world.prov_origin_" + origin) else "drawing"))))
	box.add_child(UiKit.label(Loc.t("world.prov_category", {"category": app.category_text(str(p.get("category", "unknown")))})))
	box.add_child(UiKit.label(Loc.t("world.prov_placed_" + ("user" if str(p.get("placed_by", "")) == "user" else "generator"))))
	box.add_child(UiKit.label(Loc.t("world.prov_shape", {"shape": AppState.asset_name(str(p.get("asset", "mark")))})))
	if p.get("bridge_provenance") != null:
		box.add_child(UiKit.label(Loc.t("world.prov_bridge")))
	box.add_child(UiKit.label(Loc.t("world.prov_note"), "CaptionLabel"))
