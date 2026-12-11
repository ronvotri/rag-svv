extends CanvasLayer
## Riku: native Thief guest, temporary clue tablets/seals/chest,
## real Minorous death callback. Direct-map disposable QA only.
const Relic = preload("friend_riku_quest.gd")
const Guard = preload("friend_quest_guard.gd")
const Bonds = preload("friend_bonds.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := Relic.JOB
const MEET_RADIUS := 3.0
const SITE_META := "svv_w45_riku_site"
const ENEMY_META := "svv_w45_riku_owner"
var world: World
var state: Dictionary = {}
var serial := 0
var stage := ""
var phase := "idle"
var reason := ""
var feedback := ""
var npc: RoVisual
var guest: Player
var point := Vector3.ZERO
var center := Vector3.ZERO
var chamber: Node3D
var sites: Dictionary = {}
var guardian: Enemy
var roster: Array = []
var panel: PanelContainer
var prompt: Label
var action: Button
var direct_fixture := false
var managed_schedule := false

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
	return Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--friend-encounter-qa") and (_scheduler_scope() or (args.has("--riku-native-qa") and args.has("--riku-direct-map-fixture")))

func _allowed(w: World) -> bool:
	if not _isolated() or not is_instance_valid(w) or not w.running or w.training or w.festival_mode or w.showcase or w.tower_start != 0 or w.raid.active() or w.morroc.active() or w.net.mode != "" or w.net.eos() != null or w.cloud._enabled() or w.map == null or not is_instance_valid(w.player):
		return false
	return stage == Relic.STAGE and str(w.stage_id) == stage and str(w.map.map_name) == str(GameData.STAGES[stage].map) and w.is_stage_exported(stage) and (w.is_stage_unlocked(stage) or direct_fixture)

func clear_guard() -> void:
	if is_instance_valid(guest):
		Guard.clear(guest)
	else:
		guest = null

func _clear_sites() -> void:
	clear_guard()
	for token in sites:
		var node: Variant = sites[token]
		if is_instance_valid(node):
			node.queue_free()
	sites.clear()
	if is_instance_valid(chamber):
		chamber.queue_free()
	chamber = null
	if is_instance_valid(guardian) and guardian.has_meta("svv_qa_death_observer"):
		guardian.remove_meta("svv_qa_death_observer")
	guardian = null

func _fail(message: String) -> bool:
	reason = message
	phase = "failed"
	if is_instance_valid(guest):
		guest.set_meta("svv_w45_riku_phase",phase)
	_clear_sites()
	if is_instance_valid(npc):
		npc.queue_free()
		npc = null
	action.hide()
	prompt.text = "Riku: Tạm dừng ở đây. Những manh mối và cột mốc đã hoàn thành vẫn được lưu."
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
	var receipt := Relic.settle(Save,state,event,serial,stage,_allowed(world),GameData.STAGES,GameData.CLASSES,GameData.MONSTERS,token,evidence)
	if not receipt.get("ok",false):
		return _fail("checkpoint_" + str(receipt.get("reason","")))
	state = receipt["state"]
	feedback = str(receipt.get("feedback",""))
	if is_instance_valid(guest):
		guest.set_meta("svv_w45_riku_relic",Relic.record(state))
	return true

func begin(w: World, run_serial: int, fixture: bool = false, scheduled: bool = false) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Relic.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS):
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
	npc.name = "SVVW45RikuRelic"
	npc.setup(art, Color(0.8, 0.8, 0.9), 40)
	if not npc.sprite is Sprite3D or npc.sprite.texture == null:
		npc.queue_free()
		return _fail("native_sprite_incomplete")
	npc.global_position = point
	SVVCompanionTown._set_idle(npc)
	npc.set_meta("svv_friend_head", str(SVVCompanionTown._resolved_look(JOB).get("head_key", "")))
	var label := Label3D.new()
	label.text = "! Đạo tặc tìm bảo vật" if Bonds.hearts(state, JOB) == 0 else "! Riku"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 34
	label.pixel_size = 0.006
	label.position = Vector3(0, 1.5, 0)
	npc.add_child(label)
	roster = w.coop_classes.duplicate()
	if managed_schedule:
		if not Relic.active(state,serial,stage,false) or state["active_run"].get("scheduler_version") != 1 or state["active_run"].get("rescued") == true:
			npc.queue_free()
			return _fail("invalid_scheduled_choice")
	elif not _settle("begin_fixture"):
		npc.queue_free()
		return false
	phase = "waiting"
	action.text = "Trò chuyện"
	panel.show()
	return true

func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	node.material_override = material
	node.position = at
	parent.add_child(node)

func _label(parent: Node3D, title: String, height: float) -> void:
	var label := Label3D.new()
	label.text = title
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 30
	label.pixel_size = 0.007
	label.position.y = height
	parent.add_child(label)

