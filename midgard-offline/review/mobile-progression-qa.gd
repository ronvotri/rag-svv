extends Node
## Native runtime regression using a separate profile and real GUI events.
const HallUI = preload("res://scripts/ui/einherjar_hall.gd")
var world: World
var failures := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func wait_ui() -> void:
	await get_tree().create_timer(0.45, true, false, true).timeout

func check(ok: bool, label: String) -> void:
	print("MOBILE_PROGRESSION ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func tap(target: Control, at := Vector2(0.5, 0.5)) -> void:
	var pos := get_viewport().get_final_transform() * (target.get_global_transform_with_canvas() * (target.size * at))
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = pos
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame

func swipe_up(target: Control) -> void:
	var transform := get_viewport().get_final_transform() * target.get_global_transform_with_canvas()
	var start := transform * (target.size * Vector2(0.5, 0.8))
	var finish := transform * (target.size * Vector2(0.5, 0.15))
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = start
	Input.parse_input_event(touch)
	await get_tree().process_frame
	for i in range(1, 9):
		var drag := InputEventScreenDrag.new()
		drag.position = start.lerp(finish, float(i) / 8)
		drag.relative = (finish - start) / 8
		Input.parse_input_event(drag)
		await get_tree().process_frame
	touch = InputEventScreenTouch.new()
	touch.position = finish
	Input.parse_input_event(touch)
	await wait_ui()

func in_view(control: Control) -> bool:
	return get_viewport().get_visible_rect().grow(1).encloses(control.get_global_rect())

func text_on(node: Node) -> String:
	var result := ""
	for child in node.find_children("*", "Control", true, false):
		if child.is_visible_in_tree() and (child is Label or child is Button):
			result += str(child.text) + "\n"
	return result

func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var output := OS.get_environment("SVV_PLAYTEST_OUTPUT")
	if not output.is_empty():
		get_viewport().get_texture().get_image().save_png(output.path_join(name + ".png"))

func button_with(root: Node, value: String) -> Button:
	for button in root.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and str(button.text) == value:
			return button
	return null

func _check_general_town() -> void:
	var menus = world.menus
	menus.show_town_menu()
	await wait_ui()
	var panel := menus._root.find_child("TownMenuTouchScroll", true, false) as ScrollContainer
	var grid := panel.get_child(0) as GridContainer if panel != null else null
	check(panel != null and grid != null and in_view(panel), "town menu fits in landscape")
	if panel == null or grid == null:
		return
	var tile := grid.get_child(0) as Button
	check(tile.size.y >= 50 and in_view(tile), "town menu tile has a large visible target")
	check(button_with(menus._root, "Đóng") != null, "town menu keeps a fixed close button")
	await shot("town-menu-landscape-compact")
	await swipe_up(panel)
	check(panel.scroll_vertical > 0 and menus.mode() == "town_menu", "town menu scroll does not select")
	menus.close()

func _check_hub_pages() -> void:
	var menus = world.menus
	var root: Control = menus._root
	var entries: Array = [
		["HeroSheetTouchScroll", func(): menus.show_hero_sheet("swordsman")],
		["BuildManagerTouchScroll", func(): menus.show_build_manager("swordsman")],
		["LoadoutTouchScroll", func(): menus.show_loadout("swordsman")],
		["ProfileTouchScroll", func(): menus.show_char_make("swordsman")],
		["GrayPactsTouchScroll", func(): menus.show_pacts("swordsman")],
	]
	for entry in entries:
		entry[1].call()
		await wait_ui()
		var page := root.find_child(entry[0], true, false) as ScrollContainer
		check(page != null and in_view(page) and page.get_global_transform().get_scale().x >= 0.90,
			str(entry[0]) + " is readable without shrinking the desktop layout")
		if page != null:
			print("MOBILE_PROGRESSION hub ", entry[0], " rect=", page.get_global_rect(), " scale=", page.get_global_transform().get_scale())
		if page != null and entry[0] == "GrayPactsTouchScroll":
			var copy := text_on(page)
			check(menus._cutin_art == null and copy.contains("Cộng dồn với Double Attack"),
				"Gray uses a light inline portrait and translated pact copy")
		await shot(str(entry[0]))
		menus.close()
		await get_tree().process_frame

	for npc_entry in [["Kafra", func(): menus.show_kafra()], ["Valkyrie", func(): menus.show_valkyrie_talk()]]:
		npc_entry[1].call()
		await wait_ui()
		check(is_instance_valid(menus._ro_window_root) and in_view(menus._ro_window_root)
			and menus._cutin_art == null, str(npc_entry[0]) + " fits in mobile view without a large side portrait")
		await shot("npc-" + str(npc_entry[0]))
		menus.close()
		await get_tree().process_frame

func _check_controller_overlay() -> void:
	var touch_pad := world.mouse_walk
	var move_pos := touch_pad.stick_center()
	touch_pad._svv_sync_joypads([])
	check(touch_pad._svv_sticks_available() and touch_pad._grabs_stick(move_pos), "touch sticks available without a controller")
	touch_pad._stick = true
	touch_pad._move_finger = 0
	touch_pad._cam_finger = 1
	touch_pad._svv_sync_joypads([4, 5])
	check(not touch_pad._svv_sticks_available() and not touch_pad._grabs_stick(move_pos)
		and not touch_pad._cam_stick_on() and not touch_pad._stick
		and touch_pad._move_finger == -1 and touch_pad._cam_finger == -1,
		"connecting controllers hides both sticks and releases active touches")
	await wait_ui()
	await shot("battle-controller-landscape")
	touch_pad._svv_sync_joypads([5])
	check(not touch_pad._svv_sticks_available(), "one remaining controller keeps both sticks hidden")
	touch_pad._svv_on_joypad_connection_changed(5, false)
	check(touch_pad._svv_sticks_available() and touch_pad._grabs_stick(move_pos), "disconnect restores the touch sticks")

func _check_desktop_hud() -> void:
	check(not MouseWalk.touch() and world.mouse_walk._pad == null, "PC uses desktop input and no touch overlay")
	get_window().size = Vector2i(1100, 620)
	world.start_run("mage")
	await wait_ui()
	var hud = world.hud
	check(hud._basic.size == Vector2(280, 120) and hud._basic._button_rect(1).size == Vector2(64, 20),
		"PC keeps the original info plate and icon hitboxes")
	check(hud._time_window.visible and hud._root.find_child("PauseTouch", true, false) == null,
		"PC keeps the visible minimap and native pause button")
	await shot("desktop-hud")
	print("DESKTOP_HUD COMPLETE errors=", failures)
	get_tree().quit(0 if failures == 0 else 1)

func _check_general_battle() -> void:
	var menus = world.menus
	menus.close()
	get_tree().paused = false
	await wait_ui()
	var hud: Control = world.hud._basic
	var hud_root: Control = world.hud._root
	var pause_button := hud_root.find_child("PauseTouch", true, false) as Button
	var map_button := hud_root.find_child("MapTouch", true, false) as Button
	var equip := hud_root.find_child("EquipTouch", true, false) as Button
	var map_panel: Control = world.hud._time_window
	check(hud.size.y <= 50 and in_view(hud), "combat health and mana use a compact strip")
	check(not map_panel.visible, "minimap is closed by default during combat")
	check(pause_button != null and equip != null and map_button != null, "combat actions are present")
	if pause_button == null or equip == null or map_button == null:
		return
	check(in_view(pause_button) and in_view(map_button) and in_view(equip)
		and pause_button.size.y >= 44 and equip.size.y >= 44 and map_button.size.y >= 44,
		"combat buttons are reachable on a small landscape display")
	var occupied := hud.get_global_rect().get_area() + pause_button.get_global_rect().get_area()
	occupied += equip.get_global_rect().get_area() + map_button.get_global_rect().get_area()
	var skills: Control = world.hud._skill_window
	if skills.visible:
		occupied += skills.get_global_rect().get_area()
	var coverage := occupied / get_viewport().get_visible_rect().get_area()
	print("MOBILE_PROGRESSION geometry opaque_overlay_fraction=", coverage)
	check(coverage < 0.18, "default combat overlay leaves over 82 percent of the screen clear")
	check(world.mouse_walk._svv_visible_stick_radius() < MouseWalk.stick_r() and MouseWalk.stick_grab() > MouseWalk.stick_r(), "joystick visual rings are smaller than the active touch zones")
	await shot("battle-hud-landscape-compact")
	await _check_controller_overlay()
	await tap(map_button)
	await wait_ui()
	check(map_panel.visible and in_view(map_panel), "tap opens the map within the display")
	await shot("battle-map-open-landscape-compact")
	await tap(map_button)
	await wait_ui()
	check(not world.hud._svv_map_open, "tap closes the map again")
	await tap(pause_button)
	await wait_ui()
	var panel := menus._root.find_child("PauseTouchScroll", true, false) as ScrollContainer
	var resume := menus._root.find_child("ResumeTouch", true, false) as Button
	check(panel != null and resume != null and in_view(panel) and in_view(resume), "HUD tap opens a readable pause panel")
	if panel != null:
		print("MOBILE_PROGRESSION geometry pause=", panel.get_global_rect())
	if panel == null or resume == null:
		return
	check(resume.size.y >= 44, "resume remains large and outside the scroll area")
	await shot("pause-landscape-compact")
	await swipe_up(panel)
	check(panel.scroll_vertical > 0 and menus.mode() == "pause", "pause settings scroll without closing")
	await tap(resume)
	await wait_ui()
	check(not get_tree().paused, "resume tap returns to battle")

func _check_skill_row(cards: Array, viewport_area: Rect2, label: String) -> void:
	check(cards.size() >= 3, label + " has three choices")
	if cards.size() < 3:
		return
	var first: Rect2 = cards[0].get_global_rect()
	var middle: Rect2 = cards[1].get_global_rect()
	var last: Rect2 = cards[2].get_global_rect()
	check(absf(first.position.y - last.position.y) < 2.0 and first.end.x <= middle.position.x
		and middle.end.x <= last.position.x and last.end.x <= viewport_area.end.x + 1.0,
		label + " keeps three separate targets on the first row")

func _check_cards_and_skills() -> void:
	var menus = world.menus
	var root: Control = menus._root
	var cid: String = "poring" if GameData.CARDS.has("poring") else str(GameData.CARDS.keys()[0])
	Save.add_card(cid)
	menus._album_tab = "cards"
	menus._album_filter = "found"
	menus.show_album()
	await wait_ui()
	await shot("card-album-landscape-compact")
	var view_card := button_with(root, "Xem thẻ")
	check(view_card != null and in_view(view_card), "owned album card has a visible detail button")
	if view_card == null:
		return
	await tap(view_card)
	await wait_ui()
	var details := root.find_child("CardDetailsScroll", true, false) as ScrollContainer
	var close := button_with(menus._options, "Đóng") if is_instance_valid(menus._options) else null
	check(details != null and in_view(details) and close != null and in_view(close), "card detail and fixed close fit")
	if details != null and close != null:
		check(close.size.y >= 44, "card detail uses large tap target")
		check(text_on(details).contains("tốc độ di chuyển"), "owned card effect is Vietnamese")
		await shot("card-detail-landscape-compact")
		await tap(close)
		await wait_ui()
		check(not is_instance_valid(details), "card detail closes by touch")

	world.start_run("mage")
	await wait_ui()
	var selected: Array[String] = []
	var ids := ["fire_bolt", "cold_bolt", "soul_strike", "fire_wall", "thunder_storm", "energy_coat"]
	menus.show_start_skill(ids, func(id: String): selected.append(id))
	await get_tree().create_timer(0.8, true, false, true).timeout
	var scroll := root.find_child("StartingSkillScroll", true, false) as ScrollContainer
	check(scroll != null and in_view(scroll), "starting skill choices fit")
	if scroll == null:
		return
	_check_skill_row(menus._cards, scroll.get_global_rect(), "starting skills")
	await shot("starting-skill-landscape-compact")
	await swipe_up(scroll)
	check(scroll.scroll_vertical > 0 and selected.is_empty(), "scrolling starting skills never selects")
	scroll.scroll_vertical = 0
	await wait_ui()
	await tap(menus._cards[2], Vector2(0.5, 0.30))
	await wait_ui()
	check(selected == ["soul_strike"], "tap chooses requested starting skill once")

	world.player.pending_levels = 1
	var choices: Array = []
	for id in ids:
		var current := int(world.player.skills[id].level) if world.player.skills.has(id) else 0
		choices.append({"kind": "skill", "id": id, "level": current + 1, "from": current, "rarity": 0})
	menus.show_level_up(choices)
	await get_tree().create_timer(1.4, true, false, true).timeout
	scroll = root.find_child("LevelChoiceScroll", true, false) as ScrollContainer
	check(scroll != null and in_view(scroll), "level-up options fit")
	if scroll == null:
		return
	check(scroll.scroll_vertical == 0, "level-up opens with skill names at top")
	_check_skill_row(menus._cards, scroll.get_global_rect(), "level-up skills")
	await shot("level-up-landscape-compact")
	await swipe_up(scroll)
	check(scroll.scroll_vertical > 0 and menus.mode() == "level_up", "scrolling level-up choices never selects")
	# Read from the top again after checking the independent scroll gesture.
	menus.show_level_up(choices, true)
	await get_tree().create_timer(1.35, true, false, true).timeout
	await tap(menus._cards[2], Vector2(0.43, 0.17))
	await wait_ui()
	check(world.player.skills.has("soul_strike") and int(world.player.skills["soul_strike"].level) == int(choices[2].level), "touch applies selected level-up skill")

func _run() -> void:
	if Save._name != "profile_offline_test" or not OS.get_cmdline_user_args().has("--mobile-progression-qa"):
		get_tree().quit(2)
		return
	Save.set_setting("onboarded", true)
	Save.set_setting("privacy_seen", true)
	world = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(world)
	await wait_ui()
	Lang.set_language("vi")
	if OS.get_cmdline_user_args().has("--desktop-hud-qa"):
		await _check_desktop_hud()
		return
	world.enter_town("super_novice")
	await wait_ui()
	world.menus.close()
	check(MouseWalk.touch(), "native touch mode enabled")
	check(SVVWebMobilePerformance._target_text_size(32) == 24
		and SVVWebMobilePerformance._target_text_size(16) == 14, "mobile scales large type and keeps a readable floor")
	for compact in [false, true]:
		var mode := "landscape-compact" if compact else "landscape"
		var screen := Vector2i(600, 338) if compact else Vector2i(720, 405)
		get_window().content_scale_size = Vector2i(520, 293) if compact else Vector2i(600, 338)
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		get_window().size = screen
		await wait_ui()
		HallUI.open(world.menus)
		await wait_ui()
		var root: Control = world.menus._root
		var next := root.find_child("NextEinherjar", true, false) as Button
		var prev := root.find_child("PreviousEinherjar", true, false) as Button
		var details := root.find_child("EinherjarDetails", true, false) as ScrollContainer
		check(next != null and prev != null and details != null, mode + " hall controls found")
		if next == null or prev == null or details == null:
			get_tree().quit(1)
			return
		var copy := text_on(details)
		check(copy.contains("Chưa thức tỉnh") and copy.contains("Tập Sự Vĩnh Cửu") and copy.contains("Tăng nhẹ mọi thuộc tính"), mode + " uses Vietnamese descriptions and title")
		check(in_view(next) and in_view(prev) and in_view(details), mode + " hall controls fit")
		check(next.size.x >= 44 and next.size.y >= 44, mode + " hall tap target")
		await shot("einherjar-" + mode)
		await tap(next)
		check(copy != text_on(details), mode + " next real tap changes class")
		await tap(prev)
		check(copy == text_on(details), mode + " previous real tap returns")
		if details.get_v_scroll_bar().max_value > details.get_v_scroll_bar().page:
			await swipe_up(details)
			check(details.scroll_vertical > 0, mode + " touch scrolls long hall copy")
		var close := root.find_child("CloseEinherjar", true, false) as Button
		check(close != null and in_view(close), mode + " close reachable")
		check(not is_instance_valid(SVVUIAccess.toolbar) or not SVVUIAccess.toolbar.visible, mode + " toolbar stays behind hall")
		await tap(close)
		await wait_ui()
		check(not is_instance_valid(details), mode + " close tap works")

		world.menus.show_valkyrie_wings()
		await wait_ui()
		details = root.find_child("ValkyrieDetails", true, false) as ScrollContainer
		var back := button_with(root, "Quay lại")
		check(details != null and back != null and in_view(back) and in_view(details), mode + " wings dialog and back fit")
		check(text_on(details).contains("Mỗi nghề phải tự giành cánh"), mode + " wings eligibility translated")
		check(back.size.y >= 44, mode + " wings back tap target")
		await shot("wings-empty-" + mode)
		await tap(back)
		await wait_ui()
		check(not is_instance_valid(details), mode + " wings back tap works")

	Save.add_to_storage({"id": GameData.TOWER_WINGS, "slots": 0, "cls": "super_novice"}, true)
	world.menus.show_valkyrie_wings()
	await wait_ui()
	var owned := world.menus._root.find_child("ValkyrieDetails", true, false) as ScrollContainer
	check(owned != null and in_view(owned) and not owned.get_h_scroll_bar().visible, "owned wings fit in single scroll column")
	if owned != null:
		await swipe_up(owned)
		check(owned.scroll_vertical > 0, "touch scrolls owned wings upgrades")
		await shot("wings-owned-landscape-compact")
	check(SVVWebMobilePerformance._target_text_size(12, false) == 16, "general mobile font has a 16px floor")
	await _check_general_town()
	await _check_hub_pages()
	await _check_cards_and_skills()
	await _check_general_battle()
	print("MOBILE_PROGRESSION COMPLETE errors=", failures)
	get_tree().quit(0 if failures == 0 else 1)
