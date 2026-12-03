extends CanvasLayer
## Cole: actual Gunslinger BotHero; contract board, native point
## finder, marked quarry spawned at contact, exact death observer.
## Isolated native encounters. Live quarry and clock are reset on resume.
const Bounty = preload("friend_cole_quest.gd")
const Clock = preload("friend_cole_clock.gd")
const Guard = preload("friend_quest_guard.gd")
const Bonds = preload("friend_bonds.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := Bounty.JOB
const MEET_RADIUS := 3.0
const ENEMY_META := "svv_w45_cole_quarry"
var world: World
var state: Dictionary = {}
var serial := 0
var stage := ""
var phase := "idle"
var reason := ""
var npc: RoVisual
var guest: Player
var point := Vector3.ZERO
var marker: Node3D
var quarry: Enemy
var clock := Clock.new()
var roster: Array = []
var panel: PanelContainer
var prompt: Label
var action: Button
var choices: Dictionary = {}
var direct_fixture := false
var managed_schedule := false
var resumed_cancelled := false

func _ready() -> void:
	# Reset the continuous hold even while native menus pause the tree.
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 8
	panel = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -175
	panel.offset_right = 175
	panel.offset_top = 80
	var body := VBoxContainer.new()
	panel.add_child(body)
	prompt = Label.new()
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(prompt)
	action = Button.new()
	action.custom_minimum_size.y = 40
	action.pressed.connect(interact)
	body.add_child(action)
	for token in Bounty.CONTRACTS:
		var choice := Button.new()
		choice.custom_minimum_size.y = 40
		choice.text = str(Bounty.LABELS[token])
		choice.pressed.connect(select_contract.bind(token))
		body.add_child(choice)
		choice.hide()
		choices[token] = choice
	add_child(panel)
	panel.hide()

func _scheduler_scope() -> bool:
	var args := OS.get_cmdline_user_args()
	return args.has("--friend-encounter-qa") and args.has("--friend-schedule-qa")

func _isolated() -> bool:
	var args := OS.get_cmdline_user_args()
	return Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--friend-encounter-qa") and (_scheduler_scope() or (args.has("--cole-native-qa") and args.has("--cole-direct-map-fixture")))

func _allowed(w: World) -> bool:
	if not _isolated() or not is_instance_valid(w) or not w.running or w.training or w.festival_mode or w.showcase or w.tower_start != 0 or w.raid.active() or w.morroc.active() or w.net.mode != "" or w.net.eos() != null or w.cloud._enabled() or w.map == null or not is_instance_valid(w.player):
		return false
	return stage == Bounty.STAGE and str(w.stage_id) == stage and str(w.map.map_name) == str(GameData.STAGES[stage].map) and w.is_stage_exported(stage) and (w.is_stage_unlocked(stage) or direct_fixture)

func clear_guard() -> void:
	if is_instance_valid(guest):
		Guard.clear(guest)
	else:
		guest = null

func _hide_choices() -> void:
	for button in choices.values():
		button.hide()

func _clear_target() -> void:
	clear_guard()
	clock.clear()
	if is_instance_valid(marker):
		marker.queue_free()
	marker = null
	if is_instance_valid(quarry) and quarry.has_meta("svv_qa_death_observer"):
		quarry.remove_meta("svv_qa_death_observer")
	quarry = null

func _fail(message: String) -> bool:
	reason = message
	phase = "failed"
	if is_instance_valid(guest):
		guest.set_meta("svv_w45_cole_phase",phase)
	_clear_target()
	if is_instance_valid(npc):
		npc.queue_free()
		npc = null
	_hide_choices()
	action.hide()
	prompt.text = "Cole: Hợp đồng kết thúc. Các hợp đồng đã xác nhận vẫn được lưu."
	return false

func _near(center: Vector3) -> bool:
	return _allowed(world) and not get_tree().paused and not world.player.downed and world.player.hp > 0.0 and world.player.global_position.distance_to(center) <= MEET_RADIUS

func _guest_valid() -> bool:
	return is_instance_valid(guest) and world.heroes.has(guest) and guest.class_id == JOB and guest.input is HeroInput.BotHero and guest.get_meta("svv_w45_guest_job", "") == JOB

func _point_near(center: Vector3, distance: float) -> Variant:
	for method in world.map.get_method_list():
		if str(method.get("name", "")) != "find_point_around":
			continue
		var args: Array = method.get("args", [])
		var defaults: Array = method.get("default_args", [])
		var required: int = args.size() - defaults.size()
		if args.size() < 2 or required > 3 or int(args[0].get("type", 0)) != TYPE_VECTOR3 or not [TYPE_FLOAT, TYPE_INT].has(int(args[1].get("type", 0))):
			return null
		var values: Array = [center, distance]
		if required == 3:
			if not [TYPE_FLOAT, TYPE_INT].has(int(args[2].get("type", 0))):
				return null
			values.append(distance + 2.0)
		var found: Variant = world.map.callv("find_point_around", values)
		if found is Vector3 and found.is_finite():
			var result: Vector3 = found
			result.y = world.map.height_at(result)
			if result.is_finite():
				return result
		return null
	return null

func _settle(event: String, token: String = "", evidence: Dictionary = {}) -> bool:
	var receipt := Bounty.settle(Save,state,event,serial,stage,_allowed(world),GameData.STAGES,GameData.CLASSES,GameData.MONSTERS,token,evidence)
	if not receipt.get("ok",false):
		return _fail("checkpoint_" + str(receipt.get("reason","")))
	state = receipt["state"]
	if is_instance_valid(guest):
		guest.set_meta("svv_w45_cole_bounty",Bounty.record(state))
	return true

func _abort(message: String) -> bool:
	if Bounty.active(state,serial,stage,false) and not _settle("abandon"):
		return false
	return _fail(message)

func begin(w: World, run_serial: int, fixture: bool = false, scheduled: bool = false) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Bounty.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS):
		return false
	if scheduled != _scheduler_scope() or (scheduled and fixture):
		return false
	managed_schedule = scheduled
	world = w
	direct_fixture = fixture
	stage = str(w.stage_id)
	serial = run_serial
	state = Bonds.migrate(Save.setting(Mira.KEY, {}), Save.setting(Mira.LEGACY_FRIENDS, []))
	if not _allowed(w) or get_tree().paused or Save.setting(Mira.LEGACY_FRIENDS, []).has(JOB):
		return false
	var found: Variant = _point_near(w.player.global_position, 8.0)
	if not found is Vector3 or found.distance_to(w.player.global_position) <= MEET_RADIUS:
		return _fail("native_point")
	point = found
	var sprite_id: String = SVVCompanionTown._first_original_sprite(JOB)
	var art: RoSprite = SVVCompanionTown._composed_original_sprite(JOB, sprite_id) if not sprite_id.is_empty() else null
	if art == null:
		return _fail("native_sprite")
	npc = RoVisual.new()
	w.run_root.add_child(npc)
	npc.name = "SVVW45ColeBounty"
	npc.setup(art, Color(0.8, 0.8, 0.9), 40)
	if not npc.sprite is Sprite3D or npc.sprite.texture == null:
		npc.queue_free()
		return _fail("native_sprite_incomplete")
	npc.global_position = point
	SVVCompanionTown._set_idle(npc)
	npc.set_meta("svv_friend_head", str(SVVCompanionTown._resolved_look(JOB).get("head_key", "")))
	var label := Label3D.new()
	label.text = "! Xạ thủ săn thưởng" if Bonds.hearts(state, JOB) == 0 else "! Cole"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 34
	label.pixel_size = 0.006
	label.position = Vector3(0, 1.5, 0)
	npc.add_child(label)
	roster = w.coop_classes.duplicate()
	if managed_schedule:
		if not Bounty.active(state, serial, stage, false) or state["active_run"].get("scheduler_version") != 1 or state["active_run"].get("rescued") == true:
			return _fail("invalid_scheduled_choice")
	elif not _settle("begin_fixture"):
		npc.queue_free()
		return false
	phase = "waiting"
	action.text = "Trò chuyện"
	panel.show()
	return true

