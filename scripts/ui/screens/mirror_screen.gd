class_name MirrorScreen
extends Control
## Base for every Mirror screen. Screens are built in code from Loc strings + the active Theme,
## so the same screens are reused across variants, locales and text sizes.

var app: AppState
var args: Dictionary = {}
## Pinned area under the scrolling sheet content: the screen's one primary action lives here,
## so it is always visible without scrolling.
var dock: VBoxContainer
var _sheet_col: VBoxContainer


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(p_app: AppState, p_args: Dictionary) -> void:
	app = p_app
	args = p_args
	_build()


func _build() -> void:
	pass


## Landscape layout metrics (viewport is 780 x 360 dp).
const RAIL_W: int = 76
const PANEL_W: int = 430
## Right margin that keeps panel content clear of the top-right Help button.
const HELP_CLEARANCE: int = 48

var help_corner: Button


## Camera framing for the 3D diorama behind this screen: hero | top | world | story.
func camera_mode() -> String:
	return "hero"


## True for opaque full-page screens: the lab then skips 3D rendering altogether.
func covers_world() -> bool:
	return false


## Called after the lab has applied this screen's camera framing.
func after_framing() -> void:
	pass


## Back request (Android back / Esc). Return true when the screen consumed it.
func handle_back() -> bool:
	return false


## Called by the lab when the 3D view reports a tap (only for screens using the "world" framing).
func on_world_tapped(_id: String) -> void:
	pass


func on_world_double_tapped(_id: String) -> void:
	pass


## Root row: left rail (Back) + body, with Help top right. Returns the body container.
func layout(title: String, back_target: String = "back", show_help: bool = true) -> VBoxContainer:
	var root := HBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.add_child(side_rail(title, back_target))
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 0)
	root.add_child(body)
	if show_help:
		add_help_corner()
	return body


## `title` is kept as the rail's tooltip for screen readers / tooling, not drawn.
func side_rail(title: String, back_target: String) -> Control:
	var pad := UiKit.margin(16, 12, 8, 16)
	pad.custom_minimum_size.x = RAIL_W
	var col := UiKit.vbox(8)
	col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.tooltip_text = title
	pad.add_child(col)
	if back_target != "":
		col.add_child(back_button("back", back_target))
	return pad


func back_button(kind: String, back_target: String) -> Button:
	var back := UiKit.button("", "IconButton", _on_back.bind(back_target))
	back.icon = InkIcons.texture(kind)
	back.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.custom_minimum_size = Vector2(52, 52)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	name_button(back, Loc.t("common.back"))
	return back


## Tooltip and accessible name for icon-only buttons.
func name_button(b: Button, name_text: String) -> void:
	b.tooltip_text = name_text
	if "accessibility_name" in b:
		b.set("accessibility_name", name_text)


## The small "?" Help button, in the same top-right spot on every screen that shows it.
func add_help_corner() -> Button:
	var help := UiKit.button("", "IconButton", func() -> void: app.go("safety"))
	help.icon = InkIcons.texture("help")
	help.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_button(help, Loc.t("common.help"))
	help.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	help.offset_left = -60
	help.offset_right = -12
	help.offset_top = 10
	help.offset_bottom = 58
	help.custom_minimum_size = Vector2(48, 48)
	help.add_theme_constant_override("icon_max_width", 24)
	add_child(help)
	help_corner = help
	return help


func _on_back(target: String) -> void:
	if target == "back":
		app.back()
	else:
		app.go(target)


## Right-hand panel, full height: scrollable content (returned) plus the pinned `dock` for the
## primary action. The 3D world stays visible to its left.
func sheet(body: BoxContainer, width: int = PANEL_W) -> VBoxContainer:
	var p := UiKit.panel("SheetPanel")
	p.custom_minimum_size.x = width
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(p)
	return _panel_content(p, true)


## Full-width page (lists, settings, canvas): scrolling column, pinned dock.
func page(body: BoxContainer, scrolls: bool = true) -> VBoxContainer:
	var bg := UiKit.panel("SheetPanel")
	bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(bg)
	return _panel_content(bg, scrolls)


func _panel_content(panel: PanelContainer, scrolls: bool) -> VBoxContainer:
	var outer := UiKit.vbox(12)
	outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(outer)
	var col := UiKit.vbox(12)
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if scrolls:
		var sc := UiKit.scroll()
		outer.add_child(sc)
		var pad := UiKit.margin(0, 0, HELP_CLEARANCE if help_corner != null else 6, 6)  # shadow room / Help
		pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(pad)
		pad.add_child(col)
	else:
		outer.add_child(col)
	dock = UiKit.vbox(8)
	outer.add_child(dock)
	_sheet_col = col
	return col


## Removes everything from the sheet/page column and the dock.
func clear_sheet() -> void:
	for box: Control in [_sheet_col, dock]:
		if box != null:
			for c: Node in box.get_children():
				c.queue_free()


## The screen's single primary action, pinned at the bottom.
func primary(text: String, cb: Callable) -> Button:
	var b := UiKit.button(text, "PrimaryButton", cb)
	dock.add_child(b)
	return b


## Optional low-emphasis actions beside/below the primary one (text buttons, never yellow).
func secondary(text: String, cb: Callable) -> Button:
	var b := UiKit.text_button(text, cb)
	dock.add_child(b)
	return b
