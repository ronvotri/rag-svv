extends Node
## Optional native updater. Offline play/LAN and native Save remain independent.
const Manifest = preload("res://addons/svv_offline/client_update_manifest.gd")
const Android = preload("res://addons/svv_offline/client_update_android.gd")
const Delta = preload("res://addons/svv_offline/client_update_delta.gd")
const CONFIG := "res://addons/svv_offline/client-updates.json"
const PUBLIC := "res://addons/svv_offline/client-update-public.pem"
## Exists only when the player opted into test builds. Not part of Save.
const TEST_FLAG := "user://svv-update-test-channel"
var config: Dictionary = {}
var release: Dictionary = {}
var envelope := PackedByteArray()
var platform := ""
var state := "idle"
var note := "Chơi offline vẫn hoạt động khi không có mạng."
var request: HTTPRequest
var dialog: AcceptDialog
var status: Label
var action: Button
var check_button: Button
var rollback_button: Button
var channel_button: CheckButton
var downloaded := ""
var tick := 0.0
var boot_confirmed := false
var notice_pending := false
var delta: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	platform = "android" if OS.has_feature("android") else ("windows" if OS.has_feature("windows") else "")
	if platform.is_empty() or OS.has_feature("web"):
		set_process(false)
		return
	var file := FileAccess.open(CONFIG, FileAccess.READ)
	if file != null:
		var data: Variant = JSON.parse_string(file.get_as_text())
		if data is Dictionary:
			config = data
	request = HTTPRequest.new()
	request.timeout = 30.0
	request.body_size_limit = Manifest.MAX_ENVELOPE
	request.request_completed.connect(_response)
	add_child(request)
	delta = Delta.new()
	add_child(delta)
	# Only transport failures get two delayed retries per session.
	get_tree().create_timer(12.0, true).timeout.connect(func():
		if state == "idle":
			check(false)
	)

var retry_at_ms := 0
var retries_left := 2

func _retry_feed() -> void:
	if retries_left > 0:
		retry_at_ms = Time.get_ticks_msec() + (45000 if retries_left == 2 else 180000)
		retries_left -= 1

func _safe() -> bool:
	var w := _world()
	var coop := get_node_or_null("/root/SVVLocalCoop")
	var activities := get_node_or_null("/root/SVVCoopActivities")
	return is_instance_valid(w) and w.get("running") == false and coop != null and activities != null and coop.get("active") == false and activities.get("pending") == false and activities.get("active") == false and not bool(activities.call("has_pending_reward"))

func _world() -> Node:
	var assistant := get_node_or_null("/root/SVVAssistant")
	return assistant.call("_world") as Node if assistant != null else null

func _flush_save() -> bool:
	var save := get_node_or_null("/root/Save")
	if save == null:
		return false
	save.call("flush")
	return save.get("_dirty") == false

func _process(delta: float) -> void:
	if not boot_confirmed:
		_confirm_boot()
	tick += delta
	if tick >= 0.5:
		tick = 0.0
		if retry_at_ms > 0 and Time.get_ticks_msec() >= retry_at_ms and state == "idle":
			check(false)
		if notice_pending and state == "available" and _safe():
			notice_pending = false
			open_menu()
		_refresh()

func _confirm_boot() -> void:
	var token := OS.get_environment("SVV_UPDATE_BOOT_TOKEN")
	if platform != "windows" or token.length() != 32 or not token.is_valid_hex_number():
		boot_confirmed = true
		return
	var w := _world()
	if not is_instance_valid(w) or not w.is_node_ready():
		return
	var file := FileAccess.open(OS.get_executable_path().get_base_dir().path_join("boot-" + token + ".ok"), FileAccess.WRITE)
	if file != null:
		file.store_string("ready")
		boot_confirmed = true

func _root() -> String:
	var path := OS.get_environment("SVV_UPDATE_ROOT")
	if path.is_empty() or not FileAccess.file_exists(path.path_join("VotriValley.exe")) or not FileAccess.file_exists(path.path_join("svv-client.json")):
		return ""
	return path

func _directory() -> String:
	return Android.directory() if platform == "android" else ProjectSettings.globalize_path("user://client-updates")

func native_ui_supported() -> bool:
	return not OS.has_feature("web") and platform in ["android", "windows"]

# Retire only the publisher updater row inside native Options. Keep unrelated controls.
func _legacy_caption(raw: String, names: Array) -> bool:
	return raw.strip_edges() in names or tr(raw).strip_edges() in names