func _alive(hero: Variant) -> bool:
	return is_instance_valid(hero) and hero is Player and not hero.downed and hero.hp > 0.0

func _scope_ready() -> bool:
	return _allowed(world) and not get_tree().paused and _guest_valid() and _alive(world.player) and _alive(guest)

func _evidence(token: String, attempt: int, origin: Vector3) -> Dictionary:
	if not _scope_ready() or not origin.is_finite():
		return {}
	return {"verified_native":true,"ordinary":true,"serial":serial,"stage":stage,"token":token,"attempt":attempt,
		"guest_job":JOB,"guest_instance":guest.get_instance_id(),"player_alive":true,"guest_alive":true,
		"player_distance":world.player.global_position.distance_to(origin),"guest_distance":guest.global_position.distance_to(origin)}

func _cole_evidence(token: String, attempt: int) -> Dictionary:
	if not _scope_ready():
		return {}
	var e := _evidence(token,attempt,guest.global_position)
	e.merge({"site_kind":"cole","site_valid":true,"site_instance":guest.get_instance_id()},true)
	return e

func _quarry_valid(enemy: Variant, token: String, attempt: int) -> bool:
	if not is_instance_valid(enemy) or enemy != quarry or not enemy is Enemy or not enemy.is_inside_tree():
		return false
	var mark: Variant = enemy.get_meta(ENEMY_META,{})
	return mark is Dictionary and mark.get("owner") == get_instance_id() and mark.get("serial") == serial and mark.get("token") == token and mark.get("attempt") == attempt and mark.get("monster") == Bounty.CONTRACTS.get(token)

