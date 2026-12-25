extends Node
## Local, host-authoritative activities. Never calls publisher World Boss services.
signal status_changed(message: String)
signal finished(result: Dictionary)

const Rewards = preload("res://addons/svv_offline/coop_rewards.gd")
const BossCards = preload("res://addons/svv_offline/boss_card_picker.gd")
const Entry = preload("res://addons/svv_offline/activity_entry.gd")
const BranchPickup = preload("res://addons/svv_offline/branch_pickup_rules.gd")
const RaidPhases = preload("res://addons/svv_offline/raid_phase_encounter.gd")
const Emp = preload("res://addons/svv_offline/emp_objectives.gd")
const BossProfiles = preload("res://addons/svv_offline/raid_boss_profiles.gd")
const BOSSES := ["baphomet", "osiris", "eddga", "mistress", "maya", "dark_lord"]
var kind := ""
var token := ""
var boss_id := ""
var active := false
var pending := false
var last_summary := ""
var last_receipt: Dictionary = {}
var _humans := 1
var _bots := 0
var _build_index := -1
var _build_signature := ""
var _expected_peers: Array = []
var _wait_left := 0.0
var _fight_left := 240.0
var _boss: Enemy
var _raid_phases: RaidPhases
var _raid_roster: Dictionary = {}
var _raid_scope_token := ""
var _raid_scope_world_id := 0
var _raid_ended := false
var _raid_end_reason := ""
var _raid_terminal_detail: Dictionary = {}
var _raid_layer: CanvasLayer
var _raid_banner: PanelContainer
var _raid_label: Label
var _raid_notice := ""
var _raid_notice_clock := 0.0
var _waiting_dialog: AcceptDialog
var _wait_label: Label
var _go_button: Button
var _finished := false
var _pending_settlement: Dictionary = {}
var _settlement_retry := 0.0
var _receipt_dialog: AcceptDialog
var _launching := false
var _load_left := 0.0
var _aborted := false
# Quick offline activities borrow a native training snapshot only in RAM.
# They never append a Tower build or persist the randomly matched party.
var _quick_class := ""
var _temporary_build: Dictionary = {}
var _activity_roster: Array[String] = []
var _quick_boss_dialog: ConfirmationDialog
var _quick_boss_picker: BossCards
var _quick_boss_scroll: ScrollContainer
var _last_native_result: Dictionary = {}
# Native end and the authoritative personal-result RPC may arrive in either
# order. A bounded confirmation window is not evidence of victory itself.
const GUEST_RESULT_GRACE_MS := 10000
var _guest_result_deadline_ms := 0
var _branch_pickups = BranchPickup.new()
var _branch_world_id := 0
var _emp_shop: AcceptDialog
var _emp_shop_balance: Label
var _emp_shop_note: Label
var _emp_shop_buttons: Dictionary = {}
const MATCHMAKING_CLASSES := ["swordsman", "acolyte", "mage", "archer", "thief", "merchant"]
const TEMPLATE_PATH := "res://addons/svv_offline/quick_activity_builds.json"
const ENTRY_KEY := Entry.KEY
# The raid no longer inherits the starting field's gentle training modifier.
# 9.6 / 0.8 == the previous 12x effective HP: restore native attack pressure
# without inflating boss health to manufacture a longer fight.
const WORLD_BOSS_HEALTH_MULTIPLIER := 9.6
var _quick_templates: Dictionary = {}
var _templates_loaded := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _world() -> World:
	return SVVAssistant._world()

func _say(message: String) -> void:
	last_summary = message
	status_changed.emit(message)

# Load immutable native snapshots prepared in the isolated build job.
# No training session, auto-level-up, additional map or player Save write
# takes place to obtain an entry build at runtime.
func _entry_template(cid: String) -> Dictionary:
	if not _templates_loaded:
		_templates_loaded = true
		var file := FileAccess.open(TEMPLATE_PATH, FileAccess.READ)
		if file != null:
			var decoded: Variant = JSON.parse_string(file.get_as_text())
			if decoded is Dictionary and decoded.get("schema") == 1 and decoded.get("builds") is Dictionary:
				_quick_templates = decoded.builds
	var row: Variant = _quick_templates.get(cid, {})
	if row is Dictionary and str(row.get("class", "")) == cid and int(row.get("level", 0)) >= int(GameData.TOWER_BUILD_MIN_LEVEL):
		return row.duplicate(true)
	return {}

func entry_balance() -> Dictionary:
	return Entry.remaining(Save.data, Entry.today())

func boss_unlocked(id: String) -> bool:
	return BOSSES.has(id) and int(entry_balance().branches) > 0

func boss_title(index: int) -> String:
	var names := ["Baphomet", "Osiris", "Eddga", "Mistress", "Maya", "Dark Lord"]
	if index < 0 or index >= BOSSES.size():
		return ""
	return names[index] + (" · Có thể vào" if boss_unlocked(BOSSES[index]) else " · Thiếu Bloody Branch")

func _entry_denial(activity: String) -> String:
	var balance: Dictionary = entry_balance()
	if activity == "festival" and int(balance.emp) <= 0:
		return "Đã hết 3 lượt Emp hôm nay. Lượt mới vào 0 giờ (giờ Việt Nam)."
	if activity == "world_boss" and int(balance.branches) <= 0:
		return "Cần 1 Bloody Branch nhặt được trong Phiêu lưu để săn World Boss."
	if Rewards.remaining_payouts(Save.data, activity, Rewards.day_for(activity)) <= 0:
		return "Đã hết lượt nhận thưởng của hoạt động hôm nay. Chưa tiêu hao lượt hay Bloody Branch."
	return ""

func _charge_entry(w: World) -> bool:
	var message: String = _entry_denial(kind)
	if message.is_empty() and Entry.commit(Save, kind, token):
		return true
	active = false
	_launching = false
	pending = false
	_say(message if not message.is_empty() else "Chưa ghi được lượt vào trận. Hãy thử lại.")
	if w.net.is_host():
		w.net.cancel_tower()
	w.menus.close()
	w.menus.show_npc_line("nearQ", "npc_teleporter", last_summary)
	return false

# Called exclusively by the patched native _collect -> use_branch call.
# Keep the original branch summon. Credit a ticket only for host/local NPC
# collections in a genuine adventure; never from drop generation or kills.
func credit_bloody_branch_pickup(w: World, pickup: Variant, branch_kind: String, by: Player, amount: int = 1) -> bool:
	if not is_instance_valid(w):
		return false
	var collector: bool = by == w.player and is_instance_valid(w.player)
	if by == null:
		collector = w.net.mode == ""
	elif is_instance_valid(by) and by.input is HeroInput.BotHero and w.heroes.has(by):
		collector = true
	if not BranchPickup.eligible(branch_kind, w.running, w.training, w.festival_mode, w.net.is_client(), collector, active or pending or _launching):
		return false
	if _branch_world_id != w.get_instance_id():
		_branch_pickups.clear()
		_branch_world_id = w.get_instance_id()
	if not _branch_pickups.available(pickup):
		return false
	if not Entry.commit(Save, "", "", true, amount):
		_say("Bloody Branch đã kích hoạt hiệu ứng gốc, nhưng chưa lưu được lượt săn boss.")
		return false
	_branch_pickups.remember(pickup)
	_say("Đã nhặt Bloody Branch · Đang có %d lượt săn World Boss." % int(entry_balance().branches))
	return true

