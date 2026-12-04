extends CanvasLayer
## Native Haneul mentor, warning ring and marked Heater. The drill
## evaluates actual hero positions; missed practice pulse gives no
## credit (no artificial HP edit). Isolated direct map QA only.
const Trial = preload("friend_haneul_quest.gd")
const Reaction = preload("friend_haneul_reaction.gd")
const Guard = preload("friend_quest_guard.gd")
const Bonds = preload("friend_bonds.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := Trial.JOB
const MEET_RADIUS := 3.0
const RING_META := "svv_w45_haneul_ring"
const ENEMY_META := "svv_w45_haneul_foe"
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
var ring: Node3D
var ring_material: StandardMaterial3D
var ring_label: Label3D
var foe: Enemy
var reaction := Reaction.new()
var roster: Array = []
var panel: PanelContainer
var prompt: Label
var action: Button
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
	add_child(panel)
	panel.hide()

func _scheduler_scope() -> bool:
	var args := OS.get_cmdline_user_args()
	return args.has("--friend-encounter-qa") and args.has("--friend-schedule-qa")

func _isolated() -> bool:
	var args := OS.get_cmdline_user_args()
	return Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--friend-encounter-qa") and (_scheduler_scope() or (args.has("--haneul-native-qa") and args.has("--haneul-direct-map-fixture")))

func _allowed(w: World) -> bool:
	if not _isolated() or not is_instance_valid(w) or not w.running or w.training or w.festival_mode or w.showcase or w.tower_start != 0 or w.raid.active() or w.morroc.active() or w.net.mode != "" or w.net.eos() != null or w.cloud._enabled() or w.map == null or not is_instance_valid(w.player):
		return false
	return stage == Trial.STAGE and str(w.stage_id) == stage and str(w.map.map_name) == str(GameData.STAGES[stage].map) and w.is_stage_exported(stage) and (w.is_stage_unlocked(stage) or (direct_fixture and not managed_schedule and OS.get_cmdline_user_args().has("--haneul-direct-map-fixture")))

func clear_guard() -> void:
	if is_instance_valid(guest):
		Guard.clear(guest)
	else:
		guest = null

func _clear_objects() -> void:
	clear_guard()
	reaction.clear()
	if is_instance_valid(ring):
		ring.queue_free()
	ring = null
	ring_label = null
	ring_material = null
	if is_instance_valid(foe) and foe.has_meta("svv_qa_death_observer"):
		foe.remove_meta("svv_qa_death_observer")
	foe = null

func _fail(message: String) -> bool:
	reason = message
	phase = "failed"
	if is_instance_valid(guest):
		guest.set_meta("svv_w45_haneul_phase",phase)
	_clear_objects()
	if is_instance_valid(npc):
		npc.queue_free()
		npc = null
	action.hide()
	prompt.text = "Haneul: Nghỉ một chút nhé. Những bài đã vượt qua vẫn được giữ."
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
	var receipt := Trial.settle(Save,state,event,serial,stage,_allowed(world),GameData.STAGES,GameData.CLASSES,GameData.MONSTERS,token,evidence)
	if not receipt.get("ok",false):
		return _fail("checkpoint_" + str(receipt.get("reason","")))
	state = receipt["state"]
	feedback = str(receipt.get("feedback",""))
	if is_instance_valid(guest):
		guest.set_meta("svv_w45_haneul_martial",Trial.record(state))
	return true

func _abort(message: String) -> bool:
	if Trial.active(state,serial,stage,false) and not _settle("abandon"):
		return false
	return _fail(message)

func begin(w: World, run_serial: int, fixture: bool = false, scheduled: bool = false) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Trial.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS):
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
	npc.name = "SVVW45HaneulTrial"
	npc.setup(art, Color(0.8, 0.8, 0.9), 40)
	if not npc.sprite is Sprite3D or npc.sprite.texture == null:
		npc.queue_free()
		return _fail("native_sprite_incomplete")
	npc.global_position = point
	SVVCompanionTown._set_idle(npc)
	npc.set_meta("svv_friend_head", str(SVVCompanionTown._resolved_look(JOB).get("head_key", "")))
	var label := Label3D.new()
	label.text = "! Võ sư luyện tập" if Bonds.hearts(state, JOB) == 0 else "! Haneul"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 34
	label.pixel_size = 0.006
	label.position = Vector3(0, 1.5, 0)
	npc.add_child(label)
	roster = w.coop_classes.duplicate()
	if managed_schedule:
		var active: Dictionary = state.get("active_run",{})
		if not Trial.active(state,serial,stage,false) or active.get("scheduler_version") != 1 or active.get("rescued") == true:
			npc.queue_free()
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

