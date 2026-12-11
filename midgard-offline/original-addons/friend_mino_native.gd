extends CanvasLayer
## Mino cargo recovery: native map points, native Merchant BotHero,
## authored temporary quest objects. No regular inventory mutation.
## Direct-map isolated QA only, no scheduler.
const Cargo = preload("friend_mino_quest.gd")
const Guard = preload("friend_quest_guard.gd")
const Bonds = preload("friend_bonds.gd")
const Mira = preload("friend_mira_quest.gd")
const JOB := Cargo.JOB
const MEET_RADIUS := 3.0
const SITE_META := "svv_w45_mino_site"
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
var sites: Dictionary = {}
var crates: Dictionary = {}
var wagon: Node3D
var carry_visual: Node3D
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
	return Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--friend-encounter-qa") and (_scheduler_scope() or (args.has("--mino-native-qa") and args.has("--mino-direct-map-fixture")))

func _allowed(w: World) -> bool:
	if not _isolated() or not is_instance_valid(w) or not w.running or w.training or w.festival_mode or w.showcase or w.tower_start != 0 or w.raid.active() or w.morroc.active() or w.net.mode != "" or w.net.eos() != null or w.cloud._enabled() or w.map == null or not is_instance_valid(w.player):
		return false
	return stage == Cargo.STAGE and str(w.stage_id) == stage and str(w.map.map_name) == str(GameData.STAGES[stage].map) and w.is_stage_exported(stage) and (w.is_stage_unlocked(stage) or direct_fixture)

func clear_guard() -> void:
	if is_instance_valid(guest):
		Guard.clear(guest)
	else:
		guest = null

func _clear_objects() -> void:
	clear_guard()
	for token in crates:
		var node: Variant = crates[token]
		if is_instance_valid(node):
			node.queue_free()
	crates.clear()
	sites.clear()
	if is_instance_valid(wagon):
		wagon.queue_free()
	wagon = null
	if is_instance_valid(carry_visual):
		carry_visual.queue_free()
	carry_visual = null

func _fail(message: String) -> bool:
	reason = message
	phase = "failed"
	if is_instance_valid(guest):
		guest.set_meta("svv_w45_mino_phase",phase)
	_clear_objects()
	action.hide()
	prompt.text = "Mino: Chuyến hàng tạm dừng. Hàng đã giao vẫn còn nguyên."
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
	var receipt := Cargo.settle(Save,state,event,serial,stage,_allowed(world),token,evidence)
	if not receipt.get("ok",false):
		return _fail("checkpoint_" + str(receipt.get("reason","")))
	state = receipt["state"]
	if is_instance_valid(guest):
		guest.set_meta("svv_w45_mino_cargo",Cargo.record(state))
	return true

func begin(w: World, run_serial: int, fixture: bool = false, scheduled: bool = false) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Cargo.native_contract(GameData.STAGES,GameData.CLASSES):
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
	npc.name = "SVVW45MinoCargo"
	npc.setup(art, Color(0.8, 0.8, 0.9), 40)
	if not npc.sprite is Sprite3D or npc.sprite.texture == null:
		npc.queue_free()
		return _fail("native_sprite_incomplete")
	npc.global_position = point
	SVVCompanionTown._set_idle(npc)
	npc.set_meta("svv_friend_head", str(SVVCompanionTown._resolved_look(JOB).get("head_key", "")))
	var label := Label3D.new()
	label.text = "! Thương nhân mất hàng" if Bonds.hearts(state, JOB) == 0 else "! Mino"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 34
	label.pixel_size = 0.006
	label.position = Vector3(0, 1.5, 0)
	npc.add_child(label)
	roster = w.coop_classes.duplicate()
	if managed_schedule:
		if not Cargo.active(state,serial,stage,false) or state["active_run"].get("scheduler_version") != 1 or state["active_run"].get("rescued") == true:
			npc.queue_free()
			return _fail("invalid_scheduled_choice")
	elif not _settle("begin_fixture"):
		npc.queue_free()
		return false
	phase = "waiting"
	action.text = "Trò chuyện"
	panel.show()
	return true