func _legacy_text(node: Node) -> String:
	if node is RichTextLabel:
		return node.get_parsed_text()
	if node is Label or node is Button:
		return str(node.get("text"))
	return ""

func clean_legacy_options(scope: Node) -> bool:
	if not native_ui_supported() or not is_instance_valid(scope):
		return false
	var headings := ["Updates", "Actualizaciones", "Cập nhật"]
	var labels := ["Check for updates", "Check for Updates", "Buscar actualizaciones", "Comprobar actualizaciones", "Kiểm tra cập nhật", "Kiểm tra bản cập nhật"]
	var messages := ["Bản game này không hỗ trợ cập nhật tự động.", "This game does not support automatic updates.", "This version does not support automatic updates.", "Esta versión no admite actualizaciones automáticas."]
	var retired := false
	for node in scope.find_children("*", "Button", true, false):
		var button := node as Button
		if button.name == "SVVOptionsUpdate" or not button.is_visible_in_tree() or not _legacy_caption(button.text, labels):
			continue
		var card: Control = null
		var ancestor: Node = button.get_parent()
		while ancestor != null and ancestor != scope:
			if ancestor is Control:
				if ancestor.find_children("*", "BaseButton", true, false).size() != 1 or not ancestor.find_children("*", "Slider", true, false).is_empty():
					break
				for child in ancestor.find_children("*", "Control", true, false):
					var raw := _legacy_text(child).strip_edges()
					if _legacy_caption(raw, messages) or raw.begins_with("Version ") or raw.begins_with("Phiên bản ") or raw.begins_with("Versión ") or raw.begins_with("Version:"):
						card = ancestor as Control
			ancestor = ancestor.get_parent()
		for connection in button.pressed.get_connections():
			var callback: Callable = connection["callable"]
			if button.pressed.is_connected(callback):
				button.pressed.disconnect(callback)
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
		button.hide()
		if is_instance_valid(card):
			card.hide()
		retired = true
	if retired:
		for node in scope.find_children("*", "Control", true, false):
			if node is Label or node is RichTextLabel:
				var raw := _legacy_text(node)
				if _legacy_caption(raw, headings) or _legacy_caption(raw, messages):
					node.hide()
	return retired

func open_menu() -> void:
	if not native_ui_supported():
		return
	notice_pending = false
	if not is_instance_valid(dialog):
		dialog = AcceptDialog.new()
		dialog.title = "Cập nhật Ragnarok QVTD"
		dialog.get_ok_button().text = "Đóng"
		add_child(dialog)
		var col := VBoxContainer.new()
		col.custom_minimum_size.x = 300
		dialog.add_child(col)
		status = Label.new()
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(status)
		check_button = Button.new()
		check_button.text = "Kiểm tra bản mới"
		check_button.custom_minimum_size.y = 44
		check_button.pressed.connect(func(): check(true))
		col.add_child(check_button)
		action = Button.new()
		action.custom_minimum_size.y = 44
		action.pressed.connect(_action)
		col.add_child(action)
		channel_button = CheckButton.new()
		channel_button.text = "Nhận bản beta (tự nguyện)"
		channel_button.custom_minimum_size.y = 44
		channel_button.button_pressed = FileAccess.file_exists(TEST_FLAG)
		channel_button.toggled.connect(_set_test_channel)
		col.add_child(channel_button)
		var downloads := LinkButton.new()
		downloads.text = "Trang tải bản mới (GitHub)"
		downloads.custom_minimum_size.y = 30
		downloads.pressed.connect(func(): OS.shell_open("https://github.com/ronvotri/rag-svv/releases"))
		col.add_child(downloads)
		rollback_button = Button.new()
		rollback_button.text = "Quay về bản PC trước"
		rollback_button.custom_minimum_size.y = 44
		rollback_button.pressed.connect(_rollback)
		col.add_child(rollback_button)
	var screen := get_viewport().get_visible_rect().size
	dialog.popup_centered(Vector2i(mini(480, int(screen.x - 24)), mini(350, int(screen.y - 24))))
	_refresh()
	if state == "idle":
		check(true)
	check_button.grab_focus.call_deferred()

