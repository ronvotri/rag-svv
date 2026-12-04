extends Node
## Uses the existing Mira heal path and native enemy damage observer.
## Only active in disposable offline QA. No arbitrary enemy HP edits.
const Rules = preload("friend_support6.gd")
const Quest = preload("friend_mira_quest.gd")
const Party = preload("friend_party_bonds.gd")
var world: World
var runtime: Node
var cooldowns: Dictionary = {}
var mark: WeakRef
var mark_seconds := 0.0
var label: Label3D
var retired := false
var weak_mark: WeakRef
var weak_seconds := 0.0
var weak_label: Label3D
var last_defense := ""
var last_guard8 := 0
var last_debit_base := 0.0
var last_debit_result := 0.0
var recovery_elapsed := 0.0
var supply_hold := 0.0
var observed_downed: Dictionary = {}
var recovery_labels: Array[Label3D] = []
var control_contract: Dictionary = {}
var control_targets: Dictionary = {}
var ultimate_panel: PanelContainer
var ultimate_body: VBoxContainer
var ultimate_layer: CanvasLayer
var ultimate_buttons: Dictionary = {}
var ultimate_toggle: Button
var ultimate_expanded := false
var ultimate_ui_elapsed := 0.0
var ward10_seconds := 0.0
var ward10_fraction := 0.0
var ultimate10_last := ""

func arm(w: World, adapter: Node) -> void:
	world = w
	runtime = adapter
	add_to_group("svv_w46_support6_adapter")
	if OS.get_cmdline_user_args().has("--friend-control6-qa") or OS.get_cmdline_user_args().has("--friend-ultimate10-qa"):
		var path := "res://addons/svv_offline/control6_contract.json"
		if FileAccess.file_exists(path):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary and parsed.get("schema") == 1 and parsed.get("keys") is Dictionary and parsed.get("state_fields") is Array:
				control_contract = parsed
	var state: Dictionary = runtime.call("_state")
	var serial := _serial()
	for job in Rules.DATA:
		# Charges persist; conservatively restart cooldown after reload.
		cooldowns[job] = Rules.COOLDOWN if Rules.spent(state,serial,job) > 0 else 0.0
	if OS.get_cmdline_user_args().has("--friend-ultimate10-qa"):
		_create_ultimate_ui()

func _serial() -> int:
	if not is_instance_valid(runtime):
		return 0
	var decision: Dictionary = runtime.get("decision")
	return int(decision.get("serial",0))

func _allowed() -> bool:
	return not retired and is_instance_valid(runtime) and is_instance_valid(world) and OS.get_cmdline_user_args().has("--friend-support6-qa") and bool(runtime.call("_ordinary")) and not get_tree().paused and str(runtime.get("status")) in ["new","existing"] and _serial() > 0

func _living(hero: Variant) -> bool:
	return is_instance_valid(hero) and hero is Player and world.heroes.has(hero) and not hero.downed and hero.hp > 0.0 and hero.max_hp > 0.0 and not hero.has_meta("svv_w45_guest_job")

func _job(hero: Variant) -> String:
	if not _living(hero) or hero == world.player or not hero.input is HeroInput.BotHero or not hero.has_meta("svv_bot_class"):
		return ""
	var native_job: String = str(hero.get_meta("svv_bot_class"))
	return "novice" if native_job == "super_novice" else native_job

func _available(job: String) -> bool:
	if not _allowed() or float(cooldowns.get(job,0.0)) > 0.0:
		return false
	var roster: Dictionary = runtime.call("_roster")
	var legacy: Variant = Save.setting(Quest.LEGACY_FRIENDS,[])
	return not roster.is_empty() and legacy is Array and Rules.available(runtime.call("_state"),_serial(),job,roster["jobs"],legacy.has(job))

func _spend(job: String) -> bool:
	if not _available(job) or not bool(runtime.call("_ready_save")):
		return false
	var state: Dictionary = runtime.call("_state")
	var roster: Dictionary = runtime.call("_roster")
	var receipt := Rules.plan_spend(Save.data,state,_serial(),job,roster.get("jobs",[]))
	if not bool(runtime.call("_commit",receipt)):
		return false
	cooldowns[job] = Rules.COOLDOWN
	print("W46_SUPPORT6_USED ",job)
	return true

