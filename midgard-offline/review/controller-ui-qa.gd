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

func _press_key(code: int) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame
	await _wait(0.1)

func _qa_viewport_bounds(control: Control) -> Rect2:
	# Independent check using the four corners in viewport coordinates.
	var canvas_xform: Transform2D = control.get_global_transform_with_canvas()
	var p0: Vector2 = canvas_xform * Vector2.ZERO
	var p1: Vector2 = canvas_xform * Vector2(control.size.x, 0.0)
	var p2: Vector2 = canvas_xform * Vector2(0.0, control.size.y)
	var p3: Vector2 = canvas_xform * control.size
	return Rect2(p0, Vector2.ZERO).expand(p1).expand(p2).expand(p3)


func _check_no_town_friends(label: String) -> void:
	var town: Node = SVVCompanionTown._town()
	_check(is_instance_valid(town), label + "_native_town_exists")
	if not is_instance_valid(town):
		return
	var found: Array[String] = []
	for node in town.find_children("*", "", true, false):
		if node.has_meta("svv_friend_head") or str(node.name).ends_with("FriendNPC") or str(node.name) == "MiraAcolyteNPC":
			found.append(str(node.name))
	_check(found.is_empty(), label + "_no_friend_sprite_or_nameplate_nodes")
	_check(SVVCompanionTown.npc_visuals.is_empty() and not is_instance_valid(SVVMiraTown.mira_visual), label + "_no_friend_registry")
	_check(not SVVMiraTown.npc_button.visible and SVVCompanionTown.fallback_buttons.values().all(func(b): return not b.visible), label + "_no_friend_fallback_buttons")


func _check_toolbar_native_overlap(label: String) -> void:
	if not SVVUIAccess.toolbar.is_visible_in_tree():
		_check(false, label + "_toolbar_visible")
		return
	_check(true, label + "_toolbar_visible")
	for child in SVVUIAccess.toolbar.get_children():
		if not child is Control or not child.is_visible_in_tree():
			continue
		var rect: Rect2 = _qa_viewport_bounds(child)
		_check(get_viewport().get_visible_rect().encloses(rect), label + "_button_in_viewport")
		for sibling in SVVUIAccess.toolbar.get_children():
			if sibling != child and sibling is Control and sibling.is_visible_in_tree():
				_check(not rect.intersects(_qa_viewport_bounds(sibling)), label + "_buttons_disjoint")
		for node in get_tree().root.find_children("*", "BaseButton", true, false):
			if not node.is_visible_in_tree() or SVVUIAccess.toolbar.is_ancestor_of(node) or node.get_viewport() != get_viewport():
				continue
			if rect.intersects(_qa_viewport_bounds(node as Control)):
				_check(false, label + "_overlaps_native_" + str(node.name))
				return
	_check(true, label + "_no_native_button_overlap")

