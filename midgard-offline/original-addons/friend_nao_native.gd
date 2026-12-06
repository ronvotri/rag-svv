extends CanvasLayer
## Native escort slice. Only disposable QA, on the legitimately available
## ordinary Prontera adventure. Native BotHero follows and fights unchanged.
## No direct fixture unlock, forced movement, or teleport of a live guest.
const Escort = preload("friend_nao_quest.gd")
const Tracker = preload("friend_nao_escort_tracker.gd")
const Guard = preload("friend_quest_guard.gd")
const Bonds = preload("friend_bonds.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := "novice"
const RADIUS := Escort.RADIUS
const COMPLETION_NOTICE_SECONDS := 4.0
var world: World
var state: Dictionary = {}
var serial := 0
var stage := ""
var phase := "idle"
var managed_schedule := false
var reason := ""
var npc: RoVisual
var guest: Player
var point := Vector3.ZERO
var roster: Array = []
var route: Array = []
var route_origin := Vector3.ZERO
var waypoint: Node3D
var tracker = Tracker.new()
var panel: PanelContainer
var prompt: Label
var action: Button
var completion_notice_left := 0.0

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
	return Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--friend-encounter-qa") and (_scheduler_scope() or args.has("--nao-native-qa"))

func _allowed(w: World) -> bool:
	if not _isolated() or not is_instance_valid(w) or not w.running or w.training or w.festival_mode or w.showcase or w.tower_start != 0 or w.raid.active() or w.morroc.active() or w.net.mode != "" or w.net.eos() != null or w.cloud._enabled() or w.map == null or not is_instance_valid(w.player):
		return false
	return stage == Escort.STAGE and str(w.stage_id) == stage and str(w.map.map_name) == str(GameData.STAGES[stage].map) and w.is_stage_exported(stage) and w.is_stage_unlocked(stage)

func clear_guard() -> void:
	if is_instance_valid(guest):
		Guard.clear(guest)
	else:
		guest = null

func _fail(message: String) -> bool:
	clear_guard()
	reason = message
	phase = "failed"
	tracker.clear()
	action.hide()
	if is_instance_valid(waypoint):
		waypoint.queue_free()
		waypoint = null
	prompt.text = "Hộ tống tạm dừng. Tiến độ đã lưu; hãy gặp lại Nao chuyến sau."
	return false

func _near(center: Vector3) -> bool:
	return _allowed(world) and not get_tree().paused and not world.player.downed and world.player.hp > 0.0 and world.player.global_position.distance_to(center) <= RADIUS

func _guest_valid() -> bool:
	return is_instance_valid(guest) and world.heroes.has(guest) and guest.class_id == Escort.NATIVE_JOB and guest.input is HeroInput.BotHero and guest.get_meta("svv_w45_guest_job", "") == JOB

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
	var receipt := Escort.settle(Save, state, event, serial, stage, _allowed(world), token, evidence)
	if not receipt.get("ok", false):
		return _fail("checkpoint_" + str(receipt.get("reason", "")))
	state = receipt["state"]
	return true

func _make_route(origin: Vector3) -> bool:
	# Bounded search, through the map's original point finder. Enforce
	# geometric separation. Actual guest traversal remains the QA gate.
	route.clear()
	route_origin = origin
	for retry in range(8):
		var candidate: Array = []
		var previous: Vector3 = origin
		for token in Escort.remaining(state):
			var chosen: Variant = null
			for attempt in range(16):
				var found: Variant = _point_near(previous, 9.0 + float(attempt % 4))
				if not found is Vector3:
					continue
				var trial: Array = candidate.duplicate()
				trial.append(found)
				if Tracker.route_valid(origin, trial):
					chosen = found
					break
			if not chosen is Vector3:
				break
			candidate.append(chosen)
			previous = chosen
		if candidate.size() == Escort.remaining(state).size() and Tracker.route_valid(origin, candidate):
			route = candidate
			return true
	return false

func begin(w: World, run_serial: int, scheduled: bool = false) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Escort.native_contract(GameData.STAGES, GameData.CLASSES):
		return false
	if scheduled != _scheduler_scope():
		return false
	managed_schedule = scheduled
	world = w
	stage = str(w.stage_id)
	serial = run_serial
	state = Bonds.migrate(Save.setting(Mira.KEY, {}), Save.setting(Mira.LEGACY_FRIENDS, []))
	if not _allowed(w) or get_tree().paused or Save.setting(Mira.LEGACY_FRIENDS, []).has(JOB) or Save.setting(Mira.LEGACY_FRIENDS, []).has(Escort.NATIVE_JOB):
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
	npc.name = "SVVW45NaoEscort"
	npc.setup(art, Color(0.8, 0.8, 0.9), 40)
	if not npc.sprite is Sprite3D or npc.sprite.texture == null:
		npc.queue_free()
		return _fail("native_sprite_incomplete")
	npc.global_position = point
	SVVCompanionTown._set_idle(npc)
	npc.set_meta("svv_friend_head", str(SVVCompanionTown._resolved_look(JOB).get("head_key", "")))
	var label := Label3D.new()
	label.text = "! Tân binh lạc đường" if Bonds.hearts(state, JOB) == 0 else "! Nao"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 34
	label.pixel_size = 0.006
	label.position = Vector3(0, 1.5, 0)
	npc.add_child(label)
	roster = w.coop_classes.duplicate()
	if managed_schedule:
		if not Escort.active(state, serial, stage, false) or state["active_run"].get("scheduler_version") != 1 or state["active_run"].get("rescued") == true:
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
	if phase != "waiting" or not _near(point):
		return
	if world.heroes.size() >= 4:
		prompt.text = "Nao: Tổ đội đang đầy. Hẹn chuyến sau nhé!"
		return
	for hero in world.heroes:
		if hero != world.player and is_instance_valid(hero) and str(hero.class_id) == Escort.NATIVE_JOB:
			prompt.text = "Đã có tân binh đồng hành; không thay thế bạn hiện tại."
			return
	if not _make_route(world.player.global_position):
		_fail("native_route_points")
		return
	if not _spawn_guest({}):
		return
	if not _settle("meet"):
		return
	npc.queue_free()
	npc = null
	phase = "escort"
	guest.set_meta("svv_w45_nao_phase", phase)
	action.hide()
	_show_next()

func _spawn_guest(hero_record: Dictionary) -> bool:
	var count: int = world.heroes.size()
	world.set_meta("svv_w45_guest_job", JOB)
	world._add_party_hero(Escort.NATIVE_JOB, world.player.position)
	world.remove_meta("svv_w45_guest_job")
	if world.heroes.size() != count + 1:
		return _fail("guest_spawn")
	var candidate: Player = world.heroes.back()
	if not is_instance_valid(candidate) or not candidate.input is HeroInput.BotHero or candidate.class_id != Escort.NATIVE_JOB or world.coop_classes != roster:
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
	guest.set_meta("svv_bot_class", Escort.NATIVE_JOB)
	world.set_meta("svv_w45_run_serial", serial)
	return true

func _show_next() -> bool:
	clear_guard()
	if is_instance_valid(waypoint):
		waypoint.queue_free()
		waypoint = null
	tracker.clear()
	if route.is_empty() or not _guest_valid():
		return _fail("route_or_guest_missing")
	var token := Escort.next_waypoint(state)
	if not tracker.bind(serial, guest.get_instance_id(), token, route[0], true):
		return _fail("route_bind")
	waypoint = Node3D.new()
	waypoint.name = "SVVNaoRally"
	world.run_root.add_child(waypoint)
	waypoint.global_position = tracker.point
	var mesh := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = RADIUS - 0.25
	ring.outer_radius = RADIUS
	mesh.mesh = ring
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("79e0a2")
	material.emission_enabled = true
	material.emission = Color("378d58")
	mesh.material_override = material
	mesh.position.y = 0.12
	waypoint.add_child(mesh)
	var label := Label3D.new()
	label.text = "◆ Điểm tập kết %d/3" % (4 - Escort.remaining(state).size())
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 30
	label.pixel_size = 0.006
	label.position.y = 1.1
	waypoint.add_child(label)
	return true

func restore_guest(w: World, snapshot: Dictionary) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Escort.native_contract(GameData.STAGES, GameData.CLASSES):
		return false
	managed_schedule = _scheduler_scope()
	if managed_schedule != snapshot.has("svv_w45_schedule"):
		return false
	world = w
	stage = str(w.stage_id)
	state = Bonds.migrate(Save.setting(Mira.KEY, {}), Save.setting(Mira.LEGACY_FRIENDS, []))
	if not _allowed(w) or get_tree().paused or not Escort.snapshot_matches(state, snapshot, stage):
		return false
	if w.heroes.size() >= 4 or w.coop_classes.has(Escort.NATIVE_JOB) or w.coop_classes.has(JOB):
		return false
	for hero in w.heroes:
		if hero != w.player and is_instance_valid(hero) and str(hero.class_id) == Escort.NATIVE_JOB:
			return false
	var block: Dictionary = snapshot[Escort.SNAPSHOT_KEY]
	serial = int(block["serial"])
	var saved_phase: String = str(block["phase"])
	roster = w.coop_classes.duplicate()
	if saved_phase == "escort" and not _make_route(w.player.global_position):
		return _fail("restore_route")
	if not _spawn_guest(block["hero"]):
		return false
	phase = saved_phase
	guest.set_meta("svv_w45_nao_phase", phase)
	panel.show()
	action.hide()
	if phase == "friend":
		# A completed quest restored from disk is not a new completion.
		completion_notice_left = 0.0
		panel.hide()
		return true
	return _show_next()

func _process(delta: float) -> void:
	if phase in ["idle", "failed", "ended"]:
		# Terminal phases need no per-frame work. Guard already cleared.
		return
	if not _allowed(world):
		var suspended: bool = RunSave.exists() and Escort.snapshot_matches(state, RunSave.info(), stage)
		if phase in ["waiting","escort"] and Escort.active(state, serial, stage, false) and not suspended and not managed_schedule:
			_settle("abandon")
		phase = "ended"
		set_process(false)
		clear_guard()
		tracker.clear()
		panel.hide()
		return
	if phase == "friend":
		# UI lifetime is independent of the real guest and quest receipt.
		if not panel.visible:
			return
		completion_notice_left = maxf(0.0, completion_notice_left - maxf(delta, 0.0))
		if completion_notice_left <= 0.0:
			panel.hide()
		return
	if get_tree().paused:
		clear_guard()
		tracker.hold = 0.0
		return
	if phase == "waiting":
		action.visible = _near(point)
		prompt.text = "Tìm tân binh — còn %d m" % ceili(world.player.global_position.distance_to(point))
	elif phase == "escort":
		if not _guest_valid() or not is_instance_valid(waypoint):
			_fail("escort_guest_or_point_lost")
			return
		# When the player waits at the rally, native BotHero returns to
		# the anchor before combat chase can break the continuous hold.
		if _near(tracker.point) and not guest.downed and guest.hp > 0.0:
			Guard.guide(guest,serial,stage,tracker.point,3.5,1.8)
		else:
			clear_guard()
		var evidence: Dictionary = tracker.sample(serial, guest.get_instance_id(), stage, world.player.global_position, guest.global_position, not world.player.downed and world.player.hp > 0.0, not guest.downed and guest.hp > 0.0, true, delta)
		if guest.downed or guest.hp <= 0.0:
			prompt.text = "Nao bị hạ gục! Hãy bảo vệ đồng đội."
		else:
			prompt.text = "Điểm %d/3 · Bạn: %d m · Nao: %d m · %d%%" % [4 - Escort.remaining(state).size(), ceili(world.player.global_position.distance_to(tracker.point)), ceili(guest.global_position.distance_to(tracker.point)), int(100.0 * tracker.hold / Escort.HOLD_SECONDS)]
		if evidence.is_empty():
			return
		if not _settle("arrive", tracker.token, evidence):
			return
		route.pop_front()
		if Escort.record(state).get("delivered") == true:
			phase = "friend"
			clear_guard()
			guest.set_meta("svv_w45_nao_phase", phase)
			tracker.clear()
			waypoint.queue_free()
			waypoint = null
			prompt.text = "Nao: Cảm ơn nhé! Lần sau chắc tôi không lạc nữa đâu! ♥ 2/10"
			completion_notice_left = COMPLETION_NOTICE_SECONDS
		else:
			_show_next()