func mira_heal(source: Variant, target: Variant, base: float) -> float:
	if not _allowed() or _job(source) != "acolyte" or not _living(target):
		return base
	var wanted := Rules.mira_heal(target.hp,target.max_hp,base,source.global_position.distance_to(target.global_position))
	if wanted <= base or not _spend("acolyte"):
		return base
	return wanted

func _valid_enemy(enemy: Variant) -> bool:
	return is_instance_valid(enemy) and enemy is Enemy and world.enemies.has(enemy) and not enemy.dead and enemy.hp > 0.0

func mark_after_hit(enemy: Variant, source: Variant, before: float) -> void:
	if OS.get_cmdline_user_args().has("--friend-control6-qa"):
		_control_after_hit(enemy,source,before)
	if OS.get_cmdline_user_args().has("--friend-defense6-qa") and _allowed() and _job(source) == "mage" and _valid_enemy(enemy) and is_finite(before) and before > enemy.hp and _available("mage"):
		if weak_mark == null or weak_seconds <= 0.0 or not _valid_enemy(weak_mark.get_ref()):
			_clear_weak()
			weak_mark = weakref(enemy)
			weak_seconds = 6.0
			weak_label = Label3D.new()
			weak_label.text = "Ấn suy yếu"
			weak_label.modulate = Color("a6c9ff")
			weak_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			weak_label.font_size = 24
			weak_label.position = Vector3(0,3.1,0)
			enemy.add_child(weak_label)
	if not _allowed() or _job(source) != "archer" or not _valid_enemy(enemy) or not is_finite(before) or before <= enemy.hp or not _available("archer"):
		return
	if mark != null and mark_seconds > 0.0 and is_instance_valid(mark.get_ref()):
		return
	_clear_mark()
	mark = weakref(enemy)
	mark_seconds = 8.0
	label = Label3D.new()
	label.text = "Dấu ngắm"
	label.modulate = Color("ffdf82")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 28
	label.position = Vector3(0,2.4,0)
	enemy.add_child(label)

# The recovered native client supplies only an allowlisted contract.
# No guessed status property, transform edit, forced target or stun flag.
func _control_snapshot(enemy: Enemy) -> Dictionary:
	var fields: Array = control_contract.get("state_fields",[])
	var result: Dictionary = {}
	for info in enemy.get_property_list():
		var name: String = str(info.get("name",""))
		if not fields.has(name):
			continue
		var value: Variant = enemy.get(name)
		if value is bool or value is int or value is float or value is String:
			result[name] = value
		elif value is Dictionary or value is Array:
			result[name] = value.duplicate(true)
	return result

func _regular_control_enemy(enemy: Variant) -> bool:
	if not _valid_enemy(enemy) or not enemy.def is Dictionary:
		return false
	return str(enemy.def.get("boss","")).is_empty() and not bool(enemy.def.get("mvp",false)) and not bool(enemy.def.get("dummy",false))

func _control_after_hit(enemy: Variant, source: Variant, before: float) -> bool:
	if not _allowed() or not OS.get_cmdline_user_args().has("--friend-control6-qa") or not _regular_control_enemy(enemy) or not is_finite(before) or before <= enemy.hp:
		return false
	var job := _job(source)
	if not Rules.CONTROL.has(job) or not _available(job):
		return false
	var cfg: Dictionary = Rules.CONTROL[job]
	var kind: String = str(cfg["kind"])
	var keys: Dictionary = control_contract.get("keys",{})
	if keys.get(kind,false) != true:
		return false
	var id: int = enemy.get_instance_id()
	if float(control_targets.get(id,0.0)) > 0.0:
		return false
	var qualifies := false
	for ally in world.heroes:
		if not _living(ally) or ally == source:
			continue
		var count := 0
		for other in world.enemies:
			if _valid_enemy(other) and other.global_position.distance_to(ally.global_position) <= 5.0:
				count += 1
		if Rules.control_ready(job,true,ally.hp/ally.max_hp,source.global_position.distance_to(enemy.global_position),ally.global_position.distance_to(enemy.global_position),count):
			qualifies = true
			break
	if not qualifies:
		return false
	var old := _control_snapshot(enemy)
	if old.is_empty() or float(old.get("status_time",0.0)) > 0.0 or not _spend(job):
		return false
	# Charge committed before invoking a native effect. If the native
	# status is rejected or unchanged, report a failed QA, not a fake pass.
	world.apply_status(enemy,kind,float(cfg["seconds"]))
	control_targets[id] = float(cfg["seconds"])
	var actual := _control_snapshot(enemy)
	var changed: bool = old != actual and str(actual.get("status","")) == kind and float(actual.get("status_time",0.0)) > 0.0
	print("W46_CONTROL_EFFECT ",job," changed=",changed)
	return changed

