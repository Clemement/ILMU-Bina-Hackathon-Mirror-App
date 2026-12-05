class_name UiKit
extends RefCounted
## Small helpers so every screen gets the same touch-target sizes, wrapping and spacing.

static var button_min_h: int = 52
## Ink colour of the active theme (icons next to text are tinted with it).
static var ink: Color = Color("#1F2240")


static func label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 40
	if variation != "":
		l.theme_type_variation = variation
	return l


static func button(text: String, variation: String = "", cb: Callable = Callable()) -> Button:
	var b := Button.new()
	b.text = text
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(button_min_h, button_min_h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	if variation != "":
		b.theme_type_variation = variation
	if variation in ["ToolButton", "ChipButton"]:
		b.autowrap_mode = TextServer.AUTOWRAP_WORD
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## Short label that must never break mid-word (Back, Help, Close): no wrap, ellipsis if too long.
static func bar_button(text: String, variation: String, cb: Callable) -> Button:
	var b := button(text, variation, cb)
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.clip_text = true
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.custom_minimum_size.x = 96
	return b


static func option() -> OptionButton:
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(0, button_min_h)
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.clip_text = true
	o.fit_to_longest_item = false
	o.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return o


static func toggle(text: String, pressed: bool, cb: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = pressed
	c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.custom_minimum_size = Vector2(0, button_min_h)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.toggled.connect(cb)
	return c


static func vbox(sep: int = 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return v


static func hbox(sep: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return h


static func grid(cols: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return g


static func panel(variation: String = "CardPanel") -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variation
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


static func margin(l: int, t: int, r: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_bottom", b)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return m


static func scroll() -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return s


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func banner(text: String) -> PanelContainer:
	var p := panel("BannerPanel")
	p.add_child(label(text, "WarnLabel"))
	return p


static func swatch_icon(c: Color, size: int = 20) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(c)
	for i in size:
		for edge: Vector2i in [Vector2i(i, 0), Vector2i(i, size - 1), Vector2i(0, i), Vector2i(size - 1, i)]:
			img.set_pixelv(edge, Color(0, 0, 0, 0.6))
	return ImageTexture.create_from_image(img)


## Themes tint button icons with the ink colour, which turns colour swatches black. Opt out.
static func keep_icon_colour(b: Button) -> void:
	for key: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(key, Color.WHITE)


## Button with an outline icon before the text.
static func icon_button(kind: String, text: String, variation: String = "", cb: Callable = Callable()) -> Button:
	var b := button(text, variation, cb)
	b.icon = InkIcons.texture(kind)
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.clip_text = true
	return b


## Low-emphasis text action (no box). Still a full 48+ px touch target.
static func text_button(text: String, cb: Callable = Callable()) -> Button:
	var b := button(text, "TextButton", cb)
	# Sized to its text: no wrap/ellipsis, which would drop the text from the minimum width.
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	b.clip_text = false
	return b


static func icon(kind: String, px: int = 24) -> TextureRect:
	var t := TextureRect.new()
	t.texture = InkIcons.texture(kind)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	t.modulate = ink
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## Icon + text row (replaces bullets). The icon sits on the first text line.
static func icon_row(kind: String, text: String, variation: String = "") -> HBoxContainer:
	var row := hbox(12)
	var ic := icon(kind)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var l := label(text, variation)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	return row


## "More" link revealing detail text that would otherwise crowd the screen.
static func more(detail: String, more_text: String, less_text: String) -> VBoxContainer:
	var box := vbox(4)
	var l := label(detail, "CaptionLabel")
	l.visible = false
	var b := text_button(more_text)
	b.icon = InkIcons.texture("chevron")
	b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func() -> void:
		l.visible = not l.visible
		b.text = less_text if l.visible else more_text)
	box.add_child(b)
	box.add_child(l)
	return box


## Big pastel choice card (Home): icon + one short title.
static func tile(kind: String, text: String, variation: String, cb: Callable) -> Button:
	var b := icon_button(kind, text, variation, cb)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = maxi(button_min_h, 64)
	return b
