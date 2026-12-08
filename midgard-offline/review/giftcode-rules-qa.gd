extends SceneTree
const Rules = preload("res://addons/svv_offline/giftcode_rules.gd")
# The welcome code is public QA evidence; nine other codes stay hashed.
const WELCOME := "RAG-PRONTERA-MLVKENTY"
var failures := 0

class SaveDouble extends Node:
	signal changed
	var _name := "profile_offline_test"
	var _dirty := false
	var fail_flush := false
	var data: Dictionary = {"zeny":10,"materials":{},"stats":{},"settings":{"unrelated":19}}
	var disk: Dictionary = {}
	func flush() -> void:
		if _dirty and not fail_flush:
			disk = data.duplicate(true)
			_dirty = false

class ImportDouble extends Node:
	var import_in_progress := true

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, key: String) -> void:
	print("GIFTCODE_QA ", "PASS " if ok else "FAIL ",key)
	if not ok:
		failures += 1

func _run() -> void:
	var profile := {"zeny":0,"materials":{},"stats":{},"settings":{"music":7},"classes":{"mage":{"level":2}}}
	var before: Dictionary = profile.duplicate(true)
	_check(Rules.CATALOG.size() == 10,"ten_catalog_entries")
	_check(Rules.normalize("  " + WELCOME.to_lower() + "  ") == WELCOME and Rules.normalize("RAG!BAD").is_empty(),"normalize")
	_check(not Rules.plan(profile,"UNKNOWN-CODE").ok,"unknown_rejected")
	var first := Rules.plan(profile,WELCOME)
	_check(first.get("ok",false) and first.profile.zeny == 5000 and first.profile.materials.oridecon == 2 and first.profile.materials.elunium == 2 and profile == before,"first_reward_and_input_unchanged")
	var all: Dictionary = profile.duplicate(true)
	for digest in Rules.CATALOG:
		var planned := Rules.plan_digest(all,digest)
		if not planned.get("ok",false):
			_check(false,"all_codes_plannable")
			quit(1)
			return
		all = JSON.parse_string(JSON.stringify(planned.profile))
		_check(Rules.plan_digest(all,digest).get("reason") == "already_claimed","no_repeat_after_json_" + str(planned.group))
	print("GIFTCODE_QA TOTALS ", JSON.stringify({"zeny":all.zeny,"materials":all.materials,"claims":all.settings[Rules.KEY].claims.size(),"classes":all.classes,"music":all.settings.music}))
	_check(int(all.zeny) == 66000 and int(all.materials.oridecon) == 17 and int(all.materials.elunium) == 17 and int(all.materials.enriched_oridecon) == 2 and int(all.materials.enriched_elunium) == 2 and all.settings[Rules.KEY].claims.size() == 10 and all.classes == JSON.parse_string(JSON.stringify(profile.classes)) and int(all.settings.music) == 7,"all_rewards_bounded_and_other_fields_preserved")
	var corrupt: Dictionary = before.duplicate(true)
	corrupt.settings[Rules.KEY] = {"schema":1,"claims":{"bad":"invalid"}}
	_check(Rules.plan(corrupt,WELCOME).get("reason") == "invalid_receipts","corrupt_receipt_rejected")
	corrupt = before.duplicate(true)
	corrupt.zeny = Rules.MAX_BALANCE
	_check(Rules.plan(corrupt,WELCOME).get("reason") == "balance_limit","wallet_cap")
	corrupt = before.duplicate(true)
	corrupt.materials["oridecon"] = Rules.MAX_BALANCE
	_check(Rules.plan(corrupt,WELCOME).get("reason") == "material_limit","inventory_cap")
	var save := SaveDouble.new()
	root.add_child(save)
	var old: Dictionary = save.data.duplicate(true)
	var importer := ImportDouble.new()
	importer.name = "SVVSaveManager"
	root.add_child(importer)
	_check(Rules.settle(save,WELCOME).get("reason") == "import_in_progress" and save.data == old,"import_guard")
	importer.free()
	save.fail_flush = true
	_check(Rules.settle(save,WELCOME).get("reason") == "save_failed" and save.data == old and save.disk.is_empty(),"failed_flush_rolls_back")
	save.fail_flush = false
	_check(Rules.settle(save,WELCOME).get("ok",false) and save.data.zeny == 5010 and save.disk.settings[Rules.KEY].claims.size() == 1,"retry_atomic")
	save.data = JSON.parse_string(JSON.stringify(save.disk))
	_check(Rules.settle(save,WELCOME).get("reason") == "already_claimed" and int(save.data.zeny) == 5010,"persisted_duplicate")
	save.free()
	print("GIFTCODE_QA COMPLETE errors=",failures)
	quit(0 if failures == 0 else 1)
