class_name HelpPathwayRepository
extends RefCounted

const ResultScript := preload("res://scripts/domain/result.gd")

const DEFAULT_RESOURCES_PATH: String = "res://content/help_resources.json"
const MIN_RESOURCES: int = 3
const MAX_RESOURCES: int = 20

const MAX_NAME_LEN: int = 100
const MAX_PURPOSE_LEN: int = 300
const MAX_CONTACT_LEN: int = 200
const MAX_HOURS_LEN: int = 100
const MAX_REVIEWER_ROLE_LEN: int = 100

# Built-in Malaysia emergency fallback list (1-5 contacts, Req 16.9)
const FALLBACK_RESOURCES: Array[Dictionary] = [
	{
		"name": "Talian Kasih (JKM)",
		"purpose": "24-hour Malaysia helpline for safety, bullying, and family help.",
		"contact_method": "Call 15999",
		"phone_number": "15999",
		"hours": "24 hours",
	},
	{
		"name": "Befrienders Kuala Lumpur",
		"purpose": "24-hour free emotional support in Malaysia.",
		"contact_method": "Call 03-7627 2929",
		"phone_number": "03-7627 2929",
		"hours": "24 hours",
	},
	{
		"name": "Malaysia Emergency Services (MERS 999)",
		"purpose": "Immediate help from police or ambulance in Malaysia.",
		"contact_method": "Call 999",
		"phone_number": "999",
		"hours": "24 hours",
	},
]

# Always-present plain-language trusted-adult option at Grade 6 or below reading level (Req 16.10)
const TRUSTED_ADULT_OPTION: Dictionary = {
	"id": "trusted_adult",
	"title": "Talk to a trusted adult",
	"description": "You can talk to a parent, teacher, school helper, or another adult you trust. You do not have to handle hard things alone.",
}

var _resources: Array[Dictionary] = []
var _using_fallback: bool = false
var _last_error: String = ""


func _init() -> void:
	_activate_fallback("")


func is_using_fallback() -> bool:
	return _using_fallback


func get_last_error() -> String:
	return _last_error


func get_resources() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for item: Dictionary in _resources:
		copy.append(item.duplicate(true))
	return copy


func get_trusted_adult_option() -> Dictionary:
	return TRUSTED_ADULT_OPTION.duplicate(true)


func get_display_bundle() -> Dictionary:
	return {
		"resources": get_resources(),
		"trusted_adult": get_trusted_adult_option(),
		"using_fallback": _using_fallback,
	}


func load_from_file(path: String = DEFAULT_RESOURCES_PATH, reference_date_ymd: String = "") -> ResultScript:
	if not FileAccess.file_exists(path):
		var msg: String = "Help resources file is missing."
		_activate_fallback(msg)
		return ResultScript.failure(msg, "missing_help_resources") as ResultScript
	var raw: String = FileAccess.get_file_as_string(path)
	return load_from_json(raw, reference_date_ymd)


func load_for_locale(
	locale_code: String,
	base_dir: String = "res://content",
	reference_date_ymd: String = ""
) -> ResultScript:
	var clean_locale: String = locale_code.strip_edges().to_lower()
	if not clean_locale.is_empty() and clean_locale != "en":
		var loc_path: String = "%s/help_resources_%s.json" % [base_dir, clean_locale]
		if FileAccess.file_exists(loc_path):
			var loc_res: ResultScript = load_from_file(loc_path, reference_date_ymd)
			if loc_res.is_ok():
				return loc_res
	return load_from_file("%s/help_resources.json" % base_dir, reference_date_ymd)


func load_from_json(json_text: String, reference_date_ymd: String = "") -> ResultScript:
	if json_text.strip_edges().is_empty():
		var msg: String = "Help resources JSON is empty."
		_activate_fallback(msg)
		return ResultScript.failure(msg, "invalid_help_json") as ResultScript

	var parser: JSON = JSON.new()
	if parser.parse(json_text) != OK or not (parser.data is Dictionary):
		var msg: String = "Help resources JSON is unreadable."
		_activate_fallback(msg)
		return ResultScript.failure(msg, "invalid_help_json") as ResultScript

	var raw_dict: Dictionary = parser.data as Dictionary
	var val_res: ResultScript = validate_resources_dict(raw_dict, reference_date_ymd)
	if val_res.is_err():
		_activate_fallback(val_res.error_message)
		return val_res

	var validated_list: Array[Dictionary] = []
	for item: Variant in raw_dict["resources"] as Array:
		validated_list.append((item as Dictionary).duplicate(true))
	_resources = validated_list
	_using_fallback = false
	_last_error = ""
	return ResultScript.success(get_resources()) as ResultScript