func bonus_damage(enemy: Variant, source: Variant, base: Variant) -> Variant:
	if not _allowed() or source != world.player or not _living(source) or not _valid_enemy(enemy) or mark == null or mark_seconds <= 0.0 or mark.get_ref() != enemy:
		return base
	# Elowen must still be alive and part of the actual party.
	var living_archer := false
	for hero in world.heroes:
		if _job(hero) == "archer":
			living_archer = true
			break
	var boosted: Variant = Rules.marked_damage(base)
	if not living_archer or boosted == base or not _spend("archer"):
		return base
	_clear_mark()
	return boosted

# Called only at a verified native damage-debit anchor. This does not
# restore HP after death, modify movement, replace native dodge RNG or stack.
func _guard8_count(target: Variant) -> int:
	if not OS.get_cmdline_user_args().has("--friend-bond8-qa") or target != world.player:
		return 0
	var roster: Dictionary = runtime.call("_roster")
	if roster.is_empty():
		return 0
	var jobs: Array = []
	for hero in world.heroes:
		var job := _job(hero)
		if not job.is_empty() and roster["jobs"].has(job):
			jobs.append(job)
	return Party.guard8_count(runtime.call("_state"),_serial(),jobs)

func _debit_result(value: Variant) -> Variant:
	last_debit_result = float(value)
	return value

func incoming_damage(target: Variant, attacker: Variant, base: Variant) -> Variant:
	last_defense = ""
	last_guard8 = 0
	last_debit_base = 0.0
	last_debit_result = 0.0
	if not _allowed() or not _living(target) or not _valid_enemy(attacker) or not (base is int or base is float) or not is_finite(float(base)) or float(base) <= 0.0:
		return base
	last_debit_base = float(base)
	last_guard8 = _guard8_count(target)
	var passive: Variant = Party.guard8_damage(base,last_guard8)
	if OS.get_cmdline_user_args().has("--friend-ultimate10-qa") and target == world.player and ward10_seconds > 0.0:
		var ward: Variant = Party.ward10_damage(base,ward10_fraction)
		if float(ward) < float(passive):
			passive = ward
	if not OS.get_cmdline_user_args().has("--friend-defense6-qa"):
		return _debit_result(passive)
	var candidates: Array = []
	for hero in world.heroes:
		var job := _job(hero)
		if job not in ["swordsman","thief","mage","doram"] or hero == target or not _available(job):
			continue
		var radius := 5.0 if job == "swordsman" else 6.0
		if job == "mage" or hero.global_position.distance_to(target.global_position) <= radius:
			candidates.append(job)
	var weakened: bool = weak_mark != null and weak_seconds > 0.0 and weak_mark.get_ref() == attacker
	var pet_guard: bool = target == world.player and _pet_near()
	# Choose the stronger active/passive result, never multiply reductions.
	# A charge is not spent for an effect weaker than the passive guard.
	while not candidates.is_empty():
		var job := Rules.defensive_choice(target.hp,target.max_hp,float(base),candidates,weakened,pet_guard)
		if job.is_empty():
			break
		var reduced: Variant = Rules.reduced_damage(base,job)
		if float(reduced) >= float(passive):
			candidates.erase(job)
			continue
		if not _spend(job):
			break
		last_defense = job
		if job == "mage":
			_clear_weak()
		return _debit_result(reduced)
	return _debit_result(passive)

