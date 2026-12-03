extends SceneTree
const Rules = preload("res://friend_bonds.gd")
const Party = preload("res://friend_party_bonds.gd")
const Catalog = preload("res://friend_encounter_catalog.gd")
const Quest = preload("res://friend_mira_quest.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	print("PARTY_BONDS_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var native: Dictionary = {}
	for stage in Catalog.STAGE_DATA:
		native[stage] = {"map":Catalog.STAGE_DATA[stage]["map"]}
	var p := {"settings":{"svv_offline_friends":["archer","acolyte"],"svv_offline_party":["archer","acolyte"],"other":123},"zeny":456}
	var s := Rules.migrate({}, ["archer","acolyte"])
	var original := p.duplicate(true)
	check(Party.milestone(s,"archer")["current"] == 2 and Party.milestone(s,"archer")["next"] == 4,"legacy_two_hearts")
	check(Party.milestone(s,"mage")["current"] == 0,"unmet_no_perks")
	check(not Party.plan_start(p,s,1,"payon",["archer"],native,false).get("ok",false),"non_adventure_rejected")
	check(not Party.plan_start(p,s,1,"fake",["archer"],native,true).get("ok",false),"unknown_stage_rejected")
	check(not Party.plan_start(p,s,1,"payon",["archer","archer"],native,true).get("ok",false),"duplicate_roster_rejected")
	check(not Party.plan_start(p,s,1,"payon",["archer","acolyte","mage","ninja"],native,true).get("ok",false),"party_size_limit")
	check(not Party.plan_start(p,s,1,"payon",["super_novice"],native,true).get("ok",false),"native_alias_requires_adapter")
	var start := Party.plan_start(p,s,1,"payon",["archer","acolyte","mage"],native,true)
	check(start.get("ok",false) and p == original and not s.has(Party.KEY),"start_pure")
	if not start.get("ok",false):
		quit(1)
		return
	p = start["profile"]
	s = start["state"]
	check(s[Party.KEY]["active"]["jobs"] == ["archer","acolyte"],"unrecruited_excluded")
	var resume := Party.plan_start(p,s,1,"payon",["mage"],native,true)
	check(resume.get("ok",false) and not resume["changed"] and Quest.same(resume["state"],s),"resume_keeps_roster")
	check(not Party.plan_start(p,s,2,"payon",[],native,true).get("ok",false),"cannot_replace_active")
	check(not Party.plan_finish(p,s,2,"payon",["archer"],true).get("ok",false),"wrong_serial")
	check(not Party.plan_finish(p,s,1,"orc",["archer"],true).get("ok",false),"wrong_map")
	var persisted: Dictionary = JSON.parse_string(JSON.stringify(p))
	var loaded := Rules.migrate(persisted["settings"][Quest.KEY],["archer","acolyte"])
	var done := Party.plan_finish(persisted,loaded,1,"payon",["archer","mage"],true)
	check(done.get("ok",false) and done.get("awards",{}).size() == 1,"clear_intersects_verified_roster")
	if not done.get("ok",false):
		quit(1)
		return
	p = done["profile"]
	s = done["state"]
	check(done["awards"]["archer"]["points"] == 7 and Rules.profile(s,"archer")["points"] == 27,"first_clear_plus_seven")
	check(Rules.profile(s,"acolyte")["points"] == 20 and Rules.profile(s,"mage")["points"] == 0,"absent_and_unmet_unchanged")
	check(p["settings"]["svv_offline_party"] == original["settings"]["svv_offline_party"] and p["settings"]["other"] == 123 and p["zeny"] == 456,"unrelated_profile_preserved")
	check(not Party.plan_finish(p,s,1,"payon",["archer"],true).get("ok",false),"replay_rejected")
	check(not Party.plan_start(p,s,1,"payon",["archer"],native,true).get("ok",false),"closed_serial_rejected")
	start = Party.plan_start(p,s,2,"payon",["archer","acolyte"],native,true)
	if not start.get("ok",false):
		check(false,"repeat_start")
		quit(1)
		return
	done = Party.plan_finish(start["profile"],start["state"],2,"payon",["archer","acolyte"],true)
	if not done.get("ok",false):
		check(false,"repeat_finish")
		quit(1)
		return
	p = done["profile"]
	s = done["state"]
	check(done["awards"]["archer"]["points"] == 2 and done["awards"]["acolyte"]["points"] == 7,"map_bonus_per_friend")
	start = Party.plan_start(p,s,3,"orc",["archer"],native,true)
	if not start.get("ok",false):
		quit(1)
		return
	done = Party.plan_finish(start["profile"],start["state"],3,"orc",["archer"],false)
	if not done.get("ok",false):
		quit(1)
		return
	p = done["profile"]
	s = done["state"]
	check(done["awards"].is_empty() and Rules.profile(s,"archer")["points"] == 29 and not s[Party.KEY]["first_clears"]["archer"].has("orc"),"abandon_no_points_or_bonus_consumption")
	start = Party.plan_start(p,s,4,"orc",["archer"],native,true)
	if not start.get("ok",false):
		quit(1)
		return
	done = Party.plan_finish(start["profile"],start["state"],4,"orc",["archer"],true)
	if not done.get("ok",false):
		quit(1)
		return
	p = done["profile"]
	s = done["state"]
	check(Rules.profile(s,"archer")["points"] == 36,"different_map_bonus")
	var stale := s.duplicate(true)
	stale["friends"]["archer"]["points"] = 20
	check(not Party.plan_start(p,stale,5,"orc",["archer"],native,true).get("ok",false),"stale_checkpoint_rejected")
	var invalid := p.duplicate(true)
	invalid["settings"][Quest.KEY][Party.KEY]["version"] = 999
	check(not Party.plan_start(invalid,invalid["settings"][Quest.KEY],5,"orc",["archer"],native,true).get("ok",false),"future_bond_schema_rejected")
	var bad := p.duplicate(true)
	bad["settings"][Quest.KEY][Party.KEY]["first_clears"]["archer"]["fake"] = true
	check(not Party.plan_start(bad,bad["settings"][Quest.KEY],5,"orc",["archer"],native,true).get("ok",false),"malformed_history_rejected")
	# Existing story awards and new party awards share the same points cap.
	check(Rules.award_story_bond(s,"archer","test_story",63),"story_points_compatible")
	p["settings"][Quest.KEY] = s
	start = Party.plan_start(p,s,5,"orc",["archer"],native,true)
	if not start.get("ok",false):
		quit(1)
		return
	done = Party.plan_finish(start["profile"],start["state"],5,"orc",["archer"],true)
	if not done.get("ok",false):
		quit(1)
		return
	s = done["state"]
	check(done["awards"]["archer"]["points"] == 1 and Rules.hearts(s,"archer") == 10,"cap_and_actual_delta")
	check(Party.milestone(s,"archer")["current"] == 10 and Party.milestone(s,"archer")["next"] == 0 and Party.milestone(s,"archer")["relationship"] == "platonic","max_bond_not_romance")
	check(not Rules.award_story_bond(s,"archer","test_story",63),"existing_story_dedup")
	for points in [20,39,40,59,60,79,80,99,100]:
		s["friends"]["archer"]["points"] = points
		var expected := mini(10, floori(float(points) / 20.0) * 2)
		check(Party.milestone(s,"archer")["current"] == expected,"milestone_" + str(points))
	print("PARTY_BONDS_QA COMPLETE checks=",checks," errors=",failures)
	quit(0 if failures == 0 else 1)
