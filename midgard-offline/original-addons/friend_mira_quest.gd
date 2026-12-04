extends RefCounted
## Mira's authored quest-only supplies. They are not native MATERIALS, gear,
## pet or consumable items. No changes to ordinary loot/drop rates.
const Bonds = preload("friend_bonds.gd")
const JOB := "acolyte"
const STAGE := "prontera"
const KEY := "svv_friend_bonds_v1"
const LEGACY_FRIENDS := "svv_offline_friends"
const QUEST := "mira_supply_v1"
const TOKENS := ["mira_bag_1", "mira_bag_2", "mira_bag_3"]

static func active(state: Dictionary, serial: int) -> bool:
	if not Bonds._valid(state) or serial <= 0:
		return false
	var run: Dictionary = state["active_run"]
	return int(run.get("serial", -1)) == serial and run.get("stage") == STAGE \
		and run.get("job") == JOB and run.get("rescued") == true


static func record(state: Dictionary) -> Dictionary:
	var raw: Variant = state.get(QUEST, {})
	if not raw is Dictionary or raw.get("version") != 1:
		return {}
	var killed: Variant = raw.get("killed")
	var collected: Variant = raw.get("collected")
	if not killed is Array or not collected is Array or not raw.get("delivered") is bool:
		return {}
	var seen: Array = []
	for token in killed:
		if not token is String or not TOKENS.has(token) or seen.has(token):
			return {}
		seen.append(token)
	seen.clear()
	for token in collected:
		if not token is String or not killed.has(token) or seen.has(token):
			return {}
		seen.append(token)
	if raw["delivered"] and (killed.size() != TOKENS.size() or collected.size() != TOKENS.size()):
		return {}
	return raw.duplicate(true)


static func start(state: Dictionary, serial: int) -> bool:
	if not active(state, serial) or Bonds.profile(state, JOB).get("status") != "quest":
		return false
	if state.has(QUEST):
		var old := record(state)
		return not old.is_empty() and not old["delivered"]
	state[QUEST] = {"version": 1, "killed": [], "collected": [], "delivered": false}
	return true


static func record_kill(state: Dictionary, serial: int, token: String) -> bool:
	if not active(state, serial) or Bonds.profile(state, JOB).get("status") != "quest":
		return false
	var row := record(state)
	if row.is_empty() or row["delivered"] or not TOKENS.has(token) or row["killed"].has(token):
		return false
	row["killed"].append(token)
	state[QUEST] = row
	return true


static func collect(state: Dictionary, serial: int, token: String) -> bool:
	if not active(state, serial) or Bonds.profile(state, JOB).get("status") != "quest":
		return false
	var row := record(state)
	if row.is_empty() or row["delivered"] or not row["killed"].has(token) or row["collected"].has(token):
		return false
	row["collected"].append(token)
	state[QUEST] = row
	return true


static func kills(state: Dictionary) -> int:
	return record(state).get("killed", []).size()


static func bags(state: Dictionary) -> int:
	var row := record(state)
	return 0 if row.get("delivered", false) else row.get("collected", []).size()


static func ready(state: Dictionary, serial: int) -> bool:
	var row := record(state)
	return active(state, serial) and Bonds.profile(state, JOB).get("status") == "quest" \
		and not row.is_empty() and not row["delivered"] \
		and row["killed"].size() == TOKENS.size() and row["collected"].size() == TOKENS.size()


static func same(a: Dictionary, b: Dictionary) -> bool:
	# Native encrypted JSON reload normalizes integer values to floats.
	return JSON.parse_string(JSON.stringify(a)) == JSON.parse_string(JSON.stringify(b))


# W45 guest progress and W46 Party benefits share one encrypted relationship
# dictionary. Refresh a cached guest checkpoint only across disjoint W46
# writes. Never rebase a changed guest, encounter, quest, legacy relationship
# or unknown field; the existing plan still checks its full expected state.
const PARTY_FIELDS := ["party_bond_run_v1","support6_v1","ultimate10_v1"]
const PARTY_ROW_FIELDS := ["points","story_awards","story4_choice","story8_v1"]