func _current_class(w: World) -> String:
	var cid: String = str(w.get_meta("svv_offline_town_class", "swordsman"))
	return cid if GameData.CLASSES.has(cid) and Save.class_unlocked(cid) else "swordsman"

func _quick_build_index(w: World) -> int:
	var builds: Array = Save.tower_builds()
	var cid: String = _current_class(w)
	var best := -1
	var best_level := -1
	for i in range(builds.size()):
		if builds[i] is Dictionary and str(builds[i].get("class", "")) == cid and int(builds[i].get("level", 0)) > best_level:
			best = i
			best_level = int(builds[i].get("level", 0))
	return best

func _quick_start(activity: String, chosen_boss: String = "baphomet") -> bool:
	var w: World = _world()
	if not is_instance_valid(w):
		return false
	if start_activity(activity, chosen_boss, _quick_build_index(w)):
		return true
	# A rejected start must explain why in the native town UI, not just
	# emit a status to a hidden Wi-Fi dialog.
	w.menus.show_npc_line("nearQ", "npc_teleporter", last_summary)
	return false

func _emp_shop_allowed() -> bool:
	var w: World = _world()
	return is_instance_valid(w) and not w.running and not active and not pending and not _launching and _pending_settlement.is_empty()

func open_emp_shop() -> void:
	if not _emp_shop_allowed():
		return
	if not is_instance_valid(_emp_shop):
		_emp_shop = AcceptDialog.new()
		_emp_shop.title = "Quầy đổi điểm Emp"
		_emp_shop.process_mode = Node.PROCESS_MODE_ALWAYS
		_emp_shop.get_ok_button().text = "Đóng"
		add_child(_emp_shop)
		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(300, 0)
		_emp_shop.add_child(col)
		_emp_shop_balance = Label.new()
		col.add_child(_emp_shop_balance)
		for item in Rewards.EMP_SHOP:
			var offer: Dictionary = Rewards.EMP_SHOP[item]
			var buy := Button.new()
			buy.text = "%s ×%d · %d điểm" % [str(offer.name), int(offer.amount), int(offer.cost)]
			buy.custom_minimum_size.y = 44
			buy.pressed.connect(_emp_shop_buy.bind(str(item)))
			col.add_child(buy)
			_emp_shop_buttons[item] = buy
		_emp_shop_note = Label.new()
		_emp_shop_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_emp_shop_note.custom_minimum_size.y = 44
		col.add_child(_emp_shop_note)
	_emp_shop_note.text = "Điểm không hết hạn. Vật phẩm vào kho nguyên liệu."
	_refresh_emp_shop()
	_emp_shop.popup_centered(Vector2i(340, 330))

func _refresh_emp_shop() -> void:
	var points: int = Rewards.emp_points(Save.data)
	_emp_shop_balance.text = "Điểm Emp đang có: %d" % maxi(0, points)
	for item in _emp_shop_buttons:
		(_emp_shop_buttons[item] as Button).disabled = points < int(Rewards.EMP_SHOP[item].cost)

func _emp_shop_buy(item: String) -> void:
	if not _emp_shop_allowed() or not is_instance_valid(_emp_shop) or not _emp_shop.visible:
		return
	var receipt: Dictionary = Rewards.exchange(Save, item)
	if receipt.get("ok", false):
		_emp_shop_note.text = "Đã đổi %d điểm lấy %s ×%d." % [int(receipt.cost), str(Rewards.EMP_SHOP[item].name), int(receipt.amount)]
	else:
		_emp_shop_note.text = "Chưa đổi được vật phẩm. Kiểm tra điểm hoặc Save rồi thử lại."
	_refresh_emp_shop()

func open_quick_emp() -> bool:
	var w: World = _world()
	if not is_instance_valid(w) or w.net.mode != "":
		return false
	_quick_start("festival")
	return true

func open_boss_menu() -> void:
	var w: World = _world()
	if not is_instance_valid(w):
		return
	if w.net.mode != "":
		SVVLocalCoop.open_menu()
		SVVLocalCoop._set_activity_form(true)
		return
	if not is_instance_valid(_quick_boss_dialog):
		_quick_boss_dialog = ConfirmationDialog.new()
		_quick_boss_dialog.title = "World Boss · Tìm party"
		_quick_boss_dialog.dialog_text = "Săn World Boss cần 1 Bloody Branch."
		_quick_boss_dialog.dialog_autowrap = true
		_quick_boss_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_quick_boss_dialog)
		_quick_boss_scroll = ScrollContainer.new()
		_quick_boss_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_quick_boss_scroll.follow_focus = true
		_quick_boss_dialog.add_child(_quick_boss_scroll)
		_quick_boss_picker = BossCards.new()
		_quick_boss_scroll.add_child(_quick_boss_picker)
		_quick_boss_dialog.get_ok_button().text = "Tìm party và vào trận"
		_quick_boss_dialog.get_cancel_button().text = "Quay lại"
		_quick_boss_picker.selection_changed.connect(func(_index: int):
			_refresh_quick_boss_entry())
		_quick_boss_dialog.confirmed.connect(func():
			var chosen: String = _quick_boss_picker.selected_id()
			if not chosen.is_empty():
				_quick_start("world_boss", chosen))
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var width: int = mini(480, int(viewport_size.x - 24))
	var height: int = mini(440, int(viewport_size.y - 48))
	_quick_boss_picker.fit_width(float(width - 44))
	_quick_boss_picker.configure(w)
	_quick_boss_scroll.custom_minimum_size = Vector2(maxi(180, width - 36), maxi(100, height - 120))
	_refresh_quick_boss_entry()
	_quick_boss_dialog.popup_centered(Vector2i(width, height))
	if _quick_boss_picker.has_selection():
		_quick_boss_picker.cards[_quick_boss_picker.selected].grab_focus.call_deferred()


func _refresh_quick_boss_entry() -> void:
	var balance: Dictionary = entry_balance()
	var denial: String = _entry_denial("world_boss")
	_quick_boss_dialog.dialog_text = "Bloody Branch: %d · Tốn 1 nhánh/trận. NPC tự ghép." % int(balance.branches)
	if not denial.is_empty():
		_quick_boss_dialog.dialog_text += "\n" + denial
	_quick_boss_dialog.get_ok_button().disabled = not _quick_boss_picker.has_selection() or not denial.is_empty()
	_quick_boss_dialog.get_ok_button().text = "Thiếu Bloody Branch" if int(balance.branches) <= 0 else "Tìm party và vào trận"


