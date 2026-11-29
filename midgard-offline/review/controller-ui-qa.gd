extends Node
## Real engine UI input test with synthetic joypad events; no physical pad claimed.
var failures := 0
var world: World
var pad: Node

func _check(ok: bool, label: String) -> void:
	print("CONTROLLER_UI_QA ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func _wait(seconds: float = 0.25) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _press(button: int) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame
	await _wait(0.1)

func _shot(name: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--controller-ui-output=") and DisplayServer.get_name() != "headless":
			var folder: String = arg.trim_prefix("--controller-ui-output=")
			DirAccess.make_dir_recursive_absolute(folder)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(folder.path_join(name + ".png"))

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	if Save._name != "profile_offline_test" or not OS.get_cmdline_user_args().has("--controller-ui-qa"):
		get_tree().quit(2)
		return
	Save.set_setting("onboarded", true)
	Save.set_setting("privacy_seen", true)
	world = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(world)
	await _wait(0.6)
	world.menus.show_class_select("mage")
	pad = world.get_meta("gamepad")
	pad.set("test_pad", true)
	await _wait()
	var chooser: Variant = world.menus._class_win
	var selected: int = chooser.selected
	pad.set("_nav_last", null)
	await _press(JOY_BUTTON_DPAD_RIGHT)
	_check(chooser.selected == selected + 1, "dpad_selects_next_native_character")
	await _press(JOY_BUTTON_DPAD_LEFT)
	_check(chooser.selected == selected, "dpad_selects_previous_native_character")
	_check(is_instance_valid(SVVUIAccess.toolbar), "unified_toolbar_exists")
	var old_strip: BaseButton = SVVSocialCleanup._find_donation_button(get_tree().root)
	_check(is_instance_valid(old_strip) and not old_strip.is_visible_in_tree(), "no_duplicate_coffee_save_or_heart")
	var root_window: Window = get_tree().root
	for resolution in [Vector2i(1280, 900), Vector2i(1280, 720), Vector2i(640, 360), Vector2i(390, 844)]:
		root_window.size = resolution
		await _wait(0.4)
		var controls: Array[Control] = []
		for child in SVVUIAccess.toolbar.get_children():
			if child is Control and child.is_visible_in_tree():
				controls.append(child)
		for i in controls.size():
			var rect: Rect2 = controls[i].get_global_rect()
			_check(Rect2(Vector2.ZERO, root_window.get_visible_rect().size).encloses(rect) and rect.end.x <= root_window.get_visible_rect().size.x - 64, "toolbar_within_safe_bounds_" + str(resolution))
			for j in range(i + 1, controls.size()):
				_check(not rect.intersects(controls[j].get_global_rect()), "toolbar_buttons_do_not_overlap_" + str(resolution))
		await _shot("toolbar-" + str(resolution.x) + "x" + str(resolution.y))
	root_window.size = Vector2i(1280, 900)
	await _wait(0.4)
	# Native resize rebuilds this widget; compare modal behavior against the
	# current instance after viewport tests, rather than the pre-resize widget.
	chooser = world.menus._class_win
	# Set the initial selection; activation and back go through real controller
	# events and the publisher's mouse/key synthesis, never pressed.emit().
	pad.call("_go_to", SVVSaveManager.open_button)
	await _press(JOY_BUTTON_A)
	_check(is_instance_valid(SVVSaveManager.dialog) and SVVSaveManager.dialog.visible, "controller_A_opens_save_manager")
	await _wait()
	var targets: Array = pad.call("_targets")
	_check(not targets.is_empty() and targets.all(func(c): return SVVSaveManager.dialog.is_ancestor_of(c)), "save_dialog_traps_pad_focus")
	SVVSaveManager.dialog.get_ok_button().grab_focus()
	await _press(JOY_BUTTON_A)
	_check(not SVVSaveManager.dialog.visible, "controller_A_activates_embedded_dialog_button")
	await _wait()
	pad.call("_go_to", SVVSaveManager.open_button)
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_B)
	_check(not SVVSaveManager.dialog.visible, "controller_B_closes_save_manager")
	await _wait()
	pad.call("_go_to", SVVAssistant.open_button)
	await _press(JOY_BUTTON_A)
	_check(SVVAssistant.panel.visible, "controller_A_opens_friends")
	targets = pad.call("_targets")
	_check(not targets.is_empty() and targets.all(func(c): return SVVAssistant.panel.is_ancestor_of(c)), "friends_dialog_traps_pad_focus")
	if not targets.is_empty():
		pad.call("_go_to", targets[0])
		await _press(JOY_BUTTON_DPAD_DOWN)
		_check(pad.get("_nav_last") != targets[0] and targets.has(pad.get("_nav_last")), "dpad_navigates_friend_controls")
	await _shot("friends-controller")
	await _press(JOY_BUTTON_B)
	_check(not SVVAssistant.panel.visible and not get_tree().paused, "controller_B_closes_friends_and_restores_pause")
	_check(is_instance_valid(chooser) and chooser == world.menus._class_win, "modal_buttons_do_not_rebuild_background_character_ui")
	chooser = world.menus._class_win
	var after_friends: int = chooser.selected
	await _press(JOY_BUTTON_DPAD_RIGHT)
	_check(chooser.selected == after_friends + 1, "character_navigation_resumes_after_closing_friends")
	await _press(JOY_BUTTON_DPAD_LEFT)
	world.menus.show_options("sound")
	await _wait()
	targets = pad.call("_targets")
	var sliders: Array = targets.filter(func(c): return c is Slider)
	_check(not sliders.is_empty(), "native_options_sliders_reachable_by_pad")
	if not sliders.is_empty():
		var slider: Slider = sliders[0]
		var before: float = slider.value
		pad.call("_go_to", slider)
		await _press(JOY_BUTTON_DPAD_LEFT if before > slider.min_value else JOY_BUTTON_DPAD_RIGHT)
		_check(not is_equal_approx(slider.value, before), "dpad_changes_native_options_slider")
	await _press(JOY_BUTTON_B)
	_check(not is_instance_valid(world.menus.get("_options")) or not world.menus.get("_options").is_visible_in_tree(), "controller_B_closes_native_options")
	world.enter_town("mage")
	await _wait(0.5)
	await _press(JOY_BUTTON_LEFT_STICK)
	_check(is_instance_valid(SVVUIAccess.controller_menu) and SVVUIAccess.controller_menu.visible and get_tree().paused, "L3_opens_safe_controller_menu_in_town")
	targets = pad.call("_targets")
	var quick_coop: Array = targets.filter(func(c): return str(c.get_meta("svv_controller_action", "")) == "coop")
	_check(quick_coop.size() == 1, "coop_accessible_by_controller_from_town")
	if quick_coop.size() == 1:
		quick_coop[0].grab_focus()
		await _press(JOY_BUTTON_A)
		_check(SVVLocalCoop.dialog.visible and not get_tree().paused, "controller_A_opens_coop_and_restores_pause")
		targets = pad.call("_targets")
		_check(not targets.is_empty() and targets.all(func(c): return SVVLocalCoop.dialog.is_ancestor_of(c)), "coop_modal_traps_controller_focus")
		for step in range(3):
			await _press(JOY_BUTTON_DPAD_DOWN)
		_check(not SVVLocalCoop.input_box.has_focus() and not SVVLocalCoop.output_box.has_focus(), "coop_dpad_does_not_get_trapped_in_code_editors")
		var coop_boss_before: int = SVVLocalCoop.boss_picker.selected
		SVVLocalCoop.boss_picker.grab_focus()
		await _press(JOY_BUTTON_A)
		_check(SVVLocalCoop.boss_picker.get_popup().visible, "controller_opens_coop_boss_dropdown")
		await _press(JOY_BUTTON_DPAD_DOWN)
		await _press(JOY_BUTTON_A)
		_check(SVVLocalCoop.boss_picker.selected != coop_boss_before and not world.running, "controller_selects_coop_boss_without_starting")
		await _shot("coop-controller")
		await _press(JOY_BUTTON_B)
		_check(not SVVLocalCoop.dialog.visible, "controller_B_closes_coop")
	await _press(JOY_BUTTON_LEFT_STICK)
	targets = pad.call("_targets")
	var quick_save: Array = targets.filter(func(c): return str(c.get_meta("svv_controller_action", "")) == "save")
	_check(quick_save.size() == 1, "save_accessible_by_controller_from_town")
	if quick_save.size() == 1:
		quick_save[0].grab_focus()
		await _press(JOY_BUTTON_A)
		_check(SVVSaveManager.dialog.visible and not get_tree().paused, "quick_save_opens_manager_and_restores_pause")
		await _press(JOY_BUTTON_B)
	await _press(JOY_BUTTON_LEFT_STICK)
	targets = pad.call("_targets")
	var quick_events: Array = targets.filter(func(c): return str(c.get_meta("svv_controller_action", "")) == "events")
	_check(quick_events.size() == 1 and not quick_events[0].disabled, "destinations_accessible_by_controller_from_town")
	if quick_events.size() == 1:
		quick_events[0].grab_focus()
		await _press(JOY_BUTTON_A)
	_check(world.menus.mode() == "teleporter" and not get_tree().paused, "quick_menu_opens_original_destination_hub")
	await _wait()
	targets = pad.call("_targets")
	_check(targets.any(func(c): return str(c.get_meta("svv_destination", "")) == "training"), "native_training_card_reachable_by_pad")
	_check(targets.any(func(c): return str(c.get_meta("svv_destination", "")) == "festival"), "native_festival_card_reachable_by_pad")
	var mvp: Button = SVVOfflineEvents.shared_mvp_button
	_check(is_instance_valid(mvp) and targets.has(mvp), "native_mvp_card_reachable_by_pad")
	if is_instance_valid(mvp):
		pad.call("_go_to", mvp)
		await _press(JOY_BUTTON_A)
		_check(is_instance_valid(SVVOfflineEvents.shared_mvp_dialog) and SVVOfflineEvents.shared_mvp_dialog.visible, "controller_A_opens_mvp_picker")
		await _wait()
		targets = pad.call("_targets")
		_check(targets.all(func(c): return SVVOfflineEvents.shared_mvp_dialog.is_ancestor_of(c)), "mvp_picker_traps_pad_focus")
		var picker: OptionButton = SVVOfflineEvents.shared_mvp_picker
		var initial: int = picker.selected
		picker.grab_focus()
		await _press(JOY_BUTTON_A)
		_check(picker.get_popup().visible, "controller_opens_boss_dropdown")
		await _press(JOY_BUTTON_DPAD_DOWN)
		await _press(JOY_BUTTON_DPAD_DOWN)
		await _press(JOY_BUTTON_A)
		_check(not picker.get_popup().visible and picker.selected != initial and not world.running, "controller_selects_boss_without_starting_fight")
		await _press(JOY_BUTTON_B)
		_check(not SVVOfflineEvents.shared_mvp_dialog.visible, "controller_B_closes_mvp_picker")
	await _shot("native-hub-controller")
	# Import/reload recreates World while autoload toolbar buttons survive.
	world.queue_free()
	await _wait(0.4)
	world = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(world)
	await _wait(0.6)
	world.menus.show_class_select("mage")
	await _wait(0.3)
	_check(is_instance_valid(SVVUIAccess._discord_source) and world.is_ancestor_of(SVVUIAccess._discord_source), "toolbar_rebinds_native_source_after_world_reload")
	old_strip = SVVSocialCleanup._find_donation_button(get_tree().root)
	_check(is_instance_valid(old_strip) and not old_strip.is_visible_in_tree() and SVVSaveManager.open_button.get_parent() == SVVUIAccess.toolbar, "reload_preserves_one_save_toolbar")
	print("CONTROLLER_UI_QA COMPLETE errors=", failures)
	get_tree().quit(0 if failures == 0 else 1)