func _refresh() -> void:
	if not is_instance_valid(dialog) or not dialog.visible:
		return
	status.text = "Đang dùng: %s\nKênh: %s\n%s" % [str(config.get("version", "bản cục bộ")), "Beta" if FileAccess.file_exists(TEST_FLAG) else "Ổn định", note]
	if state == "downloading":
		status.text += "\nĐã tải: %d / %d MB" % [request.get_downloaded_bytes() / 1048576, int(release.get("size", 0)) / 1048576]
	elif state == "patching":
		status.text += "\nĐã ghép: %d / %d MB (tải mới %d MB)" % [delta.progress / 1048576, int(release.get("size", 0)) / 1048576, delta.fetched / 1048576]
	check_button.disabled = state in ["checking", "downloading", "patching"]
	channel_button.disabled = state in ["checking", "downloading", "patching"]
	action.visible = state in ["available", "downloaded"]
	action.text = ("Cài bản mới" if platform == "android" else "Cập nhật và mở lại") if state == "downloaded" else "Tải bản %s" % str(release.get("version", "mới"))
	action.disabled = not _safe() or (platform == "windows" and _root().is_empty())
	rollback_button.visible = platform == "windows" and not _root().is_empty() and FileAccess.file_exists(_root().path_join("previous.json"))
	rollback_button.disabled = not _safe() or state in ["checking", "downloading", "patching"]

func check(manual: bool = true) -> void:
	if state in ["checking", "downloading", "patching"]:
		return
	if request == null:
		note = "Không thể khởi tạo trình cập nhật. Có thể tải bản mới từ GitHub."
		_refresh()
		return
	var feeds := "test_manifests" if FileAccess.file_exists(TEST_FLAG) else "manifests"
	var url: Variant = config.get(feeds, {}).get(platform)
	if not Manifest.https(url):
		note = "Chưa có địa chỉ phát hành đã duyệt."
		_refresh()
		return
	retry_at_ms = 0
	state = "checking"
	note = "Đang kiểm tra bản mới…"
	request.download_file = ""
	request.body_size_limit = Manifest.MAX_ENVELOPE
	request.timeout = 30.0
	var fresh_url := str(url)
	if fresh_url.begins_with("https://github.com/ronvotri/rag-svv/releases/"):
		fresh_url += ("&" if "?" in fresh_url else "?") + "svv_check=" + str(Time.get_ticks_msec())
	if request.request(fresh_url, ["Cache-Control: no-cache"]) != OK:
		state = "idle"
		_retry_feed()
		note = "Chưa kết nối được. Bạn vẫn chơi bản hiện tại bình thường."
	if manual:
		_refresh()

