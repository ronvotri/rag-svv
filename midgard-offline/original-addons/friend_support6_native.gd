extends Node
## Uses the existing Mira heal path and native enemy damage observer.
## Only active in disposable offline QA. No arbitrary enemy HP edits.
const Rules = preload("friend_support6.gd")
const Quest = preload("friend_mira_quest.gd")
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
var recovery_elapsed := 0.0
var supply_hold := 0.0
var observed_downed: Dictionary = {}
var recovery_labels: Array[Label3D] = []

func arm(w: World, adapter: Node) -> void:
	world = w
	runtime = adapter
	add_to_group("svv_w46_support6_adapter")
	var state: Dictionary = runtime.call("_state")
	var serial := _serial()
	for job in Rules.DATA:
		# Charges persist; conservatively restart cooldown after reload.
		cooldowns[job] = Rules.COOLDOWN if Rules.spent(state,serial,job) > 0 else 0.0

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
	if not hero is Player or not _living(hero) or hero == world.player or not hero.input is HeroInput.BotHero or not hero.has_meta("svv_bot_class"):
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
func incoming_damage(target: Variant, attacker: Variant, base: Variant) -> Variant:
	last_defense = ""
	if not OS.get_cmdline_user_args().has("--friend-defense6-qa") or not _allowed() or not _living(target) or not _valid_enemy(attacker) or not (base is int or base is float):
		return base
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
	# A failed save must not grant an effect. If a rounded result would be
	# unchanged, try the next available non-stacking effect instead.
	while not candidates.is_empty():
		var job := Rules.defensive_choice(target.hp,target.max_hp,float(base),candidates,weakened,pet_guard)
		if job.is_empty():
			return base
		var reduced: Variant = Rules.reduced_damage(base,job)
		if reduced == base:
			candidates.erase(job)
			continue
		if not _spend(job):
			return base
		last_defense = job
		if job == "mage":
			_clear_weak()
		return reduced
	return base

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
		return
	for job in cooldowns:
		cooldowns[job] = maxf(0.0,float(cooldowns[job])-delta)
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
	_clear_mark()
	_clear_weak()
	observed_downed.clear()
	supply_hold = 0.0
	for tag in recovery_labels:
		if is_instance_valid(tag):
			tag.queue_free()
	recovery_labels.clear()
	if is_in_group("svv_w46_support6_adapter"):
		remove_from_group("svv_w46_support6_adapter")
	set_process(false)