func _shot(name: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--controller-ui-output=") and DisplayServer.get_name() != "headless":
			var folder: String = arg.trim_prefix("--controller-ui-output=")
			DirAccess.make_dir_recursive_absolute(folder)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(folder.path_join(name + ".png"))

func _check_reported_menu_copy() -> void:
	# Authored UI fixture for the exact screenshot strings. It is not a
	# claim that the publisher's native Shop purchase flow was exercised.
	var fixture := VBoxContainer.new()
	add_child(fixture)
	var shop := Label.new()
	shop.text = "Shop"
	fixture.add_child(shop)
	var promo := RichTextLabel.new()
	promo.bbcode_enabled = true
	promo.text = "[b]Coming soon: artist skins[/b]\nSkins hand-drawn by guest artists, no AI.\nMost of what you pay for each skin goes to its artist.\nAre you an artist and want to collaborate? Write to us on Discord."
	fixture.add_child(promo)
	var slot := Label.new()
	slot.text = "Miễn phí"
	fixture.add_child(slot)
	SVVUIAccess._translate_reported_menu(fixture)
	_check(shop.text == "Cửa hàng" and promo.text.begins_with("[b]Sắp ra mắt: trang phục từ họa sĩ[/b]"), "reported_copy_shop_title_markup")
	_check(promo.text.contains("không dùng AI.") and promo.text.contains("đến tay họa sĩ.") and promo.text.contains("qua Discord nhé."), "reported_copy_four_artist_lines")
	_check(slot.text == "Miễn phí", "reported_copy_free_item_untouched")
	var party := Label.new()
	party.text = "Party Co-op"
	fixture.add_child(party)
	var channel := Button.new()
	channel.text = "Xem các kênh"
	fixture.add_child(channel)
	SVVUIAccess._translate_reported_menu(fixture)
	_check(party.text == "Tổ đội Co-op" and slot.text == "Ô trống", "reported_copy_party_title_and_slot")
	_check(channel.disabled and channel.text == "Kênh online (không khả dụng)", "reported_copy_online_channel_disabled_in_party")
	fixture.queue_free()


func _check_gift_button_visible(button: Button) -> bool:
	var ready := is_instance_valid(button) and button.is_visible_in_tree()
	_check(ready, "class_giftcode_visible")
	return ready

func _check_native_updater_access() -> void:
	# Linux QA simulates only the native UI platform; no install or public request.
	var updater = get_node("/root/SVVClientUpdates")
	var previous_platform: String = updater.platform
	var previous_request: HTTPRequest = updater.request
	var previous_config: Dictionary = updater.config
	var previous_note: String = updater.note
	updater.platform = "android"
	updater.request = null
	updater.config = {"version": "qa", "sequence": 243017}
	var page := VBoxContainer.new()
	add_child(page)
	var heading := Label.new()
	heading.text = "Updates"
	page.add_child(heading)
	var card := VBoxContainer.new()
	page.add_child(card)
	var old_note := Label.new()
	old_note.text = "Bản game này không hỗ trợ cập nhật tự động."
	card.add_child(old_note)
	var old_button := Button.new()
	old_button.text = "Check for updates"
	card.add_child(old_button)
	var invoked := [false]
	old_button.pressed.connect(func(): invoked[0] = true)
	var slider := HSlider.new()
	page.add_child(slider)
	_check(updater.clean_legacy_options(page), "legacy_update_row_recognized")
	old_button.pressed.emit()
	_check(not heading.visible and not card.visible and old_button.disabled and not invoked[0] and slider.visible, "legacy_updater_retired_without_hiding_slider")
	page.queue_free()
	await _wait(0.4)
	var entry: Button = SVVUIAccess.update_button
	_check(is_instance_valid(entry) and entry.is_visible_in_tree(), "native_class_update_button_visible")
	if is_instance_valid(entry) and entry.is_visible_in_tree():
		pad.call("_go_to", entry)
		await _press(JOY_BUTTON_A)
		_check(is_instance_valid(updater.dialog) and updater.dialog.visible and updater.status.text.contains("Kênh:"), "native_class_update_opens_canonical_dialog")
		if is_instance_valid(updater.dialog):
			updater.dialog.hide()
	await _wait()
	world.menus.show_options("game")
	await _wait(0.4)
	var options: Control = world.menus.get("_options")
	var option_entry: Button = options.find_child("SVVOptionsUpdate", true, false) as Button if is_instance_valid(options) else null
	_check(is_instance_valid(option_entry) and option_entry.is_visible_in_tree(), "native_game_options_update_visible")
	if is_instance_valid(option_entry) and option_entry.is_visible_in_tree():
		option_entry.pressed.emit()
		await _wait()
		_check(is_instance_valid(updater.dialog) and updater.dialog.visible, "native_options_update_opens_canonical_dialog")
		if is_instance_valid(updater.dialog):
			updater.dialog.hide()
	await _press(JOY_BUTTON_B)
	updater.platform = previous_platform
	updater.request = previous_request
	updater.config = previous_config
	updater.note = previous_note
	await _wait()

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
	_check(SVVSocialCleanup.DISCORD_INVITE_URL == "https://discord.gg/z36Hb9775K", "owner_discord_invite")
	_check(SVVUIAccess.discord_button.icon != null and SVVUIAccess.discord_button.icon_alignment == HORIZONTAL_ALIGNMENT_CENTER and SVVUIAccess.discord_button.vertical_icon_alignment == VERTICAL_ALIGNMENT_CENTER, "discord_icon_centered")
	var discord_style: StyleBoxFlat = SVVUIAccess.discord_button.get_theme_stylebox("normal") as StyleBoxFlat
	_check(discord_style != null and discord_style.bg_color == Color("3746a4") and SVVUIAccess.discord_button.get_theme_color("icon_normal_color") == Color.WHITE, "discord_high_contrast_surface")
	_check_reported_menu_copy()
	await get_tree().process_frame
	# Pure geometry fixture: simulate the visible Shop in the top-right row.
	var occupied: Array[Rect2] = [Rect2(1100, 8, 110, 38)]
	var slot: Vector2 = SVVUIAccess._toolbar_slot(Vector2(1280, 720), Vector2(500, 38), occupied, true)
	_check(slot.is_finite() and not Rect2(slot, Vector2(500, 38)).intersects(occupied[0]), "toolbar_avoids_native_shop_fixture")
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
		if resolution.x >= 1280:
			_check_toolbar_native_overlap("class_" + str(resolution))
		await _shot("toolbar-" + str(resolution.x) + "x" + str(resolution.y))
	root_window.size = Vector2i(1280, 900)
	await _wait(0.4)
	var class_gift: Button = SVVUIAccess.gift_button
	if _check_gift_button_visible(class_gift):
		pad.call("_go_to", class_gift)
		await _press(JOY_BUTTON_A)
		var gift := get_node("/root/SVVGiftcode")
		_check(is_instance_valid(gift.dialog) and gift.dialog.visible,"controller_A_opens_giftcode_at_class_select")
		await _press(JOY_BUTTON_B)
		_check(not gift.dialog.visible,"controller_B_closes_giftcode")
	await _check_native_updater_access()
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
	_check(not SVVAssistant.open_button.is_visible_in_tree(), "friends_no_duplicate_toolbar_entry")
	var friends_rail: BaseButton
	for node in world.menus.find_children("*", "BaseButton", true, false):
		if node.is_visible_in_tree() and str(node.get_meta("rail", "")) == "friends":
			friends_rail = node
	_check(is_instance_valid(friends_rail), "native_friends_rail_available")
	pad.call("_go_to", friends_rail)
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
	SVVAssistant.open_button.pressed.emit()
	await _wait()
	_check(SVVAssistant.back_button.is_visible_in_tree() and SVVAssistant.panel.get_global_rect().encloses(SVVAssistant.back_button.get_global_rect()), "friends_fixed_back_visible")
	_check(SVVAssistant.status.text.begins_with("Đồng đội NPC:") and SVVAssistant._friend_rarity_label("Normal") == "Thường" and SVVAssistant._friend_rarity_label("Rare") == "Hiếm", "friends_labels_localized")
	SVVAssistant.entry.grab_focus()
	await _press_key(KEY_ESCAPE)
	_check(not SVVAssistant.panel.visible and not get_tree().paused, "escape_closes_friends_even_with_chat_focus")
	get_tree().paused = true
	SVVAssistant._open()
	await _press_key(KEY_ESCAPE)
	_check(not SVVAssistant.panel.visible and get_tree().paused, "escape_restores_preexisting_pause")
	get_tree().paused = false
	SVVAssistant._open()
	SVVAssistant.back_button.pressed.emit()
	_check(not SVVAssistant.panel.visible and not get_tree().paused, "fixed_back_button_closes_friends")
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
	await _wait(0.8)
	_check(not SVVAssistant.town_friend_visuals_enabled(), "friend_town_visuals_default_off")
	_check(SVVCompanionTown._town() != null and SVVCompanionTown.npc_visuals.is_empty() and not is_instance_valid(SVVMiraTown.mira_visual), "no_authored_friend_sprites_in_native_town")
	_check(not SVVMiraTown.npc_button.visible and SVVCompanionTown.fallback_buttons.values().all(func(b): return not b.visible), "no_town_friend_fallback_buttons")
	_check(SVVAssistant._friend_profile("acolyte").get("name") == "Mira" and SVVAssistant._portrait_texture("acolyte") != null, "friend_profiles_and_portraits_preserved")
	_check_no_town_friends("town_initial")
	_check(not world.town._hud_chan.is_visible_in_tree(), "offline_town_channel_hud_removed")
	_check(SVVAssistant.open_button.is_visible_in_tree() and not SVVUIAccess.discord_button.is_visible_in_tree(), "town_top_row_friends_and_no_duplicate_discord")
	var town_updater = get_node("/root/SVVClientUpdates")
	var town_platform: String = town_updater.platform
	town_updater.platform = "android"
	world.menus.show_town_menu()
	await _wait()
	var menu_copy: String = ""
	for node in world.menus.find_children("*", "Control", true, false):
		if node.is_visible_in_tree() and (node is Label or node is Button):
			menu_copy += tr(str(node.text)) + "\n"
	_check(not menu_copy.contains("Các kênh") and not menu_copy.contains("Báo lỗi") and not menu_copy.contains("Canales") and not menu_copy.contains("Reportar un problema"), "removed_town_menu_rows_absent")
	_check(menu_copy.contains("Discord") and menu_copy.contains("Cộng đồng Votri Valley"), "native_menu_retains_owner_discord")
	_check(menu_copy.contains("Cập nhật game"), "native_town_menu_update_visible")
	town_updater.platform = town_platform
	_check(not SVVSocialCleanup.is_donation_text(menu_copy), "town_menu_no_monetary_support")
	var fixture := Button.new()
	fixture.text = "Ủng hộ qua Ko-fi"
	add_child(fixture)
	var invoked := [false]
	fixture.pressed.connect(func(): invoked[0] = true)
	await _wait()
	fixture.pressed.emit()
	_check(fixture.disabled and not fixture.visible and fixture.focus_mode == Control.FOCUS_NONE and not invoked[0], "donation_callback_disconnected")
	fixture.show()
	_check(not fixture.visible, "donation_button_cannot_reappear")
	fixture.queue_free()
	_check(not SVVSocialCleanup.is_donation_text("Hỗ trợ hồi phục · 10 tim · Sao lưu · Discord"), "friendship_and_backup_not_monetization")
	await _shot("town-menu-cleanup")
	world.menus.show_friends()
	await _wait()
	_check(SVVAssistant.panel.visible, "town_menu_friends_opens_shared_npc_panel")
	SVVAssistant._close()
	world.menus.enter_town_mode()
	await _wait()
	# The earlier QA exercised four sizes in character select, but only one
	# in town. Reproduce the reported city HUD on wide, narrow landscape and
	# portrait viewports, checking actual native controls after each resize.
	for resolution in [Vector2i(1280, 900), Vector2i(1280, 720), Vector2i(960, 540), Vector2i(640, 360), Vector2i(390, 844)]:
		root_window.size = resolution
		await _wait(0.65)
		var label: String = "town_" + str(resolution)
		_check_no_town_friends(label)
		if SVVUIAccess.toolbar.is_visible_in_tree() or resolution.x >= 960:
			_check_toolbar_native_overlap(label)
		else:
			print("CONTROLLER_UI_QA NOTE ", label, " no safe toolbar slot; controller/side menu fallback")
		await _shot("town-" + str(resolution.x) + "x" + str(resolution.y))
	root_window.size = Vector2i(1280, 900)
	await _wait(0.5)
	_check_toolbar_native_overlap("town_restored")
	_check_no_town_friends("town_restored")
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
		_check(not SVVLocalCoop.input_box.visible and not SVVLocalCoop.output_box.visible and not SVVLocalCoop.boss_picker.visible, "coop_initial_menu_hides_advanced_controls")
		SVVLocalCoop.buttons.choose_join.grab_focus()
		await _press(JOY_BUTTON_A)
		var manual_join: bool = OS.has_feature("web") or SVVLocalCoop._manual_form
		var join_input_visible: bool = (SVVLocalCoop.input_box.visible and SVVLocalCoop.buttons.join.visible) if manual_join else (SVVLocalCoop.short_input.visible and SVVLocalCoop.buttons.join_short.visible and not SVVLocalCoop.input_box.visible)
		_check(join_input_visible and not SVVLocalCoop.output_box.visible, "coop_join_step_shows_only_input")
		if not manual_join:
			_check(SVVLocalCoop.short_input.max_length == 6 and SVVLocalCoop.short_pad.visible, "coop_native_join_six_digit_keypad")
			var first_digit: Button = SVVLocalCoop.short_pad.get_child(0) as Button
			first_digit.grab_focus()
			await _press(JOY_BUTTON_A)
			_check(SVVLocalCoop.short_input.text == "1", "coop_controller_A_enters_room_digit")
			SVVLocalCoop.short_input.clear()
		SVVLocalCoop.buttons.back_join.grab_focus()
		await _press(JOY_BUTTON_A)
		_check(not SVVLocalCoop.input_box.visible and SVVLocalCoop.buttons.host.visible, "coop_back_to_room_choices")
		SVVLocalCoop.buttons.activities.grab_focus()
		await _press(JOY_BUTTON_A)
		_check(not SVVLocalCoop.boss_picker.visible and not SVVLocalCoop.build_picker.visible and not SVVLocalCoop.input_box.visible, "coop_offline_activity_choices_hide_build_and_boss_until_needed")
		SVVLocalCoop.buttons.world_boss.grab_focus()
		await _press(JOY_BUTTON_A)
		var cards = SVVLocalCoop.boss_picker
		_check(cards.visible and cards.cards.size() == 6 and SVVLocalCoop.buttons.confirm_boss.visible, "controller_opens_six_boss_cards")
		_check(cards.cards.all(func(card): return card.icon != null and cards.sprite_keys.has(str(card.get_meta("svv_boss_id")))), "boss_cards_use_six_real_native_sprite_frames")
		_check(cards.cards.all(func(card): return not card.disabled), "boss_cards_native_roster_available")
		if cards.cards.size() == 6 and not cards.cards[1].disabled:
			cards.cards[1].grab_focus()
			await _press(JOY_BUTTON_A)
			_check(cards.selected_id() == "osiris" and cards.cards[1].button_pressed and not world.running, "controller_selects_osiris_card_without_starting")
		_check(SVVLocalCoop.buttons.confirm_boss.disabled, "boss_cards_no_branch_locks_confirm")
		# Isolated UI fixture only; not evidence of native item pickup.
		Save.set_setting(SVVCoopActivities.ENTRY_KEY, {"day": SVVCoopActivities.Entry.today(), "emp": 0, "branches": 1, "last_token": ""})
		SVVLocalCoop._refresh_ui()
		_check(not SVVLocalCoop.buttons.confirm_boss.disabled, "boss_cards_branch_enables_confirm_without_saved_build")
		SVVLocalCoop.buttons.back_boss.grab_focus()
		await _press(JOY_BUTTON_A)
		_check(not cards.visible and SVVLocalCoop.buttons.world_boss.visible, "boss_cards_back_to_activity_choices")
		_check(int(SVVCoopActivities.entry_balance().branches) == 1, "boss_cards_selection_and_back_do_not_spend_branch")
		SVVLocalCoop.buttons.world_boss.grab_focus()
		await _press(JOY_BUTTON_A)
		await _shot("coop-controller")
		await _press(JOY_BUTTON_B)
		_check(not SVVLocalCoop.dialog.visible, "controller_B_closes_coop")
	# The older preview flag below intentionally exercises the legacy QA
	# path. Check the actual player-facing quick picker separately.
	SVVCoopActivities.open_boss_menu()
	await _wait(0.3)
	var quick_dialog: ConfirmationDialog = SVVCoopActivities._quick_boss_dialog
	var quick_cards = SVVCoopActivities._quick_boss_picker
	_check(is_instance_valid(quick_dialog) and quick_dialog.visible and quick_cards.cards.size() == 6, "boss_cards_quick_dialog_six")
	_check(quick_cards.cards.all(func(card): return card.icon != null and quick_cards.sprite_keys.has(str(card.get_meta("svv_boss_id")))), "boss_cards_quick_six_native_textures")
	quick_cards.cards[2].grab_focus()
	await _press(JOY_BUTTON_A)
	_check(quick_cards.selected_id() == "eddga" and not world.running, "boss_cards_quick_select_eddga_without_launch")
	await _shot("quick-boss-cards")
	await _press(JOY_BUTTON_B)
	_check(not quick_dialog.visible and not world.running, "boss_cards_quick_back_no_launch")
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
	# 0.3.6.1 NearqWindow owns the tagged native cards. Its World Boss
	# callback deliberately opens the current offline six-card picker, not
	# the old isolated shared-MVP dropdown. Keep both actual routes tested.
	if ResourceLoader.exists("res://scripts/ui/nearq_window.gd"):
		var mvp_targets: Array = targets.filter(func(c): return c is Button and str(c.get_meta("svv_destination","")) == "world_boss")
		_check(mvp_targets.size() == 1 and not mvp_targets[0].disabled, "native_mvp_card_reachable_by_pad")
		if mvp_targets.size() == 1 and not mvp_targets[0].disabled:
			var balance_before: int = int(SVVCoopActivities.entry_balance().branches)
			pad.call("_go_to",mvp_targets[0])
			await _shot("native-hub-before-boss")
			await _press(JOY_BUTTON_A)
			var modern_dialog: ConfirmationDialog = SVVCoopActivities._quick_boss_dialog
			var modern_picker = SVVCoopActivities._quick_boss_picker
			var opened: bool = is_instance_valid(modern_dialog) and modern_dialog.visible and is_instance_valid(modern_picker)
			_check(opened,"controller_A_opens_mvp_picker")
			if opened:
				await _wait()
				targets = pad.call("_targets")
				_check(not targets.is_empty() and targets.all(func(c): return modern_dialog.is_ancestor_of(c)),"mvp_picker_traps_pad_focus")
				_check(modern_picker.cards.size() == 6 and modern_picker.cards.all(func(c): return c.icon != null and not c.disabled),"modern_mvp_six_selectable_native_cards")
				if modern_picker.cards.size() == 6:
					var other: Button = modern_picker.cards[1]
					_check(targets.has(other),"modern_mvp_other_card_in_pad_targets")
					pad.call("_go_to",other)
					await _press(JOY_BUTTON_A)
					_check(modern_picker.selected_id() == str(other.get_meta("svv_boss_id")) and other.button_pressed and not world.running,"controller_selects_boss_without_starting_fight")
				await _press(JOY_BUTTON_B)
				_check(not modern_dialog.visible,"controller_B_closes_mvp_picker")
				_check(int(SVVCoopActivities.entry_balance().branches) == balance_before and not world.running,"modern_mvp_back_preserves_branch_and_no_launch")
	else:
		var mvp: Button = SVVOfflineEvents.shared_mvp_button
		_check(is_instance_valid(mvp) and targets.has(mvp), "native_mvp_card_reachable_by_pad")
		if is_instance_valid(mvp):
			pad.call("_go_to", mvp)
			await _shot("native-hub-before-boss")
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