func _quarry_evidence(token: String, attempt: int, enemy: Enemy) -> Dictionary:
	if not _quarry_valid(enemy,token,attempt):
		return {}
	var e := _evidence(token,attempt,enemy.global_position)
	if e.is_empty():
		return {}
	e.merge({"quest_spawn":true,"monster":Bounty.CONTRACTS[token],"enemy_instance":enemy.get_instance_id(),"enemy_alive":not enemy.dead and enemy.hp > 0.0},true)
	return e

func _label(parent: Node3D, title: String, height: float) -> void:
	var label := Label3D.new()
	label.text = title
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 32
	label.pixel_size = 0.007
	label.position.y = height
	parent.add_child(label)

func _make_marker() -> bool:
	var row := Bounty.record(state)
	var token: String = row["selected"]
	var found: Variant = null
	for retry in range(16):
		var at: Variant = _point_near(world.player.global_position,14.0+float(retry%5)*2.0)
		if at is Vector3 and at.distance_to(world.player.global_position) >= 12.0 and at.distance_to(world.player.global_position) <= 28.0:
			found = at
			break
	if not found is Vector3:
		return _abort("tracking_point")
	marker = Node3D.new()
	marker.name = "SVVColeQuarryTrail"
	world.run_root.add_child(marker)
	marker.global_position = found
	marker.set_meta(ENEMY_META,{"owner":get_instance_id(),"serial":serial,"token":token,"attempt":row["attempt"]})
	var mesh := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.7
	ring.outer_radius = 1.0
	mesh.mesh = ring
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("e8b75c")
	material.emission_enabled = true
	material.emission = material.albedo_color
	mesh.material_override = material
	mesh.position.y = 0.2
	marker.add_child(mesh)
	_label(marker,"! Dấu vết " + str(Bounty.LABELS[token]),1.4)
	return true

