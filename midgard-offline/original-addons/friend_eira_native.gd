extends CanvasLayer
## Eira: scoped native research encounter. Real combat and independent
## spatial crystal pickups. Managed scheduler or isolated direct-map QA.
const Research = preload("friend_eira_quest.gd")
const Bonds = preload("friend_bonds.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "mage"
const RADIUS := 3.0
const META := "svv_w45_eira_owner"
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
var crystals: Dictionary = {}
var fixture_batch_limit := 0

func _ready() -> void:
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
	add_child(panel)
	panel.hide()

func _scheduler_scope() -> bool:
	var args := OS.get_cmdline_user_args()
	return args.has("--friend-encounter-qa") and args.has("--friend-schedule-qa")

func _isolated() -> bool:
	var args := OS.get_cmdline_user_args()
	return Save._name == "profile_offline_test" and args.has("--offline-test") and (_scheduler_scope() or (args.has("--eira-native-qa") and args.has("--eira-direct-map-fixture")))

func _allowed(w: World) -> bool:
	if not _isolated() or not is_instance_valid(w) or not w.running or w.training or w.festival_mode or w.showcase or w.tower_start != 0 or w.raid.active() or w.morroc.active() or w.net.mode != "" or w.net.eos() != null or w.cloud._enabled() or w.map == null or not is_instance_valid(w.player):
		return false
	if stage != Research.STAGE or str(w.stage_id) != stage or str(w.map.map_name) != str(GameData.STAGES[stage].map):
		return false
	# Direct map probes explicitly do not test unlock progression.
	return w.is_stage_exported(stage) and (w.is_stage_unlocked(stage) or (direct_fixture and not managed_schedule and OS.get_cmdline_user_args().has("--eira-direct-map-fixture")))

func _fail(message: String) -> bool:
	reason = message
	phase = "failed"
	action.hide()
	prompt.text = "Thí nghiệm tạm dừng. Hãy thử lại ở chuyến sau."
	return false

func _near(center: Vector3) -> bool:
	return _allowed(world) and not get_tree().paused and not world.player.downed and world.player.global_position.distance_to(center) <= RADIUS

func _guest_ready() -> bool:
	return _allowed(world) and not get_tree().paused and not world.player.downed and is_instance_valid(guest) and world.heroes.has(guest) and guest.input is HeroInput.BotHero and not guest.downed and guest.hp > 0.0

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
	var receipt := Research.settle(Save, state, event, serial, stage, _allowed(world), token, monster)
	if not receipt.get("ok", false):
		return _fail("checkpoint_" + str(receipt.get("reason", "")))
	state = receipt["state"]
	return true

func begin(w: World, run_serial: int, fixture: bool = false, scheduled: bool = false) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Research.native_contract(GameData.STAGES, GameData.MONSTERS):
		return false
	if scheduled != _scheduler_scope() or (scheduled and fixture):
		return false
	world = w
	direct_fixture = fixture
	managed_schedule = scheduled
	# A separately named test-only case creates one real enemy before
	# suspend, so the next process must restore the remaining two.
	fixture_batch_limit = 1 if fixture and OS.get_cmdline_user_args().has("--eira-partial-spawn-fixture") else 0
	stage = str(w.stage_id)
	serial = run_serial
	state = Bonds.migrate(Save.setting(Mira.KEY, {}), Save.setting(Mira.LEGACY_FRIENDS, []))
	if not _allowed(w) or get_tree().paused or stage != Research.STAGE or Save.setting(Mira.LEGACY_FRIENDS, []).has(JOB):
		return false
	var found: Variant = _point_near(w.player.global_position, 8.0)
	if not found is Vector3 or found.distance_to(w.player.global_position) <= RADIUS:
		return _fail("native_point")
	point = found
	var sprite_id: String = SVVCompanionTown._first_original_sprite(JOB)
	var art: RoSprite = SVVCompanionTown._composed_original_sprite(JOB, sprite_id) if not sprite_id.is_empty() else null
	if art == null:
		return _fail("native_sprite")
	npc = RoVisual.new()
	w.run_root.add_child(npc)
	npc.name = "SVVW45EiraResearch"
	npc.setup(art, Color(0.8, 0.8, 0.9), 40)
	if not npc.sprite is Sprite3D or npc.sprite.texture == null:
		return _fail("native_sprite_incomplete")
	npc.global_position = point
	SVVCompanionTown._set_idle(npc)
	npc.set_meta("svv_friend_head", str(SVVCompanionTown._resolved_look(JOB).get("head_key", "")))
	var marker := Label3D.new()
	marker.text = "! Pháp sư bí ẩn" if Bonds.hearts(state, JOB) == 0 else "! Eira"
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.font_size = 34
	marker.pixel_size = 0.006
	marker.position = Vector3(0, 1.5, 0)
	npc.add_child(marker)
	roster = w.coop_classes.duplicate()
	if managed_schedule:
		if not Research.active(state, serial, stage, false) or state["active_run"].get("scheduler_version") != 1 or state["active_run"].get("rescued") == true:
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
	if phase == "waiting" and _near(point):
		_join()
	elif phase == "research" and _guest_ready():
		var token := _nearest_crystal()
		if not token.is_empty():
			_collect_crystal(token)
		elif _near(guest.global_position) and Research.ready(state, serial, stage):
			if _settle("turn_in"):
				phase = "friend"
				guest.set_meta("svv_w45_eira_phase", phase)
				action.hide()
				prompt.text = "Eira: Thí nghiệm thành công rồi! Từ giờ chúng ta là bạn! ♥ 2/10"


func _join() -> void:
	if world.heroes.size() >= 4:
		prompt.text = "Eira: Tổ đội đang đầy. Hẹn chuyến sau nhé!"
		return
	for hero in world.heroes:
		if hero != world.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
			prompt.text = "Đã có Pháp Sư đồng hành; không thay thế bạn hiện tại."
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
	phase = "research"
	guest.set_meta("svv_w45_eira_phase", phase)
	if _spawn_crystals():
		_spawn_targets(fixture_batch_limit)

func _spawn_targets(limit: int = 0) -> bool:
	var left := Research.remaining_targets(state)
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
		enemy.set_meta("svv_w45_eira_token", token)
		enemy.set_meta("svv_qa_boss_hits", 0)
		enemy.set_meta("svv_qa_death_observer", _on_death)
		targets[token] = {"ref":weakref(enemy), "monster":mob}
	return true

# Native RunSave.resume restores the regular roster first; the persistent
# quest checkpoint determines which enemies still need to appear.
func restore_guest(w: World, snapshot: Dictionary, fixture: bool = false) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Research.native_contract(GameData.STAGES, GameData.MONSTERS):
		return false
	managed_schedule = _scheduler_scope()
	if (managed_schedule and fixture) or managed_schedule != snapshot.has("svv_w45_schedule"):
		return false
	world = w
	direct_fixture = fixture
	stage = str(w.stage_id)
	state = Bonds.migrate(Save.setting(Mira.KEY, {}), Save.setting(Mira.LEGACY_FRIENDS, []))
	if not _allowed(w) or get_tree().paused or not Research.snapshot_matches(state, snapshot, stage):
		return false
	if w.heroes.size() >= 4 or w.coop_classes.has(JOB):
		return false
	for hero in w.heroes:
		if hero != w.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
			return false
	var block: Dictionary = snapshot[Research.SNAPSHOT_KEY]
	serial = int(block["serial"])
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
	var look: Dictionary = SVVCompanionTown._resolved_look(JOB)
	if str(candidate.appearance.get("gender", "")) != "f" or int(candidate.appearance.get("hair", -1)) != int(look.get("hair", -2)) or w.coop_classes != roster:
		return _fail("restore_guest_appearance_or_roster")
	guest = candidate
	guest.set_meta("svv_w45_guest_job", JOB)
	guest.set_meta("svv_bot_class", JOB)
	guest.set_meta("svv_w45_eira_phase", saved_phase)
	w.set_meta("svv_w45_run_serial", serial)
	phase = saved_phase
	panel.show()
	action.hide()
	if phase == "friend":
		prompt.text = "Eira đang đồng hành cùng bạn. ♥ 2/10"
		return true
	# Only this run's missing tokens can be spawned. Already committed
	# deaths cannot be replayed, even if the native snapshot is older.
	return _spawn_crystals() and _spawn_targets()

func _on_death(enemy: Enemy) -> void:
	if phase != "research" or not _guest_ready() or not is_instance_valid(enemy) or enemy.hp > 0.0 or int(enemy.get_meta(META, -1)) != get_instance_id():
		return
	var token: String = str(enemy.get_meta("svv_w45_eira_token", ""))
	if not targets.has(token):
		return
	var record: Dictionary = targets[token]
	var ref: WeakRef = record["ref"]
	if ref.get_ref() != enemy:
		return
	if _settle("kill", token, str(record["monster"])):
		targets.erase(token)

func _process(_delta: float) -> void:
	if phase in ["idle", "failed", "ended"]:
		return
	if not _allowed(world):
		# Leaving a suspended adventure must not erase its active serial.
		var suspended: bool = RunSave.exists() and Research.snapshot_matches(state, RunSave.info(), stage)
		if phase in ["waiting", "research"] and Research.active(state, serial, stage, false) and not suspended and not managed_schedule:
			_settle("abandon")
		phase = "ended"
		panel.hide()
		return
	if phase == "waiting":
		action.visible = _near(point)
		prompt.text = "Tìm pháp sư — còn %d m" % ceili(world.player.global_position.distance_to(point))
	elif phase == "research":
		for token in targets:
			var ref: WeakRef = targets[token]["ref"]
			if not is_instance_valid(ref.get_ref()):
				_fail("enemy_disappeared_without_death")
				return
		prompt.text = "Tinh thể: %d/2 · Quái: %d/3" % [2 - Research.remaining_reagents(state).size(), 3 - Research.remaining_targets(state).size()]
		if is_instance_valid(guest) and guest.downed:
			prompt.text = "Eira bị hạ gục. Hãy bảo vệ đồng đội!"
		var near_crystal := _nearest_crystal()
		action.text = "Nhặt tinh thể" if not near_crystal.is_empty() else "Hoàn thành thí nghiệm"
		action.visible = _guest_ready() and (not near_crystal.is_empty() or (_near(guest.global_position) and Research.ready(state, serial, stage)))

func _spawn_crystals() -> bool:
	# Reserve separated native walkable points before creating quest items.
	var positions: Dictionary = {}
	for token in Research.remaining_reagents(state):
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
			return _fail("research_crystal_point")
		positions[token] = chosen
	for token in positions:
		var crystal := Node3D.new()
		crystal.name = "SVV_" + str(token)
		world.run_root.add_child(crystal)
		crystal.global_position = positions[token]
		var mesh := MeshInstance3D.new()
		var shape := SphereMesh.new()
		shape.radius = 0.24
		shape.height = 0.48
		mesh.mesh = shape
		var material := StandardMaterial3D.new()
		material.albedo_color = Color("ad7afa")
		material.emission_enabled = true
		material.emission = Color("8652ce")
		mesh.material_override = material
		mesh.position.y = 0.3
		crystal.add_child(mesh)
		var label := Label3D.new()
		label.text = "◆ Tinh thể ma lực"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 28
		label.pixel_size = 0.005
		label.position.y = 0.8
		crystal.add_child(label)
		crystals[token] = crystal
	return true

func _nearest_crystal() -> String:
	if not _guest_ready():
		return ""
	var closest := ""
	var distance := RADIUS
	for token in crystals:
		var crystal: Node3D = crystals[token]
		if not is_instance_valid(crystal):
			continue
		var current: float = world.player.global_position.distance_to(crystal.global_position)
		if current <= distance:
			closest = str(token)
			distance = current
	return closest

func _collect_crystal(token: String) -> bool:
	if phase != "research" or not _guest_ready() or not crystals.has(token):
		return false
	var crystal: Node3D = crystals[token]
	if not is_instance_valid(crystal) or not _near(crystal.global_position):
		return false
	if not _settle("collect", token):
		return false
	crystal.queue_free()
	crystals.erase(token)
	return true