# Keep explicitly selected companions. For automatic raid vacancies,
# prioritize a tank and a healer, then randomize the remaining roles.
func _match_raid_roster(selected: Array, player_class: String, slots: int) -> Array[String]:
	var preferred: Array[String] = []
	for value in selected:
		var cid: String = str(value)
		if preferred.size() < slots and GameData.CLASSES.has(cid) and not preferred.has(cid):
			preferred.append(cid)
	for cid in ["swordsman", "acolyte"]:
		if preferred.size() < slots and cid != player_class and GameData.CLASSES.has(cid) and not preferred.has(cid):
			preferred.append(cid)
	return _match_roster(preferred, player_class, slots)

func _match_roster(selected: Array, player_class: String, slots: int) -> Array[String]:
	var result: Array[String] = []
	for value in selected:
		var cid: String = str(value)
		if result.size() < slots and GameData.CLASSES.has(cid) and not result.has(cid):
			result.append(cid)
	var pool: Array[String] = []
	for cid in MATCHMAKING_CLASSES:
		if GameData.CLASSES.has(cid) and cid != player_class and not result.has(cid):
			pool.append(cid)
	pool.shuffle()
	for cid in pool:
		if result.size() >= slots:
			break
		result.append(cid)
	return result

# Only the native Festival launch/result lookup is patched to call this.
# No change to Save.tower_builds(), Save.add_tower_build() or profile schema.
func festival_builds() -> Array:
	if kind == "festival" and _build_index == -1 and not _temporary_build.is_empty() and (active or is_current("festival")):
		return [_temporary_build.duplicate(true)]
	return Save.tower_builds()

func retry_festival(index: int) -> void:
	var w: World = _world()
	if not is_current("festival") or not _finished or not is_instance_valid(w) or w.net.is_client():
		return
	var retry_index: int = -1 if _build_index == -1 else index
	w.leave_training()
	await get_tree().process_frame
	start_activity("festival", "baphomet", retry_index)

func _local_transport(w: World) -> bool:
	return w.net.mode == "" or ((w.net.is_host() or w.net.is_client()) and w.net.multiplayer.multiplayer_peer is WebRTCMultiplayerPeer)

func start_activity(activity: String, chosen_boss := "baphomet", build_index := 0) -> bool:
	var w: World = _world()
	if not _pending_settlement.is_empty():
		_say("Thưởng lượt trước chưa ghi được vào save. Đang thử lưu lại trước khi bắt đầu lượt mới.")
		return false
	if not is_instance_valid(w) or w.running or pending or active or activity not in ["festival", "world_boss"] or not _local_transport(w) or w.net.is_client():
		_say("Chỉ chủ phòng ở thị trấn mới bắt đầu được hoạt động.")
		return false
	if RunSave.exists():
		_say("Hãy tiếp tục hoặc kết thúc lượt đang lưu trước; hoạt động không xóa lượt đó.")
		return false
	if SVVLocalCoop.active and not SVVLocalCoop.room_ready():
		_say("Chờ mọi người hoàn tất vào phòng trước khi chốt đội hình.")
		return false
	var builds: Array = Save.tower_builds()
	var offline: bool = w.net.mode == "" and not SVVLocalCoop.active
	# The existing LAN invitation protocol still requires each person's own
	# saved build. Instant matchmaking is for the entirely local route.
	var temporary: bool = offline and (build_index == -1 or builds.is_empty())
	if not temporary and (build_index < 0 or build_index >= builds.size() or not builds[build_index] is Dictionary or not GameData.CLASSES.has(str(builds[build_index].get("class", "")))):
		_say("Co-op Wi-Fi cần bộ trang bị đã lưu của chính bạn từ một lượt phiêu lưu.")
		return false
	var roster: Dictionary = {}
	if activity == "world_boss":
		if not BOSSES.has(chosen_boss) or not w.raid.supports(chosen_boss):
			_say("Boss hoặc bản đồ gốc chưa sẵn sàng.")
			return false
		roster = RaidPhases.resolve(chosen_boss)
		if not BossProfiles.valid(chosen_boss, GameData.RAIDS[chosen_boss]):
			_say("Bộ kỹ năng boss chưa khớp client. Chưa tiêu hao Bloody Branch.")
			return false
		if roster.is_empty():
			_say("Đội quái hộ vệ của boss chưa sẵn sàng. Chưa tiêu hao Bloody Branch.")
			return false
	var denial: String = _entry_denial(activity)
	if not denial.is_empty():
		_say(denial)
		return false
	var launch_class: String = _current_class(w) if temporary else str(builds[build_index].get("class", ""))
	var template: Dictionary = {}
	if temporary:
		template = _entry_template(launch_class)
		if template.is_empty():
			_say("Nghề này chưa có bộ trang bị mẫu. Hãy hoàn thành một lượt Phiêu lưu để lưu bộ trang bị rồi thử lại.")
			return false
	_clear_raid_phases()
	_raid_roster = roster
	_raid_terminal_detail.clear()
	_raid_end_reason = ""
	kind = activity
	boss_id = chosen_boss
	_temporary_build = template
	_quick_class = launch_class
	_build_index = -1 if temporary else build_index
	_build_signature = "" if temporary else var_to_str(builds[build_index])
	token = Rewards.new_token(-1, activity)
	_finished = false
	_aborted = false
	last_receipt = {}
	_last_native_result.clear()
	_guest_result_deadline_ms = 0
	_expected_peers = w.net.ready_peers().duplicate() if w.net.is_host() else []
	_expected_peers.sort()
	if _expected_peers.size() > 3:
		return false
	_humans = 1 + _expected_peers.size()
	# Keep the roster typed on both paths. A plain [] in a ternary has a
	# different element type from Array[String] in Godot.
	_activity_roster.clear()
	if offline:
		_activity_roster.assign(_match_roster(w.coop_classes, _quick_class, 3))
		if activity == "world_boss":
			_activity_roster.assign(_match_raid_roster(w.coop_classes, _quick_class, 3))
	_bots = _activity_roster.size() if offline else mini(w.coop_classes.size(), 4 - _humans)
	if offline and _bots != 3:
		_say("Chưa đủ nghề NPC hợp lệ để ghép tổ đội. Hãy thử lại.")
		return false
	if not _expected_peers.is_empty():
		pending = true
		_wait_left = 120.0
		w.net.ask_festival()
		_show_waiting()
		_say("Mỗi người chọn bộ trang bị của mình. Chủ phòng bắt đầu sau khi tất cả sẵn sàng.")
	else:
		_launch()
	return true

func _show_waiting() -> void:
	if is_instance_valid(_waiting_dialog):
		_waiting_dialog.queue_free()
	_waiting_dialog = AcceptDialog.new()
	_waiting_dialog.title = "Co-op · Chờ chọn bộ trang bị"
	_waiting_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	_waiting_dialog.get_ok_button().text = "Hủy"
	_waiting_dialog.confirmed.connect(cancel_pending)
	_waiting_dialog.canceled.connect(cancel_pending)
	var box := VBoxContainer.new()
	_waiting_dialog.add_child(box)
	_wait_label = Label.new()
	_wait_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wait_label.custom_minimum_size = Vector2(300, 96)
	box.add_child(_wait_label)
	_go_button = Button.new()
	_go_button.text = "Cả đội đã sẵn sàng · Bắt đầu"
	_go_button.disabled = true
	_go_button.custom_minimum_size = Vector2(300, 42)
	_go_button.pressed.connect(_launch)
	box.add_child(_go_button)
	get_tree().root.add_child(_waiting_dialog)
	_waiting_dialog.popup_centered(Vector2i(340, 220))

