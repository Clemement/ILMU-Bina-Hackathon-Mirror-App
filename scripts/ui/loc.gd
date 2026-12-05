class_name Loc
extends RefCounted
## Tiny string table. Every user-facing string lives in res://content/locales/<code>.json.
## English is the fallback for keys a locale does not define yet.

const LOCALE_DIR: String = "res://content/locales/"
static var _strings: Dictionary = {}
static var _fallback: Dictionary = {}
static var current: String = ""


static func load_locale(code: String) -> void:
	if _fallback.is_empty():
		_fallback = _read(LOCALE_DIR + "en.json")
	_strings = _read(LOCALE_DIR + code + ".json")
	current = code


static func _read(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Loc: missing locale file " + path)
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		return parsed
	push_error("Loc: invalid JSON in " + path)
	return {}


static func has(key: String) -> bool:
	return _strings.has(key) or _fallback.has(key)


static func t(key: String, args: Dictionary = {}) -> String:
	var s: String
	if _strings.has(key):
		s = str(_strings[key])
	elif _fallback.has(key):
		s = str(_fallback[key])
	else:
		push_warning("Loc: missing key " + key)
		return "[" + key + "]"
	if not args.is_empty():
		s = s.format(args)
	return s


static func all_keys() -> Array:
	return _fallback.keys()
