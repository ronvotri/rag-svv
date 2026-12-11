extends CanvasLayer
## Lumi: scoped native rescue encounter with real equipped pet and independent
## spatial herb pickups. Managed scheduler or isolated direct-map QA.
const Rescue = preload("friend_lumi_quest.gd")
const Pet = preload("friend_lumi_pet_native.gd")
const Bonds = preload("friend_bonds.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "doram"
const RADIUS := 3.0
const META := "svv_w45_lumi_owner"
var world: World
var state: Dictionary = {}
var serial := 0
var stage := ""
var phase := "idle"
var reason := ""
var npc: RoVisual
var guest: Player
var point := Vector3.ZERO
var targets: Dictionary = {}
var roster: Array = []
var panel: PanelContainer
var prompt: Label
var action: Button
var direct_fixture := false
var managed_schedule := false
var injured: RoVisual
var uncredited_death := false
var herbs: Dictionary = {}
var fixture_batch_limit := 0

func _ready() -> void:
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
	return Save._name == "profile_offline_test" and args.has("--offline-test") and (_scheduler_scope() or (args.has("--lumi-quest-native-qa") and args.has("--lumi-direct-map-fixture")))

func _allowed(w: World) -> bool:
	if not _isolated() or not is_instance_valid(w) or not w.running or w.training or w.festival_mode or w.showcase or w.tower_start != 0 or w.raid.active() or w.morroc.active() or w.net.mode != "" or w.net.eos() != null or w.cloud._enabled() or w.map == null or not is_instance_valid(w.player):
		return false
	if stage != Rescue.STAGE or str(w.stage_id) != stage or str(w.map.map_name) != str(GameData.STAGES[stage].map):
		return false
	# Direct map probes explicitly do not test unlock progression.
	return w.is_stage_exported(stage) and (w.is_stage_unlocked(stage) or (direct_fixture and not managed_schedule and OS.get_cmdline_user_args().has("--lumi-direct-map-fixture")))

func _fail(message: String) -> bool:
	reason = message
	phase = "failed"
	action.hide()
	prompt.text = "Giải cứu tạm dừng. Hãy thử lại ở chuyến sau."
	SVVUIAccess.expire_friend_failure(panel)
	return false

func _near(center: Vector3) -> bool:
	return _allowed(world) and not get_tree().paused and not world.player.downed and world.player.global_position.distance_to(center) <= RADIUS

func _guest_ready() -> bool:
	return _allowed(world) and not get_tree().paused and not world.player.downed and is_instance_valid(guest) and world.heroes.has(guest) and guest.input is HeroInput.BotHero and not guest.downed and guest.hp > 0.0 and not uncredited_death and Rescue.pet_ready(Pet.evidence(world, serial), serial, stage)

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

func _settle(event: String, token: String = "", monster: String = "") -> bool:
	var receipt := Rescue.settle(Save, state, event, serial, stage, _allowed(world), Pet.evidence(world, serial), token, monster)
	if not receipt.get("ok", false):
		return _fail("checkpoint_" + str(receipt.get("reason", "")))
	state = receipt["state"]
	return true

func begin(w: World, run_serial: int, fixture: bool = false, scheduled: bool = false) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Rescue.native_map_contract(GameData.STAGES, GameData.MONSTERS):
		return false
	if scheduled != _scheduler_scope() or (scheduled and fixture):
		return false
	world = w
	direct_fixture = fixture
	managed_schedule = scheduled
	# A separately named test-only case creates one real enemy before
	# suspend, so the next process must restore the remaining two.
	fixture_batch_limit = 1 if fixture and OS.get_cmdline_user_args().has("--lumi-partial-spawn-fixture") else 0
	stage = str(w.stage_id)
	serial = run_serial
	state = Bonds.migrate(Save.setting(Mira.KEY, {}), Save.setting(Mira.LEGACY_FRIENDS, []))
	if not _allowed(w) or get_tree().paused or stage != Rescue.STAGE or Save.setting(Mira.LEGACY_FRIENDS, []).has(JOB) or not Pet.eligible(w, serial):
		return false
	var found: Variant = _point_near(w.player.global_position, 8.0)
	if not found is Vector3 or found.distance_to(w.player.global_position) <= RADIUS:
		return _fail("native_point")
	point = found
	var art: RoSprite = Pet.art()
	if art == null:
		return _fail("native_sprite")
	npc = RoVisual.new()
	w.run_root.add_child(npc)
	npc.name = "SVVW45LumiRescue"
	npc.setup(art, Color(0.8, 0.8, 0.9), 40)
	if not npc.sprite is Sprite3D or npc.sprite.texture == null:
		return _fail("native_sprite_incomplete")
	npc.global_position = point
	SVVCompanionTown._set_idle(npc)
	npc.set_meta("svv_friend_head", str(Pet.look().get("head_key", "")))
	var marker := Label3D.new()
	marker.text = "! Doram bí ẩn" if Bonds.hearts(state, JOB) == 0 else "! Lumi"
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.font_size = 34
	marker.pixel_size = 0.006
	marker.position = Vector3(0, 1.5, 0)
	npc.add_child(marker)
	roster = w.coop_classes.duplicate()
	if managed_schedule:
		if not Rescue.active(state, serial, stage, false) or state["active_run"].get("scheduler_version") != 1 or state["active_run"].get("rescued") == true:
			npc.queue_free()
			return _fail("invalid_scheduled_choice")
	elif not _settle("begin_fixture"):
		npc.queue_free()
		return false
	phase = "waiting"
	action.text = "Trò chuyện"
	panel.show()
	return true

func interact() -> void:
	if phase == "waiting" and _near(point) and Pet.eligible(world, serial):
		_join()
	elif phase == "rescue" and _guest_ready():
		var token := _nearest_herb()
		if not token.is_empty():
			_collect_herb(token)
		elif is_instance_valid(injured) and _near(injured.global_position) and Rescue.ready(state, serial, stage, Pet.evidence(world, serial)):
			if _settle("turn_in"):
				phase = "friend"
				guest.set_meta("svv_w45_lumi_phase", phase)
				action.hide()
				prompt.text = "Lumi: Cục Bông khỏe rồi! Từ giờ chúng ta là bạn! 2/10 tim"
				SVVUIAccess.expire_friend_completion(panel)
				injured.queue_free()
				injured = null


func _join() -> void:
	if world.heroes.size() >= 4:
		prompt.text = "Lumi: Tổ đội đang đầy. Hẹn chuyến sau nhé!"
		return
	for hero in world.heroes:
		if hero != world.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
			prompt.text = "Đã có Doram đồng hành; không thay thế bạn hiện tại."
			return
	var count: int = world.heroes.size()
	world.set_meta("svv_w45_guest_job", JOB)
	world._add_party_hero(JOB, world.player.position)
	world.remove_meta("svv_w45_guest_job")
	if world.heroes.size() != count + 1:
		_fail("guest_spawn")
		return
	var candidate: Player = world.heroes.back()
	if not is_instance_valid(candidate) or not candidate.input is HeroInput.BotHero or candidate.class_id != JOB or str(candidate.appearance.get("gender", "")) != "f" or world.coop_classes != roster:
		_fail("guest_identity_or_roster")
		return
	guest = candidate
	guest.set_meta("svv_w45_guest_job", JOB)
	guest.set_meta("svv_bot_class", JOB)
	world.set_meta("svv_w45_run_serial", serial)
	if not _settle("meet"):
		return
	npc.queue_free()
	npc = null
	phase = "rescue"
	guest.set_meta("svv_w45_lumi_phase", phase)
	if _spawn_injured() and _spawn_herbs():
		_spawn_targets(fixture_batch_limit)

func _spawn_targets(limit: int = 0) -> bool:
	var left := Rescue.remaining_targets(state)
	var positions: Dictionary = {}
	for token in left:
		if limit > 0 and positions.size() >= limit:
			break
		var at: Variant = _point_near(guest.global_position, 2.5 + float(positions.size()))
		if not at is Vector3:
			return _fail("hunt_point")
		positions[token] = at
	for token in positions:
		var before: Array = world.enemies.duplicate()
		var mob: String = left[token]
		world.spawn_enemy(mob, positions[token], false)
		var created: Array[Enemy] = []
		for enemy in world.enemies:
			if is_instance_valid(enemy) and enemy is Enemy and not before.has(enemy):
				created.append(enemy)
		if created.size() != 1 or created[0].dead or created[0].hp <= 0.0:
			return _fail("hunt_spawn")
		var enemy: Enemy = created[0]
		enemy.set_meta(META, get_instance_id())
		enemy.set_meta("svv_w45_lumi_token", token)
		enemy.set_meta("svv_qa_boss_hits", 0)
		enemy.set_meta("svv_qa_death_observer", _on_death)
		targets[token] = {"ref":weakref(enemy), "monster":mob}
	return true

# Native RunSave.resume restores the regular roster first; the persistent
# quest checkpoint determines which enemies still need to appear.
func restore_guest(w: World, snapshot: Dictionary, fixture: bool = false) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Rescue.native_map_contract(GameData.STAGES, GameData.MONSTERS):
		return false
	managed_schedule = _scheduler_scope()
	if (managed_schedule and fixture) or managed_schedule != snapshot.has("svv_w45_schedule"):
		return false
	world = w
	direct_fixture = fixture
	stage = str(w.stage_id)
	state = Bonds.migrate(Save.setting(Mira.KEY, {}), Save.setting(Mira.LEGACY_FRIENDS, []))
	if not _allowed(w) or get_tree().paused or not Rescue.snapshot_matches(state, snapshot, stage):
		return false
	if w.heroes.size() >= 4 or w.coop_classes.has(JOB):
		return false
	for hero in w.heroes:
		if hero != w.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
			return false
	var block: Dictionary = snapshot[Rescue.SNAPSHOT_KEY]
	serial = int(block["serial"])
	if not Pet.eligible(w, serial):
		return false
	var hero_record: Dictionary = block["hero"]
	var saved_phase: String = str(block["phase"])
	roster = w.coop_classes.duplicate()
	var count: int = w.heroes.size()
	w.set_meta("svv_w45_guest_job", JOB)
	w._add_party_hero(JOB, w.player.position)
	w.remove_meta("svv_w45_guest_job")
	if w.heroes.size() != count + 1:
		return _fail("restore_guest_spawn")
	var candidate: Player = w.heroes.back()
	if not is_instance_valid(candidate) or not candidate.input is HeroInput.BotHero or str(candidate.class_id) != JOB:
		return _fail("restore_guest_identity")
	RunSave.apply_hero(w, hero_record, candidate, false)
	candidate.downed = hero_record["offline_downed"]
	candidate.hp = 0.0 if candidate.downed else clampf(float(hero_record["offline_hp"]), 1.0, candidate.max_hp)
	candidate.revive_t = maxf(0.0, float(hero_record["offline_revive_t"]))
	var look: Dictionary = Pet.look()
	if str(candidate.appearance.get("gender", "")) != "f" or int(candidate.appearance.get("hair", -1)) != int(look.get("hair", -2)) or w.coop_classes != roster:
		return _fail("restore_guest_appearance_or_roster")
	guest = candidate
	guest.set_meta("svv_w45_guest_job", JOB)
	guest.set_meta("svv_bot_class", JOB)
	guest.set_meta("svv_w45_lumi_phase", saved_phase)
	w.set_meta("svv_w45_run_serial", serial)
	phase = saved_phase
	panel.show()
	action.hide()
	if phase == "friend":
		panel.hide()
		return true
	# Only this run's missing tokens can be spawned. Already committed
	# deaths cannot be replayed, even if the native snapshot is older.
	return _spawn_injured() and _spawn_herbs() and _spawn_targets()

func _on_death(enemy: Enemy) -> void:
	if phase != "rescue" or not is_instance_valid(enemy) or enemy.hp > 0.0 or int(enemy.get_meta(META, -1)) != get_instance_id():
		return
	var token: String = str(enemy.get_meta("svv_w45_lumi_token", ""))
	if not targets.has(token):
		return
	var record: Dictionary = targets[token]
	var ref: WeakRef = record["ref"]
	if ref.get_ref() != enemy:
		return
	if not _guest_ready():
		# Never credit an ineligible kill or repeatedly spawn reward mobs in
		# the same live run. Keep confirmed tokens; retry on a later run.
		targets.erase(token)
		uncredited_death = true
		return
	if _settle("kill", token, str(record["monster"])):
		targets.erase(token)

func _process(_delta: float) -> void:
	if phase in ["idle", "failed", "ended"]:
		return
	if not _allowed(world):
		# Leaving a suspended adventure must not erase its active serial.
		var suspended: bool = RunSave.exists() and Rescue.snapshot_matches(state, RunSave.info(), stage)
		if phase in ["waiting", "rescue"] and Rescue.active(state, serial, stage, false) and not suspended and not managed_schedule:
			_settle("abandon")
		phase = "ended"
		panel.hide()
		return
	if phase == "waiting":
		action.visible = _near(point) and Pet.eligible(world, serial)
		prompt.text = "Tìm Doram — còn %d m" % ceili(world.player.global_position.distance_to(point))
	elif phase == "rescue":
		if uncredited_death:
			action.hide()
			prompt.text = "Mục tiêu bị hạ khi chưa đủ điều kiện. Tiến độ đã lưu; hãy gặp lại Lumi chuyến sau."
			SVVUIAccess.expire_friend_failure(panel,"rescue")
			return
		if not Rescue.pet_ready(Pet.evidence(world, serial), serial, stage):
			action.hide()
			prompt.text = "Cần thú cưng đang đồng hành. Tiến độ đã lưu."
			return
		for token in targets:
			var ref: WeakRef = targets[token]["ref"]
			if not is_instance_valid(ref.get_ref()):
				_fail("enemy_disappeared_without_death")
				return
		prompt.text = "Thảo dược: %d/2 · Quái: %d/3" % [2 - Rescue.remaining_herbs(state).size(), 3 - Rescue.remaining_targets(state).size()]
		if is_instance_valid(guest) and guest.downed:
			prompt.text = "Lumi bị hạ gục. Hãy bảo vệ đồng đội!"
		var near_herb := _nearest_herb()
		action.text = "Nhặt thảo dược" if not near_herb.is_empty() else "Cứu Cục Bông"
		action.visible = _guest_ready() and (not near_herb.is_empty() or (is_instance_valid(injured) and _near(injured.global_position) and Rescue.ready(state, serial, stage, Pet.evidence(world, serial))))

func _spawn_herbs() -> bool:
	# Reserve separated native walkable points before creating quest items.
	var positions: Dictionary = {}
	for token in Rescue.remaining_herbs(state):
		var chosen: Variant = null
		for attempt in range(10):
			var found: Variant = _point_near(guest.global_position, 6.0 + float(positions.size()) * 4.0)
			if not found is Vector3 or found.distance_to(guest.global_position) <= RADIUS + 0.5:
				continue
			var separated := true
			for old in positions.values():
				if found.distance_to(old) <= RADIUS + 0.5:
					separated = false
			if separated:
				chosen = found
				break
		if not chosen is Vector3:
			return _fail("rescue_herb_point")
		positions[token] = chosen
	for token in positions:
		var herb := Node3D.new()
		herb.name = "SVV_" + str(token)
		world.run_root.add_child(herb)
		herb.global_position = positions[token]
		var mesh := MeshInstance3D.new()
		var shape := SphereMesh.new()
		shape.radius = 0.24
		shape.height = 0.48
		mesh.mesh = shape
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("58b775")
		material.emission_enabled = true
		material.emission = Color("296d37")
		mesh.material_override = material
		mesh.position.y = 0.3
		herb.add_child(mesh)
		var label := Label3D.new()
		label.text = "◆ Thảo dược chữa thương"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 28
		label.pixel_size = 0.005
		label.position.y = 0.8
		herb.add_child(label)
		herbs[token] = herb
	return true

func _nearest_herb() -> String:
	if not _guest_ready():
		return ""
	var closest := ""
	var distance := RADIUS
	for token in herbs:
		var herb: Node3D = herbs[token]
		if not is_instance_valid(herb):
			continue
		var current: float = world.player.global_position.distance_to(herb.global_position)
		if current <= distance:
			closest = str(token)
			distance = current
	return closest

func _collect_herb(token: String) -> bool:
	if phase != "rescue" or not _guest_ready() or not herbs.has(token):
		return false
	var herb: Node3D = herbs[token]
	if not is_instance_valid(herb) or not _near(herb.global_position):
		return false
	if not _settle("collect", token):
		return false
	herb.queue_free()
	herbs.erase(token)
	return true


func _spawn_injured() -> bool:
	# A quest-only noncombatant with a real native Spore visual. Never
	# insert it into the pet album or award a new owned pet.
	var art: RoSprite = RoAssets.sprite(["spore"])
	if art == null:
		return _fail("injured_sprite_missing")
	var at: Variant = _point_near(guest.global_position, 4.5)
	if not at is Vector3:
		return _fail("injured_point")
	injured = RoVisual.new()
	world.run_root.add_child(injured)
	injured.name = "SVVLumiInjuredCreature"
	injured.setup(art, Color.WHITE, 28)
	if not injured.sprite is Sprite3D or injured.sprite.texture == null:
		return _fail("injured_sprite_incomplete")
	injured.global_position = at
	var label := Label3D.new()
	label.text = "! Cục Bông bị thương"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 28
	label.pixel_size = 0.005
	label.position = Vector3(0, 1.2, 0)
	injured.add_child(label)
	return true