func _evidence(token: String, at: Vector3) -> Dictionary:
	if not _scope_ready() or not at.is_finite():
		return {}
	return {"verified_native":true,"ordinary":true,"serial":serial,"stage":stage,"token":token,
		"guest_job":JOB,"guest_instance":guest.get_instance_id(),"player_instance":world.player.get_instance_id(),"player_alive":true,"guest_alive":true,
		"player_distance":world.player.global_position.distance_to(at),"guest_distance":guest.global_position.distance_to(at)}

func _ring_valid(kind: String) -> bool:
	if not is_instance_valid(ring) or not ring.is_inside_tree() or ring.global_position != center:
		return false
	var mark: Variant = ring.get_meta(RING_META,{})
	return mark is Dictionary and mark.get("owner") == get_instance_id() and mark.get("serial") == serial and mark.get("kind") == kind

func _create_ring(kind: String) -> bool:
	if is_instance_valid(ring) or not center.is_finite():
		return false
	var radius: float = Trial.SAFE_RADIUS if kind == "reaction" else Trial.SPAR_RADIUS
	ring = Node3D.new()
	ring.name = "SVVHaneul_" + kind
	world.run_root.add_child(ring)
	ring.global_position = center
	ring.set_meta(RING_META,{"owner":get_instance_id(),"serial":serial,"kind":kind})
	var mesh := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.3
	torus.outer_radius = radius
	mesh.mesh = torus
	ring_material = StandardMaterial3D.new()
	ring_material.albedo_color = Color("78bbdf") if kind == "reaction" else Color("e6c277")
	ring_material.emission_enabled = true
	ring_material.emission = ring_material.albedo_color
	mesh.material_override = ring_material
	mesh.position.y = 0.16
	ring.add_child(mesh)
	if kind == "reaction":
		var center_mesh := MeshInstance3D.new()
		var small := TorusMesh.new()
		small.inner_radius = Trial.START_RADIUS - 0.2
		small.outer_radius = Trial.START_RADIUS
		center_mesh.mesh = small
		center_mesh.material_override = ring_material
		center_mesh.position.y = 0.18
		ring.add_child(center_mesh)
	ring_label = Label3D.new()
	ring_label.text = "◇ Tâm luyện tập" if kind == "reaction" else "◆ Khu đối luyện"
	ring_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	ring_label.font_size = 32
	ring_label.pixel_size = 0.007
	ring_label.position.y = 1.4
	ring.add_child(ring_label)
	return true

func _paint_ring(color: Color, title: String) -> void:
	if is_instance_valid(ring) and is_instance_valid(ring_label) and ring_material != null:
		ring_material.albedo_color = color
		ring_material.emission = color
		ring_label.text = title

func _spawn_foe() -> bool:
	var at: Variant = _point_near(center,3.0)
	if not at is Vector3 or at.distance_to(center) > Trial.SPAR_RADIUS - 3.0:
		return _abort("spar_point")
	var before: Array = world.enemies.duplicate()
	world.spawn_enemy(Trial.FOE,at,false)
	var created: Array[Enemy] = []
	for enemy in world.enemies:
		if is_instance_valid(enemy) and enemy is Enemy and not before.has(enemy):
			created.append(enemy)
	if created.size() != 1 or created[0].dead or created[0].hp <= 0.0:
		return _abort("native_spar_spawn")
	foe = created[0]
	foe.set_meta(ENEMY_META,{"owner":get_instance_id(),"serial":serial,"token":Trial.FOE_TOKEN})
	foe.set_meta("svv_qa_boss_hits",0)
	foe.set_meta("svv_qa_death_observer",_on_death)
	return true

func _build_objective() -> bool:
	_clear_objects()
	var objective := Trial.objective(state)
	if objective == "reaction":
		if not _create_ring("reaction"):
			return _abort("reaction_ring")
	elif objective == "spar":
		if not _create_ring("spar") or not _spawn_foe():
			return false
	elif objective != "report":
		return _abort("unknown_objective")
	action.hide()
	return true

func _ring_evidence() -> Dictionary:
	if not _ring_valid("reaction"):
		return {}
	var e := _evidence(Trial.DRILL_TOKEN,center)
	if e.is_empty():
		return {}
	e.merge({"ring_valid":true,"ring_instance":ring.get_instance_id(),"attempt":int(Trial.record(state)["attempt"])+1},true)
	return e

