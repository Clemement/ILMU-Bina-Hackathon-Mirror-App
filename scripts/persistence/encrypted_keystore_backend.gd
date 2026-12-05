class_name EncryptedKeystoreBackend
extends "res://scripts/persistence/storage_backend.gd"

const StorageBackendScript := preload("res://scripts/persistence/storage_backend.gd")
const AndroidKeystoreBridgeScript := preload("res://scripts/persistence/android_keystore_bridge.gd")

var _raw_backend: StorageBackendScript = null
var _bridge: AndroidKeystoreBridgeScript = null


func _init(p_raw_backend: StorageBackendScript, p_bridge: AndroidKeystoreBridgeScript) -> void:
	_raw_backend = p_raw_backend
	_bridge = p_bridge


func is_encrypted() -> bool:
	return true


func get_raw_backend() -> StorageBackendScript:
	return _raw_backend


func get_bridge() -> AndroidKeystoreBridgeScript:
	return _bridge


func write_bytes(key: String, bytes: PackedByteArray) -> ResultScript:
	if _raw_backend == null or _bridge == null:
		return ResultScript.failure("Encrypted storage is not configured.", "backend_unconfigured") as ResultScript

	var enc_res: ResultScript = _bridge.encrypt(bytes)
	if enc_res.is_err() or not (enc_res.value is PackedByteArray):
		# Fail closed (Req 21.3): zero plaintext bytes written, prior stored file untouched
		var code: String = enc_res.error_code if not enc_res.error_code.is_empty() else "encrypt_failed"
		return ResultScript.failure("Data could not be saved safely.", code) as ResultScript

	var ciphertext: PackedByteArray = enc_res.value as PackedByteArray
	if ciphertext.is_empty():
		return ResultScript.failure("Data could not be saved safely.", "encrypt_failed") as ResultScript

	return _raw_backend.write_bytes(key, ciphertext)


func read_bytes(key: String) -> ResultScript:
	if _raw_backend == null or _bridge == null:
		return ResultScript.failure("Encrypted storage is not configured.", "backend_unconfigured") as ResultScript

	var read_res: ResultScript = _raw_backend.read_bytes(key)
	if read_res.is_err():
		return read_res
	if not (read_res.value is PackedByteArray):
		return ResultScript.failure("Stored encrypted data is unreadable.", "read_failed") as ResultScript

	var dec_res: ResultScript = _bridge.decrypt(read_res.value as PackedByteArray)
	if dec_res.is_err() or not (dec_res.value is PackedByteArray):
		# Fail closed (Req 21.3): zero plaintext bytes returned
		var code: String = dec_res.error_code if not dec_res.error_code.is_empty() else "decrypt_failed"
		return ResultScript.failure("Data could not be loaded safely.", code) as ResultScript

	return ResultScript.success(dec_res.value as PackedByteArray) as ResultScript


func exists(key: String) -> bool:
	if _raw_backend == null:
		return false
	return _raw_backend.exists(key)


func delete_data(key: String) -> ResultScript:
	if _raw_backend == null:
		return ResultScript.failure("Encrypted storage is not configured.", "backend_unconfigured") as ResultScript
	return _raw_backend.delete_data(key)


func delete_key() -> ResultScript:
	if _bridge == null:
		return ResultScript.failure("Keystore bridge is not configured.", "backend_unconfigured") as ResultScript
	return _bridge.delete_key()


func delete_all(key: String) -> ResultScript:
	if _raw_backend == null or _bridge == null:
		return ResultScript.failure("Encrypted storage is not configured.", "backend_unconfigured") as ResultScript

	# Step 1: Delete stored data BEFORE removing encryption key (Req 21.8, 21.11)
	var data_res: ResultScript = _raw_backend.delete_data(key)
	if data_res.is_err():
		# Keep encryption key intact so user can retry cleanly
		return ResultScript.failure("Deletion did not finish. You can try again.", "delete_data_failed") as ResultScript

	# Step 2: Remove encryption key only after data deletion succeeds
	var key_res: ResultScript = _bridge.delete_key()
	if key_res.is_err():
		return ResultScript.failure("Deletion did not finish. You can try again.", "delete_key_failed") as ResultScript

	return ResultScript.success(true) as ResultScript
