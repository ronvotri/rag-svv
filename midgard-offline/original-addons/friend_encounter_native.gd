extends CanvasLayer
## W45-02 native encounter slice. Installed only in disposable QA projects
## by the dedicated runner. Never an autoload in a released client.
const Bonds = preload("res://addons/svv_offline/friend_bonds.gd")
const Catalog = preload("res://addons/svv_offline/friend_encounter_catalog.gd")
const Quest = preload("res://addons/svv_offline/friend_mira_quest.gd")
const JOB := "acolyte"
const STAGE := "prontera"
const WAVE_SIZE := 3
const TALK_RADIUS := 3.0
const ENCOUNTER_META := "svv_w45_rescue_owner"
const GUEST_META := "svv_w45_guest_job"
const RUN_META := "svv_w45_run_serial"
const SNAPSHOT_KEY := "svv_w45_guest"
var world: World
var state: Dictionary = {}
var run_serial := 0
var phase := "idle"
var error_reason := ""
var npc: RoVisual
var guest: Player
var encounter_pos := Vector3.ZERO
var enemy_ids: Dictionary = {}
var defeated := 0
var prompt: Label
var action: Button
var panel: PanelContainer
var last_roster: Array = []
var _used := false
var saved_state: Dictionary = {}
var supply_targets: Dictionary = {}
var supply_nodes: Dictionary = {}
var supply_started := false
var heal_cooldown := 3.0
var heal_count := 0
const SUPPLY_META := "svv_w45_supply_token"
const HEAL_INTERVAL := 9.0
const HEAL_RANGE := 8.0

func _allowed(w: World) -> bool:
	return OS.get_cmdline_user_args().has("--offline-test") \
		and OS.get_cmdline_user_args().has("--friend-encounter-qa") \
		and Save._name == "profile_offline_test" \
		and is_instance_valid(w) and w.running and not w.training and not w.festival_mode \
		and w.net.mode == "" and w.net.eos() == null and not w.cloud._enabled() \
		and w.map != null and is_instance_valid(w.player) \
		and str(w.stage_id) == STAGE and str(w.map.map_name) == "prt_fild08"

func _ready() -> void:
	layer = 8
	panel = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -180
	panel.offset_right = 180
	panel.offset_top = 80
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	panel.add_child(body)
	prompt = Label.new()
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(prompt)
	action = Button.new()
	action.text = "Giải cứu Mira"
	action.custom_minimum_size.y = 40
	action.pressed.connect(interact)
	body.add_child(action)
	add_child(panel)
	panel.hide()

# Do not guess a publisher method signature or spawn into an invalid tile.
# Support the native point finder only if its observed signature supplies
# one Vector3 center followed by one/two numeric radius arguments.
func _point_near(center: Vector3, distance: float) -> Variant:
	for method in world.map.get_method_list():
		if str(method.get("name", "")) != "find_point_around":
			continue
		var args: Array = method.get("args", [])
		var defaults: Array = method.get("default_args", [])
		var required: int = args.size() - defaults.size()
		if args.size() < 2 or required > 3 or int(args[0].get("type", 0)) != TYPE_VECTOR3:
			return null
		var numeric := [TYPE_FLOAT, TYPE_INT]
		if not numeric.has(int(args[1].get("type", 0))):
			return null
		var values: Array = [center, distance]
		if required == 3:
			if not numeric.has(int(args[2].get("type", 0))):
				return null
			values.append(distance + 2.0)
		var point: Variant = world.map.callv("find_point_around", values)
		if point is Vector3 and point.is_finite():
			var result: Vector3 = point
			result.y = world.map.height_at(result)
			if result.is_finite():
				return result
		return null
	return null

func _fail(reason: String) -> bool:
	error_reason = reason
	phase = "failed"
	if is_instance_valid(prompt):
		prompt.text = "Chưa thể tiếp tục cuộc gặp. Có thể thử lại ở chuyến sau."
		action.hide()
	if is_instance_valid(npc):
		npc.queue_free()
		npc = null
	return false

