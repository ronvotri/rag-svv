extends CanvasLayer
## Alden native defense. Direct-map disposable QA, not scheduler activation.
## Actual native enemies, BotHero and spatial readiness. Never set HP to kill.
const Defense = preload("friend_alden_quest.gd")
const Tracker = preload("friend_alden_defense_tracker.gd")
const Guard = preload("friend_quest_guard.gd")
const Bonds = preload("friend_bonds.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := Defense.JOB
const MEET_RADIUS := 3.0
const META := "svv_w45_alden_owner"
var world: World
var state: Dictionary = {}
var serial := 0
var stage := ""
var phase := "idle"
var reason := ""
var npc: RoVisual
var guest: Player
var point := Vector3.ZERO
var center := Vector3.ZERO
var zone: Node3D
var targets: Dictionary = {}
var roster: Array = []
var tracker = Tracker.new()
var panel: PanelContainer
var prompt: Label
var action: Button
var direct_fixture := false
var managed_schedule := false
var fixture_batch_limit := 0
var failure_evidence: Dictionary = {}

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
	return Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--friend-encounter-qa") and (_scheduler_scope() or (args.has("--alden-native-qa") and args.has("--alden-direct-map-fixture")))

func _allowed(w: World) -> bool:
	if not _isolated() or not is_instance_valid(w) or not w.running or w.training or w.festival_mode or w.showcase or w.tower_start != 0 or w.raid.active() or w.morroc.active() or w.net.mode != "" or w.net.eos() != null or w.cloud._enabled() or w.map == null or not is_instance_valid(w.player):
		return false
	return stage == Defense.STAGE and str(w.stage_id) == stage and str(w.map.map_name) == str(GameData.STAGES[stage].map) and w.is_stage_exported(stage) and (w.is_stage_unlocked(stage) or direct_fixture)

func clear_guard() -> void:
	if is_instance_valid(guest):
		Guard.clear(guest)
	else:
		guest = null

func _fail(message: String) -> bool:
	reason = message
	failure_evidence = _evidence()
	clear_guard()
	# Retire the unfinished wave. Keep confirmed earlier waves, no
	# replacement reward enemies in this run. The guest remains temporary.
	if Defense.active(state, serial, stage, false):
		var receipt := Defense.settle(Save,state,"abandon",serial,stage,false,GameData.STAGES,GameData.MONSTERS)
		if receipt.get("ok",false):
			state = receipt["state"]
	phase = "failed"
	if is_instance_valid(guest):
		guest.set_meta("svv_w45_alden_phase", phase)
	tracker.clear()
	action.hide()
	if is_instance_valid(zone):
		zone.queue_free()
		zone = null
	var why := "Không còn giữ được phòng tuyến."
	if failure_evidence.get("player_alive") == false:
		why = "Bạn đã bị hạ gục."
	elif failure_evidence.get("guest_alive") == false:
		why = "Alden đã bị hạ gục."
	elif float(failure_evidence.get("player_distance",0.0)) > Defense.RADIUS:
		why = "Bạn đã rời vùng phòng thủ."
	elif float(failure_evidence.get("guest_distance",0.0)) > Defense.RADIUS:
		why = "Alden đã rời vùng phòng thủ."
	prompt.text = why + " Các đợt đã giữ được lưu lại. Hãy gặp Alden chuyến sau."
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

func _settle(event: String, token: String = "", monster: String = "", evidence: Dictionary = {}) -> bool:
	var receipt := Defense.settle(Save,state,event,serial,stage,_allowed(world),GameData.STAGES,GameData.MONSTERS,token,monster,evidence)
	if not receipt.get("ok",false):
		return _fail("checkpoint_" + str(receipt.get("reason","")))
	state = receipt["state"]
	return true

func begin(w: World, run_serial: int, fixture: bool = false, scheduled: bool = false) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or Defense.native_lineup(GameData.STAGES, GameData.MONSTERS).is_empty():
		return false
	if scheduled != _scheduler_scope() or (scheduled and fixture):
		return false
	managed_schedule = scheduled
	world = w
	direct_fixture = fixture
	fixture_batch_limit = 1 if fixture and OS.get_cmdline_user_args().has("--alden-partial-spawn-fixture") else 0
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
	npc.name = "SVVW45AldenDefense"
	npc.setup(art, Color(0.8, 0.8, 0.9), 40)
	if not npc.sprite is Sprite3D or npc.sprite.texture == null:
		npc.queue_free()
		return _fail("native_sprite_incomplete")
	npc.global_position = point
	SVVCompanionTown._set_idle(npc)
	npc.set_meta("svv_friend_head", str(SVVCompanionTown._resolved_look(JOB).get("head_key", "")))
	var label := Label3D.new()
	label.text = "! Vệ binh giữ phòng tuyến" if Bonds.hearts(state, JOB) == 0 else "! Alden"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 34
	label.pixel_size = 0.006
	label.position = Vector3(0, 1.5, 0)
	npc.add_child(label)
	roster = w.coop_classes.duplicate()
	if managed_schedule:
		if not Defense.active(state,serial,stage,false) or state["active_run"].get("scheduler_version") != 1 or state["active_run"].get("rescued") == true:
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
		if world.heroes.size() >= 4:
			prompt.text = "Alden: Tổ đội đã đầy. Hẹn chuyến sau!"
			return
		for hero in world.heroes:
			if hero != world.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
				prompt.text = "Đã có Kiếm Sĩ đồng hành; không thay thế bạn hiện tại."
				return
		center = point
		if not _spawn_guest({}) or not _settle("meet"):
			return
		npc.queue_free()
		npc = null
		phase = "defense"
		guest.set_meta("svv_w45_alden_phase", phase)
		_show_zone()
		_bind_wave()
	elif phase == "defense" and _guest_valid() and not get_tree().paused and not Defense.record(state).get("wave_open",false):
		var evidence := _evidence()
		if Defense.zone_ready(evidence,serial,stage,tracker.wave) and tracker.hold >= Defense.HOLD_SECONDS:
			if _settle("open_wave","","",evidence):
				action.hide()
				_spawn_targets(fixture_batch_limit)
				fixture_batch_limit = 0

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

func _show_zone() -> void:
	if is_instance_valid(zone):
		zone.queue_free()
	zone = Node3D.new()
	zone.name = "SVVAldenDefenseZone"
	world.run_root.add_child(zone)
	zone.global_position = center
	var mesh := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = Defense.RADIUS - 0.4
	ring.outer_radius = Defense.RADIUS
	mesh.mesh = ring
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("f6cb77")
	material.emission_enabled = true
	material.emission = Color("98612a")
	mesh.material_override = material
	mesh.position.y = 0.15
	zone.add_child(mesh)
	var label := Label3D.new()
	label.text = "◆ Phòng tuyến Alden"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 32
	label.pixel_size = 0.007
	label.position.y = 1.2
	zone.add_child(label)

func _bind_wave() -> bool:
	var row := Defense.record(state)
	if not _guest_valid() or row.is_empty() or row["delivered"] or not tracker.bind(serial,guest.get_instance_id(),int(row["cleared"])+1,center,true):
		return _fail("zone_bind")
	action.text = "Bắt đầu đợt %d/3" % tracker.wave
	action.hide()
	return true

func _evidence() -> Dictionary:
	if not _allowed(world) or get_tree().paused or not _guest_valid() or not is_instance_valid(zone):
		return {}
	return {"verified_native":true,"ordinary":true,"zone_valid":true,"serial":serial,"stage":stage,"wave":tracker.wave,
		"guest_job":JOB,"guest_instance":guest.get_instance_id(),"player_alive":not world.player.downed and world.player.hp > 0.0,
		"guest_alive":not guest.downed and guest.hp > 0.0,"player_distance":world.player.global_position.distance_to(center),
		"guest_distance":guest.global_position.distance_to(center),"hold_seconds":tracker.hold}

func _spawn_targets(limit: int = 0) -> bool:
	var left := Defense.remaining_targets(state)
	if left.is_empty() or not targets.is_empty():
		return _fail("wave_targets_invalid")
	var positions: Dictionary = {}
	for token in left:
		if limit > 0 and positions.size() >= limit:
			break
		for attempt in range(12):
			var at: Variant = _point_near(center,3.0+float(positions.size()))
			if at is Vector3 and at.distance_to(center) <= Defense.RADIUS - 2.0:
				positions[token] = at
				break
		if not positions.has(token):
			return _fail("wave_spawn_point")
	for token in positions:
		var before: Array = world.enemies.duplicate()
		var mob: String = left[token]
		world.spawn_enemy(mob,positions[token],false)
		var created: Array[Enemy] = []
		for enemy in world.enemies:
			if is_instance_valid(enemy) and enemy is Enemy and not before.has(enemy):
				created.append(enemy)
		if created.size() != 1 or created[0].dead or created[0].hp <= 0.0:
			return _fail("wave_native_spawn")
		var enemy: Enemy = created[0]
		enemy.set_meta(META,get_instance_id())
		enemy.set_meta("svv_w45_alden_token",token)
		enemy.set_meta("svv_qa_boss_hits",0)
		enemy.set_meta("svv_qa_death_observer",_on_death)
		targets[token] = {"ref":weakref(enemy),"monster":mob}
	return true

func _on_death(enemy: Enemy) -> void:
	if phase != "defense" or not is_instance_valid(enemy) or enemy.hp > 0.0 or int(enemy.get_meta(META,-1)) != get_instance_id():
		return
	var token: String = str(enemy.get_meta("svv_w45_alden_token",""))
	if not targets.has(token):
		return
	var record: Dictionary = targets[token]
	var ref: WeakRef = record["ref"]
	if ref.get_ref() != enemy:
		return
	var evidence := _evidence()
	if not Defense.zone_ready(evidence,serial,stage,tracker.wave):
		_fail("uncredited_death_outside_zone")
		return
	var mob: String = str(record["monster"])
	evidence.merge({"combat_death":true,"quest_spawn":true,"token":token,"monster":mob,"enemy_instance":enemy.get_instance_id()},true)
	if not _settle("kill",token,mob,evidence):
		return
	targets.erase(token)
	var row := Defense.record(state)
	if row["delivered"]:
		phase = "friend"
		clear_guard()
		guest.set_meta("svv_w45_alden_phase",phase)
		tracker.clear()
		action.hide()
		zone.queue_free()
		zone = null
		prompt.text = "Alden: Tốt lắm! Từ giờ cứ gọi tôi khi cần giữ tuyến đầu. ♥ 2/10"
	elif not row["wave_open"]:
		_bind_wave()

func restore_guest(w: World, snapshot: Dictionary, fixture: bool = false) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or Defense.native_lineup(GameData.STAGES, GameData.MONSTERS).is_empty():
		return false
	managed_schedule = _scheduler_scope()
	if managed_schedule != snapshot.has("svv_w45_schedule") or (managed_schedule and fixture):
		return false
	world = w
	direct_fixture = fixture
	stage = str(w.stage_id)
	state = Bonds.migrate(Save.setting(Mira.KEY,{}),Save.setting(Mira.LEGACY_FRIENDS,[]))
	if not _allowed(w) or get_tree().paused or not Defense.snapshot_matches(state,snapshot,stage) or not Mira.same(Defense.record(state).get("lineup",{}),Defense.native_lineup(GameData.STAGES,GameData.MONSTERS)):
		return false
	if w.heroes.size() >= 4 or w.coop_classes.has(JOB):
		return false
	for hero in w.heroes:
		if hero != w.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
			return false
	var block: Dictionary = snapshot[Defense.SNAPSHOT_KEY]
	serial = int(block["serial"])
	roster = w.coop_classes.duplicate()
	if not _spawn_guest(block["hero"]):
		return false
	phase = str(block["phase"])
	guest.set_meta("svv_w45_alden_phase",phase)
	panel.show()
	action.hide()
	if phase == "friend":
		prompt.text = "Alden đang đồng hành cùng bạn. ♥ 2/10"
		return true
	# Resume uses the actual restored player's map position as new center.
	# Keep only authenticated saved quest progress, not old world nodes.
	center = w.player.global_position
	_show_zone()
	if not _bind_wave():
		return false
	if Defense.record(state).get("wave_open",false):
		return _spawn_targets()
	return true

func _process(delta: float) -> void:
	if phase in ["idle","failed","ended"]:
		# Terminal phases need no per-frame work. Guard already cleared.
		return
	if not _allowed(world):
		var suspended: bool = RunSave.exists() and Defense.snapshot_matches(state,RunSave.info(),stage)
		if phase in ["waiting","defense"] and Defense.active(state,serial,stage,false) and not suspended and not managed_schedule:
			_settle("abandon")
		phase = "ended"
		set_process(false)
		clear_guard()
		panel.hide()
		tracker.clear()
		return
	if get_tree().paused:
		clear_guard()
		tracker.hold = 0.0
		return
	if phase == "waiting":
		action.visible = _near(point)
		prompt.text = "Tìm vệ binh — còn %d m" % ceili(world.player.global_position.distance_to(point))
	elif phase == "defense":
		if not _guest_valid() or not is_instance_valid(zone):
			_fail("guest_or_zone_lost")
			return
		# The defense leash is smaller than the failure boundary. This
		# only requests a native steering goal, not a teleport or immunity.
		if world.player.global_position.distance_to(center) <= Defense.RADIUS and not world.player.downed and world.player.hp > 0.0 and not guest.downed and guest.hp > 0.0:
			Guard.guide(guest,serial,stage,center,6.0,3.0)
		else:
			clear_guard()
		var evidence: Dictionary = tracker.sample(serial,guest.get_instance_id(),stage,world.player.global_position,guest.global_position,not world.player.downed and world.player.hp > 0.0,not guest.downed and guest.hp > 0.0,true,delta)
		var row := Defense.record(state)
		if row["wave_open"]:
			# A large frame resets readiness, but actual out-of-zone/downed
			# state is evaluated independently from frame duration.
			if not Defense.zone_ready(_evidence(),serial,stage,tracker.wave):
				_fail("defense_broken")
				return
			for token in targets:
				var ref: WeakRef = targets[token]["ref"]
				if not is_instance_valid(ref.get_ref()):
					_fail("enemy_disappeared_without_death")
					return
			var pd: float = world.player.global_position.distance_to(center)
			var gd: float = guest.global_position.distance_to(center)
			prompt.text = "Đợt %d/3 · Hạ %d/%d · Bạn %d/%dm · Alden %d/%dm" % [tracker.wave,row["killed"].size(),Defense.WAVES[row["cleared"]].size(),ceili(pd),int(Defense.RADIUS),ceili(gd),int(Defense.RADIUS)]
			if maxf(pd,gd) >= Defense.RADIUS - 3.0:
				prompt.text += "\nSắp rời phòng tuyến! Quay lại vòng sáng."
			action.hide()
		else:
			prompt.text = "Đã giữ %d/3 đợt · Tập hợp (%d%%)" % [row["cleared"],int(100.0*tracker.hold/Defense.HOLD_SECONDS)]
			action.visible = not evidence.is_empty() and tracker.hold >= Defense.HOLD_SECONDS
