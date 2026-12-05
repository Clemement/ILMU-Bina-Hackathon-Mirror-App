class_name AndroidKeystoreBridge
extends RefCounted

const ResultScript := preload("res://scripts/domain/result.gd")
const InMemoryCryptoStubScript := preload("res://scripts/persistence/in_memory_crypto_stub.gd")

const PLUGIN_SINGLETON_NAME: String = "MirrorKeystorePlugin"

# Test hook to exercise Android plugin lookup fail-closed behavior on desktop
var force_android_plugin: bool = false

var _crypto_provider: RefCounted = null


func _init(p_crypto_provider: RefCounted = null) -> void:
	_crypto_provider = p_crypto_provider


func _should_use_android_plugin() -> bool:
	return force_android_plugin or (OS.get_name() == "Android" and _crypto_provider == null)


func _ensure_desktop_provider() -> RefCounted:
	if _crypto_provider == null:
		_crypto_provider = InMemoryCryptoStubScript.new()
	return _crypto_provider


func has_key() -> bool:
	if _should_use_android_plugin():
		if not Engine.has_singleton(PLUGIN_SINGLETON_NAME):
			return false
		var plugin: Object = Engine.get_singleton(PLUGIN_SINGLETON_NAME)
		if plugin == null or not plugin.has_method("hasKey"):
			return false
		return bool(plugin.call("hasKey"))
	var provider: RefCounted = _ensure_desktop_provider()
	if provider.has_method("has_key"):
		return bool(provider.call("has_key"))
	return false


func encrypt(plaintext: PackedByteArray) -> ResultScript:
	if _should_use_android_plugin():
		if not Engine.has_singleton(PLUGIN_SINGLETON_NAME):
			return ResultScript.failure("Android Keystore plugin is unavailable.", "keystore_unavailable") as ResultScript
		var plugin: Object = Engine.get_singleton(PLUGIN_SINGLETON_NAME)
		if plugin == null or not plugin.has_method("encrypt"):
			return ResultScript.failure("Android Keystore plugin encrypt method unavailable.", "keystore_unavailable") as ResultScript
		return _unpack_plugin_bytes_result(plugin.call("encrypt", plaintext), "encrypt_failed")

	var provider: RefCounted = _ensure_desktop_provider()
	if not provider.has_method("encrypt"):
		return ResultScript.failure("Crypto provider cannot encrypt.", "encrypt_failed") as ResultScript
	var res: Variant = provider.call("encrypt", plaintext)
	if res is ResultScript:
		return res as ResultScript
	return ResultScript.failure("Invalid crypto provider encrypt response.", "encrypt_failed") as ResultScript


func decrypt(blob: PackedByteArray) -> ResultScript:
	if _should_use_android_plugin():
		if not Engine.has_singleton(PLUGIN_SINGLETON_NAME):
			return ResultScript.failure("Android Keystore plugin is unavailable.", "keystore_unavailable") as ResultScript
		var plugin: Object = Engine.get_singleton(PLUGIN_SINGLETON_NAME)
		if plugin == null or not plugin.has_method("decrypt"):
			return ResultScript.failure("Android Keystore plugin decrypt method unavailable.", "keystore_unavailable") as ResultScript
		return _unpack_plugin_bytes_result(plugin.call("decrypt", blob), "decrypt_failed")

	var provider: RefCounted = _ensure_desktop_provider()
	if not provider.has_method("decrypt"):
		return ResultScript.failure("Crypto provider cannot decrypt.", "decrypt_failed") as ResultScript
	var res: Variant = provider.call("decrypt", blob)
	if res is ResultScript:
		var typed_res: ResultScript = res as ResultScript
		if typed_res.is_err():
			# Fail closed: never propagate any value on error
			return ResultScript.failure(typed_res.error_message, typed_res.error_code) as ResultScript
		return typed_res
	return ResultScript.failure("Invalid crypto provider decrypt response.", "decrypt_failed") as ResultScript


func delete_key() -> ResultScript:
	if _should_use_android_plugin():
		if not Engine.has_singleton(PLUGIN_SINGLETON_NAME):
			return ResultScript.failure("Android Keystore plugin is unavailable.", "keystore_unavailable") as ResultScript
		var plugin: Object = Engine.get_singleton(PLUGIN_SINGLETON_NAME)
		if plugin == null or not plugin.has_method("deleteKey"):
			return ResultScript.failure("Android Keystore plugin deleteKey method unavailable.", "keystore_unavailable") as ResultScript
		var raw: Variant = plugin.call("deleteKey")
		if raw is Dictionary:
			var d: Dictionary = raw as Dictionary
			if bool(d.get("ok", false)):
				return ResultScript.success(true) as ResultScript
			return ResultScript.failure(
				str(d.get("error_message", "Key deletion failed.")),
				str(d.get("error_code", "delete_key_failed"))
			) as ResultScript
		if raw is bool and bool(raw):
			return ResultScript.success(true) as ResultScript
		return ResultScript.failure("Android Keystore key deletion failed.", "delete_key_failed") as ResultScript

	var provider: RefCounted = _ensure_desktop_provider()
	if not provider.has_method("delete_key"):
		return ResultScript.failure("Crypto provider cannot delete key.", "delete_key_failed") as ResultScript
	var res: Variant = provider.call("delete_key")
	if res is ResultScript:
		return res as ResultScript
	return ResultScript.failure("Invalid crypto provider delete_key response.", "delete_key_failed") as ResultScript


static func _unpack_plugin_bytes_result(raw: Variant, default_code: String) -> ResultScript:
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		if bool(d.get("ok", false)) and d.get("data") is PackedByteArray:
			return ResultScript.success(d["data"] as PackedByteArray) as ResultScript
		return ResultScript.failure(
			str(d.get("error_message", "Keystore cryptographic operation failed.")),
			str(d.get("error_code", default_code))
		) as ResultScript
	if raw is PackedByteArray and not (raw as PackedByteArray).is_empty():
		return ResultScript.success(raw as PackedByteArray) as ResultScript
	return ResultScript.failure("Keystore cryptographic operation failed.", default_code) as ResultScript
