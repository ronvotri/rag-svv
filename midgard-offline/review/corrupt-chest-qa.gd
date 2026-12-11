extends Node
## Real native menu and Input pipeline on a disposable profile, never autoloaded.
var world: World
var failures := 0
var picked: Array[String] = []
var output := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("CORRUPT_CHEST_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func _wait(seconds := 0.08) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _event(event: InputEvent) -> void:
	Input.parse_input_event(event)
	await get_tree().process_frame
	await get_tree().process_frame

func _key(code: int, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		event.shift_pressed = shift
		await _event(event)

func _pad(code: int) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.device = 0
		event.pressed = down
		await _event(event)

func _axis(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 0
	event.axis = JOY_AXIS_LEFT_X
	event.axis_value = value
	await _event(event)

func _buttons() -> Array:
	return world.menus.get_meta("svv_corrupt_buttons", [])

func _show() -> void:
	world.menus.show_corrupt_chest(func(): picked.append("dark"), func(): picked.append("light"))
	await _wait()

func _settle() -> void:
	await _wait(float(world.menus.get("_grace")) + 0.08)

func _point(button: Control, touch: bool, body := false) -> void:
	var target: Control = button
	if body:
		while target.get_parent() != null and not target.get_parent() is HBoxContainer:
			target = target.get_parent() as Control
	var point: Vector2 = get_viewport().get_final_transform() * (target.get_global_transform_with_canvas() * (target.size * 0.5))
	for down in [true, false]:
		if touch:
			var event := InputEventScreenTouch.new()
			event.position = point
			event.index = 0
			event.pressed = down
			await _event(event)
		else:
			var event := InputEventMouseButton.new()
			event.position = point
			event.global_position = point
			event.button_index = MOUSE_BUTTON_LEFT
			event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
			event.pressed = down
			await _event(event)

func _copy(root: Node) -> String:
	var result := ""
	for node in root.find_children("*", "Control", true, false):
		if node.is_visible_in_tree() and (node is Label or node is RichTextLabel or node is Button):
			result += tr(str(node.text)) + "\n"
	return result

func _shot(name: String) -> void:
	if output.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(output)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(output.path_join(name + ".png"))

func _run() -> void:
	if Save._name != "profile_offline_test" or not OS.get_cmdline_user_args().has("--corrupt-chest-qa"):
		get_tree().quit(2)
		return
	output = OS.get_environment("SVV_PLAYTEST_OUTPUT")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--corrupt-output="):
			output = arg.trim_prefix("--corrupt-output=")
	Save.set_setting("onboarded", true)
	Save.set_setting("privacy_seen", true)
	world = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(world)
	await _wait(0.6)
	get_window().title = "Votri Valley - QA Ruong Tha Hoa"
	Lang.set_language("vi")
	world.menus.show_class_select("mage")
	world.get_meta("gamepad").set("test_pad", true)
	await _wait()
	var saved_before: Variant = Save.setting("svv_offline_friends", {})
	_check(Town._svv_prontera_christmas_before_cutoff(1798649999.0)
		and not Town._svv_prontera_christmas_before_cutoff(1798650000.0)
		and not Town._svv_prontera_christmas_before_cutoff(1798650001.0), "christmas_ends_at_midnight_vietnam")
	if OS.get_cmdline_user_args().has("--mobile-layout-qa"):
		get_window().size = Vector2i(720, 405)
		await _wait(0.2)
	await _show()
	_check(get_viewport().gui_get_focus_owner() == _buttons()[0], "default_focus_hel")
	await _key(KEY_ENTER)
	_check(picked.is_empty() and world.menus.mode() == "corrupt", "native_grace_blocks_early_confirm")
	await _settle()
	var text := _copy(world.menus)
	_check(text.contains("Rương Tha Hóa") and not text.contains("Corrupt Chest"), "chest_title_vietnamese_in_real_menu")
	_check(text.contains("Lông Vũ Valkyrie") and not text.contains("Valkyrie's Feather"), "feather_vietnamese_in_real_menu")
	await _key(KEY_RIGHT)
	_check(get_viewport().gui_get_focus_owner() == _buttons()[1], "keyboard_right_selects_valhalla")
	if OS.get_cmdline_user_args().has("--mobile-layout-qa"):
		for button in _buttons():
			var bounds: Rect2 = button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, button.size)
			_check(get_viewport().get_visible_rect().encloses(bounds) and button.get_theme_font_size("font_size") >= 15, "mobile_visible_readable_path_button")
		await _shot("corrupt-mobile-landscape")
		get_window().size = Vector2i(390, 844)
		await _wait(0.2)
		world.menus.close()
		await _show()
		await _settle()
		var portrait_bounds: Rect2 = _buttons()[1].get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _buttons()[1].size)
		_check(get_viewport().get_visible_rect().encloses(portrait_bounds), "portrait_valhalla_button_inside_viewport")
		await _shot("corrupt-mobile-portrait")
		await _point(_buttons()[1], true)
		_check(picked == ["light"], "portrait_tap_confirms_valhalla")
		picked.clear()
		get_window().size = Vector2i(720, 405)
		await _wait(0.2)
		await _show()
		await _settle()
		await _key(KEY_RIGHT)
	await _shot("corrupt-valhalla-keyboard")
	await _key(KEY_ENTER)
	_check(picked == ["light"] and world.corrupt_auto == "light" and not get_tree().paused, "keyboard_enter_confirms_valhalla_once")
	await _show()
	await _settle()
	await _key(KEY_D)
	await _key(KEY_A)
	await _key(KEY_SPACE)
	_check(picked == ["light", "dark"], "keyboard_ad_space_confirms_hel_once")
	await _show()
	await _settle()
	await _key(KEY_TAB)
	_check(get_viewport().gui_get_focus_owner() == _buttons()[1], "tab_selects_valhalla")
	await _key(KEY_TAB, true)
	_check(get_viewport().gui_get_focus_owner() == _buttons()[0], "shift_tab_returns_hel")
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	_check(get_viewport().gui_get_focus_owner() == _buttons()[1], "dpad_right_selects_valhalla")
	await _pad(JOY_BUTTON_A)
	_check(picked.size() == 3 and picked[-1] == "light", "controller_a_confirms_valhalla_once")
	await _show()
	await _settle()
	await _axis(0.8)
	await _axis(0.58)
	await _axis(0.7)
	_check(get_viewport().gui_get_focus_owner() == _buttons()[1], "held_stick_jitter_does_not_toggle_twice")
	await _axis(0.0)
	await _axis(-0.8)
	_check(get_viewport().gui_get_focus_owner() == _buttons()[0], "stick_neutral_then_left_returns_hel")
	await _axis(0.0)
	await _pad(JOY_BUTTON_A)
	_check(picked.size() == 4 and picked[-1] == "dark", "stick_controller_hel_confirm_once")
	for touch in [false, true]:
		for side in [0, 1]:
			await _show()
			await _settle()
			var count := picked.size()
			await _point(_buttons()[side], touch)
			_check(picked.size() == count + 1 and picked[-1] == ("dark" if side == 0 else "light"), ("touch" if touch else "mouse") + "_button_" + str(side))
	for side in [0, 1]:
		await _show()
		await _settle()
		var count := picked.size()
		await _point(_buttons()[side], false, true)
		_check(picked.size() == count + 1 and picked[-1] == ("dark" if side == 0 else "light"), "mouse_native_card_body_" + str(side))
	await _show()
	await _settle()
	var stale: Button = _buttons()[1]
	var count := picked.size()
	# Exercise queued callbacks explicitly: this is a replay/transaction test,
	# separate from the physical input-pipeline cases above.
	stale.pressed.emit()
	stale.pressed.emit()
	_check(picked.size() == count + 1 and picked[-1] == "light", "queued_native_callback_cannot_choose_twice")
	_check(Save.setting("svv_offline_friends", {}) == saved_before, "friends_progress_untouched")
	await _show()
	await _settle()
	var move := InputEventMouseMotion.new()
	move.position = get_viewport().get_final_transform() * (_buttons()[1].get_global_transform_with_canvas() * (_buttons()[1].size * 0.5))
	move.global_position = move.position
	await _event(move)
	_check(get_viewport().gui_get_focus_owner() == _buttons()[1], "mouse_hover_updates_keyboard_choice")
	count = picked.size()
	await _key(KEY_ENTER)
	_check(picked.size() == count + 1 and picked[-1] == "light", "mouse_then_enter_confirms_hovered_path")
	# Exercise the native rewards as well as the callback-routing fixtures.
	world.menus.auto_pick = true
	world.training = true
	world.coop_classes.clear()
	world.set_stage(GameData.TRAINING_STAGE)
	world.start_run("mage")
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline and (not world.running or not is_instance_valid(world.player)):
		await get_tree().process_frame
	_check(world.running and is_instance_valid(world.player), "native_training_player_ready")
	if not is_instance_valid(world.player):
		get_tree().quit(1)
		return
	world.menus.auto_pick = false
	world.autopilot = false
	world.menus.close()
	world.corrupt_auto = ""
	var p: Player = world.player
	var marks: int = p.hel_marks
	var feathers: int = p.feathers
	var karma: int = world.karma.value
	world.karma.chest_choice(p.position, p)
	await _settle()
	await _key(KEY_ENTER)
	_check(p.hel_marks == marks + 1 and p.feathers == feathers and world.karma.value < karma, "native_hel_reward_and_karma_match_choice")
	world.menus.close()
	world.corrupt_auto = ""
	karma = world.karma.value
	world.karma.chest_choice(p.position, p)
	await _settle()
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_A)
	_check(p.feathers == feathers + 1 and p.hel_marks == marks + 1 and world.karma.value > karma, "native_valhalla_reward_and_karma_match_choice")
	world.menus.show_level_up([
		{"kind": "skill", "id": "recognized_spell", "level": 1, "from": 0, "rarity": 0},
		{"kind": "skill", "id": "mystical_amplification", "level": 1, "from": 0, "rarity": 0}
	])
	await _wait(1.0)
	text = _copy(world.menus)
	_check(text.contains("Thấu Hiểu Phép Thuật") and text.contains("Khuếch Đại Ma Thuật") and text.contains("Nội tại"), "both_passives_rendered_vietnamese_in_native_levelup")
	_check(not text.contains("Recognized Spell") and not text.contains("Mystical Amplification") and not text.contains("Wizard passive") and not text.contains("Passive:"), "reported_english_absent_from_native_cards")
	await _shot("native-passives-vietnamese")
	for id in ["recognized_spell", "mystical_amplification"]:
		var skill: Dictionary = GameData.SKILLS[id]
		print("CORRUPT_CHEST_QA TRANSLATION ", id, " ", tr(skill.name), " | ", tr(skill.desc))
		_check(tr(skill.name) != skill.name and not tr(skill.desc).begins_with("Passive") and not tr(skill.desc).begins_with("Wizard passive"), "translated_native_passive_" + id)
	if OS.get_cmdline_user_args().has("--mobile-layout-qa"):
		world.menus._close_chest()
		await _wait()
		var move_stick: MouseWalk = world.mouse_walk
		var mid: float = get_viewport().get_visible_rect().size.x * 0.5
		_check(move_stick._grabs_stick(move_stick.stick_center())
			and not move_stick._grabs_stick(Vector2(mid + 1.0, move_stick.stick_center().y)), "movement_stick_does_not_steal_camera_half")
		var touch := InputEventScreenTouch.new()
		touch.index = 0
		touch.pressed = true
		touch.position = get_viewport().get_final_transform() * move_stick.stick_center()
		await _event(touch)
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = touch.position + Vector2(45.0, 0.0)
		drag.relative = Vector2(45.0, 0.0)
		await _event(drag)
		_check(move_stick.input_vector(p.position).length() > 0.0, "virtual_stick_drags_to_move")
		var cancel := InputEventScreenTouch.new()
		cancel.index = 0
		cancel.position = drag.position
		cancel.canceled = true
		await _event(cancel)
		_check(move_stick.input_vector(p.position).is_zero_approx(), "canceled_touch_releases_movement")
	print("CORRUPT_CHEST_QA COMPLETE errors=", failures)
	get_tree().paused = false
	get_tree().quit(0 if failures == 0 else 1)
