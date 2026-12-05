class_name InMemoryCryptoStub
extends RefCounted

const ResultScript := preload("res://scripts/domain/result.gd")

const ENVELOPE_MAGIC: PackedByteArray = [0x4D, 0x45, 0x4E, 0x43] # "MENC"
const ENVELOPE_VERSION: int = 1
const NONCE_LEN: int = 12
const TAG_LEN: int = 32
const KEY_LEN: int = 32
const HEADER_LEN: int = 4 + 1 + NONCE_LEN
const MIN_BLOB_LEN: int = HEADER_LEN + TAG_LEN

# Injectable fault hooks for fail-closed verification (Req 21.3)
var fail_encrypt: bool = false
var fail_decrypt: bool = false
var corrupt_tag: bool = false
var fail_key_retrieval: bool = false
var fail_delete_key: bool = false

var _key: PackedByteArray = PackedByteArray()
var _key_present: bool = false
var _nonce_counter: int = 0
var _seed_base: int = 0


func _init(p_seed_base: int = 20260405) -> void:
	_seed_base = p_seed_base
	_generate_key()


func has_key() -> bool:
	return _key_present and _key.size() == KEY_LEN


func delete_key() -> ResultScript:
	if fail_delete_key:
		return ResultScript.failure("Key deletion failed.", "delete_key_failed") as ResultScript
	for i: int in range(_key.size()):
		_key[i] = 0
	_key.clear()
	_key_present = false
	return ResultScript.success(true) as ResultScript


func encrypt(plaintext: PackedByteArray) -> ResultScript:
	if fail_key_retrieval:
		return ResultScript.failure("Encryption key could not be retrieved.", "key_retrieval_failed") as ResultScript
	if fail_encrypt:
		return ResultScript.failure("Encryption failed.", "encrypt_failed") as ResultScript
	if not has_key():
		_generate_key()

	var nonce: PackedByteArray = _next_nonce()
	var ciphertext: PackedByteArray = _xor_keystream(_key, nonce, plaintext)

	var header_and_body: PackedByteArray = PackedByteArray()
	header_and_body.append_array(ENVELOPE_MAGIC)
	header_and_body.append(ENVELOPE_VERSION)
	header_and_body.append_array(nonce)
	header_and_body.append_array(ciphertext)

	var tag: PackedByteArray = _hmac_sha256(_key, header_and_body)
	if corrupt_tag and tag.size() > 0:
		tag[0] = tag[0] ^ 0xFF

	var blob: PackedByteArray = PackedByteArray()
	blob.append_array(header_and_body)
	blob.append_array(tag)
	return ResultScript.success(blob) as ResultScript


func decrypt(blob: PackedByteArray) -> ResultScript:
	if fail_key_retrieval:
		return ResultScript.failure("Encryption key could not be retrieved.", "key_retrieval_failed") as ResultScript
	if not has_key():
		return ResultScript.failure("Encryption key is not available.", "key_missing") as ResultScript
	if fail_decrypt:
		return ResultScript.failure("Decryption failed.", "decrypt_failed") as ResultScript
	if blob.size() < MIN_BLOB_LEN:
		return ResultScript.failure("Encrypted payload is truncated or invalid.", "invalid_blob") as ResultScript

	for i: int in range(ENVELOPE_MAGIC.size()):
		if blob[i] != ENVELOPE_MAGIC[i]:
			return ResultScript.failure("Encrypted payload header is invalid.", "invalid_header") as ResultScript
	if blob[4] != ENVELOPE_VERSION:
		return ResultScript.failure("Unsupported encryption envelope version.", "unsupported_envelope") as ResultScript

	var body_end: int = blob.size() - TAG_LEN
	var header_and_body: PackedByteArray = blob.slice(0, body_end)
	var provided_tag: PackedByteArray = blob.slice(body_end, blob.size())
	var expected_tag: PackedByteArray = _hmac_sha256(_key, header_and_body)

	if corrupt_tag or not _constant_time_equals(provided_tag, expected_tag):
		return ResultScript.failure("Authentication tag verification failed.", "auth_tag_invalid") as ResultScript

	var nonce: PackedByteArray = blob.slice(5, HEADER_LEN)
	var ciphertext: PackedByteArray = blob.slice(HEADER_LEN, body_end)
	var plaintext: PackedByteArray = _xor_keystream(_key, nonce, ciphertext)
	return ResultScript.success(plaintext) as ResultScript


func _generate_key() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _seed_base + Time.get_ticks_usec()
	var key_material: PackedByteArray = PackedByteArray()
	key_material.resize(KEY_LEN)
	for i: int in range(KEY_LEN):
		key_material[i] = rng.randi_range(0, 255)
	_key = _sha256(key_material)
	_key_present = true


func _next_nonce() -> PackedByteArray:
	_nonce_counter += 1
	var seed_input: PackedByteArray = ("nonce|%d|%d|%d" % [_seed_base, _nonce_counter, Time.get_ticks_usec()]).to_utf8_buffer()
	var digest: PackedByteArray = _sha256(seed_input)
	return digest.slice(0, NONCE_LEN)


static func _xor_keystream(key: PackedByteArray, nonce: PackedByteArray, data: PackedByteArray) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(data.size())
	if data.is_empty():
		return out

	var block_idx: int = 0
	var offset: int = 0
	while offset < data.size():
		var block_input: PackedByteArray = PackedByteArray()
		block_input.append_array(key)
		block_input.append_array(nonce)
		block_input.append((block_idx >> 24) & 0xFF)
		block_input.append((block_idx >> 16) & 0xFF)
		block_input.append((block_idx >> 8) & 0xFF)
		block_input.append(block_idx & 0xFF)
		var stream_block: PackedByteArray = _sha256(block_input)
		var chunk_len: int = mini(stream_block.size(), data.size() - offset)
		for i: int in range(chunk_len):
			out[offset + i] = data[offset + i] ^ stream_block[i]
		offset += chunk_len
		block_idx += 1
	return out


static func _sha256(data: PackedByteArray) -> PackedByteArray:
	var ctx: HashingContext = HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	if not data.is_empty():
		ctx.update(data)
	return ctx.finish()


static func _hmac_sha256(key: PackedByteArray, message: PackedByteArray) -> PackedByteArray:
	var block_size: int = 64
	var k_block: PackedByteArray = key.duplicate()
	if k_block.size() > block_size:
		k_block = _sha256(k_block)
	while k_block.size() < block_size:
		k_block.append(0)

	var o_key_pad: PackedByteArray = PackedByteArray()
	var i_key_pad: PackedByteArray = PackedByteArray()
	o_key_pad.resize(block_size)
	i_key_pad.resize(block_size)
	for i: int in range(block_size):
		o_key_pad[i] = k_block[i] ^ 0x5C
		i_key_pad[i] = k_block[i] ^ 0x36

	var inner_in: PackedByteArray = PackedByteArray()
	inner_in.append_array(i_key_pad)
	inner_in.append_array(message)
	var inner_hash: PackedByteArray = _sha256(inner_in)

	var outer_in: PackedByteArray = PackedByteArray()
	outer_in.append_array(o_key_pad)
	outer_in.append_array(inner_hash)
	return _sha256(outer_in)


static func _constant_time_equals(a: PackedByteArray, b: PackedByteArray) -> bool:
	if a.size() != b.size():
		return false
	var diff: int = 0
	for i: int in range(a.size()):
		diff = diff | (a[i] ^ b[i])
	return diff == 0