func begin(w: World, bonds: Dictionary, serial: int, scheduled: bool = false) -> bool:
	if _used or not _allowed(w) or get_tree().paused:
		return false
	# The next wave will connect persistent run serials and the resume
	# adapter. This native slice cannot modify a released profile.
	var assignments: Dictionary = Catalog.resolve(GameData.STAGES)
	var allowed: Dictionary = Catalog.allowed_stages(GameData.STAGES)
	if assignments.is_empty() or bonds.is_empty():
		return false
	saved_state = bonds.duplicate(true)
	var roll: Dictionary = bonds.get("active_run", {}).duplicate(true) if scheduled else Bonds.begin_run(bonds, serial, STAGE, assignments, allowed, 99, 0, true)
	if roll.is_empty() or roll.get("job") != JOB or int(roll.get("serial", -1)) != serial or roll.get("stage") != STAGE:
		return false
	if scheduled and roll.get("scheduler_version") != 1:
		return false
	if bool(roll.get("rescued", false)) and (not scheduled or Bonds.profile(bonds, JOB).get("status") != "met"):
		return false
	_used = true
	world = w
	state = bonds
	run_serial = serial
	var point: Variant = _point_near(world.player.position, 8.0)
	if not point is Vector3:
		return _fail("native_walkable_point_unavailable")
	encounter_pos = point
	if encounter_pos.distance_to(world.player.position) <= TALK_RADIUS:
		return _fail("encounter_point_too_close")
	var original: RoSprite = SVVCompanionTown._composed_original_sprite(JOB, SVVMiraTown.MIRA_SPRITE)
	if original == null:
		return _fail("native_mira_sprite_unavailable")
	npc = RoVisual.new()
	world.run_root.add_child(npc)
	npc.name = "SVVW45MiraRescue"
	npc.setup(original, Color(0.8, 0.8, 0.9), 40)
	if not npc.sprite is Sprite3D or npc.sprite.texture == null:
		return _fail("native_mira_sprite_incomplete")
	npc.global_position = encounter_pos
	SVVCompanionTown._set_idle(npc)
	npc.set_meta("svv_friend_head", str(SVVCompanionTown._resolved_look(JOB).get("head_key", "")))
	var marker := Label3D.new()
	marker.text = "!  Mira — Cầu cứu"
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.font_size = 34
	marker.pixel_size = 0.006
	marker.position = Vector3(0.0, 1.5, 0.0)
	npc.add_child(marker)
	last_roster = world.coop_classes.duplicate()
	if not _persist():
		return false
	phase = "rescued" if roll.get("rescued", false) else "waiting"
	prompt.text = "Mira: Cho tôi đi cùng nhé?" if phase == "rescued" else "Có tiếng cầu cứu gần đây! Hãy tìm Mira."
	if phase == "rescued":
		action.text = "Mời Mira đồng hành"
	panel.show()
	action.hide()
	return true

