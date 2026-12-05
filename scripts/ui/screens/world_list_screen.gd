extends MirrorScreen
## 6. Accessible 2D list of every object; usable instead of the 3D view. Reads MirrorService only.


func camera_mode() -> String:
	return "top"


func covers_world() -> bool:
	return true


const CARD_FILLS: Array[String] = ["CardLavender", "CardMint", "CardPeach"]


func _build() -> void:
	var body := layout(Loc.t("list.title"), "world", true)
	var col := page(body)
	var world := app.service.get_world()
	var nodes: Array = world.get("nodes", [])
	var edges: Array = world.get("edges", [])
	var titles: Dictionary = {}
	for raw: Variant in nodes:
		var nd: Dictionary = raw
		titles[str(nd.id)] = app.node_title(nd)

	var head := UiKit.vbox(4)
	head.add_child(UiKit.label(Loc.t("list.objects_n", {"n": nodes.size()}), "SectionLabel"))
	head.add_child(UiKit.label(Loc.t("list.intro"), "CaptionLabel"))
	col.add_child(head)
	if nodes.is_empty():
		col.add_child(UiKit.label(Loc.t("list.empty")))
	var i := 0
	var cards := UiKit.grid(2)
	cards.add_theme_constant_override("h_separation", 14)
	for raw: Variant in nodes:
		var card := _card(raw as Dictionary, CARD_FILLS[i % CARD_FILLS.size()])
		card.size_flags_vertical = Control.SIZE_FILL
		cards.add_child(card)
		i += 1
	col.add_child(cards)
	var links := UiKit.vbox(8)
	links.add_child(UiKit.label(Loc.t("list.connections"), "SectionLabel"))
	if edges.is_empty():
		links.add_child(UiKit.label(Loc.t("list.no_connections"), "CaptionLabel"))
	for raw: Variant in edges:
		var e: Dictionary = raw
		links.add_child(UiKit.icon_row("bridge", Loc.t("list.edge", {"a": titles.get(str(e.from), "?"), "b": titles.get(str(e.to), "?")})))
	col.add_child(links)
	var pending := app.service.list_pending_suggestions()
	if not pending.is_empty():
		col.add_child(UiKit.icon_button("help", Loc.t("world.optional_question_n", {"n": pending.size()}), "ChipButton", func() -> void: app.go("suggestion")))
	col.add_child(UiKit.icon_row("info", Loc.t("list.decorations_body"), "CaptionLabel"))
	var see := primary(Loc.t("suggestion.back_world"), func() -> void: app.go("world"))
	see.icon = InkIcons.texture("island")


func _card(n: Dictionary, fill: String) -> PanelContainer:
	var p := UiKit.panel(fill)
	var col := UiKit.vbox(8)
	p.add_child(col)
	var hidden := bool(AppState.visual(n, "hidden", false))
	var head := UiKit.vbox(2)
	head.add_child(UiKit.label(app.node_title(n), "SectionLabel"))
	var meta := Loc.t("world.meta", {"category": app.category_text(str(n.category)), "status": app.status_text(n)})
	head.add_child(UiKit.label(meta + (" · " + Loc.t("list.line_hidden") if hidden else ""), "CaptionLabel"))
	col.add_child(head)
	var detail := Loc.t("list.more_shape", {"v": AppState.asset_name(str(AppState.visual(n, "asset", "mark")))})
	if bool(AppState.visual(n, "detached", false)):
		detail += "
" + Loc.t("list.line_detached")
	col.add_child(UiKit.more(detail, Loc.t("common.more"), Loc.t("common.less")))
	var row := UiKit.hbox(10)
	var id := str(n.id)
	row.add_child(UiKit.icon_button("island", Loc.t("list.open_3d"), "ToolButton", func() -> void:
		app.service.set_node_hidden(id, false)
		app.selected_id = id
		app.go("world")))
	row.add_child(UiKit.icon_button("eye", Loc.t("list.show") if hidden else Loc.t("list.hide"), "ToolButton", func() -> void:
		app.service.set_node_hidden(id, not hidden)
		app.go("world_list")))
	col.add_child(row)
	return p