func cancel_pending() -> void:
	var w: World = _world()
	if pending and is_instance_valid(w) and w.net.is_host():
		w.net.cancel_tower()
	pending = false
	if is_instance_valid(_waiting_dialog):
		_waiting_dialog.hide()
	_say("Đã hủy chọn bộ trang bị; tiến trình được giữ nguyên.")

func reject_invitation() -> bool:
	return RunSave.exists() or active

func has_pending_reward() -> bool:
	return not _pending_settlement.is_empty()

func _process(delta: float) -> void:
	var w: World = _world()
	if _guest_result_deadline_ms > 0:
		if Time.get_ticks_msec() >= _guest_result_deadline_ms or not is_instance_valid(w) or not w.net.is_client() or not _raid_scope_matches(w):
			_guest_result_deadline_ms = 0
			if not _finished:
				_finished = true
				last_receipt = {"ok":false,"reason":"host_result_unconfirmed"}
				_show_receipt()
	if not is_instance_valid(w) or not w.running:
		_branch_pickups.clear()
		_branch_world_id = 0
	if not _pending_settlement.is_empty():
		_settlement_retry -= delta
		if _settlement_retry <= 0.0:
			_settlement_retry = 2.0
			retry_pending_reward()
	if pending:
		_wait_left -= delta
		if not is_instance_valid(w) or not w.net.is_host() or _wait_left <= 0.0:
			cancel_pending()
			return
		var current: Array = w.net.ready_peers().duplicate()
		current.sort()
		if current != _expected_peers:
			cancel_pending()
			_say("Đội hình đã thay đổi. Hãy mời cả đội chọn lại bộ trang bị.")
			return
		var lines: Array[String] = []
		for id in _expected_peers:
			var row: Dictionary = w.net.tower_party.get(id, {})
			var state: String = str(row.get("state", "asking"))
			lines.append("%s · %s" % [str(w.net.peers.get(id, {}).get("name", "Bạn chơi")), "Sẵn sàng" if state == "ready" else "Chưa chọn bộ trang bị"])
		if is_instance_valid(_wait_label):
			_wait_label.text = "\n".join(lines) + "\nCòn %d giây" % ceili(_wait_left)
		if is_instance_valid(_go_button):
			_go_button.disabled = not w.net.tower_ready()
	if not active or not is_instance_valid(w) or not w.running or kind != "world_boss":
		_hide_raid_banner()
	if not active or not is_instance_valid(w) or w.net.is_client():
		return
	if _launching:
		_load_left -= delta
		if _load_left <= 0.0:
			_launching = false
			active = false
			w.menus.close()
			_say("Không tải được hoạt động trong thời gian chờ. Hãy thử lại; chưa cấp thưởng.")
		return
	if get_tree().paused:
		return
	if not w.running:
		if kind == "world_boss" and not _finished and is_current("world_boss"):
			if _raid_end_reason.is_empty():
				_raid_end_reason = "native_run_stopped"
			finish_native_run(false)
		else:
			active = false
		return
	if kind == "world_boss":
		# Normal training does not tick a raid. This is a real raid with mortal
		# heroes, native mechanics and native snapshots, isolated from normal loot.
		w.raid.tick(minf(delta, 0.05))
		if is_instance_valid(w.raid.boss) and w.raid.state == "fight":
			_boss = w.raid.boss
			_boss.set_meta("svv_local_activity_boss", token)
			if _raid_phases != null:
				_raid_phases.step(w, minf(delta, 0.05))
				if _raid_phases.failed:
					_raid_end_reason = _raid_phases.failure_reason
					_say("Không tạo được đợt quái World Boss. Trận kết thúc, không cấp thưởng.")
					w._end_run(false)
					return
				_update_raid_banner(w, delta)
			_fight_left -= minf(delta, 0.05)
			if _fight_left <= 0.0:
				_raid_end_reason = "timeout"
				active = false
				_say("Hết 240 giây săn boss. Không nhận thưởng chiến thắng.")
				w._end_run(false)

func _launch() -> void:
	var w: World = _world()
	if not is_instance_valid(w) or w.running or RunSave.exists() or w.net.is_client():
		return
	if pending and not w.net.tower_ready():
		return
	var peers_now: Array = w.net.ready_peers().duplicate() if w.net.is_host() else []
	peers_now.sort()
	if peers_now != _expected_peers or not _same_build():
		cancel_pending()
		_say("Đội hình hoặc bộ trang bị đã thay đổi. Hãy chọn lại hoạt động.")
		return
	if is_instance_valid(_waiting_dialog):
		_waiting_dialog.hide()
	pending = false
	active = true
	_launching = true
	_load_left = 120.0
	_fight_left = 240.0
	_boss = null
	_show_activity_loading(w)

func _show_activity_loading(w: World) -> void:
	w.set_meta("svv_coop_activity", network_start_info())
	if kind == "festival":
		w.menus.show_loading(_start_festival, [str(GameData.FESTIVAL_STAGE.map)])
	else:
		w.menus.show_loading(_start_boss, [str(GameData.STAGES[GameData.TRAINING_STAGE].map), str(GameData.RAIDS[boss_id].arena)])

func _apply_bot_builds(w: World) -> void:
	var builds: Array = Save.tower_builds()
	for hero in w.heroes:
		if not is_instance_valid(hero) or not hero.input is HeroInput.BotHero:
			continue
		var selected: Dictionary = {}
		for build in builds:
			if build is Dictionary and str(build.get("class", "")) == str(hero.class_id):
				if selected.is_empty() or int(build.get("level", 0)) > int(selected.get("level", 0)):
					selected = build
				if kind != "world_boss":
					break
		# Raid companions without a saved class build get the same real,
		# isolated native starter template as the player, not a level-1 bot.
		if selected.is_empty() and kind == "world_boss":
			selected = _entry_template(str(hero.class_id))
		if not selected.is_empty():
			w._festival_hero(hero, selected.duplicate(true))

func _same_build() -> bool:
	if _build_index == -1:
		var w: World = _world()
		return is_instance_valid(w) and w.net.mode == "" and GameData.CLASSES.has(_quick_class) and not _temporary_build.is_empty() and str(_temporary_build.get("class", "")) == _quick_class
	var builds: Array = Save.tower_builds()
	return _build_index >= 0 and _build_index < builds.size() and var_to_str(builds[_build_index]) == _build_signature

func _start_festival() -> void:
	var w: World = _world()
	if not active or not is_instance_valid(w) or RunSave.exists() or not _same_build():
		active = false
		_launching = false
		return
	if not _charge_entry(w):
		return
	var original_party: Array[String] = []
	original_party.assign(w.coop_classes)
	if w.net.mode == "":
		w.coop_classes.assign(_activity_roster)
	w.start_festival(0 if _build_index == -1 else _build_index)
	w.coop_classes.assign(original_party)
	_launching = false
	_apply_bot_builds(w)
	_say("Emp · 60 giây · Phá càng nhiều Emperium càng tốt. Mỗi mục tiêu cho 10 điểm, tối đa 100 điểm/trận.")
	if is_instance_valid(w.festival):
		_emp_ready.call_deferred(w.festival)

