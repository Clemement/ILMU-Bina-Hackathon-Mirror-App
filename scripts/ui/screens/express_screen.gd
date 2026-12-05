extends MirrorScreen
## 3. Express canvas: a near full-screen drawing surface with a slim icon rail (pen, eraser, lasso,
## shapes/symbols, "Aa" typed note), with colour, line width, undo / redo / clear in a small bar,
## and Skip / Next. Symbols have no preset meaning,
## and lasso grouping only changes stroke_group ids. "tell" mode is the text-only variant.

const INKS: Array[Array] = [
	["ink.navy", "#1F2240"], ["ink.blue", "#2F5DA8"], ["ink.teal", "#1F7A8C"], ["ink.green", "#2F7A4F"],
	["ink.amber", "#B5741A"], ["ink.red", "#B03A3A"], ["ink.purple", "#6A4C9C"], ["ink.grey", "#6F7080"],
]
const WIDTH_MIN: float = 0.003
const WIDTH_MAX: float = 0.036
const MARGIN: float = 24.0
const TOOL_W: float = 64.0
const CELL: float = 48.0
const BACK_TOP: float = 6.0  ## Back, then "?", head the rail.
const HELP_TOP: float = 60.0
const RAIL_TOP: float = 112.0
const CANVAS_RIGHT: float = 76.0  ## Rail plus its gap to the screen edge.


## Round colour dot filled with its colour; the chosen one gets an ink ring. All dots share one
## texture (plain row, ringed row), so the whole palette costs a single draw call.
class Dot extends Button:
	var index: int = 0:
		set(v):
			index = v
			queue_redraw()
	var colour: Color:
		get:
			return Color.html(str(INKS[index][1]))
	var ringed: bool = false
	static var _atlas: Texture2D

	func _init() -> void:
		theme_type_variation = "RailButton"
		custom_minimum_size = Vector2(48, 48)

	static func _sheet() -> Texture2D:
		if _atlas == null:
			var body := ""
			for i in INKS.size():
				for row in 2:
					var cx := 24 + 48 * i
					var cy := 24 + 48 * row
					body += "<circle cx='%d' cy='%d' r='13' fill='%s' stroke='#1F2240' stroke-width='1.5'/>" % [cx, cy, INKS[i][1]]
					if row == 1:
						body += "<circle cx='%d' cy='%d' r='18' fill='none' stroke='#1F2240' stroke-width='2.5'/>" % [cx, cy]
			var img := Image.new()
			img.load_svg_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='96'>%s</svg>" % [48 * INKS.size(), body], 3.0)
			_atlas = ImageTexture.create_from_image(img)
		return _atlas

	func _draw() -> void:
		draw_texture_rect_region(_sheet(), Rect2(size * 0.5 - Vector2(24, 24), Vector2(48, 48)),
			Rect2(144.0 * index, 144.0 if ringed else 0.0, 144.0, 144.0))


## A dot the size and colour of the line being drawn.
class WidthPreview extends Control:
	var colour: Color = Color.BLACK
	var diameter: float = 6.0

	func _draw() -> void:
		draw_circle(size * 0.5, maxf(1.0, diameter * 0.5), colour, true, -1.0, true)


var mode: String = "draw"
var canvas: DrawCanvas
var tool_buttons: Dictionary = {}  ## "pen" | "eraser" | "lasso" | "stamp" | "text" -> Button
var note_popover: PanelContainer
var note_edit: LineEdit
var note_add_button: Button
var _note_at: Vector2 = Vector2(0.5, 0.5)
var colour_button: Dot
var width_button: Button  ## In the history bar: the rail has no room for it.
var back_corner: Button
var history_bar: PanelContainer
var next_row: HBoxContainer
var hint: Control
var _hint_timer: Timer
var undo_button: Button
var redo_button: Button
var clear_button: Button
var next_button: Button
var skip_button: Button
var popovers: Dictionary = {}  ## "shapes" | "colour" | "width" -> PanelContainer
var colour_dots: Array[Button] = []
var shape_buttons: Dictionary = {}
var symbol_buttons: Dictionary = {}
var stamp_tabs: Dictionary = {}  ## "shapes" | "symbols" -> tab Button
var _stamp_pages: Dictionary = {}
var width_slider: HSlider
var width_preview: WidthPreview
var action_bar: PanelContainer
var move_button: Button
var group_button: Button
var ungroup_button: Button
var delete_button: Button
var confirm_sheet: Control
var keep_button: Button
var confirm_clear_button: Button
var _tell_edit: TextEdit


