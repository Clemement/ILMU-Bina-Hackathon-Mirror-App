class_name ShowAs
extends RefCounted
## "Show it as": My drawing (default) / A symbol / A simple mark. Used in Clarify and in the edit
## panel. Only the user's own drawing, a symbol they pick, or a neutral mark: never chosen for them.

const CHOICES: Array[String] = ["drawing", "symbol", "mark"]


## Which choice an asset id corresponds to.
static func choice_of(asset: String) -> String:
	if asset.begins_with("symbol:"):
		return "symbol"
	if asset == "mark":
		return "mark"
	return "drawing"


## Three choice buttons; the current one is ticked (not colour alone). `cb(choice)`.
static func row(current_asset: String, is_text: bool, picking_symbol: bool, cb: Callable) -> HBoxContainer:
	var r := UiKit.hbox(8)
	var current := "symbol" if picking_symbol else choice_of(current_asset)
	for c: String in CHOICES:
		var text := Loc.t("show.sign") if c == "drawing" and is_text else Loc.t("show." + c)
		var b := UiKit.button(("✓ " if c == current else "") + text, "ToolButton", cb.bind(c))
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.custom_minimum_size.y = 48
		b.set_meta("choice", c)
		r.add_child(b)
	return r


## The 12 symbols as icon buttons with accessible names. `cb(symbol_id)`.
static func symbol_grid(palette: Array[String], current_asset: String, cb: Callable) -> GridContainer:
	var g := UiKit.grid(6)
	g.add_theme_constant_override("h_separation", 0)
	g.add_theme_constant_override("v_separation", 0)
	for id: String in palette:
		var b := UiKit.button("", "RailButton", cb.bind(id))
		b.icon = InkIcons.texture("symbol_" + id)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 28)
		b.custom_minimum_size = Vector2(48, 48)
		b.toggle_mode = true
		b.set_pressed_no_signal(current_asset == "symbol:" + id)
		b.tooltip_text = Loc.t("metaphor." + id)
		if "accessibility_name" in b:
			b.set("accessibility_name", Loc.t("metaphor." + id))
		b.set_meta("symbol", id)
		g.add_child(b)
	return g
