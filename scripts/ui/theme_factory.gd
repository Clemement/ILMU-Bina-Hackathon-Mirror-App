class_name ThemeFactory
extends RefCounted
## Bootstraps the three variant Theme resources (assets/ui/themes/variant_*.tres).
## Designers can edit the saved .tres files in the Godot editor afterwards; re-running
## scripts/tools/build_variant_resources.gd overwrites them from these specs.
## Variant D ("Ink & Pastel") is built by _build_ink(): cream ground, ink outlines, hard offset
## shadows and the bundled Nunito font (assets/fonts, SIL OFL 1.1).

const BASE_FONT_SIZE: int = 17


const NUNITO_PATH: String = "res://assets/fonts/Nunito-Variable.ttf"
const INK: Color = Color("#1F2240")
const CREAM: Color = Color("#FFF8EE")
const LAVENDER: Color = Color("#D9D2FF")
const MINT: Color = Color("#CDEFE0")
const PEACH: Color = Color("#FFE3D3")
const YELLOW: Color = Color("#FFD45C")
## Button-like types whose "pressed" box moves down 2 px in D (swapped for a still box under reduced motion).
const PRESS_TYPES: Array[String] = ["Button", "PrimaryButton", "QuietButton", "ChipButton", "ToolButton", "OptionButton", "TileLavender", "TileMint", "TilePeach", "IconButton", "TextButton", "PillPrimary", "PillGrey", "PillOff", "HelpTile", "RailButton"]


static func spec(variant_id: String) -> Dictionary:
	match variant_id:
		"d":  # Ink & Pastel: light, outlined, hard offset shadow, one rounded sans.
			return {
				"ink": true, "font_size": 16, "text": INK, "muted": Color("#4A4E6E"),
				"panel_bg": CREAM, "panel_border": INK, "border_w": 2, "radius": 22,
				"bar_bg": Color(0, 0, 0, 0), "banner_bg": PEACH, "banner_border": INK,
				"btn_bg": Color("#FFFFFF"), "btn_hover": Color("#F6F2FF"), "btn_pressed": Color("#ECE7FF"),
				"btn_border": INK, "btn_text": INK, "btn_bottom": 0,
				"primary_bg": YELLOW, "primary_hover": Color("#FFDC78"), "primary_text": INK,
				"focus": Color("#5B4BD6"), "input_bg": Color("#FFFFFF"), "input_border": INK,
				"shadow": INK, "shadow_size": 1, "min_h": 52, "pad_h": 18, "pad_v": 10,
			}
		"b":  # Soft morning: light card-style overlay.
			return {
				"font_size": 17, "text": Color("#1D2736"), "muted": Color("#46536A"),
				"panel_bg": Color(1, 1, 1, 0.96), "panel_border": Color("#C9D3E2"), "border_w": 1, "radius": 18,
				"bar_bg": Color(1, 1, 1, 0.9), "banner_bg": Color("#FFF4E0"), "banner_border": Color("#C98A2B"),
				"btn_bg": Color("#EEF2F8"), "btn_hover": Color("#E1E8F3"), "btn_pressed": Color("#CFDAEB"),
				"btn_border": Color("#8796AE"), "btn_text": Color("#1D2736"), "btn_bottom": 0,
				"primary_bg": Color("#355585"), "primary_hover": Color("#2C4A77"), "primary_text": Color("#FFFFFF"),
				"focus": Color("#C2410C"), "input_bg": Color("#FFFFFF"), "input_border": Color("#8796AE"),
				"shadow": Color(0.12, 0.18, 0.3, 0.16), "shadow_size": 10, "min_h": 52, "pad_h": 16, "pad_v": 10,
			}
		"c":  # Lantern night: warm, dim, chunky tactile buttons, rounded panels.
			return {
				"font_size": 18, "text": Color("#FCEEDC"), "muted": Color("#E2C9AE"),
				"panel_bg": Color(0.13, 0.09, 0.075, 0.94), "panel_border": Color("#7A5839"), "border_w": 2, "radius": 24,
				"bar_bg": Color(0.13, 0.09, 0.075, 0.88), "banner_bg": Color("#3A2616"), "banner_border": Color("#F0A24E"),
				"btn_bg": Color("#40301F"), "btn_hover": Color("#4C3925"), "btn_pressed": Color("#33261A"),
				"btn_border": Color("#22170E"), "btn_text": Color("#FCEEDC"), "btn_bottom": 5,
				"primary_bg": Color("#F0A24E"), "primary_hover": Color("#F6B266"), "primary_text": Color("#1E130A"),
				"focus": Color("#FFE08A"), "input_bg": Color("#2A1E15"), "input_border": Color("#9A7650"),
				"shadow": Color(0, 0, 0, 0.35), "shadow_size": 6, "min_h": 58, "pad_h": 18, "pad_v": 12,
			}
		_:  # A. Dusk starfield: minimal translucent overlay panels.
			return {
				"font_size": 17, "text": Color("#F5F1E8"), "muted": Color("#C9D0E4"),
				"panel_bg": Color(0.05, 0.08, 0.18, 0.82), "panel_border": Color(1, 1, 1, 0.22), "border_w": 1, "radius": 14,
				"bar_bg": Color(0.05, 0.08, 0.18, 0.7), "banner_bg": Color(0.2, 0.15, 0.06, 0.9), "banner_border": Color("#FFC46B"),
				"btn_bg": Color(1, 1, 1, 0.1), "btn_hover": Color(1, 1, 1, 0.17), "btn_pressed": Color(1, 1, 1, 0.24),
				"btn_border": Color(1, 1, 1, 0.38), "btn_text": Color("#F5F1E8"), "btn_bottom": 0,
				"primary_bg": Color("#FFC46B"), "primary_hover": Color("#FFD38E"), "primary_text": Color("#1A1406"),
				"focus": Color("#FFE7A8"), "input_bg": Color(0, 0, 0, 0.35), "input_border": Color(1, 1, 1, 0.4),
				"shadow": Color(0, 0, 0, 0), "shadow_size": 0, "min_h": 52, "pad_h": 14, "pad_v": 10,
			}