func camera_mode() -> String:
	return "top"


func covers_world() -> bool:
	return true


func handle_back() -> bool:
	if confirm_sheet != null and confirm_sheet.visible:
		confirm_sheet.visible = false
		return true
	if _open_popover() != "":
		_close_popovers()
		return true
	if canvas != null and not app.canvas.selection.is_empty():
		app.canvas.clear_selection()
		return true
	return false


func _build() -> void:
	mode = str(args.get("mode", "draw"))
	if mode == "tell":
		var body := layout(Loc.t("express.title_tell"), "back", true)
		var col := page(body, false)
		col.add_theme_constant_override("separation", 12)
		_build_tell(col)
	else:
		_build_draw()


func _build_tell(col: VBoxContainer) -> void:
	var head := UiKit.vbox(4)
	head.add_child(UiKit.label(Loc.t("express.tell_prompt"), "SectionLabel"))
	head.add_child(UiKit.label(Loc.t("express.tell_caption"), "CaptionLabel"))
	var head_pad := UiKit.margin(0, 0, HELP_CLEARANCE, 0)
	head_pad.add_child(head)
	col.add_child(head_pad)
	_tell_edit = TextEdit.new()
	_tell_edit.placeholder_text = Loc.t("express.tell_placeholder")
	_tell_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_tell_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tell_edit.custom_minimum_size.y = 160
	_tell_edit.text = app.tell_text
	col.add_child(_tell_edit)
	var row := UiKit.hbox(12)
	var skip := UiKit.text_button(Loc.t("common.skip"), func() -> void: app.go("world"))
	skip.size_flags_stretch_ratio = 0.6
	row.add_child(skip)
	var next := UiKit.button(Loc.t("express.next"), "PrimaryButton", _tell_next)
	next.icon = InkIcons.texture("chevron")
	next.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(next)
	dock.add_child(row)


func _tell_next() -> void:
	app.tell_text = _tell_edit.text.strip_edges()
	if app.tell_text == "":
		app.go("world")
		return
	app.clarify_group = -1
	app.go("clarify", {"source": "text"})


# --- drawing -----------------------------------------------------------------------------------

func _build_draw() -> void:
	var title := Loc.t("express.title_" + mode)
	var bg := UiKit.panel("SheetPanel")
	_pin(bg, 0, 0, 1, 1, -4, -4, 4, 4)  # its edge lines sit just off screen
	bg.tooltip_text = title
	add_child(bg)

	canvas = DrawCanvas.new()
	canvas.paper = app.preset.paper
	canvas.frame_color = ThemeFactory.INK
	canvas.bind(app.canvas)
	canvas.ink = app.ink_color
	canvas.ink_picked = app.ink_picked
	canvas.width = app.ink_width
	canvas.tooltip_text = title
	_pin(canvas, 0, 0, 1, 1, MARGIN, MARGIN, -CANVAS_RIGHT, -MARGIN)
	add_child(canvas)
	canvas.model_changed.connect(_refresh)
	canvas.shape_tapped.connect(_on_shape_tapped)
	canvas.note_requested.connect(_ask_note)
	canvas.touched.connect(_close_popovers)
	canvas.resized.connect(_refresh)

	if mode == "neutral":
		var banner := UiKit.label(Loc.t("express.neutral_banner"), "CaptionLabel")
		banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pin(banner, 0, 0, 1, 0, MARGIN, 2, -CANVAS_RIGHT, MARGIN - 2)  # above the canvas, not in it
		add_child(banner)

	# Back and Help are twin round buttons at the head of the rail; the canvas holds neither.
	back_corner = back_button("chevron_left", "back")
	back_corner.custom_minimum_size = Vector2(CELL, CELL)
	back_corner.add_theme_constant_override("icon_max_width", 24)
	_pin(back_corner, 1, 0, 1, 0, -60, BACK_TOP, -12, BACK_TOP + CELL)
	add_child(back_corner)
	var help := add_help_corner()
	help.offset_top = HELP_TOP
	help.offset_bottom = HELP_TOP + CELL

	_build_rail()
	_build_history()
	_build_next()
	_build_popovers()
	_build_action_bar()
	_build_confirm()
	_build_hint()

	_set_tool("stamp" if mode == "symbols" else "pen")
	_refresh()