# Same live ownership / appearance checks as W45 Pet.evidence, without
# imposing that quest's Payon-only stage. The follower is not a combatant.
func _pet_near() -> bool:
	if not _allowed() or not _living(world.player):
		return false
	var id: String = Save.active_pet()
	if id.is_empty() or not GameData.PETS.has(id) or not Save.has_pet(id) or world.player.pet_id != id or world.pet_id != id:
		return false
	var skin: String = str(world.player.pet_skin)
	if skin.is_empty() or not GameData.PETS.has(skin) or not Save.has_pet(skin):
		return false
	var follower: RoVisual = world.pet
	return is_instance_valid(follower) and not follower.is_queued_for_deletion() and follower.is_inside_tree() and follower.is_visible_in_tree() and follower.sprite is Sprite3D and follower.sprite.texture != null and follower.global_position.distance_to(world.player.global_position) <= 5.0

func _near_friend(job: String, target: Player, radius: float) -> Player:
	for hero in world.heroes:
		if _job(hero) == job and hero != target and hero.global_position.distance_to(target.global_position) <= radius:
			return hero
	return null

func _safe_player() -> bool:
	if not _living(world.player):
		return false
	for enemy in world.enemies:
		if _valid_enemy(enemy) and enemy.global_position.distance_to(world.player.global_position) <= 8.0:
			return false
	return true

func _recovery_notice(target: Player, text: String) -> void:
	var tag := Label3D.new()
	tag.text = text
	tag.modulate = Color("a9f5bb")
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 25
	tag.position = Vector3(0,2.6,0)
	target.add_child(tag)
	recovery_labels.append(tag)
	var timer := get_tree().create_timer(1.5,false)
	timer.timeout.connect(func():
		if is_instance_valid(tag):
			recovery_labels.erase(tag)
			tag.queue_free()
	)

func _recover(job: String, target: Player, fraction: float) -> bool:
	if not _living(target):
		return false
	var amount := Rules.recovery_amount(target.hp,target.max_hp,fraction)
	if amount <= 0.0 or not _spend(job):
		return false
	target.hp = minf(target.max_hp,target.hp+amount)
	_recovery_notice(target,("Mino" if job == "merchant" else "Nao") + " · +" + str(int(amount)) + " HP")
	return true

func _sample_recovery(elapsed: float) -> void:
	if not OS.get_cmdline_user_args().has("--friend-recovery6-qa") or not _allowed():
		supply_hold = 0.0
		observed_downed.clear()
		return
	# Continuous eligibility: no waiting at full HP, then banking a heal.
	var mino := _near_friend("merchant",world.player,5.0) if _living(world.player) else null
	if is_instance_valid(mino) and _available("merchant") and _safe_player() and world.player.hp <= world.player.max_hp*0.60:
		supply_hold += clampf(elapsed,0.0,0.25)
		if Rules.supply_ready(world.player.hp,world.player.max_hp,supply_hold,mino.global_position.distance_to(world.player.global_position)):
			if _recover("merchant",world.player,0.15):
				supply_hold = 0.0
	else:
		supply_hold = 0.0
	# Observe actual native downed->living transition; no revive_t writes.
	# Use instance identities and the permanent party, never quest guests.
	var still_downed: Dictionary = {}
	for hero in world.heroes:
		if not is_instance_valid(hero) or not hero is Player or hero.has_meta("svv_w45_guest_job"):
			continue
		if hero != world.player and (not hero.input is HeroInput.BotHero or not hero.has_meta("svv_bot_class")):
			continue
		var id: int = hero.get_instance_id()
		if hero.downed and hero.hp <= 0.0:
			still_downed[id] = true
		elif observed_downed.has(id) and _living(hero):
			var nao := _near_friend("novice",hero,6.0)
			if is_instance_valid(nao) and Rules.recovery_ready(true,hero.downed,hero.hp,hero.max_hp,nao.global_position.distance_to(hero.global_position)):
				_recover("novice",hero,0.15)
	observed_downed = still_downed

func _clear_weak() -> void:
	if is_instance_valid(weak_label):
		weak_label.queue_free()
	weak_label = null
	weak_mark = null
	weak_seconds = 0.0

func _clear_mark() -> void:
	if is_instance_valid(label):
		label.queue_free()
	label = null
	mark = null
	mark_seconds = 0.0

