extends CanvasLayer
## W45-02 native encounter slice. Installed only in disposable QA projects
## by the dedicated runner. Never an autoload in a released client.
const Bonds = preload("res://addons/svv_offline/friend_bonds.gd")
const Catalog = preload("res://addons/svv_offline/friend_encounter_catalog.gd")
const JOB := "acolyte"
const STAGE := "prontera"
const WAVE_SIZE := 3
const TALK_RADIUS := 3.0
const ENCOUNTER_META := "svv_w45_rescue_owner"
const GUEST_META := "svv_w45_guest_job"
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

func begin(w: World, bonds: Dictionary, serial: int) -> bool:
	if _used or not _allowed(w) or get_tree().paused:
		return false
	# The next wave will connect persistent run serials and the resume
	# adapter. This native slice cannot modify a released profile.
	var assignments: Dictionary = Catalog.resolve(GameData.STAGES)
	var allowed: Dictionary = Catalog.allowed_stages(GameData.STAGES)
	if assignments.is_empty() or bonds.is_empty():
		return false
	var roll: Dictionary = Bonds.begin_run(bonds, serial, STAGE, assignments, allowed, 99, 0, true)
	if roll.is_empty() or roll.get("job") != JOB or bool(roll.get("rescued", false)):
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
	phase = "waiting"
	prompt.text = "Có tiếng cầu cứu gần đây! Hãy tìm Mira."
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
	phase = "guest"
	npc.queue_free()
	npc = null
	prompt.text = "Mira đã đồng hành tạm thời! Chưa kết bạn. Nhiệm vụ tiếp tế sẽ được nối ở đợt sau."
	action.hide()

func _process(_delta: float) -> void:
	if phase == "idle" or phase == "failed":
		return
	if not _allowed(world):
		if is_instance_valid(npc):
			npc.queue_free()
			npc = null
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
	elif phase == "guest":
		if not is_instance_valid(guest):
			_fail("guest_missing")
		elif guest.downed:
			prompt.text = "Mira bị hạ gục. Hãy bảo vệ đồng đội!"