# Called only after the native RunSave.resume has restored the normal party.
# The snapshot stores the transient guest separately from offline_party.
# Persistent quest evidence is authoritative; never restore old bag counts
# from the adventure snapshot or turn a guest into a recruited companion.
func restore_guest(w: World, bonds: Dictionary, snapshot: Dictionary) -> bool:
	if _used or not _allowed(w) or get_tree().paused or not Bonds._valid(bonds):
		return false
	var block: Variant = snapshot.get(SNAPSHOT_KEY, {})
	if not block is Dictionary or block.get("schema") != 1:
		return false
	var serial: int = int(block.get("serial", 0))
	var hero_record: Variant = block.get("hero")
	var status: String = str(Bonds.profile(bonds, JOB).get("status", ""))
	var supplies: Dictionary = Quest.record(bonds)
	if not Quest.active(bonds, serial) or status not in ["quest", "friend"] \
		or supplies.is_empty() or bool(supplies.get("delivered", false)) != (status == "friend") \
		or not hero_record is Dictionary or hero_record.get("class") != JOB \
		or w.heroes.size() >= 4 or w.coop_classes.has(JOB):
		return false
	for h in w.heroes:
		if is_instance_valid(h) and h != w.player and h.class_id == JOB:
			return false
	var saved_hp: Variant = hero_record.get("offline_hp")
	var saved_downed: Variant = hero_record.get("offline_downed")
	var saved_revive: Variant = hero_record.get("offline_revive_t")
	if not (saved_hp is float or saved_hp is int) or not is_finite(float(saved_hp)) \
		or float(saved_hp) < 0.0 or not saved_downed is bool \
		or not (saved_revive is float or saved_revive is int) or not is_finite(float(saved_revive)) \
		or float(saved_revive) < 0.0 or (not saved_downed and float(saved_hp) <= 0.0):
		return false
	_used = true
	world = w
	state = bonds
	saved_state = bonds.duplicate(true)
	run_serial = serial
	last_roster = w.coop_classes.duplicate()
	var count: int = w.heroes.size()
	w.set_meta(GUEST_META, JOB)
	w._add_party_hero(JOB, w.player.position)
	w.remove_meta(GUEST_META)
	if w.heroes.size() != count + 1:
		return _fail("resume_guest_spawn_failed")
	var candidate: Player = w.heroes.back()
	if not is_instance_valid(candidate) or not candidate.input is HeroInput.BotHero or candidate.class_id != JOB:
		return _fail("resume_guest_identity_failed")
	# Reuse the actual native hero snapshot restore used by ordinary bots.
	RunSave.apply_hero(w, hero_record, candidate, false)
	candidate.downed = saved_downed
	candidate.hp = 0.0 if candidate.downed else clampf(float(saved_hp), 1.0, candidate.max_hp)
	candidate.revive_t = maxf(0.0, float(saved_revive))
	if str(candidate.appearance.get("gender", "")) != "f" or w.coop_classes != last_roster:
		return _fail("resume_guest_appearance_or_roster_failed")
	guest = candidate
	guest.set_meta(GUEST_META, JOB)
	guest.set_meta("svv_bot_class", JOB)
	w.set_meta(RUN_META, serial)
	# Fresh cooldown prevents repeated reloads giving instant extra heals.
	heal_cooldown = HEAL_INTERVAL
	phase = "friend" if status == "friend" else "guest"
	supply_started = false
	prompt.text = "Mira: Chúng ta tiếp tục chuyến đi nhé!" if phase == "guest" else "Mira đang đồng hành cùng bạn. ♥ 2/10"
	panel.show()
	action.hide()
	return true


func _monster() -> String:
	# Native table and stage data must both contain the proposed beginner mob.
	# Never substitute a training dummy or an invented item/monster identifier.
	var stage_text: String = JSON.stringify(GameData.STAGES[STAGE])
	for id in ["poring", "lunatic", "fabre", "drops"]:
		var row: Variant = GameData.MONSTERS.get(id, {})
		if row is Dictionary and float(row.get("hp", row.get("max_hp", 0))) > 0.0 \
			and not bool(row.get("dummy", false)) and stage_text.contains('"' + id + '"'):
			return id
	return ""

func can_interact() -> bool:
	return phase in ["waiting", "rescued"] and _allowed(world) and not get_tree().paused \
		and world.player.position.distance_to(encounter_pos) <= TALK_RADIUS \
		and not world.player.downed

func interact() -> void:
	if phase == "guest":
		_quest_action()
		return
	if not can_interact():
		return
	if phase == "rescued":
		_join_guest()
		return
	var monster_id := _monster()
	if monster_id.is_empty():
		_fail("stage_monster_not_verified")
		return
	# Reserve all validated positions before spawning anything. The native
	# combat registry must add exactly one actual enemy per requested spawn.
	var points: Array[Vector3] = []
	for i in range(WAVE_SIZE):
		var point: Variant = _point_near(encounter_pos, 2.0 + float(i))
		if not point is Vector3:
			_fail("native_rescue_wave_position_unavailable")
			return
		points.append(point)
	phase = "defend"
	for point in points:
		var before: Array = world.enemies.duplicate()
		world.spawn_enemy(monster_id, point, false)
		var created: Array[Enemy] = []
		for enemy in world.enemies:
			if is_instance_valid(enemy) and enemy is Enemy and not before.has(enemy):
				created.append(enemy)
		if created.size() != 1 or created[0].dead or created[0].hp <= 0.0:
			_fail("native_rescue_wave_spawn_mismatch")
			return
		var target: Enemy = created[0]
		target.set_meta(ENCOUNTER_META, get_instance_id())
		# Reuse the existing native Enemy.die observer in the disposable
		# project. Despawn or queue_free is never a confirmed kill.
		target.set_meta("svv_qa_boss_hits", 0)
		target.set_meta("svv_qa_death_observer", _on_native_death)
		enemy_ids[target.get_instance_id()] = weakref(target)
	prompt.text = "Bảo vệ Mira: đánh bại quái đang bao vây cô."
	action.hide()