func _arm() -> bool:
	if phase != "martial" or Trial.objective(state) != "reaction" or not _scope_ready() or not _ring_valid("reaction") or not Trial.record(state)["pulse_id"].is_empty():
		return false
	var e := _ring_evidence()
	if not Trial._scope(e,serial,stage,Trial.DRILL_TOKEN) or not Trial._ring(e) or float(e["player_distance"]) > Trial.START_RADIUS or float(e["guest_distance"]) > 4.0:
		return false
	Guard.guide(guest,serial,stage,center,3.5,2.0)
	if not reaction.bind(serial,int(e["attempt"]),ring.get_instance_id(),world.player.get_instance_id(),guest.get_instance_id(),center,world.player.global_position,guest.global_position):
		return false
	if not _settle("arm",Trial.DRILL_TOKEN,e):
		reaction.clear()
		return false
	_paint_ring(Color("ef6666"),"NÉ ĐÒN!")
	action.hide()
	return true

func interact() -> void:
	if phase == "waiting" and _near(point):
		if world.heroes.size() >= 4:
			prompt.text = "Haneul: Tổ đội đầy rồi. Hẹn buổi tập sau!"
			return
		for hero in world.heroes:
			if hero != world.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
				prompt.text = "Đã có Võ sư đồng hành."
				return
		center = point
		if not _spawn_guest({}) or not _settle("meet"):
			return
		npc.queue_free()
		npc = null
		phase = "martial"
		guest.set_meta("svv_w45_haneul_phase",phase)
		_build_objective()
	elif phase == "martial" and _scope_ready():
		var objective := Trial.objective(state)
		if objective == "reaction":
			_arm()
		elif objective == "report":
			var e := _evidence("haneul_report",guest.global_position)
			e.merge({"site_kind":"mentor","site_valid":true,"site_instance":guest.get_instance_id()},true)
			if float(e.get("player_distance",INF)) <= 3.0 and _settle("report","haneul_report",e):
				phase = "friend"
				guest.set_meta("svv_w45_haneul_phase",phase)
				_clear_objects()
				action.hide()
				prompt.text = "Haneul: Khá lắm! Lần tới lại luyện tập cùng nhau. ♥ 2/10"

func _on_death(enemy: Enemy) -> void:
	if phase != "martial" or Trial.objective(state) != "spar" or not is_instance_valid(foe) or enemy != foe or enemy.hp > 0.0:
		return
	var mark: Variant = enemy.get_meta(ENEMY_META,{})
	if not mark is Dictionary or mark.get("owner") != get_instance_id() or mark.get("serial") != serial or mark.get("token") != Trial.FOE_TOKEN:
		return
	if not _scope_ready() or not _ring_valid("spar"):
		_abort("spar_scope_lost")
		return
	var e := _evidence(Trial.FOE_TOKEN,center)
	if float(e.get("player_distance",INF)) > Trial.SPAR_RADIUS or float(e.get("guest_distance",INF)) > Trial.SPAR_RADIUS:
		_abort("spar_outside_arena")
		return
	e.merge({"quest_spawn":true,"combat_death":true,"monster":Trial.FOE,"enemy_instance":enemy.get_instance_id(),"arena_valid":true},true)
	if _settle("spar",Trial.FOE_TOKEN,e):
		foe = null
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
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Trial.native_contract(GameData.STAGES,GameData.CLASSES,GameData.MONSTERS):
		return false
	managed_schedule = _scheduler_scope()
	if managed_schedule != snapshot.has("svv_w45_schedule") or (managed_schedule and fixture):
		return false
	world = w
	direct_fixture = fixture
	stage = str(w.stage_id)
	state = Bonds.migrate(Save.setting(Mira.KEY,{}),Save.setting(Mira.LEGACY_FRIENDS,[]))
	if not _allowed(w) or get_tree().paused or not Trial.snapshot_matches(state,snapshot,stage):
		return false
	if w.heroes.size() >= 4 or w.coop_classes.has(JOB):
		return false
	for hero in w.heroes:
		if hero != w.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
			return false
	var block: Dictionary = snapshot[Trial.SNAPSHOT_KEY]
	serial = int(block["serial"])
	roster = w.coop_classes.duplicate()
	if not _spawn_guest(block["hero"]):
		return false
	phase = str(block["phase"])
	guest.set_meta("svv_w45_haneul_phase",phase)
	guest.set_meta("svv_w45_haneul_martial",Trial.record(state))
	panel.show()
	action.hide()
	if phase == "friend":
		prompt.text = "Haneul đang đồng hành cùng bạn. ♥ 2/10"
		return true
	if not Trial.record(state)["pulse_id"].is_empty():
		if not _settle("resume_cancel","",{"snapshot":snapshot}):
			return false
		resumed_cancelled = true
		if not RunSave.save(w):
			return _fail("cancel_snapshot_refresh_failed")
	center = w.player.global_position
	return _build_objective()

