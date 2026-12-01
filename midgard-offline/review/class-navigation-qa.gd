extends Node
var failures := 0

func _check(ok: bool, label: String) -> void:
	print("CLASS_NAV_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	if Save._name != "profile_offline_test" or not "--class-navigation-qa" in OS.get_cmdline_user_args():
		get_tree().quit(1)
		return
	Save.set_setting("intro_kafra_seen", true)
	Save.set_setting("privacy_seen", true)
	Save.set_setting("onboarded", true)
	var world: World = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(world)
	await get_tree().create_timer(0.2).timeout
	world.menus.show_class_select("mage")
	for frame in range(10):
		await get_tree().process_frame
	if OS.get_cmdline_user_args().has("--offline-web-ui-review"):
		var backup: BaseButton = SVVSocialCleanup._find_donation_button(get_tree().root)
		_check(is_instance_valid(backup) and str(backup.name) == "SVVSaveBackupButton" and backup.text == "Sao lưu", "web_backup_replaces_coffee_in_preview")
		_check(is_instance_valid(SVVUIAccess.toolbar) and not backup.is_visible_in_tree(), "legacy_strip_replaced_by_one_toolbar")
		if is_instance_valid(SVVUIAccess.toolbar):
			_check(not SVVUIAccess.discord_button.is_visible_in_tree() and not SVVAssistant.open_button.is_visible_in_tree() and SVVSaveManager.open_button.get_parent() == SVVUIAccess.toolbar, "one_backup_button_no_duplicate_discord_or_friends")
			SVVSaveManager.open_button.pressed.emit()
			await get_tree().process_frame
			_check(is_instance_valid(SVVSaveManager.dialog) and SVVSaveManager.dialog.visible, "backup_button_opens_real_save_manager")
			if is_instance_valid(SVVSaveManager.dialog):
				SVVSaveManager.dialog.hide()
	var chooser = world.menus._class_win
	_check(is_instance_valid(chooser), "native_class_selector")
	if not is_instance_valid(chooser):
		get_tree().quit(1)
		return
	for pair in [chooser._page_buttons, chooser._move_buttons]:
		_check(pair.size() == 2, "native_arrow_pair")
		for arrow in pair:
			_check(arrow.text == "" and arrow.icon != null and arrow.pressed.get_connections().size() >= 2, "font_independent_icon_and_native_callback")
	var left: Button = chooser._move_buttons[0]
	var right: Button = chooser._move_buttons[1]
	var outer: Button = chooser._page_buttons[0]
	_check(left.size == outer.size and right.size == outer.size, "interior_arrows_match_outer_button_sizes")
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var lower_style: StyleBox = left.get_theme_stylebox(state)
		var outer_style: StyleBox = outer.get_theme_stylebox(state)
		_check(lower_style.get_class() == outer_style.get_class() and lower_style.get_minimum_size() == outer_style.get_minimum_size(), "interior_arrows_match_outer_style_" + state)
	_check(left.size == right.size and not left.expand_icon and not right.expand_icon and left.get_theme_constant("icon_max_width") == right.get_theme_constant("icon_max_width"), "interior_arrows_have_equal_fixed_icon_and_button_sizes")
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		_check(left.get_theme_stylebox(state).get_minimum_size() == right.get_theme_stylebox(state).get_minimum_size() and left.get_theme_stylebox(state).get_minimum_size() == left.get_theme_stylebox("normal").get_minimum_size(), "arrow_padding_same_in_" + state)
	var previous_index: int = chooser.selected
	var previous_id: String = str(chooser._ids[previous_index])
	_check(left.visible and not left.disabled, "interior_left_arrow_visible_and_enabled")
	if not left.disabled:
		left.pressed.emit()
		for frame in range(3):
			await get_tree().process_frame
		_check(chooser.selected == previous_index - 1 and str(chooser._ids[chooser.selected]) == previous_id, "left_moves_actual_selected_character")
		_check((Save.setting("class_order", []) as Array).has(previous_id), "native_character_order_saved")
	var page_before: int = chooser._page()
	chooser._page_buttons[1].pressed.emit()
	await get_tree().process_frame
	_check(chooser._page() != page_before, "outer_right_changes_native_page")
	chooser._page_buttons[0].pressed.emit()
	await get_tree().process_frame
	_check(chooser._page() == page_before, "outer_left_returns_native_page")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--class-nav-output=") and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var path: String = argument.trim_prefix("--class-nav-output=")
			_check(get_viewport().get_texture().get_image().save_png(path) == OK, "actual_selector_screenshot")
	print("CLASS_NAV_QA COMPLETE errors=", failures)
	get_tree().quit(0 if failures == 0 else 1)
