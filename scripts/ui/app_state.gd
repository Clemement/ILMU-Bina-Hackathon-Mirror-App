class_name AppState
extends RefCounted
## Shared, in-memory app context for the screens. Nothing here is written to disk.

signal navigate_requested(screen_id: String, args: Dictionary)
signal back_requested
signal prefs_changed
signal quit_requested

## The ONLY data source for screens. Swap MockMirrorService for the real backend implementation.
var service: MirrorService
## Frontend-only drawing buffer; automatic grouping is delegated to the service.
var canvas: CanvasBuffer = CanvasBuffer.new()
var diorama: DioramaView
var preset: VariantPreset

var variant_id: String = "a"
var locale: String = "en"
var reduced_motion: bool = false
var low_graphics: bool = false
var hide_intense: bool = false
var text_scale: float = 1.0
var decorations: String = "light"  ## "none" | "light" | "cozy"; purely visual, never tied to content
var local_set: bool = false
var music_box_sound: bool = true
var privacy_seen: bool = false  ## The first-run "Before you start" sheet was shown (preference only)

var tell_text: String = ""
var clarify_group: int = -1
var selected_id: String = ""
var ink_color: Color = Color("#1F2240")
var ink_width: float = 0.008  ## Fraction of canvas width.
var ink_picked: bool = false  ## The user chose a colour from the palette this session.
## One-time "double-tap to look closer" hint, per session (memory only).
var focus_hint_shown: bool = false
var shape_hint_shown: bool = false  ## One-time "Drag to draw a shape.", per session.
var story_concern_id: String = ""
var story_branch: String = ""
var bridge_choice: String = ""  ## "", "added", "declined"
var real_world_step: String = ""


func _init(p_service: MirrorService = null) -> void:
	service = p_service if p_service != null else MockMirrorService.new()
	canvas.grouper = service.suggest_stroke_group
	_pull_prefs()


func _pull_prefs() -> void:
	var p := service.get_preferences()
	reduced_motion = bool(p.get("reduced_motion", false))
	low_graphics = bool(p.get("low_graphics", false))
	hide_intense = bool(p.get("hide_intense", false))
	text_scale = float(p.get("text_scale", 1.0))
	decorations = str(p.get("decorations", "light"))
	local_set = bool(p.get("local_set", false))
	music_box_sound = bool(p.get("music_box_sound", true))
	privacy_seen = bool(p.get("privacy_seen", false))


## Dev-only: reset the backend fixture and all frontend session state.
func reset_demo() -> void:
	if service != null and service.has_method("reset_demo"):
		service.call("reset_demo")
	# Resetting demo data must not silently flip the user's comfort/accessibility settings.
	for key: String in ["reduced_motion", "low_graphics", "hide_intense", "text_scale", "decorations", "local_set", "music_box_sound", "privacy_seen"]:
		service.set_preference(key, get(key))
	canvas.reset()
	tell_text = ""
	selected_id = ""
	focus_hint_shown = false
	shape_hint_shown = false
	story_branch = ""
	bridge_choice = ""
	real_world_step = ""


func go(screen_id: String, args: Dictionary = {}) -> void:
	navigate_requested.emit(screen_id, args)


func back() -> void:
	back_requested.emit()


func set_pref(key: String, value: Variant) -> void:
	set(key, value)
	service.set_preference(key, value)
	prefs_changed.emit()


func category_text(cat: String) -> String:
	return Loc.t("category." + cat) if Loc.has("category." + cat) else cat


## Helpers for node payloads (Dictionary, see MirrorService).
static func has_label(n: Dictionary) -> bool:
	return n.get("label") != null and str(n.get("label")).strip_edges() != ""


func node_title(n: Dictionary) -> String:
	return str(n.label) if has_label(n) else Loc.t("world.unnamed_mark")


func status_text(n: Dictionary) -> String:
	return Loc.t("status." + str(n.get("status", "unconfirmed")))


static func visual(n: Dictionary, key: String, fallback: Variant = null) -> Variant:
	return (n.get("visual", {}) as Dictionary).get(key, fallback)


## Display name of a node's look ("Your drawing", "Star", "Rock", "Simple mark", "Sign").
static func asset_name(asset: String) -> String:
	var a := ObjectShapes.normalise_asset(asset)
	if a.begins_with("shape:"):
		return Loc.t("express.shape_" + a.trim_prefix("shape:"))
	if a.begins_with("symbol:"):
		return Loc.t("metaphor." + a.trim_prefix("symbol:"))
	return Loc.t("asset." + a)


func motion_time(seconds: float) -> float:
	return 0.0 if reduced_motion else seconds
