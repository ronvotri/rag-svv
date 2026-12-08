extends RefCounted
## Free offline community gifts. Not payment, RPC, or anti-cheat.
## Stable group IDs and SHA-256 of normalized codes. Never reuse a group ID.
const KEY := "svv_giftcode_claims_v1"
const MAX_BALANCE := 2147483647
const CATALOG := {
	"200de7b865e461683a2db4c554c346c01a2829824da524862e2ec6b386cac45b": {"group":"community-2026-01","zeny":5000,"materials":{"oridecon":2,"elunium":2}},
	"fa032ef31180fbda372a22fb226142dfb54d6d8cd1de62d87dd836d2b3c63e26": {"group":"community-2026-02","zeny":4000,"materials":{"oridecon":3}},
	"f25c92f7717b7f71e29c97b5b3200921be49bf0398a43bfd98cc390e89480bc8": {"group":"community-2026-03","zeny":4000,"materials":{"elunium":3}},
	"bf0eddb8f2f64a53f95c858c43d4d33c6b2cdb389f7b7f2a421ed04eedf75cfa": {"group":"community-2026-04","zeny":6000,"materials":{"oridecon":2,"elunium":2}},
	"b77636d7a00a97c73c2f54046029d82845c319413daec1f5f962e9dce8ec77d7": {"group":"community-2026-05","zeny":8000,"materials":{"oridecon":2,"elunium":2}},
	"91e8092682e5f7ef66143ba50cc20262d3df528a9b944bcfdb9acb2dc9740dc8": {"group":"community-2026-06","zeny":5000,"materials":{"enriched_oridecon":1}},
	"362b393ea549c30041ba0deb60cd1488d478acc27bfee45cf92e06e9ec3ac95b": {"group":"community-2026-07","zeny":5000,"materials":{"enriched_elunium":1}},
	"17a814b69745e88dd786ff6d6f5ee5f4d7365dfa2f2c1bc0571d1b11ac76be0e": {"group":"community-2026-08","zeny":7000,"materials":{"oridecon":3,"elunium":3}},
	"7956a7b9c763de7dff29126f1e4aec1c9ef5b5d2386b24f0eb4fcdc6c1f1c3cf": {"group":"community-2026-09","zeny":10000,"materials":{"oridecon":2,"elunium":2}},
	"3ca6d889512a36f32143fed07847ea63b964c8d484824fd2d2aaa6d0afa09851": {"group":"community-2026-10","zeny":12000,"materials":{"oridecon":3,"elunium":3,"enriched_oridecon":1,"enriched_elunium":1}},
}
const MATERIAL_NAMES := {"oridecon":"Oridecon","elunium":"Elunium","enriched_oridecon":"Enriched Oridecon","enriched_elunium":"Enriched Elunium"}

static func normalize(raw: String) -> String:
	var code := raw.strip_edges().to_upper()
	if code.length() < 4 or code.length() > 64:
		return ""
	for i in range(code.length()):
		var n := code.unicode_at(i)
		if not ((n >= 65 and n <= 90) or (n >= 48 and n <= 57) or n == 45):
			return ""
	return code

static func _whole(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0.0 and float(value) <= MAX_BALANCE and floorf(float(value)) == float(value)

static func _reject(reason: String) -> Dictionary:
	return {"ok":false,"reason":reason}

static func _digest(value: Variant) -> bool:
	return value is String and value.length() == 64 and value == value.to_lower() and value.is_valid_hex_number(false)

static func _valid_ledger(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	if raw.is_empty():
		return true
	if not _whole(raw.get("schema")) or int(raw.schema) != 1 or not raw.get("claims") is Dictionary or raw.claims.size() > 2048:
		return false
	var seen: Dictionary = {}
	for group in raw.claims:
		if not group is String or group.length() < 1 or group.length() > 64 or not _digest(raw.claims[group]) or seen.has(raw.claims[group]):
			return false
		seen[raw.claims[group]] = true
	return true

static func plan(profile: Dictionary, raw: String) -> Dictionary:
	var code := normalize(raw)
	return _reject("unknown_code") if code.is_empty() else plan_digest(profile, code.sha256_text())

# Pure planning permits isolated catalog QA without disclosing community codes.
static func plan_digest(profile: Dictionary, digest: String) -> Dictionary:
	if not CATALOG.has(digest):
		return _reject("unknown_code")
	if not profile.get("settings") is Dictionary or not _whole(profile.get("zeny")):
		return _reject("invalid_profile")
	var stored: Variant = profile.settings.get(KEY, {})
	if not _valid_ledger(stored):
		return _reject("invalid_receipts")
	var ledger: Dictionary = {"schema":1,"claims":{}} if stored.is_empty() else stored.duplicate(true)
	var gift: Dictionary = CATALOG[digest]
	var group: String = gift.group
	if ledger.claims.has(group) or ledger.claims.values().has(digest):
		return _reject("already_claimed")
	if ledger.claims.size() >= 2048:
		return _reject("invalid_receipts")
	var materials: Variant = profile.get("materials", {})
	var stats: Variant = profile.get("stats", {})
	if not materials is Dictionary or not stats is Dictionary or not _whole(stats.get("zeny_earned",0)):
		return _reject("invalid_profile")
	var zeny: int = int(gift.zeny)
	if int(profile.zeny) > MAX_BALANCE - zeny or int(stats.get("zeny_earned",0)) > MAX_BALANCE - zeny:
		return _reject("balance_limit")
	for item in gift.materials:
		if not MATERIAL_NAMES.has(item) or not _whole(materials.get(item,0)) or int(materials.get(item,0)) > MAX_BALANCE - int(gift.materials[item]):
			return _reject("material_limit")
	var updated: Dictionary = profile.duplicate(true)
	updated.zeny = int(profile.zeny) + zeny
	updated["stats"] = stats.duplicate(true)
	updated.stats["zeny_earned"] = int(stats.get("zeny_earned",0)) + zeny
	updated["materials"] = materials.duplicate(true)
	for item in gift.materials:
		updated.materials[item] = int(materials.get(item,0)) + int(gift.materials[item])
	ledger.claims[group] = digest
	updated.settings[KEY] = ledger
	return {"ok":true,"profile":updated,"reward":{"zeny":zeny,"materials":gift.materials.duplicate(true)},"group":group}

# Wallet, inventory, statistics and claim are one encrypted Save transaction.
# A failed flush rolls back RAM to the previous complete profile.
static func settle(save: Node, raw: String) -> Dictionary:
	if not is_instance_valid(save) or save.get("_name") not in ["profile_offline","profile_offline_test"]:
		return _reject("wrong_profile")
	var importer := save.get_node_or_null("/root/SVVSaveManager")
	if is_instance_valid(importer) and importer.get("import_in_progress") == true:
		return _reject("import_in_progress")
	save.call("flush")
	if save.get("_dirty") == true or not save.get("data") is Dictionary:
		return _reject("save_not_ready")
	var previous: Dictionary = save.get("data").duplicate(true)
	var transaction := plan(previous, raw)
	if not transaction.get("ok",false):
		return transaction
	save.set("data",transaction.profile)
	save.set("_dirty",true)
	save.call("flush")
	if save.get("_dirty") == true:
		save.set("data",previous)
		return _reject("save_failed")
	if save.has_signal("changed"):
		save.emit_signal("changed")
	transaction.erase("profile")
	return transaction