func _alive(hero: Variant) -> bool:
	return is_instance_valid(hero) and hero is Player and not hero.downed and hero.hp > 0.0

func _site_valid(node: Variant, kind: String, token: String) -> bool:
	if not is_instance_valid(node) or not node is Node3D or not node.is_inside_tree() or not node.global_position.is_finite():
		return false
	var mark: Variant = node.get_meta(SITE_META,{})
	return mark is Dictionary and mark.get("owner") == get_instance_id() and mark.get("serial") == serial and mark.get("kind") == kind and mark.get("token") == token and sites.get(token) == node

func _find_sites(origin: Vector3, tokens: Array, minimum: float, maximum: float, spacing: float) -> Dictionary:
	# Native point finder and geometric sanity checks; no fake position
	# fallback or claim of pathfinding proof. Retry a bounded layout.
	for retry in range(8):
		var result: Dictionary = {}
		for token in tokens:
			for attempt in range(24):
				var d: float = lerpf(minimum,maximum,float(attempt % 6)/5.0)
				var at: Variant = _point_near(origin,d)
				if not at is Vector3 or at.distance_to(origin) < minimum or at.distance_to(origin) > maximum:
					continue
				var apart := true
				for prior in result.values():
					if at.distance_to(prior) < spacing:
						apart = false
						break
				if apart:
					result[token] = at
					break
			if not result.has(token):
				break
		if result.size() == tokens.size():
			return result
	return {}

