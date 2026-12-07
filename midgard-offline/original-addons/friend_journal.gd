extends RefCounted
## Read-only journal model and actual Godot row/detail presentation.
## Native recruitment/party actions remain in the assistant adapter.
const Bonds = preload("friend_bonds.gd")
const PartyBonds = preload("friend_party_bonds.gd")
const Story4 = preload("friend_story4.gd")
const Story8 = preload("friend_story8.gd")
const Support6 = preload("friend_support6.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const Quest = preload("friend_mira_quest.gd")
const Hunt = preload("friend_elowen_quest.gd")
const Research = preload("friend_eira_quest.gd")
const Rescue = preload("friend_lumi_quest.gd")
const Escort = preload("friend_nao_quest.gd")
const Defense = preload("friend_alden_quest.gd")
const Cargo = preload("friend_mino_quest.gd")
const Relic = preload("friend_riku_quest.gd")
const Bounty = preload("friend_cole_quest.gd")
const Trial = preload("friend_haneul_quest.gd")
const Intel = preload("friend_kira_quest.gd")
const HEART_ICON_FILLED = "res://addons/svv_offline/friend_heart_filled.svg"
const HEART_ICON_EMPTY = "res://addons/svv_offline/friend_heart_empty.svg"

static func legacy_pending(quests: Dictionary, job: String) -> bool:
	var row: Variant = quests.get(job, {})
	if not row is Dictionary or not row.has("kills_at_start") or not row.has("runs_at_start"):
		return false
	for key in ["kills_at_start", "runs_at_start"]:
		var value: Variant = row[key]
		if not (value is int or value is float) or not is_finite(float(value)) or float(value) < 0.0 or floorf(float(value)) != float(value):
			return false
	return true


static func roster_ids(classes: Dictionary, profiles: Dictionary, legacy: Array, quests: Dictionary) -> Array[String]:
	# Canonical 11 portraits first. Keep already recruited or legitimately
	# pending older class IDs even if absent from the new catalog.
	var result: Array[String] = []
	for job in profiles:
		if Catalog.FRIEND_DATA.has(job):
			result.append(str(job))
	for job in classes:
		if not result.has(str(job)) and (legacy.has(job) or legacy_pending(quests, str(job))):
			result.append(str(job))
	return result


static func entry(job: String, profile: Dictionary, job_label: String, bonds: Dictionary,
		assignments: Dictionary, legacy: Array, party: Array, quests: Dictionary,
		progress: Dictionary, enabled_jobs: Array, native_available: bool = true) -> Dictionary:
	var row: Dictionary = Bonds.profile(bonds, job)
	var recruited: bool = legacy.has(job)
	var old_pending: bool = not recruited and legacy_pending(quests, job)
	var mapped: bool = assignments.has(job)
	var hint: Dictionary = Catalog.hint(job) if mapped else {}
	# The hunting destination moves after Elowen's forest chapter.
	# Keep her on the cave card after completion so totals remain unique.
	if mapped and job == Hunt.JOB and bonds.has(Hunt.KEY):
		var hunt := Hunt.record(bonds)
		if not hunt.is_empty() and int(hunt.get("chapter", 0)) >= 1:
			hint["stage"] = "pay_cave"
			hint["location"] = Catalog.STAGE_DATA["pay_cave"]["label"]
			hint["rumor"] = "Cung thủ tiếp tục cuộc săn trong hang động."
	var status: String = str(row.get("status", "unmet"))
	var conflict: bool = bonds.is_empty() or (status == "friend" and not recruited)
	var hearts: int = clampi(Bonds.hearts(bonds, job), 0, Bonds.MAX_HEARTS)
	if recruited:
		hearts = maxi(2, hearts)
		status = "friend"
	var label := "Chưa gặp mặt"
	var action := "wait"
	var action_label := "Tìm gặp trên bản đồ"
	var active: bool = mapped and native_available and enabled_jobs.has(job)
	if recruited:
		label = "Đã kết bạn"
		if party.has(job):
			label = "Đang đi cùng"
			action = "party"
			action_label = "Rời tổ đội"
		elif party.size() < 3:
			action = "party"
			action_label = "Mời vào tổ đội"
		else:
			action_label = "Tổ đội đã đầy"
	elif conflict:
		label = "Cần kiểm tra dữ liệu"
		action_label = "Chưa thể tiếp tục"
	elif old_pending:
		label = "Nhiệm vụ đã nhận trước đây"
		if bool(progress.get("started", false)) and bool(progress.get("ready", false)):
			action = "legacy_claim"
			action_label = "Hoàn thành nhiệm vụ cũ"
		else:
			action_label = "Đang làm nhiệm vụ cũ"
	elif status == "met":
		label = "Đã gặp mặt"
		action_label = "Gặp lại trên bản đồ"
	elif status == "quest":
		label = "Đang làm nhiệm vụ"
		action_label = "Tiếp tục nhiệm vụ trên bản đồ"
	elif not active:
		action_label = "Sự kiện chưa mở"
	# A planned portrait is not proof that this native class can spawn.
	# Preserve old friendship/quest data even if its class is unavailable.
	if not native_available:
		action = "wait"
		action_label = "Nghề chưa khả dụng"
	var hidden: bool = not recruited and not old_pending and status == "unmet"
	var detail := ""
	if old_pending:
		detail = str(profile.get("quest", "")) + "\nTiến độ cũ: %d/%d quái · %d/%d lượt." % [
			int(progress.get("kills", 0)), int(profile.get("kills", 0)), int(progress.get("runs", 0)), int(profile.get("runs", 0))]
	elif not recruited and status == "quest" and job == Quest.JOB and not Quest.record(bonds).is_empty():
		detail = "Tiếp tế cho Mira\nHạ quái: %d/3 · Túi tiếp tế: %d/3\nGặp Mira để giao đủ túi tiếp tế." % [Quest.kills(bonds), Quest.bags(bonds)]
	elif not recruited and job == Hunt.JOB and status in ["met", "quest"] and not Hunt.detail(bonds).is_empty():
		detail = Hunt.detail(bonds)
	elif not recruited and job == Research.JOB and status in ["met", "quest"] and not Research.detail(bonds).is_empty():
		detail = Research.detail(bonds)
	elif not recruited and job == Rescue.JOB and status in ["met", "quest"] and not Rescue.detail(bonds).is_empty():
		detail = Rescue.detail(bonds)
	elif not recruited and job == Escort.JOB and status in ["met", "quest"] and not Escort.detail(bonds).is_empty():
		detail = Escort.detail(bonds)
	elif not recruited and job == Defense.JOB and status in ["met", "quest"] and not Defense.detail(bonds).is_empty():
		detail = Defense.detail(bonds)
	elif not recruited and job == Cargo.JOB and status in ["met", "quest"] and not Cargo.detail(bonds).is_empty():
		detail = Cargo.detail(bonds)
	elif not recruited and job == Relic.JOB and status in ["met", "quest"] and not Relic.detail(bonds).is_empty():
		detail = Relic.detail(bonds)
	elif not recruited and job == Bounty.JOB and status in ["met", "quest"] and not Bounty.detail(bonds).is_empty():
		detail = Bounty.detail(bonds)
	elif not recruited and job == Trial.JOB and status in ["met", "quest"] and not Trial.detail(bonds).is_empty():
		detail = Trial.detail(bonds)
	elif not recruited and job == Intel.JOB and status in ["met", "quest"] and not Intel.detail(bonds).is_empty():
		detail = Intel.detail(bonds)
	elif not recruited and status == "met":
		detail = "Tìm lại nhân vật để tiếp tục câu chuyện."
	elif not recruited and job == Rescue.JOB and mapped:
		detail = "Điều kiện gặp: trang bị một thú cưng thuộc sở hữu của bạn và mang theo khi phiêu lưu."
	elif recruited:
		detail = str(profile.get("role", "")) + "\nCó thể mời vào tổ đội trước khi phiêu lưu."
		if job == Research.JOB and not Research.detail(bonds).is_empty():
			detail += "\n" + Research.detail(bonds)
		if job == Rescue.JOB and not Rescue.detail(bonds).is_empty():
			detail += "\n" + Rescue.detail(bonds)
		if job == Escort.JOB and not Escort.detail(bonds).is_empty():
			detail += "\n" + Escort.detail(bonds)
		if job == Defense.JOB and not Defense.detail(bonds).is_empty():
			detail += "\n" + Defense.detail(bonds)
		if job == Cargo.JOB and not Cargo.detail(bonds).is_empty():
			detail += "\n" + Cargo.detail(bonds)
		if job == Relic.JOB and not Relic.detail(bonds).is_empty():
			detail += "\n" + Relic.detail(bonds)
		if job == Bounty.JOB and not Bounty.detail(bonds).is_empty():
			detail += "\n" + Bounty.detail(bonds)
		if job == Trial.JOB and not Trial.detail(bonds).is_empty():
			detail += "\n" + Trial.detail(bonds)
		if job == Intel.JOB and not Intel.detail(bonds).is_empty():
			detail += "\n" + Intel.detail(bonds)
	if not native_available:
		detail += "\nNghề này chưa khả dụng trong client hiện tại. Dữ liệu tình bạn được giữ nguyên."
	return {
		"job": job, "name": "???" if hidden else str(profile.get("name", job_label)),
		"job_label": job_label, "rarity": str(profile.get("rarity", "Normal")),
		"status": status, "status_label": label, "hidden": hidden,
		"hearts": hearts, "bond": friendship_progress(bonds, job, recruited), "story4": Story4.journal_hint(bonds, job, recruited), "story8": Story8.progress(bonds,job,recruited), "ultimate10": PartyBonds.ultimate10_hint(bonds,job,recruited), "support6": Support6.journal_hint(bonds, job, recruited), "stage": str(hint.get("stage", "")), "location": str(hint.get("location", "")),
		"rumor": str(hint.get("rumor", "")), "active": active,
		"recruited": recruited, "legacy_pending": old_pending, "detail": detail,
		"action": action, "action_label": action_label,
		"conflict": conflict, "native_available": native_available,
	}


# Read-only; the legacy roster remains the authority for actual recruitment.
# A corrupt or unrecognized record must not display fabricated point progress.
static func friendship_progress(bonds: Dictionary, job: String, recruited: bool) -> Dictionary:
	if not recruited or not Bonds.JOB_RARITY.has(job) or not Bonds._valid(bonds) or PartyBonds._record(bonds).is_empty():
		return {}
	if Bonds.profile(bonds, job).get("status") != "friend":
		return {}
	var model := PartyBonds.milestone(bonds, job)
	var points: int = int(model["points"])
	var next_heart: int = mini(Bonds.MAX_POINTS, (floori(float(points) / float(Bonds.POINTS_PER_HEART)) + 1) * Bonds.POINTS_PER_HEART)
	model["to_next_heart"] = maxi(0, next_heart - points)
	model["to_next_milestone"] = maxi(0, int(model["next_points"]) - points)
	model["guard8_ready"] = points >= 80
	return model


static func friendship_text(bond: Dictionary) -> String:
	if bond.is_empty():
		return ""
	var text := "[color=#b3f3d0][b]" + _safe(str(bond["title"])) + "[/b][/color] · %d/100 điểm tình bạn\n" % int(bond["points"])
	if int(bond["next"]) == 0:
		text += "Đã đạt tối đa 10 tim.\n"
	else:
		text += "Tim kế: còn %d điểm · Mốc %d tim: còn %d điểm.\n" % [int(bond["to_next_heart"]), int(bond["next"]), int(bond["to_next_milestone"])]
	# These are development previews, NOT unlocked gameplay effects.
	text += "[color=#f3d49e]Quyền lợi dự kiến (chưa mở):[/color]\n"
	text += "4 tim: Sự kiện riêng · 6 tim: Hỗ trợ theo nghề\n"
	text += "8 tim: Hành trình, kỷ vật, bảo hộ Tri kỷ · 10 tim: Phối hợp đặc trưng\n"
	if bool(bond.get("guard8_ready",false)):
		text += "Bảo hộ Tri kỷ (QA): mỗi NPC 8 tim còn sống trong tổ đội giảm 5% sát thương quái lên bạn (tối đa 15%); lấy mức giảm mạnh hơn kỹ năng chủ động, không cộng dồn.\n"
	return text


static func map_counts(entries: Array, stage: String) -> Dictionary:
	var result := {"total": 0, "met": 0, "friends": 0, "unmet": 0, "available_unmet": 0}
	if stage.is_empty():
		return result
	for row in entries:
		if row.get("stage", "") != stage:
			continue
		result["total"] += 1
		if row.get("recruited", false):
			result["friends"] += 1
		if row.get("status") == "unmet":
			result["unmet"] += 1
			if row.get("active", false) and not row.get("conflict", true) and not row.get("legacy_pending", false):
				result["available_unmet"] += 1
		else:
			result["met"] += 1
	return result


# The future native adventure selector must supply a verified stage key,
# never match on the translated label or the shared Training resource map.
static func stage_caption(entries: Array, stage: String) -> String:
	var count := map_counts(entries, stage)
	if count.total == 0:
		return ""
	var text := "Bạn bè: %d/%d · Đã gặp: %d/%d" % [count.friends, count.total, count.met, count.total]
	if count.available_unmet > 0:
		text += "\nCó %d cuộc gặp thử nghiệm" % count.available_unmet
	var planned: int = 0
	for row in entries:
		if row.get("stage", "") == stage and row.get("status") == "unmet" and not row.get("active", false) and not row.get("legacy_pending", false):
			planned += 1
	if planned > 0:
		text += "\n%d nhân vật chưa mở sự kiện" % planned
	return text


static func grid_caption(entries: Array, stage: String) -> String:
	var count := map_counts(entries, stage)
	return "Bạn %d/%d" % [count.friends, count.total] if count.total > 0 else ""


static func hearts_text(value: int) -> String:
	var count := clampi(value, 0, Bonds.MAX_HEARTS)
	return "♥".repeat(count) + "♡".repeat(Bonds.MAX_HEARTS - count)


# Web has no reliable system-font fallback for U+2665/U+2661.
# Inline textures keep the ten-slot display independent of font coverage.
static func heart_icon_markup(value: int) -> String:
	var count := clampi(value, 0, Bonds.MAX_HEARTS)
	return ("[img=12x12]" + HEART_ICON_FILLED + "[/img]").repeat(count) + ("[img=12x12]" + HEART_ICON_EMPTY + "[/img]").repeat(Bonds.MAX_HEARTS - count)


static func fallback_job_label(job: String) -> String:
	var labels := {"acolyte":"Tu Sĩ","swordsman":"Kiếm Sĩ","mage":"Pháp Sư","archer":"Cung Thủ",
		"thief":"Đạo Tặc","merchant":"Thương Nhân","novice":"Tân Binh","gunslinger":"Xạ Thủ",
		"taekwon":"Võ Sư","ninja":"Ninja","doram":"Triệu Hồi Sư"}
	return str(labels.get(job, job))


static func rarity_label(value: String) -> String:
	match value:
		"Rare": return "Hiếm"
		"Ultra Rare": return "Cực hiếm"
		_: return "Thường"


static func _safe(text: String) -> String:
	# Native names are usually plain; prevent accidental BBCode injection.
	return text.replace("[", "［").replace("]", "］")


static func detail_text(row: Dictionary, entries: Array, force_heart_icons: bool = false) -> String:
	var text := "[color=#ffdc89][b]" + _safe(str(row["name"])) + "[/b][/color] · " + _safe(str(row["job_label"])) + "\n"
	text += rarity_label(str(row["rarity"])) + " · " + _safe(str(row["status_label"])) + "\n"
	if OS.has_feature("web") or force_heart_icons:
		# Missing resources must never bring back unsupported Unicode glyphs.
		if ResourceLoader.exists(HEART_ICON_FILLED, "Texture2D") and ResourceLoader.exists(HEART_ICON_EMPTY, "Texture2D"):
			text += heart_icon_markup(int(row["hearts"])) + "  "
		text += str(row["hearts"]) + "/10 tim\n"
	else:
		text += "[color=#ff9eac]" + hearts_text(int(row["hearts"])) + "[/color]  " + str(row["hearts"]) + "/10 tim\n"
	text += friendship_text(row.get("bond", {}))
	var support: Dictionary = row.get("support6", {})
	if not support.is_empty():
		text += "\n6 tim (QA): " + _safe(str(support["title"])) + (" · đủ tim\n" if support["ready"] else " · chưa đủ tim\n")
		text += _safe(str(support["description"])) + "\nTối đa 2 lần mỗi trận, hồi 30 giây; tính năng thử nghiệm.\n"
		if bool(support.get("control_candidate",false)):
			text += "Khống chế thử nghiệm: chỉ mở sau khi kiểm chứng trạng thái gốc.\n"
		if str(row["job"]) in ["swordsman","mage","thief","doram"]:
			text += "Kỹ năng phòng thủ đang kiểm định API; chưa cộng dồn trên cùng một đòn.\n"
	var story: Dictionary = row.get("story4", {})
	if not story.is_empty():
		text += "\nSự kiện 4 tim (QA): " + _safe(str(story["title"])) + "\n"
		text += "Đã hoàn thành.\n" if story["status"] == "completed" else "Mang NPC này đến " + _safe(str(story["location"])) + " và trò chuyện ở nơi an toàn (bản thử nghiệm).\n"
	var ultimate: Dictionary = row.get("ultimate10",{})
	if not ultimate.is_empty():
		text += "\n10 tim (QA): " + _safe(str(ultimate["title"])) + (" · đủ tim\n" if ultimate["ready"] else " · chưa đủ tim\n")
		text += _safe(str(ultimate["description"])) + "\nCả tổ đội dùng chung 1 lượt mỗi chuyến phiêu lưu.\n"
	var journey: Dictionary = row.get("story8",{})
	if not journey.is_empty() and journey["status"] != "locked":
		text += "\nHành trình 8 tim (QA): " + _safe(str(journey["title"])) + " · %d/2 chặng\n" % int(journey["step"])
		match str(journey["status"]):
			"need_story4": text += "Hoàn thành sự kiện 4 tim trước.\n"
			"ready": text += _safe(str(journey["objective"])) + "\nNếu bản đồ còn khóa, hãy mở theo tiến trình gốc trước.\n"
			"completed": text += "Kỷ vật: " + _safe(str(journey["keepsake"])) + "\n" + _safe(str(journey["note"])) + "\n"
	if not str(row["location"]).is_empty():
		var count := map_counts(entries, str(row["stage"]))
		text += "\n[color=#b3f3d0][b]Khu vực gặp:[/b][/color] " + _safe(str(row["location"])) + "\n"
		text += "Đã gặp %d/%d · Đã kết bạn %d/%d\n" % [count.met, count.total, count.friends, count.total]
		if count.available_unmet > 0:
			text += "Còn %d người có sự kiện thử nghiệm tại đây.\n" % count.available_unmet
		if not row["recruited"] and not row["legacy_pending"] and not row["active"]:
			text += "[color=#f3d49e]Sự kiện đang phát triển; chưa thể săn gặp.[/color]\n"
		elif row["active"] and not row["recruited"] and not row["legacy_pending"]:
			text += "[color=#f3d49e]Sự kiện chỉ có trong bản QA hiện tại.[/color]\n"
	if row["hidden"] and not str(row["rumor"]).is_empty():
		text += "\n[i]" + _safe(str(row["rumor"])) + "[/i]\n"
	if not str(row["detail"]).is_empty():
		text += "\n" + _safe(str(row["detail"]))
	if row["conflict"] and not row["recruited"]:
		text += "\nKhông tự sửa hay ghi đè dữ liệu quan hệ."
	return text


# A modal can only navigate its own controls. Retain eligible native
# candidates, then include explicitly focusable roster buttons (including
# rows inside the scroll container). Never return the panel itself,
# a hidden/disabled button or a control belonging to the background menu.
static func controller_targets(modal: Control, native_targets: Array) -> Array[Control]:
	var result: Array[Control] = []
	if not is_instance_valid(modal) or not modal.is_visible_in_tree():
		return result
	for node in native_targets:
		if node is Control:
			var control: Control = node as Control
			if modal.is_ancestor_of(control) and control.is_visible_in_tree() and control.focus_mode != Control.FOCUS_NONE:
				if control is BaseButton and (control as BaseButton).disabled:
					continue
				if not result.has(control):
					result.append(control)
	for node in modal.find_children("*", "BaseButton", true, false):
		var button: BaseButton = node as BaseButton
		if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled and button.focus_mode != Control.FOCUS_NONE and not result.has(button):
			result.append(button)
	return result


static func make_row(row: Dictionary, portrait: Texture2D, selected: bool, choose: Callable) -> PanelContainer:
	var root := PanelContainer.new()
	root.name = "Friend_" + str(row["job"])
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.set_meta("friend_job", row["job"])
	var style := StyleBoxFlat.new()
	style.bg_color = Color("295243") if selected else Color("183b31")
	style.border_color = Color("f8cb68") if selected else Color("4b7768")
	style.set_border_width_all(2 if selected else 1)
	style.set_corner_radius_all(9)
	style.set_content_margin_all(8)
	root.add_theme_stylebox_override("panel", style)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	root.add_child(line)
	var face := TextureRect.new()
	face.name = "Portrait"
	face.texture = portrait
	face.custom_minimum_size = Vector2(56, 56) if portrait != null else Vector2.ZERO
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.modulate = Color(0.23, 0.23, 0.23, 1.0) if row["hidden"] else Color.WHITE
	line.add_child(face)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("separation", 3)
	line.add_child(identity)
	var button := Button.new()
	button.name = "SelectFriend"
	button.text = str(row["name"]) + " · " + str(row["job_label"])
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.flat = true
	button.custom_minimum_size.y = 38
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_color_override("font_color", Color("ffdc89"))
	button.pressed.connect(choose.bind(str(row["job"])))
	identity.add_child(button)
	root.set_meta("select_button", button)
	var location := Label.new()
	location.name = "MapHint"
	location.text = rarity_label(str(row["rarity"]))
	if not str(row["location"]).is_empty():
		location.text += " · " + str(row["location"])
	location.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	location.add_theme_font_size_override("font_size", 14)
	identity.add_child(location)
	var progress := Label.new()
	progress.name = "Progress"
	progress.text = str(row["status_label"]) + " · " + str(row["hearts"]) + "/10 tim"
	var bond: Dictionary = row.get("bond", {})
	if not bond.is_empty():
		progress.text += " · %d/100 điểm" % int(bond["points"])
	if not row["active"] and not row["recruited"] and not row["legacy_pending"]:
		progress.text += " · Chưa mở sự kiện"
	progress.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	progress.add_theme_font_size_override("font_size", 13)
	progress.add_theme_color_override("font_color", Color("9ef0c7") if row["recruited"] else Color("e4d4ad"))
	identity.add_child(progress)
	return root