func _process(delta: float) -> void:
	if not _allowed():
		if is_instance_valid(ultimate_panel):
			ultimate_panel.hide()
			ultimate_expanded = false
		return
	ward10_seconds = maxf(0.0,ward10_seconds-delta)
	if is_instance_valid(ultimate_panel):
		ultimate_ui_elapsed += delta
		if ultimate_ui_elapsed >= 0.20:
			ultimate_ui_elapsed = 0.0
			_refresh_ultimate_ui()
	for job in cooldowns:
		cooldowns[job] = maxf(0.0,float(cooldowns[job])-delta)
	for id in control_targets.keys():
		var remaining: float = float(control_targets[id])-delta
		if remaining <= 0.0:
			control_targets.erase(id)
		else:
			control_targets[id] = remaining
	recovery_elapsed += delta
	if recovery_elapsed >= 0.20:
		_sample_recovery(recovery_elapsed)
		recovery_elapsed = 0.0
	if mark != null:
		mark_seconds -= delta
		if mark_seconds <= 0.0 or not _valid_enemy(mark.get_ref()):
			_clear_mark()
	if weak_mark != null:
		weak_seconds -= delta
		if weak_seconds <= 0.0 or not _valid_enemy(weak_mark.get_ref()):
			_clear_weak()

func retire() -> void:
	if retired:
		return
	retired = true
	ward10_seconds = 0.0
	ward10_fraction = 0.0
	if is_instance_valid(ultimate_layer):
		ultimate_layer.queue_free()
	_clear_mark()
	_clear_weak()
	observed_downed.clear()
	control_targets.clear()
	control_contract.clear()
	supply_hold = 0.0
	for tag in recovery_labels:
		if is_instance_valid(tag):
			tag.queue_free()
	recovery_labels.clear()
	if is_in_group("svv_w46_support6_adapter"):
		remove_from_group("svv_w46_support6_adapter")
	set_process(false)

# Real Party buttons, with activation preflight performed again at press.
# QA-only; layout/input device acceptance still required.
func _create_ultimate_ui() -> void:
	ultimate_layer = CanvasLayer.new()
	ultimate_layer.layer = 8
	add_child(ultimate_layer)
	ultimate_panel = PanelContainer.new()
	ultimate_layer.add_child(ultimate_panel)
	ultimate_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	ultimate_panel.offset_top = 60
	ultimate_body = VBoxContainer.new()
	ultimate_panel.add_child(ultimate_body)
	ultimate_toggle = Button.new()
	ultimate_toggle.text = "Phối hợp · 1 lượt"
	ultimate_toggle.custom_minimum_size = Vector2(160,40)
	ultimate_body.add_child(ultimate_toggle)
	ultimate_toggle.pressed.connect(_toggle_ultimate_ui)
	var decision: Dictionary = runtime.get("decision")
	var state: Dictionary = runtime.call("_state")
	for job in decision.get("jobs",[]):
		if Party.ultimate10_hint(state,job,true).get("ready",false):
			var button := Button.new()
			var cfg: Dictionary = Party.ULT10_DATA[job]
			button.text = str(cfg["name"]) + " · " + str(cfg["title"])
			button.tooltip_text = str(cfg["description"])
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			button.custom_minimum_size.y = 40
			ultimate_body.add_child(button)
			button.hide()
			button.pressed.connect(_activate_ultimate10.bind(job))
			ultimate_buttons[job] = button
	ultimate_panel.hide()
	_refresh_ultimate_ui()

func _ultimate_nearby() -> Array:
	if not _allowed() or not OS.get_cmdline_user_args().has("--friend-ultimate10-qa") or not _living(world.player):
		return []
	var roster: Dictionary = runtime.call("_roster")
	if roster.is_empty():
		return []
	var jobs: Array = []
	for hero in world.heroes:
		var job := _job(hero)
		if not job.is_empty() and roster["jobs"].has(job) and hero.global_position.distance_to(world.player.global_position) <= 8.0:
			jobs.append(job)
	return jobs