func _marker_valid(row: Dictionary) -> bool:
	if not is_instance_valid(marker) or not marker.is_inside_tree():
		return false
	var mark: Variant = marker.get_meta(ENEMY_META,{})
	return mark is Dictionary and mark.get("owner") == get_instance_id() and mark.get("serial") == serial and mark.get("token") == row["selected"] and mark.get("attempt") == row["attempt"]

func select_contract(token: String) -> bool:
	if phase != "bounty" or not _scope_ready() or not Bounty.available(state).has(token):
		return false
	var row := Bounty.record(state)
	var e := _cole_evidence(token,int(row["attempt"])+1)
	if not Bounty._cole_site(e):
		return false
	if not _settle("select",token,e):
		return false
	_hide_choices()
	action.hide()
	return _make_marker()

func _contact() -> bool:
	var row := Bounty.record(state)
	if phase != "bounty" or not _scope_ready() or row.get("phase") != "tracking" or not _marker_valid(row):
		return false
	var token: String = row["selected"]
	var attempt: int = row["attempt"]
	var at: Vector3 = marker.global_position
	if not Bounty._near(_evidence(token,attempt,at),Bounty.CONTACT_RADIUS,Bounty.HUNT_RADIUS):
		return false
	# Spawn only now, so incidental attacks cannot kill a marked
	# quarry before contact has bound its instance and started the clock.
	var before: Array = world.enemies.duplicate()
	world.spawn_enemy(Bounty.CONTRACTS[token],at,false)
	var created: Array[Enemy] = []
	for enemy in world.enemies:
		if is_instance_valid(enemy) and enemy is Enemy and not before.has(enemy):
			created.append(enemy)
	if created.size() != 1 or created[0].dead or created[0].hp <= 0.0:
		return _abort("native_quarry_spawn")
	quarry = created[0]
	quarry.set_meta(ENEMY_META,{"owner":get_instance_id(),"serial":serial,"token":token,"attempt":attempt,"monster":Bounty.CONTRACTS[token]})
	quarry.set_meta("svv_qa_boss_hits",0)
	quarry.set_meta("svv_qa_death_observer",_on_death)
	if not _settle("contact",token,_quarry_evidence(token,attempt,quarry)):
		return false
	if not clock.bind(serial,attempt,token,guest.get_instance_id(),quarry.get_instance_id()):
		return _abort("clock_bind")
	marker.queue_free()
	marker = null
	clear_guard()
	action.hide()
	_label(quarry,"◆ Truy nã: " + str(Bounty.LABELS[token]),2.0)
	return true

func _on_death(enemy: Enemy) -> void:
	if phase != "bounty":
		return
	var row := Bounty.record(state)
	if row.get("phase") != "hunt" or not _quarry_valid(enemy,str(row.get("selected","")),int(row.get("attempt",0))) or enemy.hp > 0.0:
		return
	if not _scope_ready():
		_abort("quarry_death_outside_scope")
		return
	var token: String = row["selected"]
	var attempt: int = row["attempt"]
	var e := _quarry_evidence(token,attempt,enemy)
	var timing := clock.sample(serial,attempt,token,stage,guest.get_instance_id(),enemy.get_instance_id(),true,false,0.0)
	if timing.is_empty():
		_abort("clock_invalid")
		return
	e.merge(timing,true)
	e["combat_death"] = true
	if clock.elapsed > Bounty.LIMIT:
		if _settle("expire",token,e):
			_fail("contract_expired")
		return
	if not Bounty._near(e,Bounty.HUNT_RADIUS,Bounty.HUNT_RADIUS):
		_abort("quarry_death_outside_range")
		return
	if _settle("kill",token,e):
		_clear_target()

