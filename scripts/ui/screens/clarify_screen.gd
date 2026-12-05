extends MirrorScreen
## 4. Clarify sheet: one highlighted part, one neutral question, all answers optional and dismissable.
## Tapping another part switches to it. After an answer or a skip: "Another part?" or "Done"; the
## user is never asked to go through every part.

const OPTIONS: Array[String] = ["situation", "thought", "feeling", "body", "behaviour", "just_drawing", "unsure", "custom"]

var canvas: DrawCanvas
var _col: VBoxContainer
var _choice: String = ""
var another_button: Button
var done_button: Button
var skip_button: Button
var show_as: String = "drawing"  ## "drawing" | "symbol:<id>" | "mark": the user's explicit choice
var show_row: HBoxContainer
var symbol_grid: GridContainer
var add_button: Button


func camera_mode() -> String:
	return "top"


func covers_world() -> bool:
	return true


func _build() -> void:
	var from_text := str(args.get("source", "drawing")) == "text"
	if not from_text and app.canvas.strokes.is_empty():
		_seed_demo_strokes()
	app.clarify_group = -1 if from_text else _preselect()
	var body := layout(Loc.t("clarify.title"), "back", true)
	var split := UiKit.hbox(0)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(split)
	var m := UiKit.margin(0, 16, 16, 16)
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(m)
	if from_text:
		var card := UiKit.panel("CardPanel")
		card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var quote := UiKit.label("“" + app.tell_text.left(240) + "”")
		card.add_child(quote)
		m.add_child(card)
	else:
		canvas = DrawCanvas.new()
		canvas.read_only = true
		canvas.paper = app.preset.paper
		canvas.frame_color = ThemeFactory.INK
		canvas.highlight_group = app.clarify_group
		canvas.bind(app.canvas)
		canvas.group_tapped.connect(_show_part)
		m.add_child(canvas)
	_col = sheet(split, 450)
	if from_text:
		_show_question()
	else:
		_show_part(app.clarify_group)


## A part counts as open until it is skipped or has an object that still exists.
func _is_open(g: int) -> bool:
	if not app.canvas.resolved.has(g):
		return true
	var node_id := str(app.canvas.resolved[g])
	return node_id != "" and app.service.get_node(node_id).is_empty()


func _is_added(g: int) -> bool:
	return str(app.canvas.resolved.get(g, "")) != "" and not _is_open(g)


## The group made last with the lasso, else the first; parts already dealt with give way to open ones.
func _preselect() -> int:
	var lasso := app.canvas.last_lasso_group()
	var all := app.canvas.groups()
	if lasso >= 0 and _is_open(lasso):
		return lasso
	for g: int in all:
		if _is_open(g):
			return g
	return lasso if lasso >= 0 else all[0]


## The next open part after the current one, or -1.
func next_part() -> int:
	if app.clarify_group < 0:
		return -1
	var all := app.canvas.groups()
	var at := all.find(app.clarify_group)
	for step in range(1, all.size()):
		var g: int = all[(at + step) % all.size()]
		if _is_open(g):
			return g
	return -1


func _show_part(g: int) -> void:
	app.clarify_group = g
	canvas.highlight_group = g
	canvas.queue_redraw()
	if _is_added(g):
		_show_after("clarify.already", "clarify.saved_caption")
	else:
		_show_question()


## Synthetic example (the "lone circle" plus a small group) used when the lab jumps straight here.
func _seed_demo_strokes() -> void:
	var circle := CanvasBuffer.Stroke.new()
	for i in 33:
		var a := TAU * float(i) / 32.0
		circle.points.append(Vector2(0.78 + cos(a) * 0.1, 0.3 + sin(a) * 0.08))
		circle.times.append(float(i) * 16.0)
	app.canvas.add_stroke(circle)
	for k in 3:
		var s := CanvasBuffer.Stroke.new()
		for i in 21:
			var a2 := TAU * float(i) / 20.0
			s.points.append(Vector2(0.25 + k * 0.09 + cos(a2) * 0.045, 0.62 + sin(a2) * 0.04 + (k % 2) * 0.05))
			s.times.append(float(i) * 16.0)
		app.canvas.add_stroke(s)


## Removes the old content at once, so a rebuilt step never sits beside the one before it.
func _clear() -> void:
	for box: Control in [_col, dock]:
		for child: Node in box.get_children():
			box.remove_child(child)
			child.queue_free()
	another_button = null
	done_button = null
	skip_button = null