func _mark(token: String, kind: String, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = "SVVRiku_" + token
	world.run_root.add_child(node)
	node.global_position = at
	node.set_meta(SITE_META,{"owner":get_instance_id(),"serial":serial,"kind":kind,"token":token})
	sites[token] = node
	if kind == "tablet":
		_box(node,Vector3(0.9,1.35,0.32),Vector3(0,0.68,0),Color("9e927b"))
		_box(node,Vector3(1.1,0.16,0.48),Vector3(0,0.08,0),Color("665f54"))
		SVVUIAccess.mark_friend_objective(self,node,"Bia đá cổ",2.0)
	elif kind == "seal":
		_box(node,Vector3(0.8,0.24,0.8),Vector3(0,0.12,0),Color("bda171"))
		var symbol: String = str(Relic.SEALS[token])
		SVVUIAccess.mark_friend_objective(self,node,symbol,1.5,false)
		var mesh := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 0.35
		ring.outer_radius = 0.52
		mesh.mesh = ring
		var material := StandardMaterial3D.new()
		var lit: bool = Relic.record(state)["prefix"].has(token)
		material.albedo_color = Color("79d6a8") if lit else Color("b49bdb")
		material.emission_enabled = true
		material.emission = material.albedo_color
		mesh.material_override = material
		mesh.position.y = 0.3
		node.add_child(mesh)
		node.set_meta("seal_material",material)
	else:
		_box(node,Vector3(1.0,0.55,0.7),Vector3(0,0.28,0),Color("7a502e"))
		_box(node,Vector3(1.05,0.22,0.75),Vector3(0,0.66,0),Color("c5a24f"))
		_box(node,Vector3(0.19,0.23,0.08),Vector3(0,0.48,0.39),Color("e7d592"))
		SVVUIAccess.mark_friend_objective(self,node,"Rương bảo vật",1.7)
	return node

func _make_chamber() -> void:
	chamber = Node3D.new()
	chamber.name = "SVVRikuChamber"
	world.run_root.add_child(chamber)
	chamber.global_position = center
	var mesh := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = Relic.GUARD_RADIUS - 0.35
	ring.outer_radius = Relic.GUARD_RADIUS
	mesh.mesh = ring
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("d5b47c")
	mesh.material_override = material
	mesh.position.y = 0.12
	chamber.add_child(mesh)
	SVVUIAccess.mark_friend_objective(self,chamber,"Gian bảo vật",1.7,false)

func _sync_seals() -> void:
	var prefix: Array = Relic.record(state)["prefix"]
	for token in sites:
		if not Relic.SEALS.has(token):
			continue
		var node: Node3D = sites[token]
		if not _site_valid(node,"seal",token):
			continue
		var material: StandardMaterial3D = node.get_meta("seal_material")
		material.albedo_color = Color("79d6a8") if prefix.has(token) else Color("b49bdb")
		material.emission = material.albedo_color
		SVVUIAccess.set_friend_objective_hint(node,not prefix.has(token))

func _spawn_guardian() -> bool:
	var at: Variant = _point_near(center,3.0)
	if not at is Vector3 or at.distance_to(center) > Relic.GUARD_RADIUS - 3.0:
		return _fail("guardian_point")
	var before: Array = world.enemies.duplicate()
	world.spawn_enemy(Relic.GUARDIAN,at,false)
	var created: Array[Enemy] = []
	for enemy in world.enemies:
		if is_instance_valid(enemy) and enemy is Enemy and not before.has(enemy):
			created.append(enemy)
	if created.size() != 1 or created[0].dead or created[0].hp <= 0.0:
		return _fail("native_guardian_spawn")
	guardian = created[0]
	guardian.set_meta(ENEMY_META,get_instance_id())
	guardian.set_meta("svv_qa_boss_hits",0)
	guardian.set_meta("svv_qa_death_observer",_on_death)
	return true

func _build_objective() -> bool:
	_clear_sites()
	var objective := Relic.objective(state)
	if objective == "clue":
		var missing := Relic.missing_clues(state)
		var layout := _find_sites(center,missing,8.0,22.0,5.0)
		if layout.size() != missing.size():
			return _fail("tablet_layout")
		for token in layout:
			_mark(token,"tablet",layout[token])
	elif objective == "seal":
		# All seals in a compact room. Distinct marker positions prevent
		# selecting a wrong seal by standing on another marker.
		var layout := _find_sites(center,Relic.SEALS.keys(),2.5,4.5,3.2)
		if layout.size() != Relic.SEALS.size():
			return _fail("seal_layout")
		for token in layout:
			_mark(token,"seal",layout[token])
		_sync_seals()
	elif objective == "guardian":
		_make_chamber()
		if not _spawn_guardian():
			return false
	elif objective == "chest":
		_mark(Relic.CHEST,"chest",center)
	else:
		return _fail("unknown_objective")
	action.hide()
	return true

func _evidence(node: Variant, kind: String, token: String) -> Dictionary:
	if not _allowed(world) or get_tree().paused or not _guest_valid() or not _site_valid(node,kind,token):
		return {}
	return {"verified_native":true,"ordinary":true,"serial":serial,"stage":stage,"token":token,
		"guest_job":JOB,"guest_instance":guest.get_instance_id(),"player_alive":_alive(world.player),"guest_alive":_alive(guest),
		"site_valid":true,"site_instance":node.get_instance_id(),"site_kind":kind,
		"player_distance":world.player.global_position.distance_to(node.global_position),
		"guest_distance":guest.global_position.distance_to(node.global_position)}

func _nearest_token() -> String:
	var best := INF
	var result := ""
	var objective := Relic.objective(state)
	var kind := "tablet" if objective == "clue" else objective
	for token in sites:
		var node: Variant = sites[token]
		if not _site_valid(node,kind,token):
			continue
		var d: float = world.player.global_position.distance_to(node.global_position)
		if d < best:
			best = d
			result = token
	return result

func interact() -> void:
	if phase == "waiting" and _near(point):
		if world.heroes.size() >= 4:
			prompt.text = "Riku: Tổ đội đầy rồi. Hẹn chuyến khác!"
			return
		for hero in world.heroes:
			if hero != world.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
				prompt.text = "Đã có Đạo Tặc đồng hành."
				return
		center = point
		if not _spawn_guest({}) or not _settle("meet"):
			return
		npc.queue_free()
		npc = null
		phase = "relic"
		guest.set_meta("svv_w45_riku_phase",phase)
		_build_objective()
	elif phase == "relic" and _allowed(world) and _guest_valid() and not get_tree().paused:
		var objective := Relic.objective(state)
		if objective == "guardian":
			return
		var token := _nearest_token()
		if token.is_empty():
			return
		var kind := "tablet" if objective == "clue" else objective
		var evidence := _evidence(sites[token],kind,token)
		if not Relic.interaction_ready(evidence,objective,serial,stage,token):
			return
		if not _settle(objective,token,evidence):
			return
		clear_guard()
		if objective == "chest":
			phase = "friend"
			guest.set_meta("svv_w45_riku_phase",phase)
			_clear_sites()
			action.hide()
			prompt.text = "Riku: Bảo vật đây rồi! Lần tới lại khám phá cùng nhau nhé. 2/10 tim"
			SVVUIAccess.expire_friend_completion(panel)
		elif Relic.objective(state) != objective:
			_build_objective()
		elif objective == "clue":
			var node: Node3D = sites[token]
			node.queue_free()
			sites.erase(token)
		else:
			_sync_seals()

func _on_death(enemy: Enemy) -> void:
	if phase != "relic" or Relic.objective(state) != "guardian" or not is_instance_valid(guardian) or enemy != guardian or enemy.hp > 0.0 or int(enemy.get_meta(ENEMY_META,-1)) != get_instance_id():
		return
	if not _allowed(world) or get_tree().paused or not _guest_valid() or not is_instance_valid(chamber):
		_fail("guardian_scope_lost")
		return
	var evidence := {"verified_native":true,"ordinary":true,"serial":serial,"stage":stage,"token":Relic.GUARDIAN_TOKEN,
		"guest_job":JOB,"guest_instance":guest.get_instance_id(),"player_alive":_alive(world.player),"guest_alive":_alive(guest),
		"chamber_valid":true,"player_distance":world.player.global_position.distance_to(center),"guest_distance":guest.global_position.distance_to(center),
		"combat_death":true,"quest_spawn":true,"monster":Relic.GUARDIAN,"enemy_instance":enemy.get_instance_id()}
	if not Relic.interaction_ready(evidence,"guardian",serial,stage,Relic.GUARDIAN_TOKEN):
		_fail("uncredited_guardian_death")
		return
	if _settle("guardian",Relic.GUARDIAN_TOKEN,evidence):
		# Defer node replacement until the native death callback returns.
		guardian = null
		_build_objective.call_deferred()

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
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Relic.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS):
		return false
	managed_schedule = _scheduler_scope()
	if managed_schedule != snapshot.has("svv_w45_schedule") or (managed_schedule and fixture):
		return false
	world = w
	direct_fixture = fixture
	stage = str(w.stage_id)
	state = Bonds.migrate(Save.setting(Mira.KEY,{}),Save.setting(Mira.LEGACY_FRIENDS,[]))
	if not _allowed(w) or get_tree().paused or not Relic.snapshot_matches(state,snapshot,stage):
		return false
	if w.heroes.size() >= 4 or w.coop_classes.has(JOB):
		return false
	for hero in w.heroes:
		if hero != w.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
			return false
	var block: Dictionary = snapshot[Relic.SNAPSHOT_KEY]
	serial = int(block["serial"])
	roster = w.coop_classes.duplicate()
	if not _spawn_guest(block["hero"]):
		return false
	phase = str(block["phase"])
	guest.set_meta("svv_w45_riku_phase",phase)
	guest.set_meta("svv_w45_riku_relic",Relic.record(state))
	panel.show()
	action.hide()
	if phase == "friend":
		panel.hide()
		return true
	center = w.player.global_position
	return _build_objective()