func _emp_ready(fest: Node) -> void:
	var w: World = _world()
	if is_instance_valid(fest) and is_instance_valid(w) and is_current("festival") and fest.state == "prep":
		w.menus.show_festival_ready(fest)

func emp_rebirth(fest: Node) -> void:
	if not is_instance_valid(fest) or not is_current("festival") or fest.state != "fight":
		return
	fest.set_meta("svv_emp_rebirthing", true)
	Emp.telegraph(fest)
	fest._send(["svv_target", fest._spot])
	await get_tree().create_timer(0.9, false).timeout
	if is_instance_valid(fest) and is_current("festival") and fest.state == "fight" and float(fest.left) > 0.0:
		fest.set_meta("svv_emp_rebirthing", false)
		fest._rise()

func _start_boss() -> void:
	var w: World = _world()
	if not active or not is_instance_valid(w) or RunSave.exists() or not _same_build():
		active = false
		_launching = false
		return
	var builds: Array = Save.tower_builds()
	var build: Dictionary = _temporary_build.duplicate(true) if _build_index == -1 else {}
	if _build_index >= 0 and _build_index < builds.size():
		build = builds[_build_index].duplicate(true)
	if build.is_empty():
		active = false
		_launching = false
		return
	if not _charge_entry(w):
		return
	_begin_raid_scope(w)
	var party: Dictionary = w.net.tower_party.duplicate(true) if w.net.is_host() else {}
	for id in party:
		if w.net.peers.has(id):
			w.net.peers[id]["class"] = str(party[id].get("build", {}).get("class", "swordsman"))
			w.net.peers[id]["profile"] = party[id].get("profile", {})
	w.set_stage(GameData.TRAINING_STAGE)
	w.training = true
	w.festival_mode = true
	var original_party: Array[String] = []
	original_party.assign(w.coop_classes)
	if w.net.mode == "":
		w.coop_classes.assign(_activity_roster)
	w.start_run(str(build.get("class", "swordsman")))
	w.coop_classes.assign(original_party)
	_launching = false
	# Training prevents ordinary run progression/loot. Festival mode makes
	# heroes mortal; no immortal practice dummy shortcut is used for a victory.
	w.training = true
	w.festival_mode = true
	# Never bank normal adventure statistics from a local raid.
	w._stats_banked = true
	w.set_meta("svv_coop_activity", network_start_info())
	w._festival_hero(w.player, build)
	for id in party:
		var hero: Variant = w.net.peers.get(id, {}).get("hero")
		if is_instance_valid(hero):
			w._festival_hero(hero, party[id].get("build", {}).duplicate(true))
	_apply_bot_builds(w)
	w.net.tower_party.clear()
	w.morroc.reset()
	w.stagger.clear()
	w.quest.skip()
	w.raid.mvp = boss_id
	w.raid.data = (GameData.RAIDS[boss_id] as Dictionary).duplicate(true)
	BossProfiles.configure(boss_id, w.raid.data)
	w.raid.color = w.raid.data.color
	w.raid._enter()
	_say("World Boss · 3 giai đoạn · 240 giây · Hạ đệ để phá khiên.")

func network_start_info() -> Dictionary:
	if not active:
		return {}
	return {"kind": kind, "token": token, "boss": boss_id, "humans": _humans, "bots": _bots}

func client_started(info: Dictionary) -> void:
	var marker: Variant = info.get("svv_activity", {})
	var w: World = _world()
	if not is_instance_valid(w) or not w.net.is_client() or not marker is Dictionary or not valid_marker(marker):
		return
	# A replayed native start must not reopen an already settled token.
	if str(marker.token) == token and str(marker.kind) == kind:
		return
	_clear_raid_phases()
	_guest_result_deadline_ms = 0
	last_receipt = {}
	_last_native_result.clear()
	kind = str(marker.kind)
	token = str(marker.token)
	boss_id = str(marker.boss)
	_humans = int(marker.humans)
	_bots = int(marker.bots)
	active = true
	_finished = false
	_aborted = false
	w.set_meta("svv_coop_activity", marker.duplicate(true))
	if kind == "world_boss":
		_begin_raid_scope(w)
		w._stats_banked = true
		var mine: Dictionary = w.net.festival_pick()
		if not mine.is_empty():
			w._festival_hero(w.player, mine)

static func valid_marker(marker: Dictionary) -> bool:
	if marker.size() != 5 or not marker.get("token") is String or not marker.get("kind") is String or not marker.get("boss") is String:
		return false
	var raw_humans: Variant = marker.get("humans")
	var raw_bots: Variant = marker.get("bots")
	if not (raw_humans is int or raw_humans is float) or not (raw_bots is int or raw_bots is float):
		return false
	if not is_finite(float(raw_humans)) or not is_finite(float(raw_bots)) or float(raw_humans) != floorf(float(raw_humans)) or float(raw_bots) != floorf(float(raw_bots)):
		return false
	if float(raw_humans) < 1.0 or float(raw_humans) > 4.0 or float(raw_bots) < 0.0 or float(raw_bots) > 3.0:
		return false
	var id: String = str(marker.get("token", ""))
	if id.length() != 32:
		return false
	for byte in id.to_ascii_buffer():
		if not (byte >= 48 and byte <= 57) and not (byte >= 97 and byte <= 102):
			return false
	var activity: String = str(marker.get("kind", ""))
	var humans: int = int(marker.get("humans", 0))
	var bots: int = int(marker.get("bots", -1))
	return id.length() == 32 and id.is_valid_hex_number() and activity in ["festival", "world_boss"] \
		and humans >= 1 and humans <= 4 and bots >= 0 and humans + bots <= 4 \
		and (activity != "world_boss" or BOSSES.has(str(marker.get("boss", ""))))

func is_current(activity: String) -> bool:
	var w: World = _world()
	if activity == "world_boss":
		return kind == activity and _raid_scope_matches(w)
	return kind == activity and not token.is_empty() and is_instance_valid(w) \
		and w.training and w.festival_mode \
		and str((w.get_meta("svv_coop_activity", {}) as Dictionary).get("token", "")) == token

func scale_emperium(enemy: Enemy) -> void:
	var w: World = _world()
	if not active or kind != "festival" or not is_instance_valid(w) or w.net.is_client() or not is_instance_valid(enemy):
		return
	if str(enemy.get_meta("svv_party_hp_scaled", "")) == token:
		return
	var factor: float = weighted_hp_factor(_party_summaries(w), float(GameData.COOP_HP.mvp))
	enemy.set_meta("svv_party_hp_scaled", token)
	enemy.set_meta("svv_party_hp_factor", factor)
	enemy.max_hp *= factor
	enemy.hp = enemy.max_hp