func _pin(c: Control, al: float, at: float, ar: float, ab: float, l: float, t: float, r: float, b: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b


func _rail_button(kind: String, name_key: String, cb: Callable) -> Button:
	var b := UiKit.button("", "RailButton", cb)
	b.icon = InkIcons.texture(kind)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(CELL, CELL)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	name_button(b, Loc.t(name_key))
	return b


func _build_rail() -> void:
	var rail := VBoxContainer.new()
	rail.add_theme_constant_override("separation", 0)
	_pin(rail, 1, 0, 1, 0, -(TOOL_W + 4), RAIL_TOP, -4, RAIL_TOP + CELL * 5)
	add_child(rail)
	var group := ButtonGroup.new()
	for entry: Array in [["pen", "pencil", "express.tool_pen"], ["eraser", "eraser", "express.tool_eraser"],
			["lasso", "lasso", "express.tool_lasso"], ["stamp", "shapes", "express.tool_shapes"], ["text", "text", "express.tool_text"]]:
		var id: String = entry[0]
		var b := _rail_button(entry[1], entry[2], _set_tool.bind(id))
		b.toggle_mode = true
		b.button_group = group
		tool_buttons[id] = b
		rail.add_child(b)



## Colour, line width, undo, redo and clear sit in a small bar over the canvas corner: the rail holds
## back, Help and five tools, which is all that fits in 360 dp at 48 dp each.
func _build_history() -> void:
	var bar := UiKit.panel("PopPanel")
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	bar.add_child(row)
	undo_button = _rail_button("undo", "express.undo", func() -> void: app.canvas.undo())
	redo_button = _rail_button("redo", "express.redo", func() -> void: app.canvas.redo())
	clear_button = _rail_button("trash", "express.clear", _ask_clear)
	width_button = _rail_button("line_width", "express.width", _toggle_popover.bind("width"))
	colour_button = Dot.new()
	colour_button.index = _ink_index()
	colour_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	colour_button.pressed.connect(_toggle_popover.bind("colour"))
	row.add_child(colour_button)
	_name_colour()
	for b: Button in [width_button, undo_button, redo_button, clear_button]:
		row.add_child(b)
	history_bar = bar
	_pin(bar, 0, 1, 0, 1, MARGIN + 8, -MARGIN - 62, MARGIN + 8, -MARGIN - 8)
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(bar)


func _build_next() -> void:
	var row := HBoxContainer.new()
	next_row = row
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin(row, 1, 1, 1, 1, -CANVAS_RIGHT - 320, -MARGIN - 62, -CANVAS_RIGHT - 10, -MARGIN - 10)
	add_child(row)
	if mode == "neutral":
		next_button = UiKit.button(Loc.t("express.done_neutral"), "PrimaryButton", func() -> void: app.back())
	else:
		skip_button = UiKit.text_button(Loc.t("common.skip"), func() -> void: app.go("world"))
		skip_button.size_flags_horizontal = Control.SIZE_SHRINK_END
		row.add_child(skip_button)
		next_button = UiKit.button(Loc.t("express.next"), "PrimaryButton", _draw_next)
		next_button.icon = InkIcons.texture("chevron")
		next_button.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	next_button.autowrap_mode = TextServer.AUTOWRAP_OFF
	next_button.custom_minimum_size.x = 120
	next_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(next_button)


# --- popovers --------------------------------------------------------------------------------

## Shapes tool: two tabs, simple shapes and the optional symbol palette (no preset meanings).
func _build_stamps() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	col.add_child(tabs)
	var tab_group := ButtonGroup.new()
	for key: String in ["shapes", "symbols"]:
		var t := UiKit.button(Loc.t("express.tab_" + key), "RailButton", _show_stamp_tab.bind(key))
		t.autowrap_mode = TextServer.AUTOWRAP_OFF
		t.custom_minimum_size = Vector2(96, CELL)
		t.toggle_mode = true
		t.button_group = tab_group
		stamp_tabs[key] = t
		tabs.add_child(t)
	var picked := ButtonGroup.new()  # one choice across both tabs
	var symbols := app.service.get_metaphor_palette().filter(func(id: String) -> bool: return CanvasBuffer.SYMBOLS.has(id))
	for entry: Array in [["shapes", CanvasBuffer.SHAPES, shape_buttons, "shape_", "express.shape_"],
			["symbols", symbols, symbol_buttons, "symbol_", "metaphor."]]:
		var grid := UiKit.grid(6)
		grid.add_theme_constant_override("h_separation", 0)
		grid.add_theme_constant_override("v_separation", 0)
		for id: String in entry[1]:
			var b := _rail_button(str(entry[3]) + id, str(entry[4]) + id, func() -> void:
				canvas.stamp_id = id
				_close_popovers())
			b.toggle_mode = true
			b.button_group = picked
			if entry[0] == "symbols":  # more detail than a tool glyph
				b.add_theme_constant_override("icon_max_width", 28)
			(entry[2] as Dictionary)[id] = b
			grid.add_child(b)
		_stamp_pages[entry[0]] = grid
		col.add_child(grid)
	var p := UiKit.panel("PopPanel")
	p.add_child(col)
	# Grows up and left from the lower right, next to the tool, so two rows always fit.
	_pin(p, 1, 1, 1, 1, -(TOOL_W + 12) - 200, -68, -(TOOL_W + 12), -12)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.visible = false
	add_child(p)
	popovers["shapes"] = p
	# "Build with symbols" starts on Symbols with nothing chosen for the user.
	if mode == "symbols":
		canvas.stamp_id = ""
		_show_stamp_tab("symbols")
	else:
		canvas.stamp_id = CanvasBuffer.SHAPES[0]
		(shape_buttons[canvas.stamp_id] as Button).button_pressed = true
		_show_stamp_tab("shapes")


func _show_stamp_tab(key: String) -> void:
	(stamp_tabs[key] as Button).button_pressed = true
	for k: String in _stamp_pages:
		(_stamp_pages[k] as Control).visible = k == key
	var p := popovers.get("shapes") as Control
	if p != null:  # shrink back to the new page's size
		p.offset_left = p.offset_right
		p.offset_top = p.offset_bottom



## `rail_row` < 0 opens it above the history bar instead of beside the rail.
func _popover(key: String, content: Control, rail_row: int, w: float) -> void:
	var p := UiKit.panel("PopPanel")
	p.add_child(content)
	if rail_row < 0:
		_pin(p, 0, 1, 0, 1, MARGIN + 8, -156, MARGIN + 8 + w, -100)
		p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	else:
		var top := minf(RAIL_TOP + CELL * rail_row - 4.0, 360.0 - 72.0)
		_pin(p, 1, 0, 1, 0, -(TOOL_W + 12) - w, top, -(TOOL_W + 12), top + 56)
		p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.visible = false
	add_child(p)
	popovers[key] = p


func _build_popovers() -> void:
	_build_stamps()
	_build_note()

	var dots := HBoxContainer.new()
	dots.add_theme_constant_override("separation", 0)
	for i in INKS.size():
		var d := Dot.new()
		d.index = i
		d.ringed = i == _ink_index()
		name_button(d, Loc.t(str(INKS[i][0])))
		d.pressed.connect(_set_colour.bind(i))
		colour_dots.append(d)
		dots.add_child(d)
	_popover("colour", dots, -1, 396)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	width_slider = HSlider.new()
	width_slider.min_value = WIDTH_MIN
	width_slider.max_value = WIDTH_MAX
	width_slider.step = 0.0
	width_slider.value = canvas.width
	width_slider.custom_minimum_size = Vector2(220, 48)
	width_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	width_slider.tooltip_text = Loc.t("express.width")
	if "accessibility_name" in width_slider:
		width_slider.set("accessibility_name", Loc.t("express.width"))
	_style_slider(width_slider)
	# Three guide dots under the track; the slider itself stays continuous.
	width_slider.draw.connect(func() -> void:
		for f: float in [0.25, 0.5, 0.75]:
			width_slider.draw_circle(Vector2(12.0 + (width_slider.size.x - 24.0) * f, width_slider.size.y * 0.5 + 14.0), 2.5, ThemeFactory.INK, true, -1.0, true))
	width_slider.value_changed.connect(_set_width)
	var pad := UiKit.margin(10, 0, 0, 0)
	pad.add_child(width_slider)
	row.add_child(pad)
	width_preview = WidthPreview.new()
	width_preview.custom_minimum_size = Vector2(48, 48)
	row.add_child(width_preview)
	_popover("width", row, -1, 300)
	_update_preview()


func _style_slider(s: HSlider) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = ThemeFactory.INK
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	for key: String in ["slider", "grabber_area", "grabber_area_highlight"]:
		s.add_theme_stylebox_override(key, track)
	var img := Image.new()
	img.load_svg_from_string("<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24'><circle cx='12' cy='12' r='10' fill='#FFFFFF' stroke='#1F2240' stroke-width='2.5'/></svg>")
	var knob := ImageTexture.create_from_image(img)
	for key2: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		s.add_theme_icon_override(key2, knob)


## "Aa": a short typed note placed where the user tapped. It is its own part; nothing is read into it.
func _build_note() -> void:
	note_popover = UiKit.panel("PopPanel")
	var row := UiKit.hbox(8)
	note_popover.add_child(row)
	note_edit = LineEdit.new()
	note_edit.max_length = CanvasBuffer.NOTE_MAX_CHARS
	note_edit.placeholder_text = Loc.t("express.note_placeholder")
	note_edit.custom_minimum_size = Vector2(260, CELL)
	note_edit.text_submitted.connect(func(_t: String) -> void: add_note())
	row.add_child(note_edit)
	note_add_button = UiKit.button(Loc.t("express.note_add"), "PrimaryButton", add_note)
	note_add_button.custom_minimum_size = Vector2(88, CELL)
	row.add_child(note_add_button)
	_pin(note_popover, 0.5, 0, 0.5, 0, -200, MARGIN + 10, 160, MARGIN + 74)
	note_popover.grow_horizontal = Control.GROW_DIRECTION_BOTH
	note_popover.visible = false
	add_child(note_popover)
	popovers["note"] = note_popover


func _ask_note(at: Vector2) -> void:
	_close_popovers()
	_note_at = at
	note_edit.text = ""
	note_popover.visible = true
	note_edit.grab_focus()


func add_note() -> void:
	var s := app.canvas.add_note(note_edit.text, _note_at, canvas.ink, canvas.ink_picked)
	note_popover.visible = false
	note_edit.text = ""
	if s != null:
		_refresh()


func _open_popover() -> String:
	for key: String in popovers:
		if (popovers[key] as Control).visible:
			return key
	return ""


func _close_popovers() -> void:
	for key: String in popovers:
		(popovers[key] as Control).visible = false


func _toggle_popover(key: String) -> void:
	var show := not (popovers[key] as Control).visible
	_close_popovers()
	(popovers[key] as Control).visible = show


func _set_tool(t: String) -> void:
	var was := canvas.tool
	var shapes_open := _open_popover() == "shapes"
	_close_popovers()
	if was != t:
		canvas.set_tool(t)
	(tool_buttons[t] as Button).button_pressed = true
	if t == "stamp":
		(popovers["shapes"] as Control).visible = not (was == t and shapes_open)
	_refresh()


func _set_colour(i: int) -> void:
	canvas.ink = Color.html(str(INKS[i][1]))
	app.ink_color = canvas.ink
	canvas.ink_picked = true
	app.ink_picked = true
	for k in colour_dots.size():
		var d := colour_dots[k] as Dot
		d.ringed = k == i
		d.queue_redraw()
	colour_button.index = i
	_name_colour()
	_update_preview()
	_close_popovers()


func _ink_index() -> int:
	for i in INKS.size():
		if Color.html(str(INKS[i][1])).is_equal_approx(canvas.ink):
			return i
	return 0


## The current colour is also given in words, never by colour alone.
func _name_colour() -> void:
	name_button(colour_button, Loc.t("express.colour_current", {"name": Loc.t(str(INKS[_ink_index()][0]))}))


func _set_width(v: float) -> void:
	canvas.width = v
	app.ink_width = v
	_update_preview()


func _update_preview() -> void:
	if width_preview == null:
		return
	width_preview.colour = canvas.ink
	width_preview.diameter = maxf(2.0, canvas.width * maxf(canvas.size.x, 680.0))
	width_preview.queue_redraw()


# --- lasso action bar ------------------------------------------------------------------------

func _build_action_bar() -> void:
	action_bar = UiKit.panel("PopPanel")
	action_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	action_bar.add_child(row)
	move_button = _rail_button("move", "express.move", func() -> void:
		canvas.move_armed = move_button.button_pressed)
	move_button.toggle_mode = true
	group_button = _rail_button("group", "express.group", func() -> void: app.canvas.group_selection())
	ungroup_button = _rail_button("ungroup", "express.ungroup", func() -> void: app.canvas.ungroup_selection())
	delete_button = _rail_button("trash", "express.delete", func() -> void: app.canvas.delete_selection())
	for b: Button in [move_button, group_button, ungroup_button, delete_button]:
		row.add_child(b)
	action_bar.visible = false
	add_child(action_bar)


## Next to the selection: above if there is room, else below, else beside it, else over its top edge.
func _place_action_bar() -> void:
	var show := canvas.tool == "lasso" and not app.canvas.selection.is_empty() and not canvas.looping and not canvas.moving
	action_bar.visible = show
	move_button.set_pressed_no_signal(canvas.move_armed)
	if not show:
		return
	group_button.disabled = not app.canvas.can_group()
	ungroup_button.disabled = not app.canvas.can_ungroup()
	var bar := action_bar.get_combined_minimum_size()
	var sel := canvas.selection_rect()
	if canvas.loop.size() > 2:  # keep clear of the dashed loop too
		var content := canvas.content_rect()
		for p: Vector2 in canvas.loop:
			sel = sel.expand(content.position + p * content.size)
	sel.position += canvas.position
	var area := Rect2(canvas.position, canvas.size)
	var top_limit := area.position.y + 4.0
	var bottom_limit := area.end.y - 70.0  # keep clear of the history bar and Skip / Next
	var y := sel.position.y - bar.y - 10.0
	var x := sel.get_center().x - bar.x * 0.5
	if y < top_limit:
		y = sel.end.y + 10.0
		if y + bar.y > bottom_limit:
			y = sel.get_center().y - bar.y * 0.5
			if sel.end.x + 10.0 + bar.x <= area.end.x - 8.0:
				x = sel.end.x + 10.0
			elif sel.position.x - 10.0 - bar.x >= area.position.x + 8.0:
				x = sel.position.x - 10.0 - bar.x
			else:
				y = sel.position.y + 6.0
	y = clampf(y, top_limit, maxf(top_limit, bottom_limit - bar.y))
	x = clampf(x, area.position.x + 8.0, maxf(area.position.x + 8.0, area.end.x - bar.x - 8.0))
	action_bar.position = Vector2(x, y)
	action_bar.size = bar


# --- shape hint ------------------------------------------------------------------------------

func _build_hint() -> void:
	var p := UiKit.panel("ToastPanel")
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.theme_type_variation = "SectionLabel"
	l.text = Loc.t("express.drag_hint")
	p.add_child(l)
	_pin(p, 0.5, 0, 0.5, 0, -26, MARGIN + 16, -26, MARGIN + 16)  # centred on the canvas
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.visible = false
	add_child(p)
	hint = p
	_hint_timer = Timer.new()
	_hint_timer.one_shot = true
	_hint_timer.wait_time = 4.0
	_hint_timer.timeout.connect(func() -> void: hint.visible = false)
	add_child(_hint_timer)


## Shown once per session, the first time a tap makes nothing.
func _on_shape_tapped() -> void:
	if app.shape_hint_shown:
		return
	app.shape_hint_shown = true
	hint.visible = true
	_hint_timer.start()


# --- clear -----------------------------------------------------------------------------------

func _build_confirm() -> void:
	confirm_sheet = Control.new()
	confirm_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	confirm_sheet.visible = false
	add_child(confirm_sheet)
	var scrim := ColorRect.new()
	scrim.color = Color(ThemeFactory.INK, 0.35)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	confirm_sheet.add_child(scrim)
	var sheet := UiKit.panel("MenuPanel")
	_pin(sheet, 0.5, 1, 0.5, 1, -200, -140, 200, 0)
	sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	confirm_sheet.add_child(sheet)
	var col := UiKit.vbox(14)
	sheet.add_child(col)
	var q := UiKit.label(Loc.t("express.clear_confirm"), "SectionLabel")
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(q)
	var row := UiKit.hbox(12)
	confirm_clear_button = UiKit.button(Loc.t("express.clear"), "", func() -> void:
		confirm_sheet.visible = false
		app.canvas.clear())
	row.add_child(confirm_clear_button)
	keep_button = UiKit.button(Loc.t("express.keep"), "PrimaryButton", func() -> void: confirm_sheet.visible = false)
	row.add_child(keep_button)
	col.add_child(row)


func _ask_clear() -> void:
	_close_popovers()
	confirm_sheet.visible = true


# --- state -----------------------------------------------------------------------------------

func _refresh() -> void:
	if canvas == null or action_bar == null:
		return
	if hint != null and not app.canvas.strokes.is_empty() and canvas.active_shape != null:
		hint.visible = false
	var model := app.canvas
	undo_button.disabled = not model.can_undo()
	redo_button.disabled = not model.can_redo()
	clear_button.disabled = model.strokes.is_empty()
	if mode != "neutral":
		next_button.disabled = model.strokes.is_empty()
	_place_action_bar()


func _draw_next() -> void:
	var model := app.canvas
	if model.strokes.is_empty():
		return
	app.clarify_group = -1  # Clarify preselects: last lasso group, else the first
	app.go("clarify", {"source": "drawing"})
