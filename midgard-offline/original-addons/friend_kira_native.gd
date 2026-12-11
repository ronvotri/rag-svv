extends CanvasLayer
## Kira's native Niflheim encounter. The isolated scope leaves ordinary saves alone.
const Intel = preload("friend_kira_quest.gd")
const Tracker = preload("friend_kira_intel_tracker.gd")
const Guard = preload("friend_quest_guard.gd")
const Bonds = preload("friend_bonds.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := Intel.JOB
const MEET_RADIUS := 3.0
const AMBUSH_SITE := "kira_ambush_site"
const REPORT := "kira_report"
const ENEMY_META := "svv_w45_kira_target"

var world: World
var state: Dictionary = {}
var serial := 0
var stage := ""
var phase := "idle"
var reason := ""
var managed_schedule := false
var npc: RoVisual
var guest: Player
var point := Vector3.ZERO
var site: Node3D
var site_token := ""
var targets: Dictionary = {}
var spawn_retry := 0.0
var spawn_attempt := 0
var tracker := Tracker.new()
var roster: Array = []
var panel: PanelContainer
var prompt: Label
var action: Button

func _ready() -> void:
	# Reset the continuous hold even while native menus pause the tree.
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 8
	panel = PanelContainer.new()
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
	add_child(panel)
	SVVUIAccess.register_friend_interaction(panel, action, JOB)
	panel.hide()

func _scheduler_scope() -> bool:
	var args := OS.get_cmdline_user_args()
	return args.has("--friend-encounter-qa") and args.has("--friend-schedule-qa")

func _isolated() -> bool:
	var args := OS.get_cmdline_user_args()
	return Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--friend-encounter-qa") and (_scheduler_scope() or (args.has("--kira-native-qa") and args.has("--kira-direct-map-fixture")))

func _allowed(w: World) -> bool:
	if not _isolated() or not is_instance_valid(w) or not w.running or w.training or w.festival_mode or w.showcase or w.tower_start != 0 or w.raid.active() or w.morroc.active() or w.net.mode != "" or w.net.eos() != null or w.cloud._enabled() or w.map == null or not is_instance_valid(w.player):
		return false
	return stage == Intel.STAGE and str(w.stage_id) == stage and str(w.map.map_name) == str(GameData.STAGES[stage].map) and w.is_stage_exported(stage) and w.is_stage_unlocked(stage)

func clear_guard() -> void:
	if is_instance_valid(guest):
		Guard.clear(guest)

func _clear_objective() -> void:
	clear_guard()
	tracker.clear()
	if is_instance_valid(site):
		site.queue_free()
	site = null
	site_token = ""
	for enemy in targets.values():
		if is_instance_valid(enemy):
			enemy.remove_meta("svv_qa_death_observer")
	targets.clear()
	spawn_retry = 0.0
	spawn_attempt = 0

func _fail(message: String) -> bool:
	reason = message
	phase = "failed"
	if is_instance_valid(guest):
		guest.set_meta("svv_w45_kira_phase", phase)
	_clear_objective()
	if is_instance_valid(npc):
		npc.queue_free()
		npc = null
	action.hide()
	prompt.text = "Kira: Chuyến này dừng ở đây. Mật thư đã giải mã vẫn được lưu."
	SVVUIAccess.expire_friend_failure(panel)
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
	var receipt := Intel.settle(Save,state,event,serial,stage,_allowed(world),GameData.STAGES,GameData.CLASSES,GameData.MONSTERS,token,evidence)
	if not receipt.get("ok",false):
		return _fail("checkpoint_" + str(receipt.get("reason","")))
	state = receipt["state"]
	if is_instance_valid(guest):
		guest.set_meta("svv_w45_kira_intel",Intel.record(state))
	return true

func _abort(message: String) -> bool:
	if Intel.active(state,serial,stage,false) and not _settle("abandon"):
		return false
	return _fail(message)

func _label(parent: Node3D, title: String, height: float) -> void:
	var label := Label3D.new()
	label.text = title
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 32
	label.pixel_size = 0.007
	label.position.y = height
	parent.add_child(label)

func begin(w: World, run_serial: int, scheduled: bool = false) -> bool:
	if phase != "idle" or not is_instance_valid(w) or not Intel.native_contract(GameData.STAGES, GameData.CLASSES, GameData.MONSTERS):
		return false
	if scheduled != _scheduler_scope():
		return false
	managed_schedule = scheduled
	world = w
	stage = str(w.stage_id)
	serial = run_serial
	state = Bonds.migrate(Save.setting(Mira.KEY, {}), Save.setting(Mira.LEGACY_FRIENDS, []))
	if not _allowed(w) or get_tree().paused:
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
	npc.name = "SVVW45Kira"
	npc.setup(art, Color(0.8, 0.8, 0.9), 40)
	if not npc.sprite is Sprite3D or npc.sprite.texture == null:
		return _fail("native_sprite_incomplete")
	npc.global_position = point
	SVVCompanionTown._set_idle(npc)
	_label(npc, "! Ninja trong sương" if Bonds.hearts(state, JOB) == 0 else "! Kira", 1.5)
	roster = w.coop_classes.duplicate()
	if managed_schedule:
		var active: Dictionary = state.get("active_run", {})
		if not Intel.active(state, serial, stage, false) or active.get("scheduler_version") != 1 or active.get("rescued") == true:
			return _fail("invalid_scheduled_choice")
	elif not _settle("begin_fixture"):
		return false
	phase = "waiting"
	action.text = "Trò chuyện"
	panel.show()
	return true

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

func _room_for_guest() -> bool:
	if world.heroes.size() >= 4 or world.coop_classes.has(JOB):
		return false
	for hero in world.heroes:
		if hero != world.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
			return false
	return true

func _alive(hero: Variant) -> bool:
	return is_instance_valid(hero) and hero is Player and not hero.downed and hero.hp > 0.0

func _scope_ready() -> bool:
	return _allowed(world) and not get_tree().paused and _guest_valid() and _alive(world.player) and _alive(guest)

func _evidence(token: String, at: Vector3) -> Dictionary:
	return {"serial":serial, "stage":stage, "token":token, "verified_native":true, "ordinary":true,
		"guest_job":JOB, "guest_instance":guest.get_instance_id(), "player_instance":world.player.get_instance_id(),
		"guest_alive":true, "player_alive":true, "player_distance":world.player.global_position.distance_to(at),
		"guest_distance":guest.global_position.distance_to(at)}

func _site_evidence(token: String, node: Node3D, kind: String) -> Dictionary:
	if not _scope_ready() or not is_instance_valid(node) or not node.is_inside_tree():
		return {}
	var evidence := _evidence(token, node.global_position)
	evidence.merge({"site_valid":true, "site_instance":node.get_instance_id(), "site_kind":kind})
	return evidence

func _build_objective() -> bool:
	_clear_objective()
	var objective := Intel.objective(state)
	if objective == "report":
		return true
	if not objective in ["decode", "ambush_start", "ambush"]:
		return _fail("invalid_objective")
	var origin: Vector3 = world.player.global_position
	var found: Variant = null
	for attempt in range(12):
		var candidate: Variant = _point_near(origin, 8.0 + float(attempt % 4) * 2.0)
		if candidate is Vector3 and candidate.distance_to(origin) > Intel.READ_RADIUS and candidate.distance_to(origin) <= 20.0:
			found = candidate
			break
	if not found is Vector3:
		return _fail("intel_point")
	site = Node3D.new()
	site.name = "SVVW45KiraIntel"
	world.run_root.add_child(site)
	site.global_position = found
	site_token = Intel.next_cache(state) if objective == "decode" else AMBUSH_SITE
	var sign := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.7
	ring.outer_radius = 1.0
	sign.mesh = ring
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("a7ccef")
	material.emission_enabled = true
	material.emission = material.albedo_color
	sign.material_override = material
	sign.position.y = 0.2
	site.add_child(sign)
	SVVUIAccess.mark_friend_objective(self,site,"Mật thư %d/3" % (Intel.record(state)["decoded"].size() + 1) if objective == "decode" else "Điểm giao nhận",1.8,false)
	if objective == "decode":
		return tracker.bind(serial, site_token, site.get_instance_id(), world.player.get_instance_id(), guest.get_instance_id(), found)
	if objective == "ambush":
		return _spawn_targets()
	return true

func _scan_threats(at: Vector3) -> int:
	var count := 0
	for enemy in world.enemies:
		if is_instance_valid(enemy) and enemy is Enemy and enemy.is_inside_tree() and not enemy.dead and enemy.hp > 0.0 and enemy.global_position.distance_to(at) <= Intel.THREAT_RADIUS:
			count += 1
	return count

func _spawn_targets() -> bool:
	var remaining := Intel.remaining_targets(state)
	if not is_instance_valid(site) or remaining.is_empty():
		return _fail("invalid_ambush")
	var center := site.global_position
	spawn_attempt += 1
	for token in remaining:
		if targets.has(token):
			continue
		# The native spawn can decline an occupied point or a full wave.
		# Keep existing targets bound and retry only the missing token.
		var at: Variant = _point_near(center, 3.0 + float((spawn_attempt + targets.size()) % 5))
		if not at is Vector3 or at.distance_to(center) >= Intel.AMBUSH_RADIUS - 2.0:
			continue
		var before: Array = world.enemies.duplicate()
		var monster: String = remaining[token]
		world.spawn_enemy(monster, at, false)
		var created: Array[Enemy] = []
		for enemy in world.enemies:
			if is_instance_valid(enemy) and enemy is Enemy and not before.has(enemy):
				created.append(enemy)
		if created.is_empty():
			continue
		if created.size() != 1 or created[0].dead or created[0].hp <= 0.0:
			return _fail("ambush_spawn_identity")
		var target := created[0]
		targets[token] = target
		target.set_meta(ENEMY_META, {"serial":serial, "token":token, "owner":get_instance_id()})
		target.set_meta("svv_qa_boss_hits", 0)
		target.set_meta("svv_qa_death_observer", _on_death)
		_label(target, "◆ " + monster.capitalize(), 2.0)
	spawn_retry = 0.5
	return true

func _on_death(enemy: Enemy) -> void:
	if phase != "intel" or Intel.objective(state) != "ambush" or enemy.hp > 0.0:
		return
	var mark: Dictionary = enemy.get_meta(ENEMY_META, {})
	var token: String = str(mark.get("token", ""))
	if targets.get(token) != enemy or mark.get("serial") != serial or mark.get("owner") != get_instance_id():
		return
	if not _scope_ready() or not is_instance_valid(site):
		_fail("ambush_scope")
		return
	var e := _evidence(token, site.global_position)
	e.merge({"quest_spawn":true, "combat_death":true, "zone_valid":true, "monster":Intel.TARGETS[token], "enemy_instance":enemy.get_instance_id()})
	if not Intel.interaction_ready(e, "ambush", serial, stage, token):
		_fail("ambush_death_outside_zone")
		return
	if _settle("ambush", token, e):
		targets.erase(token)
		if Intel.objective(state) == "report":
			_clear_objective()

func interact() -> void:
	if phase == "waiting" and _near(point):
		if not _room_for_guest():
			prompt.text = "Kira: Tổ đội chưa có chỗ trống cho tôi."
			return
		if not _spawn_guest({}) or not _settle("meet"):
			return
		npc.queue_free()
		npc = null
		phase = "intel"
		guest.set_meta("svv_w45_kira_phase", phase)
		action.hide()
		_build_objective()
	elif phase == "intel" and _scope_ready():
		match Intel.objective(state):
			"ambush_start":
				var e := _site_evidence(AMBUSH_SITE, site, "ambush")
				if Intel.interaction_ready(e, "ambush_start", serial, stage, AMBUSH_SITE) and _settle("ambush_start", AMBUSH_SITE, e):
					action.hide()
					_spawn_targets()
			"report":
				var e := _site_evidence(REPORT, guest, "guest")
				if Intel.interaction_ready(e, "report", serial, stage, REPORT) and _settle("report", REPORT, e):
					phase = "friend"
					guest.set_meta("svv_w45_kira_phase", phase)
					action.hide()
					prompt.text = "Kira: Tin đã tới tay người cần. Lần sau cứ gọi tôi. 2/10 tim"
					SVVUIAccess.expire_friend_completion(panel)

func restore_guest(w: World, snapshot: Dictionary) -> bool:
	if phase != "idle" or not is_instance_valid(w) or not Intel.native_contract(GameData.STAGES, GameData.CLASSES, GameData.MONSTERS):
		return false
	managed_schedule = _scheduler_scope()
	if managed_schedule != snapshot.has("svv_w45_schedule"):
		return false
	world = w
	stage = str(w.stage_id)
	state = Bonds.migrate(Save.setting(Mira.KEY, {}), Save.setting(Mira.LEGACY_FRIENDS, []))
	if not _allowed(w) or get_tree().paused or not Intel.snapshot_matches(state, snapshot, stage) or not _room_for_guest():
		return false
	var block: Dictionary = snapshot[Intel.SNAPSHOT_KEY]
	serial = int(block["serial"])
	roster = w.coop_classes.duplicate()
	if not _spawn_guest(block["hero"]):
		return false
	phase = str(block["phase"])
	guest.set_meta("svv_w45_kira_phase", phase)
	guest.set_meta("svv_w45_kira_intel", Intel.record(state))
	panel.show()
	action.hide()
	if phase == "friend":
		panel.hide()
		return true
	return _build_objective()

func _physics_process(delta: float) -> void:
	if phase in ["idle", "ended"]:
		return
	if not _allowed(world):
		var suspended: bool = RunSave.exists() and Intel.snapshot_matches(state, RunSave.info(), stage)
		if not managed_schedule and Intel.active(state, serial, stage, false) and not suspended:
			_settle("abandon")
		phase = "ended"
		_clear_objective()
		panel.hide()
		return
	if phase in ["failed", "friend"]:
		return
	if get_tree().paused:
		tracker.hold = 0.0
		clear_guard()
		action.hide()
		return
	if phase == "waiting":
		action.visible = _near(point)
		prompt.text = "Tìm ninja trong sương — còn %d m" % ceili(world.player.global_position.distance_to(point))
		return
	if not _guest_valid():
		_fail("guest_lost")
		return
	if not _scope_ready():
		tracker.hold = 0.0
		clear_guard()
		action.hide()
		prompt.text = "Hãy hồi sinh trước khi tiếp tục."
		return
	var objective := Intel.objective(state)
	prompt.text = Intel.detail(state)
	if objective == "report":
		action.text = "Báo cáo tình báo"
		action.visible = Intel.interaction_ready(_site_evidence(REPORT, guest, "guest"), "report", serial, stage, REPORT)
		return
	if not is_instance_valid(site) or not site.is_inside_tree():
		_fail("intel_site_lost")
		return
	var center := site.global_position
	var distance: float = world.player.global_position.distance_to(center)
	if distance <= Intel.AMBUSH_RADIUS:
		Guard.guide(guest, serial, stage, center, 5.0, 2.0)
	else:
		clear_guard()
	prompt.text += "\nĐiểm đánh dấu còn %d m." % ceili(distance)
	if objective == "decode":
		var threats := _scan_threats(center)
		var witness := tracker.sample(serial, site_token, stage, site.get_instance_id(), world.player.get_instance_id(), guest.get_instance_id(),
			true, false, true, true, delta, world.player.global_position, guest.global_position, true, threats)
		if distance <= Intel.READ_RADIUS:
			prompt.text += "\nQuái trong vùng: %d · Giải mã %.1f/3 giây" % [threats, tracker.hold]
		if not witness.is_empty():
			witness.merge({"verified_native":true, "ordinary":true, "guest_job":JOB, "player_alive":true, "guest_alive":true})
			if _settle("decode", site_token, witness):
				_build_objective()
	elif objective == "ambush_start":
		action.text = "Tiến vào điểm giao nhận"
		action.visible = Intel.interaction_ready(_site_evidence(AMBUSH_SITE, site, "ambush"), "ambush_start", serial, stage, AMBUSH_SITE)
	else:
		for target in targets.values():
			if not is_instance_valid(target) or not target.is_inside_tree():
				_fail("ambush_target_lost")
				return
		if targets.size() < Intel.remaining_targets(state).size():
			prompt.text += "\nDọn đường ở điểm giao nhận để lộ kẻ phục kích."
			spawn_retry -= delta
			if spawn_retry <= 0.0 and distance <= Intel.AMBUSH_RADIUS:
				_spawn_targets()