static func weighted_party_strength(members: Array) -> float:
	if members.is_empty():
		return 1.0
	# A malformed summary fails toward full party strength, not a free HP cut.
	if members.size() > 4:
		return 4.0
	var human_levels := 0.0
	var humans := 0
	for member in members:
		if not member is Dictionary or not member.get("bot") is bool:
			return float(members.size())
		var level: Variant = member.get("level")
		if not (level is int or level is float) or not is_finite(float(level)) or float(level) < 1.0:
			return float(members.size())
		if not bool(member.bot):
			humans += 1
			human_levels += float(level)
	if humans == 0:
		return float(members.size())
	var mean_human_level: float = human_levels / float(humans)
	var strength: float = float(humans)
	for member in members:
		if bool(member.bot):
			strength += clampf(float(member.level) / mean_human_level, 0.25, 1.0)
	return clampf(strength, 1.0, 4.0)

static func weighted_hp_factor(members: Array, per_extra: float = 1.1) -> float:
	return 1.0 + per_extra * maxf(0.0, weighted_party_strength(members) - 1.0)

func _party_summaries(w: World) -> Array:
	var members: Array = []
	for hero in w.heroes:
		if is_instance_valid(hero):
			members.append({"bot": hero.input is HeroInput.BotHero, "level": hero.level})
	return members

func effective_party_strength(w: World) -> float:
	return weighted_party_strength(_party_summaries(w))

func finish_festival(_res: Dictionary) -> void:
	var w: World = _world()
	if not active or kind != "festival" or _finished or not is_instance_valid(w) or w.net.is_client():
		return
	var native: Node = w.festival
	if not is_instance_valid(native) or str(native.get("state")) != "done":
		return
	var result := {"completed": true, "seconds": float(GameData.FESTIVAL_TIME), "checks": int(native.get("checks")), "damage": float(native.call("score")), "humans": _humans, "bots": _bots}
	_finish(result)

func intercept_kill(enemy: Enemy) -> bool:
	var w: World = _world()
	if not is_current("world_boss"):
		return false
	if not is_instance_valid(w) or w.net.is_client() or not is_instance_valid(enemy):
		return false
	# This hook executes only after native combat reduced HP to zero and before
	# native loot/achievement branches. It handles raid adds without extra loot.
	# The native damage caller may have computed a kill before Enemy.hurt
	# clamps damage at a phase boundary. Never let a live boss fall through
	# to ordinary _kill after its shield preserved positive HP.
	if enemy == w.raid.boss and enemy.hp > 0.0:
		return true
	if enemy.dead or enemy.hp > 0.0:
		return false
	if enemy.has_meta("killed"):
		return true
	if enemy == w.raid.boss and (_raid_phases == null or not _raid_phases.rules.can_finish()):
		# Unexpected lethal path bypassing the native HP gate is not a win.
		_raid_end_reason = "lethal_before_final_phase"
		w._end_run(false)
		return true
	if _raid_phases != null:
		_raid_phases.killed(enemy)
	enemy.set_meta("killed", true)
	w.enemies.erase(enemy)
	w._grid_fresh = false
	w._clear_marks(enemy)
	enemy.die()
	if _finished or not active or enemy != w.raid.boss or w.raid.state != "fight" or str(enemy.get_meta("svv_local_activity_boss", "")) != token:
		return true
	w.raid.state = "won"
	w.raid._clear_mechanics()
	w.raid._net(["won"])
	var alive: bool = is_instance_valid(w.player) and w.player.hp > 0.0 and not w.player.downed
	var result := {"victory": true, "native_death": true, "boss_id": boss_id, "boss_hp": float(enemy.hp), "player_alive": alive, "humans": _humans, "bots": _bots}
	_finish(result)
	w._end_run(true)
	return true

func boss_spawned(enemy: Enemy) -> void:
	var w: World = _world()
	if not active or kind != "world_boss" or not is_instance_valid(w) or w.net.is_client() or not is_instance_valid(enemy) or enemy != w.raid.boss:
		return
	_boss = enemy
	enemy.set_meta("svv_local_activity_boss", token)
	if str(enemy.get_meta("svv_party_hp_scaled", "")) == token:
		return
	# spawn_enemy already applies the original full-member party multiplier.
	# Replace that factor once, before the first hit; retain native raid HP,
	# gear, damage and mechanics instead of multiplying the party bonus twice.
	var native_factor: float = GameData.coop_hp(w.heroes.size(), "mvp")
	# Keep native mechanics/damage, but give a raid boss enough health to
	# survive its opening mechanics rather than dying to a single burst.
	var desired_factor: float = weighted_hp_factor(_party_summaries(w), float(GameData.COOP_HP.mvp)) * WORLD_BOSS_HEALTH_MULTIPLIER
	enemy.set_meta("svv_party_hp_scaled", token)
	enemy.set_meta("svv_party_hp_factor", desired_factor)
	enemy.set_meta("svv_raid_health_multiplier", WORLD_BOSS_HEALTH_MULTIPLIER)
	enemy.max_hp = maxf(1.0, enemy.max_hp * desired_factor / native_factor)
	enemy.hp = enemy.max_hp
	_raid_phases = RaidPhases.new()
	if not _raid_phases.begin(enemy, token, _raid_roster):
		_raid_phases.failed = true
	_raid_notice = ""
	_raid_notice_clock = 1.0

func finish_native_run(victory: bool) -> bool:
	var w: World = _world()
	if not is_current("world_boss") or not is_instance_valid(w):
		return false
	if _raid_ended:
		return true
	_raid_ended = true
	var await_personal_result: bool = w.net.is_client() and active and victory and not _finished
	if await_personal_result:
		_guest_result_deadline_ms = Time.get_ticks_msec() + GUEST_RESULT_GRACE_MS
	# Native completion alone is insufficient: the local final-phase death
	# callback must have supplied verified proof before a victory is accepted.
	victory = victory and _finished and bool(_last_native_result.get("victory", false))
	if _raid_end_reason.is_empty():
		_raid_end_reason = "verified_victory" if victory else ("player_defeated" if is_instance_valid(w.player) and w.player.hp <= 0.0 else "native_end")
	_raid_terminal_detail = raid_diagnostic(w)
	# Do not invoke ordinary adventure banking, bag sale, daily-first-run bonus,
	# build creation or achievement checks for this separate raid activity.
	if w.net.is_host():
		w.net.send_end(victory)
	elif w.net.is_client():
		w.net._in_run = false
		w.net._pause_banner(false)
	w._stats_banked = true
	w.running = false
	w.get_tree().paused = false
	w._stop_song()
	w.raid._clear_mechanics()
	_clear_raid_phases()
	w.menus.close()
	active = false
	if await_personal_result:
		_say("Đã kết thúc trận. Đang xác nhận phần thưởng riêng từ chủ phòng.")
	elif not victory and not _finished:
		_finished = true
		last_receipt = {"ok": false, "reason": "defeat_or_timeout"}
		_show_receipt()
	elif _finished:
		_open_receipt.call_deferred(token)
	return true