func _on_native_death(enemy: Enemy) -> void:
	if phase != "defend" or not _allowed(world) or not is_instance_valid(enemy):
		return
	if enemy.hp > 0.0 or int(enemy.get_meta(ENCOUNTER_META, -1)) != get_instance_id():
		return
	var id: int = enemy.get_instance_id()
	if not enemy_ids.has(id):
		return
	var ref: WeakRef = enemy_ids[id]
	if ref.get_ref() != enemy:
		return
	enemy_ids.erase(id)
	defeated += 1
	if defeated == WAVE_SIZE and enemy_ids.is_empty():
		# Defer the transition until the original death callback has returned.
		_rescue_finished.call_deferred()

func _rescue_finished() -> void:
	if phase != "defend" or not _allowed(world) or defeated != WAVE_SIZE or not enemy_ids.is_empty():
		return
	if not Bonds.complete_rescue(state, run_serial, JOB):
		_fail("rescue_state_transition_rejected")
		return
	if not _persist():
		return
	phase = "rescued"
	prompt.text = "Mira: May quá, cảm ơn bạn! Cho tôi đi cùng nhé?"
	action.text = "Mời Mira đồng hành"

func _join_guest() -> void:
	if not can_interact() or phase != "rescued":
		return
	if world.heroes.size() >= 4:
		prompt.text = "Mira: Tổ đội đang đầy. Tôi sẽ đợi bạn trong chuyến sau!"
		return
	for hero in world.heroes:
		if hero != world.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
			prompt.text = "Đã có một Tu Sĩ đồng hành. Không thay thế đồng đội hiện tại."
			return
	# Native _add_party_hero registers the real Player/BotHero and flow field.
	# The temporary marker scopes the prepared-source appearance override
	# to this exact call; the player and existing bots are untouched.
	var count: int = world.heroes.size()
	world.set_meta(GUEST_META, JOB)
	world._add_party_hero(JOB, world.player.position)
	world.remove_meta(GUEST_META)
	if world.heroes.size() != count + 1:
		_fail("native_guest_spawn_failed")
		return
	var candidate: Player = world.heroes.back()
	if not is_instance_valid(candidate) or not candidate.input is HeroInput.BotHero or str(candidate.class_id) != JOB:
		_fail("native_guest_identity_failed")
		return
	if str(candidate.appearance.get("gender", "")) != "f":
		_fail("native_guest_gender_failed")
		return
	if world.coop_classes != last_roster:
		_fail("native_guest_changed_saved_roster")
		return
	guest = candidate
	guest.set_meta(GUEST_META, JOB)
	guest.set_meta("svv_bot_class", JOB)
	if not Bonds.accept_quest(state, JOB) and Bonds.profile(state, JOB).get("status") != "quest":
		_fail("quest_accept_failed")
		return
	if not Quest.start(state, run_serial) or not _persist():
		_fail("quest_checkpoint_failed")
		return
	world.set_meta(RUN_META, run_serial)
	phase = "guest"
	npc.queue_free()
	npc = null
	prompt.text = "Mira: Bầy quái lấy mất túi tiếp tế của tôi. Giúp tôi tìm lại 3 túi nhé!"
	action.text = "Tìm túi tiếp tế"
	action.hide()


# Persist the complete encounter state at meaningful boundaries, not per frame.
# Keep the caller's Dictionary identity intact so UI/QA read the committed state.
func _persist(recruit: bool = false) -> bool:
	var receipt: Dictionary = Quest.settle(Save, saved_state, state, recruit, run_serial)
	if not receipt.get("ok", false):
		state.clear()
		state.merge(saved_state.duplicate(true), true)
		return _fail("checkpoint_" + str(receipt.get("reason", "unknown")))
	saved_state = receipt["state"].duplicate(true)
	state.clear()
	state.merge(saved_state.duplicate(true), true)
	return true


func _guest_ready() -> bool:
	return _allowed(world) and not get_tree().paused and not world.player.downed \
		and is_instance_valid(guest) and world.heroes.has(guest) \
		and guest.input is HeroInput.BotHero and guest.get_meta(GUEST_META, "") == JOB \
		and not guest.downed and guest.hp > 0.0


func _near_guest() -> bool:
	return _guest_ready() and world.player.global_position.distance_to(guest.global_position) <= TALK_RADIUS


