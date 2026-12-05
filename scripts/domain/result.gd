class_name Result
extends RefCounted

var ok: bool = false
var value: Variant = null
var error_code: String = ""
var error_message: String = ""


static func success(val: Variant = null) -> RefCounted:
	var r: RefCounted = new()
	r.set("ok", true)
	r.set("value", val)
	return r


static func failure(message: String, code: String = "error") -> RefCounted:
	var r: RefCounted = new()
	r.set("ok", false)
	r.set("error_code", code)
	r.set("error_message", message)
	return r


func is_ok() -> bool:
	return ok


func is_err() -> bool:
	return not ok