func _response(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
	if state == "checking":
		state = "idle"
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			if result != HTTPRequest.RESULT_SUCCESS or code in [408, 429] or code >= 500:
				_retry_feed()
			note = "Không kết nối được kênh cập nhật (HTTP %s). Thử lại khi có mạng." % str(code)
			return
		var found := Manifest.verify(bytes, platform, PUBLIC)
		if found.is_empty():
			note = "Không xác minh được bản cập nhật. Giữ nguyên bản đang dùng."
			return
		if int(found.sequence) <= int(config.get("sequence", 0)):
			note = "Bạn đang dùng bản mới nhất của kênh %s." % ("beta" if FileAccess.file_exists(TEST_FLAG) else "ổn định")
			return
		release = found
		envelope = bytes
		state = "available"
		notice_pending = true
		note = "Có bản %s. Chỉ tải khi bạn chọn cập nhật." % str(found.version)
		if _safe():
			open_menu()
	elif state == "downloading":
		state = "available"
		if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not _valid_download():
			note = "Tải chưa hoàn tất hoặc tệp chưa đúng. Bấm Tải để thử lại; bản cũ và save được giữ."
			return
		state = "downloaded"
		note = "Đã tải và xác minh. Về thị trấn, rời phòng co-op trước khi cài."
	_refresh()

func _set_test_channel(enabled: bool) -> void:
	if enabled:
		var file := FileAccess.open(TEST_FLAG, FileAccess.WRITE)
		if file != null:
			file.store_string("test")
	else:
		DirAccess.remove_absolute(TEST_FLAG)
	# Never install something offered by the channel just left.
	release = {}
	envelope = PackedByteArray()
	downloaded = ""
	state = "idle"
	notice_pending = false
	check(true)

func _valid_download() -> bool:
	if downloaded.is_empty() or not FileAccess.file_exists(downloaded):
		return false
	var file := FileAccess.open(downloaded, FileAccess.READ)
	return file != null and file.get_length() == int(release.get("size", 0)) and FileAccess.get_sha256(downloaded) == str(release.get("sha256", ""))

func _action() -> void:
	if not _safe():
		note = "Về thị trấn và rời phòng co-op trước khi cập nhật."
		return
	if state == "available":
		var folder := _directory()
		if folder.is_empty() or DirAccess.make_dir_recursive_absolute(folder) != OK:
			note = "Chưa tạo được thư mục tải cập nhật."
			return
		downloaded = folder.path_join(str(release.sha256) + (".apk" if platform == "android" else ".zip"))
		if _valid_download():
			state = "downloaded"
			_refresh()
			return
		var directory := DirAccess.open(folder)
		var part := FileAccess.open(downloaded + ".part", FileAccess.READ) if FileAccess.file_exists(downloaded + ".part") else null
		var saved := mini(part.get_length(), int(release.size)) if part != null else 0
		if part != null:
			part.close()
		if directory == null or directory.get_space_left() < int(release.size) - saved + 67108864:
			note = "Chưa đủ dung lượng để tải bản cập nhật. Bản cũ được giữ nguyên."
			return
		_patch_then_download()
	elif state == "downloaded" and _valid_download():
		if not _flush_save():
			note = "Save chưa ghi xong. Hãy thử lại sau."
			return
		if platform == "android":
			note = Android.install(downloaded, str(release.entry), int(release.sequence))
		else:
			var file := FileAccess.open(_directory().path_join("release.json"), FileAccess.WRITE)
			if file == null or _root().is_empty():
				note = "Bản thử này cần mở từ launcher PC để cập nhật."
				return
			file.store_buffer(envelope)
			file.close()
			var pid := OS.create_process(_root().path_join("VotriValley.exe"), ["--apply", _directory().path_join("release.json"), downloaded, str(OS.get_process_id())])
			if pid > 0:
				get_tree().quit()
			else:
				note = "Chưa mở được launcher; giữ bản hiện tại."
	_refresh()

## Try the small update first; any problem falls back to the full package.
func _patch_then_download() -> void:
	state = "patching"
	note = "Đang tải phần thay đổi…"
	_refresh()
	if await _patch():
		state = "downloaded"
		note = "Đã tải và xác minh. Về thị trấn, rời phòng co-op trước khi cài."
		_refresh()
		return
	if state == "available":
		_refresh()
		return
	request.download_file = downloaded
	request.body_size_limit = int(release.size)
	request.timeout = 1800.0
	state = "downloading"
	note = "Đang tải bản mới…"
	if request.request(str(release.url)) != OK:
		state = "available"
		note = "Chưa bắt đầu được lượt tải. Thử lại khi có mạng."
	_refresh()

func _patch() -> bool:
	var sources := _installed_files()
	var current := int(config.get("sequence", 0))
	var url := str(release.url)
	var old_url := Delta.index_url(url, platform, current)
	if sources.is_empty() or old_url.is_empty():
		return false
	var old: Variant = await _index(old_url)
	var new: Variant = await _index(Delta.index_url(url, platform, int(release.sequence)))
	var part := downloaded + ".part"
	if not Delta.valid_index(old, platform, current) or not Delta.valid_index(new, platform, int(release.sequence)):
		if FileAccess.file_exists(part):
			state = "available"
			note = "Chưa đọc được danh sách cập nhật. Bấm Tải để tiếp tục khi có mạng."
		return false
	var reason: String = await delta.rebuild(url, Delta.plan(old, new, sources), part)
	if reason == "offline":
		state = "available"
		note = "Kết nối gián đoạn. Bấm Tải để tiếp tục từ phần đã xác minh."
		return false
	if not reason.is_empty():
		print("SVV_DELTA_FALLBACK ", reason)
		return false
	DirAccess.remove_absolute(downloaded)
	if DirAccess.rename_absolute(part, downloaded) != OK:
		return false
	return _valid_download()

func _index(url: String) -> Variant:
	var http := HTTPRequest.new()
	http.timeout = 30.0
	http.body_size_limit = Delta.MAX_INDEX
	add_child(http)
	var data: Variant = null
	if http.request(url) == OK:
		var reply: Array = await http.request_completed
		if reply[0] == HTTPRequest.RESULT_SUCCESS and reply[1] == 200:
			data = JSON.parse_string(reply[3].get_string_from_utf8())
	http.queue_free()
	return data

func _installed_files() -> Dictionary:
	if platform == "android":
		var apk := Android.installed_apk()
		return {} if apk.is_empty() else {"base.apk": apk}
	var found := {}
	var folder := OS.get_executable_path().get_base_dir()
	for name in DirAccess.get_files_at(folder):
		found[name] = folder.path_join(name)
	return found

func _rollback() -> void:
	if not _safe() or _root().is_empty():
		return
	if not _flush_save():
		return
	if OS.create_process(_root().path_join("VotriValley.exe"), ["--rollback", str(OS.get_process_id())]) > 0:
		get_tree().quit()
