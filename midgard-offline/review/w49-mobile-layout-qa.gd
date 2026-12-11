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

func _inside(c: Control) -> bool:
	if not is_instance_valid(c) or not c.is_visible_in_tree():
		return false
	var xf := c.get_global_transform_with_canvas()
	var rect := Rect2(xf * Vector2.ZERO,Vector2.ZERO).expand(xf * c.size)
	return get_viewport().get_visible_rect().grow(2).encloses(rect)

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
		if method == "show_wardrobe":
			var left := frame.find_child("WardrobeCharacterPreview",true,false) as Control
			var filters := frame.find_child("WardrobeTouchFilters",true,false) as Control
			var toggle := _button(frame,"Bộ lọc")
			_check(_inside(left) and is_instance_valid(toggle) and _inside(toggle) and left.get_global_rect().get_center().x < toggle.get_global_rect().get_center().x,"wardrobe_preview_left_filter_right")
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
	var ids: Array[String] = ["fire_bolt","cold_bolt","soul_strike"]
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
	var mouse: Node = world.mouse_walk
	mouse.call("_svv_sync_joypads",[] as Array[int])
	_check(mouse.call("_svv_sticks_available") and float(mouse.call("_svv_visible_stick_radius")) < float(mouse.call("stick_grab")),"combat_small_touch_rings")
	mouse.call("_svv_sync_joypads",[4] as Array[int])
	_check(not mouse.call("_svv_sticks_available") and not mouse.call("_grabs_stick",mouse.call("stick_center")),"combat_controller_hides_sticks")
	mouse.call("_svv_sync_joypads",[] as Array[int])
	_check(mouse.call("_svv_sticks_available"),"combat_controller_disconnect_restores_sticks")
	print("W49_MOBILE_LAYOUT COMPLETE errors=",failures)
	get_tree().quit(0 if failures == 0 else 1)
