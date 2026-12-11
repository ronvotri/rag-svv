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
	await shot("starting-skill-landscape-compact")
	await swipe_up(scroll)
	check(scroll.scroll_vertical > 0 and selected.is_empty(), "scrolling starting skills never selects")
	scroll.scroll_vertical = 0
	await wait_ui()
	await tap(menus._cards[1], Vector2(0.5, 0.30))
	await wait_ui()
	check(selected == ["cold_bolt"], "tap chooses requested starting skill once")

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
	await shot("level-up-landscape-compact")
	await swipe_up(scroll)
	check(scroll.scroll_vertical > 0 and menus.mode() == "level_up", "scrolling level-up choices never selects")
	scroll.scroll_vertical = 0
	await wait_ui()
	var target: Button = menus._cards[1]
	var point := target.size * Vector2(0.5, 0.30)
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = get_viewport().get_final_transform() * (target.get_global_transform_with_canvas() * point)
		touch.pressed = pressed
		Input.parse_input_event(touch)
		await get_tree().process_frame
	await wait_ui()
	check(world.player.skills.has("cold_bolt") and int(world.player.skills["cold_bolt"].level) == int(choices[1].level), "touch applies selected level-up skill")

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
	world.enter_town("super_novice")
	await wait_ui()
	world.menus.close()
	check(MouseWalk.touch(), "native touch mode enabled")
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
	await _check_cards_and_skills()
	print("MOBILE_PROGRESSION COMPLETE errors=", failures)
	get_tree().quit(0 if failures == 0 else 1)
