class_name DevBar
extends PanelContainer
## Debug-only bar (never created in release builds). Uses its own fixed neutral theme so it does
## not change with the variant being reviewed.

var lab: Node
var screen_order: Array[String] = []
var _collapsed: bool = false
var _variant: OptionButton
var _screen: OptionButton
var _locale: OptionButton
var _rm: CheckBox
var _low: CheckBox
var _fps: Label
var _frame_ms: Array[float] = []


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.08, 0.92)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	add_theme_stylebox_override("panel", sb)
	var th := Theme.new()
	th.default_font_size = 12
	theme = th
	rebuild()


func rebuild() -> void:
	for c: Node in get_children():
		c.queue_free()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	add_child(col)
	var row1 := HBoxContainer.new()
	col.add_child(row1)
	var toggle := Button.new()
	toggle.text = Loc.t("dev.show") if _collapsed else Loc.t("dev.hide")
	toggle.custom_minimum_size = Vector2(48, 28)
	toggle.pressed.connect(func() -> void:
		_collapsed = not _collapsed
		rebuild())
	row1.add_child(toggle)
	_fps = Label.new()
	_fps.custom_minimum_size.x = 70
	row1.add_child(_fps)
	if _collapsed:
		return
	_variant = _option(row1, ["dev.variant_d", "dev.variant_a", "dev.variant_b", "dev.variant_c"])
	_variant.item_selected.connect(func(i: int) -> void: lab.set_variant(["d", "a", "b", "c"][i]))
	_locale = _option(row1, ["dev.locale_en", "dev.locale_pseudo"])
	_locale.item_selected.connect(func(i: int) -> void: lab.set_locale(["en", "pseudo_bm"][i]))
	var row2 := HBoxContainer.new()
	col.add_child(row2)
	var keys: Array = []
	for sid: String in screen_order:
		keys.append("dev.screen_" + sid)
	_screen = _option(row2, keys)
	_screen.item_selected.connect(func(i: int) -> void:
		var sid: String = screen_order[i]
		lab.go(sid, {"mode": "draw"} if sid == "express" else {}))
	_rm = CheckBox.new()
	_rm.text = Loc.t("dev.reduced_motion")
	_rm.toggled.connect(func(on: bool) -> void: lab.app.set_pref("reduced_motion", on))
	row2.add_child(_rm)
	_low = CheckBox.new()
	_low.text = Loc.t("dev.low_gfx")
	_low.toggled.connect(func(on: bool) -> void: lab.app.set_pref("low_graphics", on))
	row2.add_child(_low)
	var reset := Button.new()
	reset.text = Loc.t("dev.reset")
	reset.pressed.connect(func() -> void: lab.reset_fixture())
	row2.add_child(reset)
	sync()


func _option(parent: Control, keys: Array) -> OptionButton:
	var o := OptionButton.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.custom_minimum_size.y = 28
	o.fit_to_longest_item = false
	o.clip_text = true
	for i in keys.size():
		o.add_item(Loc.t(str(keys[i])), i)
	parent.add_child(o)
	return o


func sync() -> void:
	if _collapsed or _variant == null or not is_instance_valid(_variant):
		return
	_variant.select(["d", "a", "b", "c"].find(lab.app.variant_id))
	_locale.select(["en", "pseudo_bm"].find(lab.app.locale))
	var idx: int = screen_order.find(lab.current_id)
	if idx >= 0:
		_screen.select(idx)
	_rm.set_pressed_no_signal(lab.app.reduced_motion)
	_low.set_pressed_no_signal(lab.app.low_graphics)


func _process(delta: float) -> void:
	_frame_ms.append(delta * 1000.0)
	if _frame_ms.size() > 60:
		_frame_ms.pop_front()
	if Engine.get_process_frames() % 15 == 0 and is_instance_valid(_fps):
		var total := 0.0
		for m: float in _frame_ms:
			total += m
		_fps.text = "%.1f ms" % (total / maxf(1.0, _frame_ms.size()))