func _ultimate_plan(job: String) -> Dictionary:
	var nearby := _ultimate_nearby()
	var state: Dictionary = runtime.call("_state")
	if not Party.ultimate10_ready(state,_serial(),job,nearby):
		return {}
	var cfg: Dictionary = Party.ULT10_DATA[job]
	var targets: Array = []
	match str(cfg["kind"]):
		"heal":
			if bool(cfg.get("pet",false)) and not _pet_near():
				return {}
			for hero in world.heroes:
				if not _living(hero) or hero.global_position.distance_to(world.player.global_position) > float(cfg["radius"]) or hero.hp >= hero.max_hp:
					continue
				if bool(cfg.get("player_only",false)) and hero != world.player:
					continue
				targets.append(hero)
			targets.sort_custom(func(x,y): return float(x.hp)/float(x.max_hp) < float(y.hp)/float(y.max_hp))
		"control":
			var keys: Dictionary = control_contract.get("keys",{})
			if keys.get(cfg["status"],false) != true:
				return {}
			for enemy in world.enemies:
				if not _regular_control_enemy(enemy) or enemy.global_position.distance_to(world.player.global_position) > float(cfg["radius"]):
					continue
				var status := _control_snapshot(enemy)
				if not status.has("status") or not status.has("status_time") or float(status["status_time"]) > 0.0:
					continue
				targets.append(enemy)
			targets.sort_custom(func(x,y): return x.global_position.distance_squared_to(world.player.global_position) < y.global_position.distance_squared_to(world.player.global_position))
		"ward":
			# Don't spend the only charge in an empty battlefield.
			for enemy in world.enemies:
				if _valid_enemy(enemy) and enemy.global_position.distance_to(world.player.global_position) <= 12.0:
					return {"cfg":cfg,"targets":[world.player],"nearby":nearby}
			return {}
		_:
			return {}
	if targets.is_empty():
		return {}
	return {"cfg":cfg,"targets":targets.slice(0,int(cfg.get("limit",1))),"nearby":nearby}

func _toggle_ultimate_ui() -> void:
	if not _allowed():
		return
	ultimate_expanded = not ultimate_expanded
	_refresh_ultimate_ui()

func _refresh_ultimate_ui() -> void:
	if not is_instance_valid(ultimate_panel):
		return
	var width := minf(360.0,maxf(160.0,get_viewport().get_visible_rect().size.x-24.0)) if ultimate_expanded else 172.0
	ultimate_panel.offset_left = -width/2.0
	ultimate_panel.offset_right = width/2.0
	var record := Party.ultimate10_record(runtime.call("_state"),_serial())
	var available: bool = _allowed() and not record.is_empty() and record["job"] == "" and not ultimate_buttons.is_empty() and _living(world.player)
	# Never cover an open personal conversation; do not steal its focus.
	var story: Variant = runtime.get("story_ui")
	if is_instance_valid(story) and is_instance_valid(story.get("panel")) and story.get("panel").visible:
		available = false
	if not available:
		ultimate_expanded = false
	ultimate_toggle.text = "Đóng phối hợp" if ultimate_expanded else "Phối hợp · 1 lượt"
	for job in ultimate_buttons:
		var button: Button = ultimate_buttons[job]
		button.visible = available and ultimate_expanded
		button.disabled = not button.visible or _ultimate_plan(job).is_empty()
	ultimate_panel.visible = available

func _activate_ultimate10(job: String) -> bool:
	var plan := _ultimate_plan(job)
	if plan.is_empty() or not bool(runtime.call("_ready_save")):
		return false
	var receipt := Party.plan_ultimate10(Save.data,runtime.call("_state"),_serial(),job,plan["nearby"])
	if not bool(runtime.call("_commit",receipt)):
		return false
	var cfg: Dictionary = plan["cfg"]
	var effects := 0
	match str(cfg["kind"]):
		"heal":
			for hero in plan["targets"]:
				if not _living(hero):
					continue
				var amount := Rules.recovery_amount(hero.hp,hero.max_hp,float(cfg["fraction"]))
				if amount > 0.0:
					hero.hp = minf(hero.max_hp,hero.hp+amount)
					effects += 1
		"ward":
			ward10_fraction = float(cfg["fraction"])
			ward10_seconds = float(cfg["seconds"])
			effects = 1
		"control":
			for enemy in plan["targets"]:
				if not _regular_control_enemy(enemy):
					continue
				world.apply_status(enemy,str(cfg["status"]),float(cfg["seconds"]))
				var actual := _control_snapshot(enemy)
				if str(actual.get("status","")) == str(cfg["status"]) and float(actual.get("status_time",0.0)) > 0.0:
					effects += 1
	ultimate10_last = job
	ultimate_expanded = false
	print("W46_ULTIMATE10_EFFECT ",job," targets=",effects)
	_refresh_ultimate_ui()
	return effects > 0
