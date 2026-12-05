class_name MetaphorPalette
extends RefCounted

const ResultScript := preload("res://scripts/domain/result.gd")
const DEFAULT_PALETTE_PATH: String = "res://content/metaphors.json"

var unknown_asset_id: String = "neutral_stone"
var unknown_color_hex: String = "#9aa5b1"
var metaphors: Array[Dictionary] = []
var styles: Array[Dictionary] = []
var _loaded: bool = false


func load_from_file(path: String = DEFAULT_PALETTE_PATH) -> ResultScript:
	if not FileAccess.file_exists(path):
		return ResultScript.failure("Metaphor palette file not found: %s" % path, "missing_palette") as ResultScript

	var raw: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return ResultScript.failure("Metaphor palette JSON is invalid.", "invalid_palette") as ResultScript

	var data: Dictionary = parsed as Dictionary
	var unk: Variant = data.get("unknown_state", null)
	var mets: Variant = data.get("metaphors", null)
	var stys: Variant = data.get("styles", null)

	if not (unk is Dictionary) or not (mets is Array) or not (stys is Array):
		return ResultScript.failure("Metaphor palette is missing required sections.", "invalid_palette") as ResultScript

	var unk_dict: Dictionary = unk as Dictionary
	var mets_arr: Array = mets as Array
	var stys_arr: Array = stys as Array
	if mets_arr.is_empty() or stys_arr.size() != 6:
		return ResultScript.failure("Metaphor palette must define metaphors and exactly 6 neutral styles.", "invalid_palette") as ResultScript

	unknown_asset_id = str(unk_dict.get("asset_id", "neutral_stone"))
	unknown_color_hex = str(unk_dict.get("color_hex", "#9aa5b1"))

	metaphors.clear()
	for m: Variant in mets_arr:
		if m is Dictionary:
			metaphors.append(m as Dictionary)

	styles.clear()
	for s: Variant in stys_arr:
		if s is Dictionary:
			styles.append(s as Dictionary)

	if metaphors.is_empty() or styles.size() != 6:
		return ResultScript.failure("Metaphor palette entries are malformed.", "invalid_palette") as ResultScript

	_loaded = true
	return ResultScript.success(self) as ResultScript


func is_loaded() -> bool:
	return _loaded


func select_appearance(
	node_seed: int,
	has_label: bool,
	importance: int,
	meaning_state: String,
	style_id: int,
	has_style_override: bool
) -> Dictionary:
	var asset: String = unknown_asset_id
	var color: String = unknown_color_hex

	# Requirement 6.3 / Property 20: Unknown_State uses the single shared neutral appearance by default;
	# Requirement 22.7 / 8.6 / 8.13: explicit Teen style overrides still apply cleanly.
	if meaning_state != "unknown_state":
		# Requirement 6.4 / 22.2: Use only Teen-provided data (label presence, importance, stable node_seed)
		var label_bit: int = 1 if has_label else 0
		var idx_raw: int = (node_seed + importance * 31 + label_bit * 7) % metaphors.size()
		if idx_raw < 0:
			idx_raw += metaphors.size()
		var chosen: Dictionary = metaphors[idx_raw]
		asset = str(chosen.get("asset_id", unknown_asset_id))
		color = str(chosen.get("color_hex", unknown_color_hex))

	if has_style_override and style_id >= 0 and style_id < styles.size():
		color = str(styles[style_id].get("tint_hex", color))

	return {
		"asset_id": asset,
		"color_hex": color,
	}