func _nearest_bag() -> String:
	if not _guest_ready():
		return ""
	var selected := ""
	var distance := TALK_RADIUS
	for token in supply_nodes:
		var bag: Variant = supply_nodes[token]
		if not is_instance_valid(bag):
			continue
		var d: float = world.player.global_position.distance_to(bag.global_position)
		if d <= distance:
			selected = str(token)
			distance = d
	return selected


func _quest_action() -> void:
	if phase != "guest" or not _guest_ready():
		return
	var token := _nearest_bag()
	if not token.is_empty():
		_collect_bag(token)
	elif _near_guest() and Quest.ready(state, run_serial):
		_turn_in()
	elif _near_guest() and not supply_started:
		_start_supply_hunt()


func _start_supply_hunt() -> bool:
	if supply_started or not _near_guest() or phase != "guest":
		return false
	var row: Dictionary = Quest.record(state)
	var monster_id := _monster()
	if row.is_empty() or monster_id.is_empty():
		return _fail("supply_contract_unavailable")
	# A previously killed-but-uncollected token becomes a bag, not another
	# enemy. A live RunSave rehydration adapter remains a later checkpoint.
	var points: Dictionary = {}
	for token in Quest.TOKENS:
		if row["collected"].has(token):
			continue
		var point: Variant = _point_near(guest.global_position, 2.5 + float(points.size()))
		if not point is Vector3:
			return _fail("supply_point_unavailable")
		points[token] = point
	supply_started = true
	for token in points:
		var point: Vector3 = points[token]
		if row["killed"].has(token):
			if not _place_bag(token, point):
				return _fail("restore_supply_bag_failed")
			continue
		var before: Array = world.enemies.duplicate()
		world.spawn_enemy(monster_id, point, false)
		var created: Array[Enemy] = []
		for enemy in world.enemies:
			if is_instance_valid(enemy) and enemy is Enemy and not before.has(enemy):
				created.append(enemy)
		if created.size() != 1 or created[0].dead or created[0].hp <= 0.0:
			return _fail("native_supply_wave_spawn_mismatch")
		var target: Enemy = created[0]
		target.set_meta(ENCOUNTER_META, get_instance_id())
		target.set_meta(SUPPLY_META, token)
		target.set_meta("svv_qa_boss_hits", 0)
		target.set_meta("svv_qa_death_observer", _on_supply_death)
		supply_targets[token] = weakref(target)
	return true


func _on_supply_death(enemy: Enemy) -> void:
	if phase != "guest" or not _allowed(world) or not is_instance_valid(enemy) \
		or not is_instance_valid(guest) or not world.heroes.has(guest) or guest.downed or guest.hp <= 0.0:
		return
	var token: String = str(enemy.get_meta(SUPPLY_META, ""))
	if enemy.hp > 0.0 or int(enemy.get_meta(ENCOUNTER_META, -1)) != get_instance_id() \
		or not supply_targets.has(token):
		return
	var ref: WeakRef = supply_targets[token]
	if ref.get_ref() != enemy:
		return
	var point: Vector3 = enemy.global_position
	supply_targets.erase(token)
	if not Quest.record_kill(state, run_serial, token) or not _persist():
		_fail("supply_death_checkpoint_failed")
		return
	_place_bag_deferred.call_deferred(token, point)


func _place_bag_deferred(token: String, point: Vector3) -> void:
	if phase == "guest" and _allowed(world) and not _place_bag(token, point):
		_fail("native_supply_bag_creation_failed")


func _place_bag(token: String, point: Vector3) -> bool:
	var row: Dictionary = Quest.record(state)
	if row.is_empty() or not row["killed"].has(token) or row["collected"].has(token) \
		or supply_nodes.has(token) or not point.is_finite():
		return false
	# Authored quest-only parcel, not a publisher loot item or inventory entry.
	var bag := Node3D.new()
	bag.name = "SVV_" + token
	world.run_root.add_child(bag)
	point.y = world.map.height_at(point)
	bag.global_position = point
	var mesh := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = 0.21
	shape.height = 0.32
	mesh.mesh = shape
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("d6a35d")
	mesh.material_override = material
	mesh.position.y = 0.22
	bag.add_child(mesh)
	var label := Label3D.new()
	label.text = "◆ Túi tiếp tế"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 28
	label.pixel_size = 0.005
	label.position.y = 0.75
	bag.add_child(label)
	supply_nodes[token] = bag
	return true