func validate_resources_dict(raw: Dictionary, reference_date_ymd: String = "") -> ResultScript:
	if not raw.has("resources") or not (raw["resources"] is Array):
		return ResultScript.failure("Help resources must contain a 'resources' array.", "invalid_help_schema") as ResultScript

	var list: Array = raw["resources"] as Array
	if list.size() < MIN_RESOURCES or list.size() > MAX_RESOURCES:
		return ResultScript.failure(
			"Help resources must contain between %d and %d entries." % [MIN_RESOURCES, MAX_RESOURCES],
			"invalid_help_count"
		) as ResultScript

	var today_ymd: String = reference_date_ymd if not reference_date_ymd.is_empty() else _today_ymd()

	for i: int in range(list.size()):
		var item: Variant = list[i]
		if not (item is Dictionary):
			return ResultScript.failure("Help resource at index %d must be an object." % i, "invalid_help_entry") as ResultScript
		var d: Dictionary = item as Dictionary

		if not _valid_str_len(d, "name", 1, MAX_NAME_LEN):
			return ResultScript.failure("Help resource[%d].name must be 1..%d chars." % [i, MAX_NAME_LEN], "invalid_help_field") as ResultScript
		if not _valid_str_len(d, "purpose", 1, MAX_PURPOSE_LEN):
			return ResultScript.failure("Help resource[%d].purpose must be 1..%d chars." % [i, MAX_PURPOSE_LEN], "invalid_help_field") as ResultScript
		if not _valid_str_len(d, "contact_method", 1, MAX_CONTACT_LEN):
			return ResultScript.failure("Help resource[%d].contact_method must be 1..%d chars." % [i, MAX_CONTACT_LEN], "invalid_help_field") as ResultScript
		if not _valid_str_len(d, "hours", 1, MAX_HOURS_LEN):
			return ResultScript.failure("Help resource[%d].hours must be 1..%d chars." % [i, MAX_HOURS_LEN], "invalid_help_field") as ResultScript
		if not _valid_str_len(d, "reviewer_role", 1, MAX_REVIEWER_ROLE_LEN):
			return ResultScript.failure("Help resource[%d].reviewer_role must be 1..%d chars." % [i, MAX_REVIEWER_ROLE_LEN], "invalid_help_field") as ResultScript

		if not d.has("review_date") or not (d["review_date"] is String):
			return ResultScript.failure("Help resource[%d].review_date is required." % i, "invalid_review_date") as ResultScript
		var rdate: String = str(d["review_date"]).strip_edges()
		if not _is_valid_calendar_date(rdate):
			return ResultScript.failure("Help resource[%d].review_date is not a valid calendar date." % i, "invalid_review_date") as ResultScript
		if rdate > today_ymd:
			return ResultScript.failure("Help resource[%d].review_date cannot be in the future." % i, "future_review_date") as ResultScript

	return ResultScript.success(true) as ResultScript


func launch_dialer(phone_number: String, opener_callable: Callable = Callable()) -> ResultScript:
	# Req 16.7 & 16.8: open device dialer via tel:<clean_number> without auto-calling;
	# on failure, return readable message and preserve phone number as readable text.
	var readable: String = phone_number.strip_edges()
	var clean: String = _clean_phone_number(readable)
	if clean.is_empty():
		var inv_res: ResultScript = ResultScript.failure(
			"The call could not be started. Phone number: %s" % readable,
			"invalid_phone_number"
		) as ResultScript
		inv_res.value = {"uri": "", "readable_number": readable, "opened": false}
		return inv_res

	var tel_uri: String = "tel:%s" % clean
	var opened: bool = false
	if opener_callable.is_valid():
		var call_res: Variant = opener_callable.call(tel_uri)
		if call_res is bool:
			opened = bool(call_res)
		elif typeof(call_res) == TYPE_INT:
			opened = int(call_res) == OK
	else:
		opened = OS.shell_open(tel_uri) == OK

	if opened:
		return ResultScript.success({
			"uri": tel_uri,
			"readable_number": readable,
			"opened": true,
		}) as ResultScript

	var fail_res: ResultScript = ResultScript.failure(
		"The call could not be started on this device. You can dial this number yourself: %s" % readable,
		"dialer_unavailable"
	) as ResultScript
	fail_res.value = {
		"uri": tel_uri,
		"readable_number": readable,
		"opened": false,
	}
	return fail_res


func _activate_fallback(reason: String) -> void:
	_resources.clear()
	for item: Dictionary in FALLBACK_RESOURCES:
		_resources.append(item.duplicate(true))
	_using_fallback = true
	_last_error = reason


static func _valid_str_len(d: Dictionary, key: String, min_len: int, max_len: int) -> bool:
	if not d.has(key) or not (d[key] is String):
		return false
	var s: String = str(d[key]).strip_edges()
	return s.length() >= min_len and s.length() <= max_len


static func _today_ymd() -> String:
	var dt: Dictionary = Time.get_date_dict_from_system(true)
	return "%04d-%02d-%02d" % [int(dt.get("year", 2026)), int(dt.get("month", 1)), int(dt.get("day", 1))]


static func _is_valid_calendar_date(ymd: String) -> bool:
	if ymd.length() != 10:
		return false
	if ymd.substr(4, 1) != "-" or ymd.substr(7, 1) != "-":
		return false
	var y_str: String = ymd.substr(0, 4)
	var m_str: String = ymd.substr(5, 2)
	var d_str: String = ymd.substr(8, 2)
	if not (y_str.is_valid_int() and m_str.is_valid_int() and d_str.is_valid_int()):
		return false
	var year: int = y_str.to_int()
	var month: int = m_str.to_int()
	var day: int = d_str.to_int()
	if year < 1900 or month < 1 or month > 12 or day < 1:
		return false
	var days_in_month: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	var is_leap: bool = (year % 4 == 0 and year % 100 != 0) or (year % 400 == 0)
	var max_day: int = 29 if (month == 2 and is_leap) else days_in_month[month - 1]
	return day <= max_day


static func _clean_phone_number(raw: String) -> String:
	var out: String = ""
	for i: int in range(raw.length()):
		var ch: String = raw.substr(i, 1)
		if ch >= "0" and ch <= "9":
			out += ch
		elif ch == "+" and out.is_empty():
			out += ch
	return out