func _layout(origin: Vector3) -> bool:
	# Actual native map point finder; bounded geometric separation.
	# Include carried token so a later drop has a valid recovery site.
	var remaining := Cargo.remaining(state)
	for retry in range(8):
		var trial: Dictionary = {}
		for token in remaining:
			for attempt in range(20):
				var at: Variant = _point_near(origin,10.0+float((attempt%5)*3))
				if not at is Vector3:
					continue
				var partial: Dictionary = trial.duplicate()
				partial[token] = at
				if Cargo.layout_valid(origin,partial,partial.keys()):
					trial = partial
					break
			if not trial.has(token):
				break
		if Cargo.layout_valid(origin,trial,remaining):
			center = origin
			sites = trial
			return true
	return false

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

func _crate_mesh(parent: Node3D) -> void:
	_box(parent,Vector3(0.85,0.8,0.7),Vector3(0,0.4,0),Color("a47745"))
	for x in [-0.3,0.3]:
		_box(parent,Vector3(0.09,0.86,0.76),Vector3(x,0.4,0),Color("e1c19a"))
	_box(parent,Vector3(0.88,0.1,0.74),Vector3(0,0.25,0),Color("654626"))

func _mark_site(node: Node3D, kind: String, token: String = "") -> void:
	node.set_meta(SITE_META,{"owner":get_instance_id(),"serial":serial,"kind":kind,"token":token})

func _create_wagon() -> bool:
	if is_instance_valid(wagon):
		return false
	wagon = Node3D.new()
	wagon.name = "SVVMinoWagon"
	world.run_root.add_child(wagon)
	wagon.global_position = center
	_mark_site(wagon,"wagon")
	_box(wagon,Vector3(1.8,0.55,1.1),Vector3(0,0.6,0),Color("755233"))
	_box(wagon,Vector3(1.45,0.55,0.95),Vector3(0,1.08,0),Color("c5a06f"))
	for x in [-0.62,0.62]:
		for z in [-0.59,0.59]:
			var wheel := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.33
			mesh.bottom_radius = 0.33
			mesh.height = 0.15
			wheel.mesh = mesh
			wheel.rotation.x = PI/2
			wheel.position = Vector3(x,0.35,z)
			wagon.add_child(wheel)
	SVVUIAccess.mark_friend_objective(self,wagon,"Xe hàng Mino",2.0)
	return true

func _create_crate(token: String) -> bool:
	if not sites.has(token) or crates.has(token) or not Cargo.ground_tokens(state).has(token):
		return false
	var node := Node3D.new()
	node.name = "SVVMinoCrate_" + token
	world.run_root.add_child(node)
	node.global_position = sites[token]
	_mark_site(node,"crate",token)
	_crate_mesh(node)
	SVVUIAccess.mark_friend_objective(self,node,"Kiện hàng thất lạc",1.7)
	crates[token] = node
	return true

func _sync_carry() -> void:
	if is_instance_valid(carry_visual):
		carry_visual.queue_free()
	carry_visual = null
	var carrying: bool = not Cargo.carrying_token(state).is_empty()
	SVVUIAccess.set_friend_objective_hint(wagon,carrying)
	for token in crates:
		SVVUIAccess.set_friend_objective_hint(crates[token],not carrying)
	if not carrying:
		return
	carry_visual = Node3D.new()
	carry_visual.name = "SVVMinoCarriedCargo"
	world.player.add_child(carry_visual)
	carry_visual.position = Vector3(0,1.55,0)
	carry_visual.scale = Vector3.ONE * 0.55
	_crate_mesh(carry_visual)

func _build_sites() -> bool:
	if not _create_wagon():
		return _fail("wagon_spawn")
	for token in Cargo.ground_tokens(state):
		if not _create_crate(token):
			return _fail("crate_spawn")
	_sync_carry()
	return true