func _collect_bag(token: String) -> bool:
	if not _guest_ready() or phase != "guest" or not supply_nodes.has(token):
		return false
	var bag: Node3D = supply_nodes[token]
	if not is_instance_valid(bag) or world.player.global_position.distance_to(bag.global_position) > TALK_RADIUS:
		return false
	if not Quest.collect(state, run_serial, token) or not _persist():
		return false
	bag.queue_free()
	supply_nodes.erase(token)
	return true


func _turn_in() -> bool:
	if phase != "guest" or not _near_guest() or not Quest.ready(state, run_serial):
		return false
	if not _persist(true):
		return false
	phase = "friend"
	action.hide()
	prompt.text = "Mira: Cảm ơn bạn! Từ nay chúng ta là bạn nhé. ♥ 2/10"
	return true


func _try_guest_heal() -> bool:
	if phase not in ["guest", "friend"] or heal_cooldown > 0.0 or not _guest_ready():
		return false
	# Same 17% rescue support as the existing recruited Mira helper, scoped
	# to a real live nearby guest. Do not revive a downed hero or stack heals.
	var recipient: Player = null
	var ratio := 0.78
	for ally in world.heroes:
		if not is_instance_valid(ally) or ally.downed or ally.hp <= 0.0 or ally.max_hp <= 0.0 \
			or guest.global_position.distance_to(ally.global_position) > HEAL_RANGE:
			continue
		var r: float = ally.hp / ally.max_hp
		if r < ratio:
			recipient = ally
			ratio = r
	if recipient == null:
		return false
	var recovered: float = minf(recipient.max_hp - recipient.hp, ceilf(recipient.max_hp * 0.17))
	if recovered <= 0.0:
		return false
	recipient.hp += recovered
	heal_cooldown = HEAL_INTERVAL
	heal_count += 1
	SVVMiraTown.play_heal_fx(recipient, recovered)
	return true


func _quest_tick(delta: float) -> void:
	if not is_instance_valid(guest):
		_fail("guest_missing")
		return
	if get_tree().paused:
		return
	heal_cooldown = maxf(0.0, heal_cooldown - delta)
	_try_guest_heal()
	if phase == "friend":
		action.hide()
		return
	for token in supply_targets:
		var ref: WeakRef = supply_targets[token]
		if not is_instance_valid(ref.get_ref()):
			# No disappearance credit; retain all committed quest progress.
			_fail("supply_enemy_disappeared_without_death")
			return
	if guest.downed:
		prompt.text = "Mira bị hạ gục. Hãy bảo vệ đồng đội!"
		action.hide()
		return
	prompt.text = "Tiếp tế cho Mira — Hạ quái %d/3 · Túi %d/3 · ♥ 1/10" % [Quest.kills(state), Quest.bags(state)]
	var nearby := _nearest_bag()
	if not nearby.is_empty():
		action.text = "Nhặt túi tiếp tế"
		action.show()
	elif _near_guest() and Quest.ready(state, run_serial):
		action.text = "Giao tiếp tế"
		action.show()
	elif _near_guest() and not supply_started:
		action.text = "Tìm túi tiếp tế"
		action.show()
	else:
		action.hide()
	action.disabled = not action.visible

func _process(delta: float) -> void:
	if phase == "idle" or phase == "failed":
		return
	if not _allowed(world):
		if is_instance_valid(npc):
			npc.queue_free()
			npc = null
		if is_instance_valid(world) and int(world.get_meta(RUN_META, 0)) == run_serial:
			world.remove_meta(RUN_META)
		phase = "ended"
		panel.hide()
		return
	if phase == "defend":
		for id in enemy_ids:
			var ref: WeakRef = enemy_ids[id]
			if not is_instance_valid(ref.get_ref()):
				_fail("enemy_disappeared_without_native_death")
				return
		prompt.text = "Giải cứu Mira — %d/%d quái" % [defeated, WAVE_SIZE]
	elif phase in ["waiting", "rescued"]:
		action.visible = can_interact()
		action.disabled = not can_interact()
		if phase == "waiting":
			prompt.text = "Tìm Mira — còn %d m" % ceili(world.player.position.distance_to(encounter_pos))
	elif phase in ["guest", "friend"]:
		_quest_tick(delta)