func _physics_process(delta: float) -> void:
	if phase in ["idle","ended"]:
		return
	if not _allowed(world):
		var suspended: bool = RunSave.exists() and Trial.snapshot_matches(state,RunSave.info(),stage)
		if phase in ["waiting","martial","failed"] and Trial.active(state,serial,stage,false) and not suspended:
			_settle("abandon")
		phase = "ended"
		set_physics_process(false)
		_clear_objects()
		panel.hide()
		return
	if phase in ["failed","friend"]:
		return
	if get_tree().paused:
		clear_guard()
		action.hide()
		return
	if phase == "waiting":
		action.visible = _near(point)
		prompt.text = "Tìm võ sư — còn %d m" % ceili(world.player.global_position.distance_to(point))
		return
	if not _guest_valid():
		_abort("mentor_lost")
		return
	var row := Trial.record(state)
	var objective := Trial.objective(state)
	if not _alive(world.player) or not _alive(guest):
		clear_guard()
		action.hide()
		if not row.get("pulse_id","").is_empty() or objective == "spar":
			_abort("mentor_or_student_downed")
		else:
			prompt.text = "Hãy hồi sinh trước khi luyện tập."
		return
	prompt.text = Trial.detail(state)
	if objective == "reaction":
		if not _ring_valid("reaction"):
			_abort("ring_lost")
			return
		if world.player.global_position.distance_to(center) <= Trial.MENTOR_RADIUS or not row["pulse_id"].is_empty():
			Guard.guide(guest,serial,stage,center,3.5,2.0)
		else:
			clear_guard()
		if row["pulse_id"].is_empty():
			action.text = "Bắt đầu né đòn"
			action.visible = world.player.global_position.distance_to(center) <= Trial.START_RADIUS and guest.global_position.distance_to(center) <= 4.0
			if feedback == "pulse_retry":
				prompt.text += "\nĐòn vừa bị gián đoạn. Hãy thử lại."
			elif feedback == "dodge_retry":
				prompt.text += "\nChưa né được! Thử lại nhé."
			elif feedback == "dodge_pass":
				prompt.text += "\nNé thành công!"
			if resumed_cancelled:
				prompt.text += "\nĐòn đang luyện đã hủy khi tải trận."
			return
		action.hide()
		var result := reaction.sample(serial,int(row["attempt"]),stage,ring.get_instance_id(),world.player.get_instance_id(),guest.get_instance_id(),true,false,true,true,delta,world.player.global_position,guest.global_position)
		if not result.is_empty():
			var e := _evidence(Trial.DRILL_TOKEN,center)
			e.merge(result,true)
			e["ring_valid"] = true
			if not _settle("pulse",Trial.DRILL_TOKEN,e):
				return
			reaction.clear()
			if Trial.objective(state) == "spar":
				_build_objective()
			else:
				_paint_ring(Color("78bbdf"),"◇ Tâm luyện tập")
		elif not reaction.valid:
			var failure: String = reaction.invalid_reason
			print("W45_NATIVE_QA HANEUL_PULSE_INTERRUPTED ",JSON.stringify({"cause":failure,"delta":delta,"elapsed":reaction.elapsed,"player_distance":world.player.global_position.distance_to(center),"guest_distance":guest.global_position.distance_to(center)}))
			# The verified ring/hero is still present. No progress is
			# granted for an invalid sample; retry rather than retire
			# all training. Death/lost identity still fails closed.
			var e := _evidence(Trial.DRILL_TOKEN,center)
			e.merge({"ring_valid":true,"ring_instance":ring.get_instance_id(),"attempt":int(row["attempt"]),"interrupted":true,"cause":failure},true)
			if _settle("cancel_pulse",Trial.DRILL_TOKEN,e):
				reaction.clear()
				_paint_ring(Color("78bbdf"),"◇ Tâm luyện tập")
		else:
			var left: float = maxf(0.0,Trial.WINDUP-reaction.elapsed)
			_paint_ring(Color("ef6666"),"NÉ ĐÒN! %.1fs" % left)
			prompt.text += "\nRời vòng đỏ! %.1f giây" % left
	elif objective == "spar":
		action.hide()
		if not _ring_valid("spar") or not is_instance_valid(foe):
			_abort("spar_foe_or_ring_lost")
			return
		if world.player.global_position.distance_to(center) <= Trial.SPAR_RADIUS:
			Guard.guide(guest,serial,stage,center,6.0,3.0)
		else:
			clear_guard()
	elif objective == "report":
		clear_guard()
		action.text = "Báo cáo kết quả"
		action.visible = world.player.global_position.distance_to(guest.global_position) <= 3.0
	else:
		_abort("invalid_martial_state")