func _site_valid(node: Node3D, kind: String, token: String) -> bool:
	if not is_instance_valid(node) or not node.is_inside_tree() or not node.global_position.is_finite():
		return false
	var mark: Variant = node.get_meta(SITE_META,{})
	if not mark is Dictionary or mark.get("owner") != get_instance_id() or mark.get("serial") != serial or mark.get("kind") != kind:
		return false
	if kind == "wagon":
		return node == wagon
	return mark.get("token") == token and crates.get(token) == node

func _alive(hero: Player) -> bool:
	return is_instance_valid(hero) and not hero.downed and hero.hp > 0.0

func _evidence(node: Node3D, kind: String, token: String) -> Dictionary:
	if not _allowed(world) or get_tree().paused or not _guest_valid() or not _site_valid(node,kind,token):
		return {}
	return {"verified_native":true,"ordinary":true,"serial":serial,"stage":stage,"token":token,
		"guest_job":JOB,"guest_instance":guest.get_instance_id(),"player_alive":_alive(world.player),"guest_alive":_alive(guest),
		"site_valid":true,"site_instance":node.get_instance_id(),"site_kind":kind,
		"player_distance":world.player.global_position.distance_to(node.global_position),
		"guest_distance":guest.global_position.distance_to(node.global_position)}

func _nearest_token() -> String:
	var result := ""
	var best := INF
	for token in crates:
		var node: Node3D = crates[token]
		if not _site_valid(node,"crate",token):
			continue
		var d: float = world.player.global_position.distance_to(node.global_position)
		if d < best:
			best = d
			result = token
	return result

func interact() -> void:
	if phase == "waiting" and _near(point):
		if world.heroes.size() >= 4:
			prompt.text = "Mino: Tổ đội đầy rồi. Hẹn chuyến sau!"
			return
		for hero in world.heroes:
			if hero != world.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
				prompt.text = "Đã có Thương nhân đồng hành."
				return
		if not _layout(point):
			_fail("native_cargo_layout")
			return
		if not _spawn_guest({}) or not _settle("meet"):
			return
		npc.queue_free()
		npc = null
		phase = "cargo"
		guest.set_meta("svv_w45_mino_phase",phase)
		_build_sites()
	elif phase == "cargo" and _guest_valid() and not get_tree().paused:
		var token := Cargo.carrying_token(state)
		if token.is_empty():
			token = _nearest_token()
			if token.is_empty():
				return
			var crate: Node3D = crates[token]
			var evidence := _evidence(crate,"crate",token)
			if Cargo.interaction_ready(evidence,"pickup",serial,stage,token) and _settle("pickup",token,evidence):
				crate.queue_free()
				crates.erase(token)
				_sync_carry()
				clear_guard()
		else:
			var evidence := _evidence(wagon,"wagon",token)
			if Cargo.interaction_ready(evidence,"return",serial,stage,token) and _settle("return",token,evidence):
				_sync_carry()
				clear_guard()
				sites.erase(token)
				if Cargo.record(state).get("delivered",false):
					phase = "friend"
					guest.set_meta("svv_w45_mino_phase",phase)
					_clear_objects()
					action.hide()
					prompt.text = "Mino: Đủ hàng rồi! Lần tới tôi mời bạn một chuyến. 2/10 tim"
					SVVUIAccess.expire_friend_completion(panel)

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

func _drop() -> bool:
	var token := Cargo.carrying_token(state)
	if token.is_empty():
		return true
	if not _guest_valid() or (_alive(world.player) and _alive(guest)):
		return false
	var evidence := {"verified_native":true,"ordinary":true,"serial":serial,"stage":stage,"token":token,
		"guest_job":JOB,"guest_instance":guest.get_instance_id(),"player_alive":_alive(world.player),"guest_alive":_alive(guest)}
	if not _settle("drop",token,evidence):
		return false
	_sync_carry()
	clear_guard()
	# Return the dropped crate to its original validated recovery point.
	# No duplicate object and no delivery credit.
	if not _create_crate(token):
		return _fail("drop_site")
	return true

