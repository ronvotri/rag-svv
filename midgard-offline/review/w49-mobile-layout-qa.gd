extends Node
## Real Godot controls in an isolated simulated touch viewport. No phone claimed.
var failures := 0
var world: World

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()

func _wait(seconds: float = 0.4) -> void:
	await get_tree().create_timer(seconds,true,false,true).timeout

func _check(ok: bool, marker: String) -> void:
	print("W49_MOBILE_LAYOUT ","PASS " if ok else "FAIL ",marker)
	if not ok:
		failures += 1

func _tap(control: Control) -> void:
	var pos := get_viewport().get_final_transform() * (control.get_global_transform_with_canvas() * (control.size * 0.5))
	for down in [true,false]:
		var event := InputEventScreenTouch.new()
		event.position = pos
		event.pressed = down
		Input.parse_input_event(event)
		await get_tree().process_frame
	await _wait()

func _canvas_rect(c: Control) -> Rect2:
	var xf := c.get_global_transform_with_canvas()
	return Rect2(xf * Vector2.ZERO,Vector2.ZERO).expand(xf * c.size)

func _inside(c: Control) -> bool:
	if not is_instance_valid(c) or not c.is_visible_in_tree():
		return false
	return get_viewport().get_visible_rect().grow(2).encloses(_canvas_rect(c))

func _inside_scroll(c: Control, scroll: ScrollContainer) -> bool:
	return _inside(c) and _inside(scroll) and _canvas_rect(scroll).grow(2).encloses(_canvas_rect(c))

func _geometry(c: Control) -> String:
	if not is_instance_valid(c):
		return "missing"
	return "%s visible=%s" % [str(_canvas_rect(c)), str(c.is_visible_in_tree())]

func _button(root: Node, label: String) -> Button:
	for child in root.find_children("*","Button",true,false):
		if child.is_visible_in_tree() and str(child.text) == label:
			return child
	return null

func _open_tab(menu: Node, method: String) -> bool:
	for info in menu.get_method_list():
		if str(info.name) != method:
			continue
		var required: int = info.args.size() - info.default_args.size()
		if required == 0:
			menu.call(method)
			return true
		if required == 1 and str(info.args[0].type) in [str(TYPE_STRING),str(TYPE_NIL)]:
			menu.call(method,"swordsman")
			return true
	return false

