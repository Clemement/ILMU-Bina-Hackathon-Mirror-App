class_name PreferencesService
extends RefCounted

const ALLOWED_TEXT_SCALES: Array[float] = [1.0, 1.25, 1.5, 2.0]
const DEFAULT_TEXT_SCALE: float = 1.0
const MAX_TEXT_SCALE: float = 2.0
const DEFAULT_LANGUAGE: String = "en"

signal preferences_changed(prefs: Dictionary)

var text_scale: float = DEFAULT_TEXT_SCALE
var high_contrast: bool = false
var reduced_motion: bool = false
var low_graphics: bool = false
var hide_intense_visuals: bool = false
var language: String = DEFAULT_LANGUAGE
var user_customized: bool = false


func set_text_scale(scale_value: float) -> float:
	text_scale = map_system_font_scale(scale_value)
	user_customized = true
	preferences_changed.emit(to_dict())
	return text_scale


func set_high_contrast(enabled: bool) -> void:
	high_contrast = enabled
	user_customized = true
	preferences_changed.emit(to_dict())


func set_reduced_motion(enabled: bool) -> void:
	reduced_motion = enabled
	user_customized = true
	preferences_changed.emit(to_dict())


func set_low_graphics(enabled: bool) -> void:
	low_graphics = enabled
	user_customized = true
	preferences_changed.emit(to_dict())


func set_hide_intense_visuals(enabled: bool) -> void:
	hide_intense_visuals = enabled
	user_customized = true
	preferences_changed.emit(to_dict())


func set_language(locale_code: String) -> void:
	var clean: String = locale_code.strip_edges()
	language = clean if not clean.is_empty() else DEFAULT_LANGUAGE
	user_customized = true
	preferences_changed.emit(to_dict())


func reset_to_defaults() -> void:
	text_scale = DEFAULT_TEXT_SCALE
	high_contrast = false
	reduced_motion = false
	low_graphics = false
	hide_intense_visuals = false
	language = DEFAULT_LANGUAGE
	user_customized = false
	preferences_changed.emit(to_dict())


func apply_system_defaults_on_first_launch(system_font_scale: float, system_reduced_motion: bool) -> void:
	# Req 18.11, 18.12, 18.13: Apply Android system defaults ONLY on first launch before user customization
	if user_customized:
		return
	text_scale = map_system_font_scale(system_font_scale)
	reduced_motion = system_reduced_motion
	preferences_changed.emit(to_dict())


func to_dict() -> Dictionary:
	return {
		"text_scale": text_scale,
		"high_contrast": high_contrast,
		"reduced_motion": reduced_motion,
		"low_graphics": low_graphics,
		"hide_intense_visuals": hide_intense_visuals,
		"language": language,
		"user_customized": user_customized,
	}


func from_dict(data: Dictionary, should_emit: bool = true) -> void:
	if data.has("text_scale"):
		var raw_scale: Variant = data["text_scale"]
		if typeof(raw_scale) == TYPE_FLOAT or typeof(raw_scale) == TYPE_INT:
			text_scale = map_system_font_scale(float(raw_scale))
		else:
			text_scale = DEFAULT_TEXT_SCALE
	else:
		text_scale = DEFAULT_TEXT_SCALE

	high_contrast = bool(data.get("high_contrast", false))
	reduced_motion = bool(data.get("reduced_motion", false))
	low_graphics = bool(data.get("low_graphics", false))
	hide_intense_visuals = bool(data.get("hide_intense_visuals", false))

	var raw_lang: String = str(data.get("language", DEFAULT_LANGUAGE)).strip_edges()
	language = raw_lang if not raw_lang.is_empty() else DEFAULT_LANGUAGE
	user_customized = bool(data.get("user_customized", false))

	if should_emit:
		preferences_changed.emit(to_dict())


static func map_system_font_scale(system_font_scale: float) -> float:
	if is_nan(system_font_scale) or is_inf(system_font_scale):
		return DEFAULT_TEXT_SCALE
	if system_font_scale >= MAX_TEXT_SCALE:
		return MAX_TEXT_SCALE
	if system_font_scale <= ALLOWED_TEXT_SCALES[0]:
		return ALLOWED_TEXT_SCALES[0]

	var best: float = ALLOWED_TEXT_SCALES[0]
	var best_diff: float = absf(system_font_scale - best)
	for candidate: float in ALLOWED_TEXT_SCALES:
		var diff: float = absf(system_font_scale - candidate)
		if diff < best_diff or (is_equal_approx(diff, best_diff) and candidate > best):
			best = candidate
			best_diff = diff
	return best


static func relative_luminance(color: Color) -> float:
	var r_lin: float = _linearize_channel(color.r)
	var g_lin: float = _linearize_channel(color.g)
	var b_lin: float = _linearize_channel(color.b)
	return 0.2126 * r_lin + 0.7152 * g_lin + 0.0722 * b_lin


static func contrast_ratio(fg: Color, bg: Color) -> float:
	var l1: float = relative_luminance(fg)
	var l2: float = relative_luminance(bg)
	var lighter: float = maxf(l1, l2)
	var darker: float = minf(l1, l2)
	return (lighter + 0.05) / (darker + 0.05)


static func get_color_tokens(p_high_contrast: bool) -> Dictionary:
	# Req 18.3 (>= 7.0:1 in high contrast) & Req 18.4 (>= 4.5:1 in standard mode) across ALL text tokens
	if p_high_contrast:
		return {
			"bg_primary": Color("#000000"),
			"bg_surface": Color("#0A0A0F"),
			"bg_button": Color("#12121A"),
			"bg_button_disabled": Color("#0D0D14"),
			"bg_accent": Color("#004488"),
			"text_primary": Color("#FFFFFF"),
			"text_secondary": Color("#F0F4F8"),
			"text_muted": Color("#D8E2EC"),
			"text_disabled": Color("#C8D4E0"),
			"text_error": Color("#FFB8B8"),
			"text_button": Color("#FFFFFF"),
			"text_on_accent": Color("#FFFFFF"),
			"border": Color("#FFFFFF"),
			"focus_ring": Color("#FFE600"),
		}
	return {
		"bg_primary": Color("#141923"),
		"bg_surface": Color("#1E2636"),
		"bg_button": Color("#263248"),
		"bg_button_disabled": Color("#1B2230"),
		"bg_accent": Color("#2A5C8F"),
		"text_primary": Color("#F4F7FA"),
		"text_secondary": Color("#CBD5E1"),
		"text_muted": Color("#A8B6C8"),
		"text_disabled": Color("#94A3B8"),
		"text_error": Color("#FF9E9E"),
		"text_button": Color("#FFFFFF"),
		"text_on_accent": Color("#FFFFFF"),
		"border": Color("#4A5A75"),
		"focus_ring": Color("#7CC4FA"),
	}


static func _linearize_channel(c: float) -> float:
	var clamped: float = clampf(c, 0.0, 1.0)
	if clamped <= 0.04045:
		return clamped / 12.92
	return pow((clamped + 0.055) / 1.055, 2.4)