static func _field_same(a: Dictionary, b: Dictionary, key: String) -> bool:
	return a.has(key) == b.has(key) and same({"v":a.get(key)},{"v":b.get(key)})

static func _party_row_delta(before: Dictionary, after: Dictionary, job: String) -> bool:
	if before.get("status") != "friend" or after.get("status") != "friend":
		return false
	var old := before.duplicate(true)
	var new := after.duplicate(true)
	for key in PARTY_ROW_FIELDS:
		old.erase(key)
		new.erase(key)
	if not same(old,new):
		return false
	var points_before: Variant = before.get("points")
	var points_after: Variant = after.get("points")
	if not (points_before is int or points_before is float) or not (points_after is int or points_after is float):
		return false
	if not is_finite(float(points_before)) or not is_finite(float(points_after)) or float(points_after) != floorf(float(points_after)) or float(points_after) < float(points_before) or float(points_after) > Bonds.MAX_POINTS:
		return false
	var awards_before: Variant = before.get("story_awards",{})
	var awards_after: Variant = after.get("story_awards",{})
	if not awards_before is Dictionary or not awards_after is Dictionary:
		return false
	for key in awards_before:
		if not _field_same(awards_before,awards_after,key):
			return false
	for key in awards_after:
		if not awards_before.has(key) and (key not in ["w46_friend4_"+job,"w46_friend8_"+job] or awards_after[key] != true):
			return false
	if not _field_same(before,after,"story4_choice"):
		if before.has("story4_choice") or after.get("story4_choice") not in ["a","b"] or awards_after.get("w46_friend4_"+job) != true:
			return false
	var step_before: Variant = before.get("story8_v1",0)
	var step_after: Variant = after.get("story8_v1",0)
	if not (step_before is int or step_before is float) or not (step_after is int or step_after is float):
		return false
	if not is_finite(float(step_after)) or float(step_after) != floorf(float(step_after)) or float(step_after) < float(step_before) or float(step_after) > 2:
		return false
	return true

static func rebase_guest_checkpoint(expected: Dictionary, proposed: Dictionary, latest: Dictionary, guest_job: String) -> Dictionary:
	if not Bonds._valid(expected) or not Bonds._valid(proposed) or not Bonds._valid(latest):
		return {}
	if same(expected,latest):
		return {"expected":latest.duplicate(true),"proposed":proposed.duplicate(true)}
	var encounter: Dictionary = expected["active_run"]
	if encounter.get("job") != guest_job or not same(encounter,latest["active_run"]):
		return {}
	var ledger: Variant = latest.get("party_bond_run_v1",{})
	if not ledger is Dictionary or ledger.get("version") != 1:
		return {}
	var active: Variant = ledger.get("active",{})
	if not active is Dictionary or active.get("stage") != encounter.get("stage"):
		return {}
	var roster: Variant = active.get("jobs")
	if not roster is Array or roster.size() > 3 or roster.has(guest_job):
		return {}
	var old_view := expected.duplicate(true)
	var new_view := latest.duplicate(true)
	var merged := proposed.duplicate(true)
	for key in PARTY_FIELDS:
		# Proposed guest mutations may not touch any Party-owned ledger.
		if not _field_same(expected,proposed,key):
			return {}
		old_view.erase(key)
		new_view.erase(key)
		if latest.has(key):
			merged[key] = latest[key]
		else:
			merged.erase(key)
	for job in latest["friends"]:
		if _field_same(expected["friends"],latest["friends"],job):
			continue
		if job == guest_job or not roster.has(job) or not Bonds.JOB_RARITY.has(job) or not _field_same(expected["friends"],proposed["friends"],job):
			return {}
		var before: Variant = expected["friends"].get(job)
		var after: Variant = latest["friends"].get(job)
		if not before is Dictionary or not after is Dictionary or not _party_row_delta(before,after,job):
			return {}
		old_view["friends"].erase(job)
		new_view["friends"].erase(job)
		merged["friends"][job] = after
	if not same(old_view,new_view):
		return {}
	return {"expected":latest.duplicate(true),"proposed":merged.duplicate(true)}