func _show_question() -> void:
	_clear()
	var top := UiKit.hbox(8)
	var head := UiKit.vbox(2)
	head.add_child(UiKit.label(Loc.t("clarify.question"), "SectionLabel"))
	var parts := canvas != null and app.canvas.groups().size() > 1
	head.add_child(UiKit.label(Loc.t("clarify.caption_parts" if parts else "clarify.caption"), "CaptionLabel"))
	top.add_child(head)
	var skip := UiKit.text_button(Loc.t("clarify.opt_skip"), _on_option.bind("skip"))
	skip_button = skip
	skip.size_flags_horizontal = Control.SIZE_SHRINK_END
	skip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(skip)
	_col.add_child(top)
	var grid := UiKit.grid(2)
	grid.add_theme_constant_override("v_separation", 8)
	for opt: String in OPTIONS:
		var b := UiKit.button(Loc.t("clarify.opt_" + opt), "ChipButton", _on_option.bind(opt))
		b.custom_minimum_size.y = 48
		grid.add_child(b)
	_col.add_child(grid)
	# No yellow here: every answer, including skipping (top right), is equally fine.


func _on_option(opt: String) -> void:
	_choice = opt
	show_as = "drawing"
	match opt:
		"skip":
			if canvas == null:
				app.go("world")
			else:
				app.canvas.resolved[app.clarify_group] = ""
				_show_after("clarify.skipped", "clarify.skipped_caption")
		"custom":
			_ask_words(true)
		_:
			_ask_words(false)


## Optional follow-up for the user's own words. One question at a time; skippable.
func _ask_words(custom: bool) -> void:
	_clear()
	var head := UiKit.vbox(4)
	head.add_child(UiKit.label(Loc.t("clarify.custom_prompt") if custom else Loc.t("clarify.words_prompt"), "TitleLabel"))
	head.add_child(UiKit.label(Loc.t("clarify.words_caption"), "CaptionLabel"))
	_col.add_child(head)
	var edit := LineEdit.new()
	edit.placeholder_text = Loc.t("clarify.words_placeholder")
	edit.max_length = 80
	edit.custom_minimum_size.y = UiKit.button_min_h
	_col.add_child(edit)
	_col.add_child(UiKit.label(Loc.t("show.title"), "SectionLabel"))
	var holder := UiKit.vbox(6)
	_col.add_child(holder)
	_show_as_ui(holder, false)
	add_button = primary(Loc.t("clarify.add_to_world"), func() -> void: _commit(edit.text))
	secondary(Loc.t("clarify.skip_words"), func() -> void: _commit(""))


## "Show it as": My drawing (default) / A symbol (opens the symbol picker) / A simple mark.
func _show_as_ui(holder: VBoxContainer, picking: bool) -> void:
	for c: Node in holder.get_children():
		holder.remove_child(c)
		c.queue_free()
	var current := "mark" if show_as == "mark" else (show_as if show_as.begins_with("symbol:") else "sculpture")
	show_row = ShowAs.row(current, canvas == null, picking, func(choice: String) -> void:
		if choice == "symbol":
			_show_as_ui(holder, true)
			return
		show_as = choice
		_show_as_ui(holder, false))
	holder.add_child(show_row)
	symbol_grid = null
	if picking or show_as.begins_with("symbol:"):
		symbol_grid = ShowAs.symbol_grid(app.service.get_metaphor_palette(), show_as, func(sym: String) -> void:
			show_as = "symbol:" + sym
			_show_as_ui(holder, false))
		holder.add_child(symbol_grid)


func _commit(words: String) -> void:
	var from_text := str(args.get("source", "")) == "text"
	var payload := {"source": "text" if from_text else "drawing", "choice": _choice, "words": words.strip_edges().left(80), "show_as": show_as}
	if from_text:
		payload["text"] = app.tell_text
	else:
		payload["stroke_group"] = app.canvas.group_payload(app.clarify_group)
	var res := app.service.create_node_from_clarification(payload)
	_clear()
	if not bool(res.get("ok", false)):
		_col.add_child(UiKit.label(Loc.t("common.error_generic"), "TitleLabel"))
		primary(Loc.t("clarify.see_world"), func() -> void: app.go("world"))
		return
	app.selected_id = str((res.get("node", {}) as Dictionary).get("id", ""))
	if not from_text:
		app.canvas.resolved[app.clarify_group] = app.selected_id
	_show_after("clarify.saved", "clarify.saved_caption")


## After an answer or a skip: offer one more part if any is open. Done is always there.
func _show_after(title_key: String, caption_key: String) -> void:
	_clear()
	var head := UiKit.vbox(4)
	head.add_child(UiKit.label(Loc.t(title_key), "TitleLabel"))
	head.add_child(UiKit.label(Loc.t(caption_key), "CaptionLabel"))
	_col.add_child(head)
	var row := UiKit.hbox(12)
	dock.add_child(row)
	var upcoming := next_part()
	if upcoming >= 0:
		another_button = UiKit.button(Loc.t("clarify.another_part"), "", _show_part.bind(upcoming))
		row.add_child(another_button)
	done_button = UiKit.button(Loc.t("common.done"), "PrimaryButton", func() -> void: app.go("world"))
	row.add_child(done_button)