func host_gone() -> bool:
	var w: World = _world()
	if not is_instance_valid(w) or not w.net.is_client() or kind not in ["festival", "world_boss"] or not is_current(kind):
		return false
	# This hook is invoked only by native connection loss, never by an RPC.
	# There is no migration or adventure banking for a terminated local activity.
	w.net._teardown()
	w.net.roster_changed.emit()
	w.running = false
	w.get_tree().paused = false
	w._stop_song()
	if kind == "world_boss":
		_raid_ended = true
		_raid_end_reason = "host_disconnected"
		_raid_terminal_detail = raid_diagnostic(w)
	w.raid._clear_mechanics()
	_clear_raid_phases()
	w.menus.close()
	active = false
	pending = false
	_launching = false
	_aborted = true
	_guest_result_deadline_ms = 0
	if is_instance_valid(_waiting_dialog):
		_waiting_dialog.hide()
	if not _finished:
		_finished = true
		last_receipt = {"ok": false, "reason": "host_disconnected"}
	# An already confirmed settlement (including a pending disk retry) remains
	# intact. Losing the connection does not mint another result or roll it back.
	_show_receipt()
	_open_receipt.call_deferred(token)
	return true

func _finish(result: Dictionary) -> void:
	if _finished:
		return
	_finished = true
	active = false
	var w: World = _world()
	if w.net.is_host():
		for id in _expected_peers:
			if not w.net.peers.has(id):
				continue
			var personal: Dictionary = result.duplicate(true)
			if kind == "world_boss":
				var hero: Variant = w.net.peers[id].get("hero")
				personal["player_alive"] = is_instance_valid(hero) and hero.hp > 0.0 and not hero.downed
			_receive_result.rpc_id(int(id), token, kind, personal)
	_settle(result)

@rpc("authority", "call_remote", "reliable")
func _receive_result(result_token: String, activity: String, result: Dictionary) -> void:
	var w: World = _world()
	var within_end_window: bool = activity == "world_boss" and _guest_result_deadline_ms > Time.get_ticks_msec() and _raid_scope_matches(w)
	if not is_instance_valid(w) or not w.net.is_client() or multiplayer.get_remote_sender_id() != 1 \
		or not (active or within_end_window) or _finished or result_token != token or activity != kind \
		or int(result.get("humans", 0)) != _humans or int(result.get("bots", -1)) != _bots:
		return
	if activity == "world_boss" and (result.get("boss_id") != boss_id or result.get("victory") != true or result.get("native_death") != true):
		return
	_guest_result_deadline_ms = 0
	_finished = true
	active = false
	_settle(result)

func _settle(result: Dictionary) -> void:
	_last_native_result = result.duplicate(true)
	last_receipt = Rewards.settle(Save, kind, token, result)
	if not bool(last_receipt.get("ok", false)) and str(last_receipt.get("reason", "")) in ["save_failed", "save_not_ready", "import_in_progress"]:
		_pending_settlement = {"activity": kind, "token": token, "result": result.duplicate(true)}
		_settlement_retry = 2.0
	_show_receipt()
	var notice: Dictionary = result.duplicate(true)
	notice["activity"] = kind
	notice["receipt"] = last_receipt.duplicate(true)
	finished.emit(notice)

func retry_pending_reward() -> void:
	if _pending_settlement.is_empty():
		return
	last_receipt = Rewards.settle(Save, str(_pending_settlement.activity), str(_pending_settlement.token), _pending_settlement.result)
	var reason: String = str(last_receipt.get("reason", ""))
	if bool(last_receipt.get("ok", false)) or reason not in ["save_failed", "save_not_ready", "import_in_progress"]:
		_pending_settlement.clear()
		_show_receipt()

func _show_receipt() -> void:
	if bool(last_receipt.get("ok", false)):
		var reward: Dictionary = last_receipt.get("reward", {})
		var materials: Dictionary = reward.get("materials", {})
		var parts: Array[String] = ["+%d Zeny" % int(reward.get("zeny", 0))]
		if int(reward.get("emp_points", 0)) > 0:
			parts.append("+%d điểm Emp" % int(reward.emp_points))
		if reward.has("chest"):
			var chest_names := {"ore": "Nguyên liệu", "refined": "Tinh luyện", "mvp": "MVP hiếm"}
			parts.append("Rương World Boss đã mở: " + str(chest_names.get(reward.chest, "Nguyên liệu")))
		for id in materials:
			var names := {"oridecon": "Orídecon", "elunium": "Elunium", "enriched_oridecon": "Orídecon tinh luyện", "enriched_elunium": "Elunium tinh luyện"}
			parts.append("+%d %s" % [int(materials[id]), str(names.get(id, id))])
		var heading := "Thưởng offline đã lưu"
		if kind == "festival":
			heading = "Hết 60 giây · Phá %d Emperium\nĐiểm: %d · Sát thương: %.0f\nCòn %d/3 lượt hôm nay\nThưởng đã lưu" % [int(_last_native_result.get("checks", 0)), int(reward.get("emp_points", 0)), float(_last_native_result.get("damage", 0.0)), int(entry_balance().emp)]
		_say(heading + "\n" + "\n".join(parts))
	else:
		var reason: String = str(last_receipt.get("reason", ""))
		var friendly := {
			"daily_cap": "Đã nhận đủ 5 lượt thưởng của hoạt động này hôm nay (UTC). Lượt mới của chủ phòng sẽ bị chặn.",
			"already_settled": "Thưởng trận này đã được ghi trước đó; không nhận thêm lần nữa.",
			"incomplete_native_result": "Chưa đạt điều kiện nhận thưởng: Emp cần hết 60 giây và phá ít nhất 1 mục tiêu; săn boss cần thắng và nhân vật còn sống.",
			"defeat_or_timeout": "Chưa thắng trận hoặc đã hết giờ. Không nhận thưởng chiến thắng; bộ trang bị được giữ nguyên.",
			"host_result_unconfirmed": "Chưa nhận được kết quả hợp lệ từ chủ phòng. Không cấp thưởng khi chưa xác minh chiến thắng; bộ trang bị được giữ nguyên.",
			"host_disconnected": "Chủ phòng đã ngắt kết nối. Hoạt động kết thúc, không cấp thưởng khi chưa xác nhận kết quả. Build của bạn được giữ nguyên.",
			"save_failed": "Chưa lưu được thưởng. Đang thử ghi lại; hãy giữ game mở.",
			"save_not_ready": "Save chưa sẵn sàng. Đang thử ghi thưởng lại; hãy giữ game mở.",
			"import_in_progress": "Đang xử lý save. Thưởng sẽ được thử ghi lại khi hoàn tất.",
		}
		_say("Chưa cấp thưởng offline\n" + str(friendly.get(reason, "Không xác nhận được thưởng (" + reason + ").")))
	if kind == "festival":
		var expected: String = token
		get_tree().create_timer(2.0, true).timeout.connect(func(): _open_receipt(expected))
	else:
		_open_receipt.call_deferred(token)