func _process(_delta: float) -> void:
	if phase in ["idle","ended"]:
		return
	if not _allowed(world):
		var suspended: bool = RunSave.exists() and Relic.snapshot_matches(state,RunSave.info(),stage)
		if phase in ["waiting","relic","failed"] and Relic.active(state,serial,stage,false) and not suspended and not managed_schedule:
			_settle("abandon")
		phase = "ended"
		set_process(false)
		_clear_sites()
		panel.hide()
		return
	if phase == "failed":
		return
	if get_tree().paused:
		clear_guard()
		action.hide()
		return
	if phase == "waiting":
		action.visible = _near(point)
		prompt.text = "Tìm đạo tặc — còn %d m" % ceili(world.player.global_position.distance_to(point))
	elif phase == "relic":
		if not _guest_valid():
			_fail("guest_lost")
			return
		var objective := Relic.objective(state)
		if not _alive(world.player) or not _alive(guest):
			clear_guard()
			action.hide()
			prompt.text = "Hãy hồi sinh trước khi tiếp tục tìm bảo vật."
			return
		if objective == "guardian":
			action.hide()
			if not is_instance_valid(guardian) or not is_instance_valid(chamber):
				_fail("guardian_disappeared")
				return
			if world.player.global_position.distance_to(center) <= Relic.GUARD_RADIUS:
				Guard.guide(guest,serial,stage,center,6.0,3.0)
			else:
				clear_guard()
			prompt.text = "Đánh bại Minorous trong gian bảo vật!\nBạn %d/12m · Riku %d/12m" % [ceili(world.player.global_position.distance_to(center)),ceili(guest.global_position.distance_to(center))]
			return
		# A death callback may have just advanced the durable objective.
		# Wait for the deferred native chest creation, not a fake credit.
		if objective == "chest" and not sites.has(Relic.CHEST) and is_instance_valid(chamber):
			return
		var token := _nearest_token()
		if token.is_empty():
			_fail("objective_marker_missing")
			return
		var node: Node3D = sites[token]
		var kind := "tablet" if objective == "clue" else objective
		var d: float = world.player.global_position.distance_to(node.global_position)
		if d <= Relic.TOUCH_RADIUS:
			Guard.guide(guest,serial,stage,node.global_position,4.0,2.0)
		else:
			clear_guard()
		action.visible = Relic.interaction_ready(_evidence(node,kind,token),objective,serial,stage,token)
		action.text = "Đọc bia đá" if objective == "clue" else ("Kích hoạt " + str(Relic.SEALS.get(token,"")) if objective == "seal" else "Mở rương")
		prompt.text = Relic.detail(state) + "\nCòn %d m đến mục tiêu gần nhất." % ceili(d)
		if feedback == "seal_reset":
			prompt.text += "\nSai thứ tự! Các phong ấn đã tắt."