static func persisted_guest_checkpoint(profile: Dictionary, expected: Dictionary, proposed: Dictionary, guest_job: String) -> Dictionary:
	var settings: Variant = profile.get("settings",{})
	if not settings is Dictionary or not settings.get(LEGACY_FRIENDS,[]) is Array:
		return {}
	var latest := Bonds.migrate(settings.get(KEY,{}),settings.get(LEGACY_FRIENDS,[]))
	return rebase_guest_checkpoint(expected,proposed,latest,guest_job)

static func reject(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


# Plan one complete profile replacement. Caller cannot silently overwrite a
# newer checkpoint, grant a friendship from a regular checkpoint, deliver
# twice, or mutate the legacy saved party. Only the scoped native adapter
# supplies combat/collection evidence; never expose this as a network RPC.
static func plan(profile: Dictionary, expected: Dictionary, proposed: Dictionary,
		recruit: bool, serial: int) -> Dictionary:
	var settings: Variant = profile.get("settings", {})
	if not settings is Dictionary or not Bonds._valid(expected) or not Bonds._valid(proposed):
		return reject("invalid_profile_or_state")
	var legacy: Variant = settings.get(LEGACY_FRIENDS, [])
	if not legacy is Array:
		return reject("invalid_legacy_friends")
	var stored: Dictionary = Bonds.migrate(settings.get(KEY, {}), legacy)
	if stored.is_empty() or not same(stored, expected):
		return reject("stale_checkpoint")
	var next: Dictionary = proposed.duplicate(true)
	if next.has(QUEST) and record(next).is_empty():
		return reject("invalid_quest_record")
	# This helper is scoped to Mira. Existing friends and all their fields
	# survive a checkpoint; new permanent friendships only through delivery.
	for job in Bonds.JOB_RARITY:
		var before := Bonds.profile(stored, job)
		var after := Bonds.profile(next, job)
		if job != JOB and not same(before, after):
			return reject("unrelated_friend_changed")
		if after.get("status") == "friend" and not legacy.has(job):
			return reject("unauthorized_friendship")
		if before.get("status") == "friend" and after.get("status") != "friend":
			return reject("existing_friend_removed")
	var result: Dictionary = profile.duplicate(true)
	if recruit:
		if not same(stored, next) or not ready(next, serial) or legacy.has(JOB):
			return reject("objectives_incomplete_or_already_recruited")
		if not Bonds.complete_friend_quest(next, JOB, true):
			return reject("friend_transition_rejected")
		next[QUEST]["delivered"] = true
		var friends: Array = legacy.duplicate(true)
		friends.append(JOB)
		result["settings"][LEGACY_FRIENDS] = friends
	result["settings"][KEY] = next
	return {"ok": true, "profile": result, "state": next}


# Use the existing native encrypted atomic temp-file/backup/rename path.
# On error the dirty rolled-back previous profile can be retried by Save.
# QA only until the run-resume and legacy recruitment adapters are integrated.
static func settle(save: Node, expected: Dictionary, proposed: Dictionary,
		recruit: bool, serial: int) -> Dictionary:
	if not is_instance_valid(save) or save.get("_name") != "profile_offline_test" \
		or not OS.get_cmdline_user_args().has("--offline-test") \
		or not OS.get_cmdline_user_args().has("--friend-encounter-qa"):
		return reject("isolated_profile_required")
	var importer: Node = save.get_node_or_null("/root/SVVSaveManager")
	if is_instance_valid(importer) and importer.get("import_in_progress") == true:
		return reject("import_in_progress")
	save.call("flush")
	if save.get("_dirty") == true or not save.get("data") is Dictionary:
		return reject("save_not_ready")
	var previous: Dictionary = save.get("data").duplicate(true)
	var checkpoint := persisted_guest_checkpoint(previous,expected,proposed,JOB)
	if checkpoint.is_empty():
		return reject("stale_checkpoint")
	var receipt := plan(previous, checkpoint["expected"], checkpoint["proposed"], recruit, serial)
	if not receipt.get("ok", false):
		return receipt
	save.set("data", receipt["profile"])
	save.set("_dirty", true)
	save.call("flush")
	if save.get("_dirty") == true:
		save.set("data", previous)
		return reject("save_failed")
	if save.has_signal("changed"):
		save.emit_signal("changed")
	receipt.erase("profile")
	return receipt
