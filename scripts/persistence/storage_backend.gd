class_name StorageBackend
extends RefCounted

const ResultScript := preload("res://scripts/domain/result.gd")


func write_bytes(_key: String, _bytes: PackedByteArray) -> ResultScript:
	return ResultScript.failure("StorageBackend.write_bytes not implemented.", "not_implemented") as ResultScript


func read_bytes(_key: String) -> ResultScript:
	return ResultScript.failure("StorageBackend.read_bytes not implemented.", "not_implemented") as ResultScript


func exists(_key: String) -> bool:
	return false


func delete_data(_key: String) -> ResultScript:
	return ResultScript.failure("StorageBackend.delete_data not implemented.", "not_implemented") as ResultScript


func delete_key() -> ResultScript:
	return ResultScript.failure("StorageBackend.delete_key not implemented.", "not_implemented") as ResultScript


func is_encrypted() -> bool:
	return false
