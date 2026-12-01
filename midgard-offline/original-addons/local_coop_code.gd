extends RefCounted
## Bounded manual LAN signaling. No saved profile, Internet directory or ICE service.
const PREFIX := "SVVWIFI1."
const PROTOCOL := "svv-native-0213-v2"
const MAX_CODE := 98000
const MAX_JSON := 72000
const TTL := 120

static func build_id() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.2.13")).get_slice("-", 0)

static func encode(value: Dictionary) -> String:
	var raw: PackedByteArray = JSON.stringify(value).to_utf8_buffer()
	if raw.size() > MAX_JSON:
		return ""
	return PREFIX + Marshalls.raw_to_base64(raw)

static func decode(code: String, expected_kind: String, now: int = -1) -> Dictionary:
	var text: String = code.strip_edges()
	if text.length() > MAX_CODE or not text.begins_with(PREFIX):
		return {}
	var encoded: String = text.substr(PREFIX.length())
	if encoded.is_empty() or encoded.length() % 4 != 0:
		return {}
	for ch in encoded:
		if not ch in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=":
			return {}
	var raw: PackedByteArray = Marshalls.base64_to_raw(encoded)
	if raw.size() > MAX_JSON or Marshalls.raw_to_base64(raw) != encoded:
		return {}
	var value: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not value is Dictionary:
		return {}
	var d: Dictionary = value
	if d.get("protocol") != PROTOCOL or d.get("kind") != expected_kind:
		return {}
	if d.get("build") != build_id():
		return {}
	for key in ["room", "nonce"]:
		if not d.get(key) is String or d[key].length() != 32 or not d[key].is_valid_hex_number():
			return {}
	if not d.get("peer") is float and not d.get("peer") is int:
		return {}
	if not is_finite(float(d.peer)) or float(d.peer) != floorf(float(d.peer)) or float(d.peer) < 2.0 or float(d.peer) > 4.0:
		return {}
	if not d.get("expires") is float and not d.get("expires") is int:
		return {}
	var clock: int = int(Time.get_unix_time_from_system()) if now < 0 else now
	if not is_finite(float(d.expires)) or float(d.expires) != floorf(float(d.expires)) or float(d.expires) < clock or float(d.expires) > clock + TTL + 15:
		return {}
	var desc: Variant = d.get("description")
	if not desc is Dictionary or desc.get("type") != ("offer" if expected_kind == "offer" else "answer"):
		return {}
	if not desc.get("sdp") is String or desc.sdp.length() < 10 or desc.sdp.length() > 48000 or not desc.sdp.begins_with("v=0"):
		return {}
	var candidates: Variant = d.get("candidates")
	if not candidates is Array or candidates.size() > 64:
		return {}
	for item in candidates:
		if not item is Array or item.size() != 3 or not item[0] is String or item[0].length() > 128 or not item[2] is String or item[2].length() > 2048:
			return {}
		if (not item[1] is float and not item[1] is int) or not is_finite(float(item[1])) or float(item[1]) != floorf(float(item[1])) or float(item[1]) < 0.0 or float(item[1]) > 16.0:
			return {}
	return d

static func matches(answer: Dictionary, offer: Dictionary) -> bool:
	for key in ["room", "nonce", "peer", "expires", "build"]:
		if answer.get(key) != offer.get(key):
			return false
	return not answer.is_empty() and not offer.is_empty()
