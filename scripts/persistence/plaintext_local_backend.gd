class_name PlaintextLocalBackend
extends "res://scripts/persistence/storage_backend.gd"

const DEFAULT_BASE_DIR: String = "user://mirror_prototype"

# Injectable fault hooks for deterministic persistence failure tests (Req 20.6, 20.7, 21.11)
var fail_during_write: bool = false
var fail_before_rename: bool = false
var fail_delete_data: bool = false
var fail_delete_key: bool = false
var fail_read: bool = false

var _base_dir: String = ""
var _in_memory_only: bool = false
var _memory_store: Dictionary = {}


func _init(p_base_dir: String = DEFAULT_BASE_DIR, p_in_memory_only: bool = false) -> void:
	_in_memory_only = p_in_memory_only
	if p_base_dir.begins_with("user://") or p_base_dir.begins_with("res://"):
		_base_dir = ProjectSettings.globalize_path(p_base_dir)
	else:
		_base_dir = p_base_dir


func get_base_dir() -> String:
	return _base_dir


func is_in_memory_only() -> bool:
	return _in_memory_only


func get_file_path(key: String) -> String:
	var safe_key: String = _sanitize_key(key)
	return _base_dir.path_join("%s.dat" % safe_key)


func get_temp_path(key: String) -> String:
	return get_file_path(key) + ".tmp"


func write_bytes(key: String, bytes: PackedByteArray) -> ResultScript:
	if key.strip_edges().is_empty():
		return ResultScript.failure("Storage key must not be empty.", "invalid_key") as ResultScript

	if _in_memory_only:
		if fail_during_write:
			return ResultScript.failure("Saving failed during write.", "write_failed") as ResultScript
		if fail_before_rename:
			return ResultScript.failure("Saving failed before replace.", "rename_failed") as ResultScript
		_memory_store[_sanitize_key(key)] = bytes.duplicate()
		return ResultScript.success(true) as ResultScript

	var mk_err: Error = DirAccess.make_dir_recursive_absolute(_base_dir)
	if mk_err != OK and not DirAccess.dir_exists_absolute(_base_dir):
		return ResultScript.failure("Could not prepare storage directory.", "dir_create_failed") as ResultScript

	var target_path: String = get_file_path(key)
	var tmp_path: String = get_temp_path(key)

	# Remove any stale temp file first
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return ResultScript.failure("Saving failed: could not open temporary file.", "write_failed") as ResultScript

	if fail_during_write:
		var partial_len: int = mini(bytes.size() >> 1, bytes.size())
		if partial_len > 0:
			file.store_buffer(bytes.slice(0, partial_len))
		file.flush()
		file.close()
		_cleanup_temp_file(tmp_path)
		return ResultScript.failure("Saving failed while writing temporary file.", "write_failed") as ResultScript

	file.store_buffer(bytes)
	file.flush()
	var write_err: Error = file.get_error()
	file.close()

	if write_err != OK:
		_cleanup_temp_file(tmp_path)
		return ResultScript.failure("Saving failed while flushing temporary file.", "write_failed") as ResultScript

	# Confirm full byte count was written before atomic replace (Req 20.6)
	var check_file: FileAccess = FileAccess.open(tmp_path, FileAccess.READ)
	var written_len: int = -1
	if check_file != null:
		written_len = check_file.get_length()
		check_file.close()
	if written_len != bytes.size():
		_cleanup_temp_file(tmp_path)
		return ResultScript.failure("Saving failed: temporary file size mismatch.", "write_failed") as ResultScript

	if fail_before_rename:
		_cleanup_temp_file(tmp_path)
		return ResultScript.failure("Saving failed before replacing stored file.", "rename_failed") as ResultScript

	var rename_err: Error = DirAccess.rename_absolute(tmp_path, target_path)
	if rename_err != OK:
		_cleanup_temp_file(tmp_path)
		return ResultScript.failure("Saving failed while replacing stored file.", "rename_failed") as ResultScript

	return ResultScript.success(true) as ResultScript


func read_bytes(key: String) -> ResultScript:
	if key.strip_edges().is_empty():
		return ResultScript.failure("Storage key must not be empty.", "invalid_key") as ResultScript
	if fail_read:
		return ResultScript.failure("Stored data could not be read.", "read_failed") as ResultScript

	if _in_memory_only:
		var safe_key: String = _sanitize_key(key)
		if not _memory_store.has(safe_key):
			return ResultScript.failure("Stored data not found.", "not_found") as ResultScript
		return ResultScript.success((_memory_store[safe_key] as PackedByteArray).duplicate()) as ResultScript

	var target_path: String = get_file_path(key)
	if not FileAccess.file_exists(target_path):
		return ResultScript.failure("Stored data not found.", "not_found") as ResultScript

	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(target_path)
	if FileAccess.get_open_error() != OK:
		return ResultScript.failure("Stored data could not be read.", "read_failed") as ResultScript
	return ResultScript.success(bytes) as ResultScript


func exists(key: String) -> bool:
	if key.strip_edges().is_empty():
		return false
	if _in_memory_only:
		return _memory_store.has(_sanitize_key(key))
	return FileAccess.file_exists(get_file_path(key))


func delete_data(key: String) -> ResultScript:
	if fail_delete_data:
		return ResultScript.failure("Deletion failed while removing stored data.", "delete_data_failed") as ResultScript

	if _in_memory_only:
		_memory_store.erase(_sanitize_key(key))
		return ResultScript.success(true) as ResultScript

	var tmp_path: String = get_temp_path(key)
	_cleanup_temp_file(tmp_path)

	var target_path: String = get_file_path(key)
	if FileAccess.file_exists(target_path):
		var rm_err: Error = DirAccess.remove_absolute(target_path)
		if rm_err != OK:
			return ResultScript.failure("Deletion failed while removing stored file.", "delete_data_failed") as ResultScript
	return ResultScript.success(true) as ResultScript


func delete_key() -> ResultScript:
	if fail_delete_key:
		return ResultScript.failure("Deletion failed while removing key.", "delete_key_failed") as ResultScript
	return ResultScript.success(true) as ResultScript


func _cleanup_temp_file(tmp_path: String) -> void:
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)


static func _sanitize_key(key: String) -> String:
	return key.strip_edges().replace("/", "_").replace("\\", "_").replace("..", "_")