func restore_guest(w: World, snapshot: Dictionary, fixture: bool = false) -> bool:
	if phase != "idle" or not _isolated() or not is_instance_valid(w) or not Cargo.native_contract(GameData.STAGES,GameData.CLASSES):
		return false
	managed_schedule = _scheduler_scope()
	if managed_schedule != snapshot.has("svv_w45_schedule") or (managed_schedule and fixture):
		return false
	world = w
	direct_fixture = fixture
	stage = str(w.stage_id)
	state = Bonds.migrate(Save.setting(Mira.KEY,{}),Save.setting(Mira.LEGACY_FRIENDS,[]))
	if not _allowed(w) or get_tree().paused or not Cargo.snapshot_matches(state,snapshot,stage):
		return false
	if w.heroes.size() >= 4 or w.coop_classes.has(JOB):
		return false
	for hero in w.heroes:
		if hero != w.player and is_instance_valid(hero) and str(hero.class_id) == JOB:
			return false
	var block: Dictionary = snapshot[Cargo.SNAPSHOT_KEY]
	serial = int(block["serial"])
	roster = w.coop_classes.duplicate()
	if block["phase"] == "cargo" and not _layout(w.player.global_position):
		return _fail("restore_layout")
	if not _spawn_guest(block["hero"]):
		return false
	phase = str(block["phase"])
	guest.set_meta("svv_w45_mino_phase",phase)
	guest.set_meta("svv_w45_mino_cargo",Cargo.record(state))
	panel.show()
	action.hide()
	if phase == "friend":
		panel.hide()
		return true
	return _build_sites()

func _process(_delta: float) -> void:
	if phase in ["idle","ended"]:
		return
	if not _allowed(world):
		var suspended: bool = RunSave.exists() and Cargo.snapshot_matches(state,RunSave.info(),stage)
		if phase in ["waiting","cargo","failed"] and Cargo.active(state,serial,stage,false) and not suspended and not managed_schedule:
			_settle("abandon")
		phase = "ended"
		set_process(false)
		_clear_objects()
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
		prompt.text = "Tìm thương nhân — còn %d m" % ceili(world.player.global_position.distance_to(point))
	elif phase == "cargo":
		if not _guest_valid() or not _site_valid(wagon,"wagon",""):
			_fail("guest_or_wagon_lost")
			return
		if not _alive(world.player) or not _alive(guest):
			clear_guard()
			action.hide()
			if not Cargo.carrying_token(state).is_empty() and not _drop():
				return
			prompt.text = "Đồng đội bị hạ gục! Hãy hồi sinh trước khi tiếp tục."
			return
		var token := Cargo.carrying_token(state)
		var event := "return"
		var site: Node3D = wagon
		var kind := "wagon"
		var radius: float = Cargo.WAGON_RADIUS
		if token.is_empty():
			event = "pickup"
			kind = "crate"
			radius = Cargo.PICKUP_RADIUS
			token = _nearest_token()
			if token.is_empty():
				_fail("remaining_crate_missing")
				return
			site = crates[token]
		if not _site_valid(site,kind,token):
			_fail("cargo_site_invalid")
			return
		var distance: float = world.player.global_position.distance_to(site.global_position)
		if distance <= radius:
			Guard.guide(guest,serial,stage,site.global_position,4.0,2.0)
		else:
			clear_guard()
		action.text = "Nhặt kiện hàng" if event == "pickup" else "Giao kiện hàng"
		action.visible = Cargo.interaction_ready(_evidence(site,kind,token),event,serial,stage,token)
		prompt.text = "Đã giao %d/3 · %s còn %d m" % [Cargo.record(state)["returned"].size(),"Kiện hàng" if event == "pickup" else "Xe hàng",ceili(distance)]
