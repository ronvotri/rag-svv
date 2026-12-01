extends RefCounted
## Bounded authenticated release metadata; no networking or Save writes.
const MAX_ENVELOPE := 65536
const MAX_PACKAGE := 2147483648

static func whole(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floorf(float(value)) and float(value) >= low and float(value) <= high

static func https(url: Variant) -> bool:
	return url is String and url.length() < 2048 and url.begins_with("https://") and not url.get_slice("/", 2).contains("@") and not url.contains("\n") and not url.contains("\r")

static func verify(bytes: PackedByteArray, platform: String, public_path: String) -> Dictionary:
	if bytes.is_empty() or bytes.size() > MAX_ENVELOPE or platform not in ["windows", "android"]:
		return {}
	var envelope: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not envelope is Dictionary or not envelope.get("payload") is String or not envelope.get("signature") is String:
		return {}
	var raw := Marshalls.base64_to_raw(envelope.payload)
	var signature := Marshalls.base64_to_raw(envelope.signature)
	if raw.is_empty() or raw.size() > 16384 or signature.size() != 384 or Marshalls.raw_to_base64(raw) != envelope.payload:
		return {}
	var key := CryptoKey.new()
	if key.load(public_path, true) != OK:
		return {}
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	if not Crypto.new().verify(HashingContext.HASH_SHA256, hash.finish(), signature, key):
		return {}
	var row: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not row is Dictionary or row.get("schema") != 1 or row.get("app") != "votri.rag-svv" or row.get("channel") != "stable" or row.get("platform") != platform:
		return {}
	if not whole(row.get("sequence"), 1, 2147483647) or not whole(row.get("size"), 1, MAX_PACKAGE) or not https(row.get("url")):
		return {}
	if not row.get("sha256") is String or row.sha256.length() != 64 or not row.sha256.is_valid_hex_number():
		return {}
	if not row.get("version") is String or row.version.is_empty() or row.version.length() > 64:
		return {}
	for character in row.version:
		if character not in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.-":
			return {}
	if row.get("entry") != ("Game.exe" if platform == "windows" else "com.votrivalley.midgardsvvoffline"):
		return {}
	return row