func interact() -> void:
	if phase == "waiting" and _near(point):
		if world.heroes.size() >= 4:
			prompt.text = "Cole: Tổ đội đầy rồi. Hẹn chuyến khác!"
			return
		for hero in world.heroes:
			if hero != world.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
				prompt.text = "Đã có Xạ thủ đồng hành."
				return
		if not _spawn_guest({}) or not _settle("meet"):
			return
		npc.queue_free()
		npc = null
		phase = "bounty"
		guest.set_meta("svv_w45_cole_phase",phase)
		action.hide()
	elif phase == "bounty" and _scope_ready():
		var row := Bounty.record(state)
		if row.get("phase") == "tracking":
			_contact()
		elif row.get("phase") == "proof":
			var token: String = row["selected"]
			var e := _cole_evidence(token,int(row["attempt"]))
			if Bounty._cole_site(e) and _settle("claim",token,e):
				if Bounty.record(state).get("delivered",false):
					phase = "friend"
					guest.set_meta("svv_w45_cole_phase",phase)
					_clear_target()
					_hide_choices()
					action.hide()
					prompt.text = "Cole: Hợp đồng ngon lành! Lần tới đi săn tiếp nhé. ♥ 2/10"

func _spawn_guest(hero_record: Dictionary) -> bool:
	var count: int = world.heroes.size()
	world.set_meta("svv_w45_guest_job", JOB)
	world._add_party_hero(JOB, world.player.position)
	world.remove_meta("svv_w45_guest_job")
	if world.heroes.size() != count + 1:
		return _fail("guest_spawn")
	var candidate: Player = world.heroes.back()
	if not is_instance_valid(candidate) or not candidate.input is HeroInput.BotHero or candidate.class_id != JOB or world.coop_classes != roster:
		return _fail("guest_identity_or_roster")
	if not hero_record.is_empty():
		RunSave.apply_hero(world, hero_record, candidate, false)
		candidate.downed = hero_record["offline_downed"]
		candidate.hp = 0.0 if candidate.downed else clampf(float(hero_record["offline_hp"]), 1.0, candidate.max_hp)
		candidate.revive_t = maxf(0.0, float(hero_record["offline_revive_t"]))
	var look: Dictionary = SVVCompanionTown._resolved_look(JOB)
	if look.is_empty():
		return _fail("guest_look_missing")
	for key in ["gender", "hair", "hair_color", "cloth"]:
		if candidate.appearance.get(key) != look.get(key):
			return _fail("guest_look_" + key)
	guest = candidate
	guest.set_meta("svv_w45_guest_job", JOB)
	guest.set_meta("svv_bot_class", JOB)
	world.set_meta("svv_w45_run_serial", serial)
	return true

func restore_guest(w: World, snapshot: Dictionary, fixture: bool = false) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Bounty.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS):
		return false
	world = w
	direct_fixture = fixture
	stage = str(w.stage_id)
	managed_schedule = _scheduler_scope()
	if managed_schedule != snapshot.has("svv_w45_schedule") or (managed_schedule and fixture):
		return false
	state = Bonds.migrate(Save.setting(Mira.KEY,{}),Save.setting(Mira.LEGACY_FRIENDS,[]))
	if not _allowed(w) or get_tree().paused or not Bounty.snapshot_matches(state,snapshot,stage):
		return false
	if w.heroes.size() >= 4 or w.coop_classes.has(JOB):
		return false
	for hero in w.heroes:
		if hero != w.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
			return false
	var block: Dictionary = snapshot[Bounty.SNAPSHOT_KEY]
	serial = int(block["serial"])
	roster = w.coop_classes.duplicate()
	if not _spawn_guest(block["hero"]):
		return false
	phase = str(block["phase"])
	guest.set_meta("svv_w45_cole_phase",phase)
	guest.set_meta("svv_w45_cole_bounty",Bounty.record(state))
	panel.show()
	action.hide()
	if phase == "friend":
		prompt.text = "Cole đang đồng hành cùng bạn. ♥ 2/10"
		return true
	if Bounty.record(state).get("phase") != "idle":
		if not _settle("resume_cancel","",{"snapshot":snapshot}):
			return false
		resumed_cancelled = true
		# Refresh the separate snapshot to the cancelled record so a later
		# suspend cannot revive the old live contract.
		if not RunSave.save(w):
			return _fail("cancel_snapshot_refresh_failed")
	# Never recreate a quarry or carry an elapsed timer across processes.
	return true