static func _box(bg: Color, radius: int, border: Color, border_w: int, pad_h: int, pad_v: int, bottom_extra: int = 0, shadow: Color = Color(0, 0, 0, 0), shadow_size: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(border_w)
	if bottom_extra > 0:
		sb.border_width_bottom = border_w + bottom_extra
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v + bottom_extra
	sb.shadow_color = shadow
	sb.shadow_size = shadow_size
	sb.shadow_offset = Vector2(0, 2)
	sb.anti_aliasing = true
	return sb


static func _button_set(th: Theme, type: String, s: Dictionary, bg: Color, hover: Color, pressed: Color, border: Color, text: Color) -> void:
	var r: int = s.radius - 4 if s.radius > 14 else s.radius
	var bw: int = maxi(1, int(s.border_w))
	var bottom: int = s.btn_bottom
	th.set_stylebox("normal", type, _box(bg, r, border, bw, s.pad_h, s.pad_v, bottom))
	th.set_stylebox("hover", type, _box(hover, r, border, bw, s.pad_h, s.pad_v, bottom))
	var p := _box(pressed, r, border, bw, s.pad_h, s.pad_v, 0)
	if bottom > 0:
		p.content_margin_top = s.pad_v + bottom
	th.set_stylebox("pressed", type, p)
	th.set_stylebox("hover_pressed", type, p)
	th.set_stylebox("disabled", type, _box(Color(bg, bg.a * 0.45), r, Color(border, 0.4), bw, s.pad_h, s.pad_v, bottom))
	var focus := _box(Color(0, 0, 0, 0), r + 2, s.focus, 3, 0, 0)
	focus.expand_margin_left = 3
	focus.expand_margin_right = 3
	focus.expand_margin_top = 3
	focus.expand_margin_bottom = 3
	th.set_stylebox("focus", type, focus)
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color",
			"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		th.set_color(key, type, text)
	th.set_color("font_disabled_color", type, Color(text, 0.55))
	th.set_color("icon_disabled_color", type, Color(text, 0.55))
	th.set_constant("icon_max_width", type, 24)
	th.set_constant("h_separation", type, 10)


static func build(variant_id: String) -> Theme:
	var s := spec(variant_id)
	if s.has("ink"):
		return _build_ink(s)
	var th := Theme.new()
	th.default_font_size = s.font_size
	th.set_constant("button_min_height", "MirrorMetrics", s.min_h)
	th.set_constant("radius", "MirrorMetrics", s.radius)

	th.set_color("font_color", "Label", s.text)
	for v: Array in [["HeaderLabel", 23], ["TitleLabel", 30], ["CaptionLabel", 15], ["SectionLabel", 19]]:
		th.set_type_variation(v[0], "Label")
		th.set_font_size("font_size", v[0], v[1] + (int(s.font_size) - BASE_FONT_SIZE))
	th.set_color("font_color", "CaptionLabel", s.muted)
	th.set_color("font_color", "WarnLabel", s.text)
	th.set_type_variation("WarnLabel", "Label")

	var panel := _box(s.panel_bg, s.radius, s.panel_border, s.border_w, 16, 14, 0, s.shadow, s.shadow_size)
	th.set_stylebox("panel", "PanelContainer", panel)
	th.set_stylebox("panel", "Panel", panel)
	th.set_type_variation("SheetPanel", "PanelContainer")
	var sheet := _box(s.panel_bg, s.radius, s.panel_border, s.border_w, 18, 16, 0, s.shadow, s.shadow_size)
	sheet.corner_radius_bottom_left = 0
	sheet.corner_radius_bottom_right = 0
	th.set_stylebox("panel", "SheetPanel", sheet)
	th.set_type_variation("CardPanel", "PanelContainer")
	th.set_stylebox("panel", "CardPanel", _box(s.panel_bg, s.radius, s.panel_border, s.border_w, 14, 12, 0, s.shadow, s.shadow_size))
	th.set_type_variation("BarPanel", "PanelContainer")
	var bar := _box(s.bar_bg, 0, s.panel_border, 0, 8, 6)
	bar.border_width_bottom = s.border_w
	th.set_stylebox("panel", "BarPanel", bar)
	th.set_type_variation("BannerPanel", "PanelContainer")
	var banner := _box(s.banner_bg, maxi(6, int(s.radius) - 6), s.banner_border, 2, 12, 8)
	banner.border_width_left = 6
	th.set_stylebox("panel", "BannerPanel", banner)
	th.set_type_variation("PaperPanel", "PanelContainer")
	th.set_stylebox("panel", "PaperPanel", _box(Color(0, 0, 0, 0), s.radius, s.panel_border, s.border_w, 0, 0))

	_button_set(th, "Button", s, s.btn_bg, s.btn_hover, s.btn_pressed, s.btn_border, s.btn_text)
	th.set_type_variation("PrimaryButton", "Button")
	_button_set(th, "PrimaryButton", s, s.primary_bg, s.primary_hover, s.primary_hover, s.btn_border if int(s.btn_bottom) > 0 else s.primary_bg, s.primary_text)
	th.set_type_variation("QuietButton", "Button")
	_button_set(th, "QuietButton", s, Color(0, 0, 0, 0), Color(s.btn_hover, 0.6), s.btn_pressed, Color(s.btn_border, 0.0), s.text)
	th.set_type_variation("ChipButton", "Button")
	_button_set(th, "ChipButton", s, s.btn_bg, s.btn_hover, s.primary_bg, s.btn_border, s.btn_text)
	th.set_color("font_pressed_color", "ChipButton", s.primary_text)
	var tool_spec := s.duplicate()
	tool_spec.pad_h = 4
	tool_spec.pad_v = 6
	th.set_type_variation("ToolButton", "Button")
	_button_set(th, "ToolButton", tool_spec, s.btn_bg, s.btn_hover, s.primary_bg, s.btn_border, s.btn_text)
	th.set_color("font_pressed_color", "ToolButton", s.primary_text)
	th.set_color("font_hover_pressed_color", "ToolButton", s.primary_text)
	th.set_font_size("font_size", "ToolButton", 15)
	th.set_color("font_hover_pressed_color", "ChipButton", s.primary_text)
	for type: String in ["CheckBox", "CheckButton"]:
		th.set_color("font_color", type, s.text)
		th.set_color("font_pressed_color", type, s.text)
		th.set_color("font_hover_color", type, s.text)
		th.set_color("font_hover_pressed_color", type, s.text)
		th.set_color("font_focus_color", type, s.text)
	_button_set(th, "OptionButton", s, s.btn_bg, s.btn_hover, s.btn_pressed, s.btn_border, s.btn_text)
	th.set_stylebox("panel", "PopupMenu", _box(Color(s.panel_bg, 1.0), 10, s.panel_border, 1, 8, 8))
	th.set_color("font_color", "PopupMenu", s.text)
	th.set_color("font_hover_color", "PopupMenu", s.text)
	th.set_stylebox("hover", "PopupMenu", _box(s.btn_hover, 6, Color(0, 0, 0, 0), 0, 8, 6))
	th.set_constant("v_separation", "PopupMenu", 14)

	var input := _box(s.input_bg, maxi(8, int(s.radius) - 6), s.input_border, 1, 12, 10)
	var input_focus := _box(s.input_bg, maxi(8, int(s.radius) - 6), s.focus, 3, 12, 10)
	for type: String in ["LineEdit", "TextEdit"]:
		th.set_stylebox("normal", type, input)
		th.set_stylebox("focus", type, input_focus)
		th.set_color("font_color", type, s.text)
		th.set_color("font_placeholder_color", type, Color(s.muted, 0.85))
		th.set_color("caret_color", type, s.text)
	th.set_constant("separation", "VBoxContainer", 10)
	th.set_constant("separation", "HBoxContainer", 8)
	th.set_constant("h_separation", "GridContainer", 8)
	th.set_constant("v_separation", "GridContainer", 8)
	# Types added for D's layouts; in A/B/C they fall back to the variant's ordinary looks.
	for v: String in ["CardLavender", "CardMint", "CardPeach"]:
		th.set_type_variation(v, "PanelContainer")
		th.set_stylebox("panel", v, th.get_stylebox("panel", "CardPanel"))
	for v2: String in ["TileLavender", "TileMint", "TilePeach", "IconButton"]:
		th.set_type_variation(v2, "Button")
		_button_set(th, v2, s, s.btn_bg, s.btn_hover, s.btn_pressed, s.btn_border, s.btn_text)
	th.set_type_variation("TextButton", "Button")
	_button_set(th, "TextButton", s, Color(0, 0, 0, 0), Color(s.btn_hover, 0.6), s.btn_pressed, Color(0, 0, 0, 0), s.text)
	th.set_type_variation("PillPrimary", "Button")
	_button_set(th, "PillPrimary", s, s.primary_bg, s.primary_hover, s.primary_hover, s.primary_bg, s.primary_text)
	for v3: String in ["PillGrey", "PillOff", "HelpTile"]:
		th.set_type_variation(v3, "Button")
		_button_set(th, v3, s, s.btn_bg, s.btn_hover, s.btn_pressed, s.btn_border, s.btn_text)
	th.set_color("font_color", "PillOff", Color(s.btn_text, 0.55))
	th.set_type_variation("RailButton", "Button")
	_button_set(th, "RailButton", s, Color(0, 0, 0, 0), s.btn_hover, s.primary_bg, Color(0, 0, 0, 0), s.text)
	th.set_color("icon_pressed_color", "RailButton", s.primary_text)
	th.set_color("icon_hover_pressed_color", "RailButton", s.primary_text)
	th.set_constant("icon_max_width", "RailButton", 22)
	th.set_type_variation("PopPanel", "PanelContainer")
	th.set_stylebox("panel", "PopPanel", _box(s.panel_bg, 16, s.panel_border, 1, 6, 2))
	for v4: String in ["TagPanel", "ToastPanel"]:
		th.set_type_variation(v4, "PanelContainer")
		th.set_stylebox("panel", v4, _box(s.panel_bg, 10, s.panel_border, 1, 10, 4))
	return th


# --- Variant D: Ink & Pastel --------------------------------------------------------------

static func _font(weight: int) -> Font:
	var base: Font = load(NUNITO_PATH) if ResourceLoader.exists(NUNITO_PATH) else ThemeDB.fallback_font
	var fv := FontVariation.new()
	fv.base_font = base
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return fv


## Ink card/button box: StyleBoxFlat border widths are integers, so 2 px + a 1 px anti-aliased
## edge (~2.5 px visually). The shadow is an ink copy offset 4 px down with a 1 px feather (no blur).
static func _ink_box(bg: Color, radius: int, pad_h: int, pad_v: int, shadow_y: int = 4, border: Color = INK) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(2 if border.a > 0.0 else 0)
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.0
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	if shadow_y > 0:
		sb.shadow_color = INK
		sb.shadow_size = 1
		sb.shadow_offset = Vector2(0, shadow_y)
	return sb


static func _ink_buttons(th: Theme, type: String, bg: Color, hover: Color, pressed: Color, pad_h: int, pad_v: int, radius: int, text: Color = INK, outlined: bool = true) -> void:
	var border := INK if outlined else Color(0, 0, 0, 0)
	var sy := 4 if outlined else 0
	th.set_stylebox("normal", type, _ink_box(bg, radius, pad_h, pad_v, sy, border))
	th.set_stylebox("hover", type, _ink_box(hover, radius, pad_h, pad_v, sy, border))
	# Pressed: the box moves down 2 px onto its shadow (shadow shrinks 4 -> 2 so its bottom stays put).
	var p := _ink_box(pressed, radius, pad_h, pad_v, 2 if outlined else 0, border)
	p.expand_margin_top = -2
	p.expand_margin_bottom = 2
	p.content_margin_top = pad_v + 2
	p.content_margin_bottom = pad_v - 2
	th.set_stylebox("pressed", type, p)
	th.set_stylebox("hover_pressed", type, p)
	# Reduced motion: same position, the darker fill alone shows the press.
	var still := _ink_box(pressed, radius, pad_h, pad_v, sy, border)
	th.set_stylebox("pressed_moving", type, p)
	th.set_stylebox("pressed_still", type, still)
	var dis := _ink_box(Color(bg, 0.5), radius, pad_h, pad_v, 0, Color(INK, 0.35) if outlined else border)
	th.set_stylebox("disabled", type, dis)
	var focus := _box(Color(0, 0, 0, 0), radius + 3, Color("#5B4BD6"), 3, 0, 0)
	for side: int in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		focus.set_expand_margin(side, 4)
	th.set_stylebox("focus", type, focus)
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color",
			"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		th.set_color(key, type, text)
	th.set_color("font_disabled_color", type, Color(text, 0.5))
	th.set_color("icon_disabled_color", type, Color(text, 0.5))
	th.set_constant("icon_max_width", type, 24)
	th.set_constant("h_separation", type, 10)
	th.set_constant("outline_size", type, 0)


static func _build_ink(s: Dictionary) -> Theme:
	var th := Theme.new()
	var regular := _font(400)
	var bold := _font(800)
	th.default_font = regular
	th.default_font_size = 16
	th.set_constant("button_min_height", "MirrorMetrics", 52)
	th.set_constant("radius", "MirrorMetrics", 22)
	th.set_constant("outer_margin", "MirrorMetrics", 24)
	th.set_constant("card_gap", "MirrorMetrics", 16)

	th.set_color("font_color", "Label", INK)
	# Three sizes only: 26 (title, bold), 16 (body), 13 (label).
	for v: Array in [["TitleLabel", 26, bold], ["HeaderLabel", 26, bold], ["SectionLabel", 16, bold], ["CaptionLabel", 13, regular], ["WarnLabel", 16, regular]]:
		th.set_type_variation(v[0], "Label")
		th.set_font_size("font_size", v[0], v[1])
		th.set_font("font", v[0], v[2])
		th.set_color("font_color", v[0], INK)
	th.set_color("font_color", "CaptionLabel", s.muted)

	var card := _ink_box(Color("#FFFFFF"), 22, 18, 16)
	th.set_stylebox("panel", "PanelContainer", card)
	th.set_stylebox("panel", "Panel", card)
	th.set_type_variation("CardPanel", "PanelContainer")
	th.set_stylebox("panel", "CardPanel", card)
	for c: Array in [["CardLavender", LAVENDER], ["CardMint", MINT], ["CardPeach", PEACH]]:
		th.set_type_variation(c[0], "PanelContainer")
		th.set_stylebox("panel", c[0], _ink_box(c[1], 22, 18, 16))
	# Landscape side panel: ink edge and rounded corners on the left only.
	th.set_type_variation("SheetPanel", "PanelContainer")
	var sheet := _ink_box(CREAM, 22, 20, 14, 0)
	sheet.corner_radius_top_right = 0
	sheet.corner_radius_bottom_right = 0
	sheet.border_width_top = 0
	sheet.border_width_bottom = 0
	sheet.border_width_right = 0
	th.set_stylebox("panel", "SheetPanel", sheet)
	# Bottom menu sheet: rounded top corners.
	th.set_type_variation("MenuPanel", "PanelContainer")
	var menu := _ink_box(CREAM, 22, 18, 12, 0)
	menu.corner_radius_bottom_left = 0
	menu.corner_radius_bottom_right = 0
	menu.border_width_bottom = 0
	th.set_stylebox("panel", "MenuPanel", menu)
	th.set_type_variation("TagPanel", "PanelContainer")
	th.set_stylebox("panel", "TagPanel", _ink_box(LAVENDER, 12, 10, 2, 0))
	th.set_type_variation("ToastPanel", "PanelContainer")
	th.set_stylebox("panel", "ToastPanel", _ink_box(Color("#FFFFFF"), 22, 18, 10))
	th.set_type_variation("FocusCard", "PanelContainer")
	th.set_stylebox("panel", "FocusCard", _ink_box(Color("#FFFFFF"), 22, 16, 12))
	th.set_type_variation("BarPanel", "PanelContainer")
	var bar := StyleBoxEmpty.new()
	bar.content_margin_left = 24
	bar.content_margin_right = 24
	bar.content_margin_top = 12
	bar.content_margin_bottom = 8
	th.set_stylebox("panel", "BarPanel", bar)
	th.set_type_variation("BannerPanel", "PanelContainer")
	th.set_stylebox("panel", "BannerPanel", _ink_box(PEACH, 16, 14, 10, 0))
	th.set_type_variation("PaperPanel", "PanelContainer")
	th.set_stylebox("panel", "PaperPanel", _ink_box(Color(0, 0, 0, 0), 22, 0, 0, 0))

	_ink_buttons(th, "Button", Color("#FFFFFF"), s.btn_hover, s.btn_pressed, 18, 10, 22)
	th.set_type_variation("PrimaryButton", "Button")
	_ink_buttons(th, "PrimaryButton", YELLOW, s.primary_hover, Color("#F5C53F"), 18, 10, 22)
	th.set_type_variation("QuietButton", "Button")
	_ink_buttons(th, "QuietButton", Color("#FFFFFF"), s.btn_hover, s.btn_pressed, 16, 10, 22)
	th.set_type_variation("ChipButton", "Button")
	_ink_buttons(th, "ChipButton", LAVENDER, Color("#E3DDFF"), Color("#C9C0FA"), 16, 8, 22)
	th.set_type_variation("ToolButton", "Button")
	_ink_buttons(th, "ToolButton", Color("#FFFFFF"), s.btn_hover, LAVENDER, 6, 6, 16)
	th.set_stylebox("pressed_still", "ToolButton", _ink_box(LAVENDER, 16, 6, 6))
	for t: Array in [["TileLavender", LAVENDER, Color("#E3DDFF"), Color("#C9C0FA")], ["TileMint", MINT, Color("#DAF4E8"), Color("#B5E4CF")], ["TilePeach", PEACH, Color("#FFEBE0"), Color("#FBD0B8")]]:
		th.set_type_variation(t[0], "Button")
		_ink_buttons(th, t[0], t[1], t[2], t[3], 18, 14, 22)
	th.set_type_variation("IconButton", "Button")
	_ink_buttons(th, "IconButton", Color("#FFFFFF"), s.btn_hover, s.btn_pressed, 12, 12, 26)
	th.set_type_variation("TextButton", "Button")
	_ink_buttons(th, "TextButton", Color(0, 0, 0, 0), Color(LAVENDER, 0.45), Color(LAVENDER, 0.8), 8, 6, 16, INK, false)
	# World pills: yellow primary, grey secondary, and a visibly "off" grey (no shadow, faded edge).
	th.set_type_variation("PillPrimary", "Button")
	_ink_buttons(th, "PillPrimary", YELLOW, s.primary_hover, Color("#F5C53F"), 18, 10, 26)
	th.set_type_variation("PillGrey", "Button")
	_ink_buttons(th, "PillGrey", Color("#E4E2EC"), Color("#ECEAF3"), Color("#D3D0E0"), 18, 10, 26)
	th.set_type_variation("PillOff", "Button")
	_ink_buttons(th, "PillOff", Color("#E4E2EC"), Color("#E4E2EC"), Color("#E4E2EC"), 18, 10, 26, Color("#55597A"))
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "pressed_still", "pressed_moving"]:
		th.set_stylebox(state, "PillOff", _ink_box(Color("#E4E2EC"), 26, 18, 10, 0, Color("#77798F")))
	# Slim tool rail: bare icons, lavender box for the selected tool, faded icon when disabled.
	th.set_type_variation("RailButton", "Button")
	_ink_buttons(th, "RailButton", Color(0, 0, 0, 0), Color(LAVENDER, 0.45), LAVENDER, 4, 4, 14, INK, false)
	for state2: String in ["pressed", "hover_pressed", "pressed_still", "pressed_moving"]:
		th.set_stylebox(state2, "RailButton", _ink_box(LAVENDER, 14, 4, 4, 0))
	th.set_stylebox("disabled", "RailButton", StyleBoxEmpty.new())
	th.set_color("icon_disabled_color", "RailButton", Color(INK, 0.3))
	th.set_constant("icon_max_width", "RailButton", 22)
	th.set_type_variation("PopPanel", "PanelContainer")
	th.set_stylebox("panel", "PopPanel", _ink_box(Color("#FFFFFF"), 18, 6, 2))
	th.set_type_variation("HelpTile", "Button")
	_ink_buttons(th, "HelpTile", PEACH, Color("#FFEBE0"), Color("#FBD0B8"), 16, 10, 22)
	for bt: String in PRESS_TYPES:
		th.set_font("font", bt, bold)
		th.set_font_size("font_size", bt, 16)
	th.set_font("font", "TextButton", bold)
	th.set_font_size("font_size", "ToolButton", 13)  # dense rows use the label size; words never split

	for type: String in ["CheckBox", "CheckButton"]:
		for key: String in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
			th.set_color(key, type, INK)
	_ink_buttons(th, "OptionButton", Color("#FFFFFF"), s.btn_hover, s.btn_pressed, 14, 8, 16)
	th.set_stylebox("panel", "PopupMenu", _ink_box(Color("#FFFFFF"), 14, 8, 8, 0))
	th.set_color("font_color", "PopupMenu", INK)
	th.set_color("font_hover_color", "PopupMenu", INK)
	th.set_stylebox("hover", "PopupMenu", _box(LAVENDER, 8, Color(0, 0, 0, 0), 0, 8, 6))
	th.set_constant("v_separation", "PopupMenu", 14)

	var input := _ink_box(Color("#FFFFFF"), 16, 14, 10, 0)
	var input_focus := _ink_box(Color("#FFFFFF"), 16, 14, 10, 0, Color("#5B4BD6"))
	input_focus.set_border_width_all(3)
	for type2: String in ["LineEdit", "TextEdit"]:
		th.set_stylebox("normal", type2, input)
		th.set_stylebox("focus", type2, input_focus)
		th.set_color("font_color", type2, INK)
		th.set_color("font_placeholder_color", type2, Color(s.muted, 0.9))
		th.set_color("caret_color", type2, INK)
	th.set_constant("separation", "VBoxContainer", 16)
	th.set_constant("separation", "HBoxContainer", 12)
	th.set_constant("h_separation", "GridContainer", 10)
	th.set_constant("v_separation", "GridContainer", 12)
	return th


## D only: buttons press down 2 px, unless reduced motion is on (then the fill alone changes).
static func apply_motion(th: Theme, reduced: bool) -> void:
	for type: String in PRESS_TYPES:
		var key := "pressed_still" if reduced else "pressed_moving"
		if th.has_stylebox(key, type):
			th.set_stylebox("pressed", type, th.get_stylebox(key, type))
			th.set_stylebox("hover_pressed", type, th.get_stylebox(key, type))


## Runtime copy with all font sizes multiplied (scalable text setting).
static func scaled(base: Theme, scale: float) -> Theme:
	var th: Theme = base.duplicate(true)
	th.default_font_size = int(round(base.default_font_size * scale))
	for type: String in th.get_font_size_type_list():
		for name: String in th.get_font_size_list(type):
			th.set_font_size(name, type, int(round(base.get_font_size(name, type) * scale)))
	return th