func _open_receipt(expected_token: String) -> void:
	if expected_token != token or token.is_empty():
		return
	if not is_instance_valid(_receipt_dialog):
		_receipt_dialog = AcceptDialog.new()
		_receipt_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
		_receipt_dialog.confirmed.connect(_receipt_closed)
		_receipt_dialog.canceled.connect(_receipt_closed)
		get_tree().root.add_child(_receipt_dialog)
	_receipt_dialog.title = "Emp · Kết quả offline" if kind == "festival" else "World Boss · Kết quả offline"
	_receipt_dialog.dialog_text = last_summary
	_receipt_dialog.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_receipt_dialog.get_ok_button().text = "Đã hiểu" if kind == "festival" and not _aborted else "Về Prontera"
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var width: int = maxi(220, mini(460, int(viewport_size.x) - 24))
	_receipt_dialog.get_label().custom_minimum_size.x = width - 40
	_receipt_dialog.popup_centered(Vector2i(width, mini(340, maxi(180, int(viewport_size.y) - 32))))
	_receipt_dialog.get_ok_button().grab_focus.call_deferred()

func _receipt_closed() -> void:
	if is_instance_valid(_receipt_dialog):
		_receipt_dialog.hide()
	var w: World = _world()
	if (kind == "world_boss" or _aborted) and is_current(kind) and is_instance_valid(w) and not w.running:
		var cid: String = str(w.player.class_id) if is_instance_valid(w.player) else _current_class(w)
		w.menus.close()
		w.enter_town(cid)
		if kind == "world_boss":
			_end_raid_scope(w)

func _hide_raid_banner() -> void:
	if is_instance_valid(_raid_banner):
		_raid_banner.hide()

func _clear_raid_phases() -> void:
	if _raid_phases != null:
		_raid_phases.clear()
	_raid_phases = null
	_raid_notice = ""
	_raid_notice_clock = 0.0
	_hide_raid_banner()

func _display_raid_notice(message: String) -> void:
	if not is_instance_valid(_raid_layer):
		_raid_layer = CanvasLayer.new()
		_raid_layer.layer = 90
		add_child(_raid_layer)
		_raid_banner = PanelContainer.new()
		_raid_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var skin := StyleBoxFlat.new()
		skin.bg_color = Color(0.09, 0.12, 0.20, 0.90)
		skin.border_color = Color("d7a64e")
		skin.set_border_width_all(2)
		skin.set_corner_radius_all(8)
		skin.set_content_margin_all(8)
		_raid_banner.add_theme_stylebox_override("panel", skin)
		_raid_layer.add_child(_raid_banner)
		_raid_label = Label.new()
		_raid_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_raid_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_raid_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_raid_label.add_theme_font_size_override("font_size", 16)
		_raid_label.add_theme_color_override("font_color", Color("ffe4a0"))
		_raid_banner.add_child(_raid_label)
	var screen: Vector2 = get_viewport().get_visible_rect().size
	var width: float = minf(420.0, maxf(180.0, screen.x - 24.0))
	_raid_label.custom_minimum_size.x = width - 16.0
	_raid_label.text = message
	_raid_banner.custom_minimum_size.x = width
	_raid_banner.size = Vector2(width, 0.0)
	_raid_banner.reset_size()
	var height: float = maxf(48.0, _raid_banner.get_combined_minimum_size().y)
	# Keep native boss HP, cast announcements and the boss itself visible.
	# The objective strip sits above the bottom skill controls instead.
	var bottom_gap: float = maxf(90.0, screen.y * 0.11)
	_raid_banner.position = Vector2((screen.x - width) * 0.5, maxf(94.0, screen.y - bottom_gap - height))
	_raid_banner.show()

func _update_raid_banner(w: World, delta: float) -> void:
	_raid_notice_clock += delta
	if _raid_notice_clock < 0.25:
		return
	_raid_notice_clock = 0.0
	var phase_rules = _raid_phases.rules
	var objective := "Giao chiến"
	if phase_rules.state in ["warning", "spawning"]:
		objective = "Dựng khiên · Gọi đệ: %ds" % ceili(phase_rules.warning_left)
	elif phase_rules.state == "shield":
		objective = "Phá khiên · Còn %d hộ vệ" % phase_rules.remaining
	elif phase_rules.phase == 3:
		objective = "Cuồng nộ · %d viện binh" % phase_rules.remaining
	var message: String = "%d/3 · %ds · %s\n%s" % [phase_rules.phase, ceili(_fight_left), objective, BossProfiles.hint(boss_id, w.raid)]
	_display_raid_notice(message)
	if message != _raid_notice and w.net.is_host():
		for id in _expected_peers:
			if w.net.peers.has(id):
				_receive_raid_notice.rpc_id(int(id), token, message)
	_raid_notice = message

@rpc("authority", "call_remote", "reliable")
func _receive_raid_notice(battle_token: String, message: String) -> void:
	var w: World = _world()
	if not is_instance_valid(w) or not w.net.is_client() or multiplayer.get_remote_sender_id() != 1 or not active or kind != "world_boss" or token != battle_token or not w.running or message.length() > 240:
		return
	_display_raid_notice(message)

# A dedicated session marker survives native training/festival flag changes.
# It is created only after admission or an authenticated guest start and
# removed on return to town. It is not a save field.
func _begin_raid_scope(w: World) -> void:
	_raid_scope_world_id = w.get_instance_id()
	_raid_scope_token = token
	_raid_ended = false
	_raid_end_reason = ""
	_raid_terminal_detail.clear()

func _raid_scope_matches(w: World) -> bool:
	return is_instance_valid(w) and not token.is_empty() and _raid_scope_token == token and _raid_scope_world_id == w.get_instance_id()

func _end_raid_scope(w: World) -> void:
	if not _raid_scope_matches(w):
		return
	_raid_scope_token = ""
	_raid_scope_world_id = 0
	_guest_result_deadline_ms = 0
	if w.has_meta("svv_coop_activity"):
		w.remove_meta("svv_coop_activity")

func suppress_native_raid_stats() -> bool:
	var w: World = _world()
	return kind == "world_boss" and _raid_scope_matches(w) and (w.running or _launching or not _raid_ended)

# Numeric/scoped diagnostics only; never log account, profile or raw native code.
func raid_diagnostic(w: World) -> Dictionary:
	var detail := {"reason": _raid_end_reason, "running": false, "phase": 0, "spawned": 0, "defeated": 0, "state": "", "training": false, "festival": false, "boss_hp": -1.0, "boss_max_hp": -1.0, "player_hp": -1.0, "player_downed": false, "time_left": _fight_left}
	if not is_instance_valid(w):
		return detail
	detail.running = w.running
	detail.state = str(w.raid.state)
	detail.training = w.training
	detail.festival = w.festival_mode
	if is_instance_valid(w.raid.boss):
		detail.boss_hp = float(w.raid.boss.hp)
		detail.boss_max_hp = float(w.raid.boss.max_hp)
	if is_instance_valid(w.player):
		detail.player_hp = float(w.player.hp)
		detail.player_downed = w.player.downed
	if _raid_phases != null:
		detail.phase = _raid_phases.rules.phase
		detail.spawned = _raid_phases.total_spawned
		detail.defeated = _raid_phases.total_defeated
		detail["phase_state"] = _raid_phases.rules.state
		detail["adapter_failure"] = _raid_phases.failure_reason
	return detail