func _run() -> void:
	if Save._name != "profile_offline_test" or OS.get_environment("SVV_W49_TOUCH_QA") != "1" or not OS.get_cmdline_user_args().has("--w49-mobile-layout-qa"):
		get_tree().quit(2)
		return
	Save.set_setting("onboarded",true)
	Save.set_setting("privacy_seen",true)
	world = load("res://scenes/main.tscn").instantiate() as World
	get_tree().root.add_child(world)
	await _wait()
	Lang.set_language("vi")
	get_window().content_scale_size = Vector2i(844,390)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	get_window().size = Vector2i(844,390)
	world.enter_town("swordsman")
	await _wait()
	var menus: Node = world.menus
	menus.call("close")
	_check(MouseWalk.touch(),"simulated_touch_predicate")
	# Authored isolated controls check the row interception independently of
	# physical devices; the real two-process co-op probe tests the room itself.
	var fixture := VBoxContainer.new()
	add_child(fixture)
	var party_title := Label.new()
	party_title.text = "Tổ đội Co-op"
	fixture.add_child(party_title)
	var host_row := Button.new()
	host_row.text = "Tạo phòng"
	fixture.add_child(host_row)
	var join_row := Button.new()
	join_row.text = "Tham gia bằng mã"
	fixture.add_child(join_row)
	var online_heading := Label.new()
	online_heading.text = "Prontera trực tuyến"
	fixture.add_child(online_heading)
	var online_row := Button.new()
	online_row.text = "Kênh online (không khả dụng)"
	fixture.add_child(online_row)
	var access: Node = get_node("/root/SVVUIAccess")
	access._translate_reported_menu(fixture)
	_check(host_row.get_meta("svv_lydia_local_action", "") == "host" and join_row.get_meta("svv_lydia_local_action", "") == "join","lydia_local_row_bindings_fixture")
	_check(not online_heading.visible and not online_row.visible and online_row.disabled,"lydia_online_rows_retired_fixture")
	_check(access._reported_ui_copy("Tier 0 of 6",false,true) == "Bậc 0/6","aruna_formatted_tier_fixture")
	_check(access._reported_ui_copy("Altar of Freyr",false,true) == "Bàn thờ Freyr","aruna_altar_name_fixture")
	_check(access._reported_ui_copy("No prizes: just for testing",false,false,true) == "Không có thưởng; chỉ dùng để luyện tập.","nearq_training_copy_fixture")
	fixture.queue_free()
	await get_tree().process_frame
	var town_mouse := world.mouse_walk
	town_mouse._svv_sync_joypads([])
	_check(is_instance_valid(town_mouse._pad) and town_mouse._svv_sticks_available() and town_mouse._grabs_stick(town_mouse.stick_center()),"town_touch_stick_available")
	# Simulate a controller that was previously active, then a real touch.
	# Do not fake a connected device for the OS.
	town_mouse._svv_sync_joypads([4])
	var touch_pos := get_viewport().get_final_transform() * town_mouse.stick_center()
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.position = touch_pos
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().process_frame
	_check(town_mouse._svv_sticks_available(),"town_first_touch_restores_controls")
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = touch_pos + Vector2(24,0)
	drag.relative = Vector2(24,0)
	Input.parse_input_event(drag)
	await _wait(0.25)
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = drag.position
	Input.parse_input_event(up)
	await _wait()
	_check(town_mouse._move_finger == -1 and not town_mouse._stick,"town_touch_release_clears_input")
	for method in ["_show_title_effects","_show_outfits","_show_auras","_show_name_look","show_titles","show_wardrobe"]:
		var invoked := _open_tab(menus,method)
		_check(invoked,"wardrobe_native_route_"+method)
		if not invoked:
			continue
		await _wait()
		var frame := menus.find_child("WardrobeTouchWindow",true,false) as Control
		var scroll := frame.find_child("WardrobeTouchScroll",true,false) as ScrollContainer if is_instance_valid(frame) else null
		_check(_inside(frame) and _inside(scroll),"wardrobe_frame_inside_"+method)
		if not is_instance_valid(frame):
			continue
		if method in ["show_titles","_show_title_effects"]:
			var primary := frame.find_child("WardrobePrimaryList",true,false) as ScrollContainer
			var fill_ok := false
			if is_instance_valid(primary) and is_instance_valid(scroll):
				var primary_rect := _canvas_rect(primary)
				var outer_rect := _canvas_rect(scroll)
				fill_ok = primary_rect.size.y > outer_rect.size.y * 0.55 and primary_rect.end.y >= outer_rect.end.y - 14.0 and primary_rect.end.y <= outer_rect.end.y + 2.0
				print("W49_MOBILE_LAYOUT GEOMETRY primary=",primary_rect," outer=",outer_rect)
			_check(fill_ok,"wardrobe_collection_uses_height_"+method)
		if method == "show_wardrobe":
			var left := frame.find_child("WardrobeCharacterPreview",true,false) as Control
			var filters := frame.find_child("WardrobeTouchFilters",true,false) as Control
			var toggle := _button(frame,"Bộ lọc")
			# The two-column HBox can stretch to the entire scrollable grid height.
			# Require the actual preview and toggle to fit in the visible scroll
			# viewport, not the offscreen bottom of their scrollable column.
			var preview := left.get_child(0) as Control if is_instance_valid(left) and left.get_child_count() > 0 else null
			var options := left.get_child(1) as ScrollContainer if is_instance_valid(left) and left.get_child_count() > 1 else null
			print("W49_MOBILE_LAYOUT GEOMETRY viewport=",get_viewport().get_visible_rect()," scroll=",_geometry(scroll)," left=",_geometry(left)," preview=",_geometry(preview)," toggle=",_geometry(toggle)," options=",_geometry(options))
			var position_ok := false
			if is_instance_valid(left) and left.is_visible_in_tree() and _inside_scroll(preview,scroll) and _inside_scroll(toggle,scroll):
				var left_rect := _canvas_rect(left)
				var scroll_rect := _canvas_rect(scroll)
				var preview_rect := _canvas_rect(preview)
				var toggle_rect := _canvas_rect(toggle)
				position_ok = left_rect.position.x >= scroll_rect.position.x - 2.0 and left_rect.end.x <= toggle_rect.position.x + 2.0 and preview_rect.position.x >= left_rect.position.x - 2.0 and preview_rect.end.x <= left_rect.end.x + 2.0
			_check(position_ok,"wardrobe_preview_left_filter_right")
			_check(is_instance_valid(preview) and preview.size.x >= 130.0 and preview.size.y >= 110.0,"wardrobe_larger_character_preview_frame")
			# The lower controls may scroll, but must be reachable without
			# leaving the left column or the outer scroll viewport.
			var options_ok := false
			if is_instance_valid(options) and options.is_visible_in_tree() and is_instance_valid(scroll):
				scroll.ensure_control_visible(options)
				await _wait()
				var options_rect := _canvas_rect(options)
				var visible_rect := _canvas_rect(scroll).intersection(get_viewport().get_visible_rect())
				var exposed := options_rect.intersection(visible_rect)
				var column_rect := _canvas_rect(left)
				options_ok = options_rect.size.x > 0.0 and options_rect.size.y > 0.0 and options_rect.position.x >= column_rect.position.x - 2.0 and options_rect.end.x <= column_rect.end.x + 2.0 and exposed.size.x >= options_rect.size.x - 2.0 and exposed.size.y >= minf(options_rect.size.y,visible_rect.size.y) - 2.0
				print("W49_MOBILE_LAYOUT GEOMETRY options_reachable=",_geometry(options)," exposed=",exposed)
				scroll.scroll_vertical = 0
				scroll.scroll_horizontal = 0
				await _wait()
			_check(options_ok,"wardrobe_left_options_scroll_reachable")
			_check(is_instance_valid(filters) and not filters.visible,"wardrobe_filter_collapsed")
			if is_instance_valid(toggle) and is_instance_valid(filters):
				await _tap(toggle)
				_check(filters.visible,"wardrobe_filter_real_touch_open")
				await _tap(toggle)
				_check(not filters.visible,"wardrobe_filter_real_touch_close")
		# Use the exact authored closet close callable. This checks layout,
		# not six manual tab-button input paths.
		var close: Callable = frame.get_meta("svv_closet_close",Callable())
		_check(close.is_valid(),"wardrobe_close_route_"+method)
		if close.is_valid():
			close.call()
		await _wait()
	menus.call("close")
	_check(not world.hud._root.visible,"combat_hud_hidden_before_player")
	world.start_run("mage")
	await _wait(1.0)
	if not is_instance_valid(world.player):
		_check(false,"live_player_created")
		get_tree().quit(1)
		return
	# Use the real skill chooser and real touch event on its first option.
	if menus.mode() != "closed":
		await _wait()
		var cards: Array = menus.get("_cards")
		if not cards.is_empty() and cards[0] is Control:
			await _tap(cards[0])
	menus.call("close")
	get_tree().paused = false
	await _wait()
	var hud: Control = world.hud._root
	var equip := hud.find_child("EquipTouch",true,false) as Button
	var options := hud.find_child("OptionsTouch",true,false) as Button
	var minimap: Control = world.hud._time_window
	_check(hud.visible and _inside(world.hud._basic) and world.hud._basic.size.y <= 50,"combat_compact_live_status")
	_check(_inside(equip) and _inside(options) and equip.size.y <= 44 and options.size.y <= 44,"combat_two_small_action_buttons")
	_check(hud.find_child("MapTouch",true,false) == null and hud.find_child("PauseTouch",true,false) == null,"combat_no_obsolete_map_or_pause_buttons")
	_check(_inside(minimap) and minimap.get_global_rect().get_center().x > get_viewport().get_visible_rect().size.x*0.5,"combat_native_minimap_visible_right")
	var mouse := world.mouse_walk
	mouse._svv_sync_joypads([])
	_check(mouse._svv_sticks_available() and mouse._svv_visible_stick_radius() < MouseWalk.stick_grab(),"combat_small_touch_rings")
	mouse._svv_sync_joypads([4])
	_check(not mouse._svv_sticks_available() and not mouse._grabs_stick(mouse.stick_center()),"combat_controller_hides_sticks")
	mouse._svv_sync_joypads([])
	_check(mouse._svv_sticks_available(),"combat_controller_disconnect_restores_sticks")
	print("W49_MOBILE_LAYOUT COMPLETE errors=",failures)
	get_tree().quit(0 if failures == 0 else 1)