func _process(delta: float) -> void:
	if phase in ["idle","ended"]:
		return
	if not _allowed(world):
		var suspended: bool = RunSave.exists() and Bounty.snapshot_matches(state,RunSave.info(),stage)
		if not managed_schedule and phase in ["waiting","bounty","failed"] and Bounty.active(state,serial,stage,false) and not suspended:
			_settle("abandon")
		phase = "ended"
		set_process(false)
		_clear_target()
		_hide_choices()
		panel.hide()
		return
	if phase == "failed" or phase == "friend":
		return
	if get_tree().paused:
		clear_guard()
		_hide_choices()
		action.hide()
		return
	if phase == "waiting":
		action.visible = _near(point)
		prompt.text = "Tìm xạ thủ — còn %d m" % ceili(world.player.global_position.distance_to(point))
		return
	if not _guest_valid():
		_abort("guest_lost")
		return
	var row := Bounty.record(state)
	var task: String = str(row.get("phase",""))
	if not _alive(world.player) or not _alive(guest):
		clear_guard()
		_hide_choices()
		action.hide()
		if task == "hunt":
			_abort("hunter_downed")
		else:
			prompt.text = "Hãy hồi sinh trước khi tiếp tục hợp đồng."
		return
	var token: String = str(row.get("selected",""))
	var attempt: int = int(row.get("attempt",0))
	prompt.text = Bounty.detail(state)
	if task == "idle":
		clear_guard()
		action.hide()
		var near_cole: bool = world.player.global_position.distance_to(guest.global_position) <= Bounty.RETURN_RADIUS
		for key in choices:
			choices[key].visible = near_cole and Bounty.available(state).has(key)
		if resumed_cancelled:
			prompt.text += "\nHợp đồng dang dở đã hủy khi tải trận."
	elif task == "tracking":
		_hide_choices()
		if not _marker_valid(row):
			_abort("trail_lost")
			return
		var distance: float = world.player.global_position.distance_to(marker.global_position)
		if distance <= Bounty.CONTACT_RADIUS:
			Guard.guide(guest,serial,stage,marker.global_position,5.0,2.0)
		else:
			clear_guard()
		action.text = "Bắt đầu săn"
		action.visible = Bounty._near(_evidence(token,attempt,marker.global_position),Bounty.CONTACT_RADIUS,Bounty.HUNT_RADIUS)
		prompt.text += "\nDấu vết còn %d m." % ceili(distance)
	elif task == "hunt":
		_hide_choices()
		action.hide()
		if not _quarry_valid(quarry,token,attempt):
			_abort("quarry_disappeared")
			return
		var timing := clock.sample(serial,attempt,token,stage,guest.get_instance_id(),quarry.get_instance_id(),true,false,delta)
		if timing.is_empty():
			_abort("clock_discontinuity")
			return
		var distance: float = world.player.global_position.distance_to(quarry.global_position)
		if distance <= Bounty.HUNT_RADIUS:
			Guard.guide(guest,serial,stage,quarry.global_position,6.0,3.0)
		else:
			clear_guard()
		if clock.elapsed > Bounty.LIMIT:
			var e := _quarry_evidence(token,attempt,quarry)
			e.merge(timing,true)
			if _settle("expire",token,e):
				_fail("contract_expired")
			return
		prompt.text += "\nCòn %d giây · Mục tiêu %d m" % [ceili(maxf(0.0,Bounty.LIMIT-clock.elapsed)),ceili(distance)]
	elif task == "proof":
		clear_guard()
		_hide_choices()
		action.text = "Xác nhận hợp đồng"
		action.visible = Bounty._cole_site(_cole_evidence(token,attempt))
	else:
		_abort("invalid_bounty_state")
