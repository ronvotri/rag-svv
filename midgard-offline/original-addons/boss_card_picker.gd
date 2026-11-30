extends VBoxContainer
## Shared visual MVP selection. No world spawn, matchmaking, save or network mutation.
signal selection_changed(index: int)
const BOSS_IDS := ["baphomet", "osiris", "eddga", "mistress", "maya", "dark_lord"]
const BOSS_NAMES := ["Baphomet", "Osiris", "Eddga", "Mistress", "Maya", "Dark Lord"]
var selected := -1
var cards: Array[Button] = []
var sprite_keys: Dictionary = {}
var _grid: GridContainer
var _selection_label: Label
var _group: ButtonGroup

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	add_child(_grid)
	_group = ButtonGroup.new()
	for i in range(BOSS_IDS.size()):
		var card := Button.new()
		card.name = "Boss_" + BOSS_IDS[i]
		card.set_meta("svv_boss_id", BOSS_IDS[i])
		card.text = BOSS_NAMES[i]
		card.custom_minimum_size = Vector2(110, 112)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.toggle_mode = true
		card.button_group = _group
		card.alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		card.expand_icon = true
		card.add_theme_constant_override("icon_max_width", 78)
		card.add_theme_font_size_override("font_size", 16)
		card.add_theme_stylebox_override("normal", _surface("eef4ff", "a3b9e6"))
		card.add_theme_stylebox_override("hover", _surface("dce9ff", "7196d6"))
		card.add_theme_stylebox_override("pressed", _surface("fff2c9", "c79230"))
		card.add_theme_stylebox_override("hover_pressed", _surface("fff2c9", "c79230"))
		for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			card.add_theme_color_override(key, Color("253d74"))
		for key in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
			card.add_theme_color_override(key, Color.WHITE)
		card.pressed.connect(select_boss.bind(i))
		_grid.add_child(card)
		cards.append(card)
	_selection_label = Label.new()
	_selection_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_selection_label)
	select_boss(0)

func _surface(background: String, border: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(background)
	style.border_color = Color(border)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(6)
	return style

func fit_width(width: float) -> void:
	if is_instance_valid(_grid):
		_grid.columns = clampi(int((width + 8.0) / 118.0), 1, 3)

func configure(world: World) -> void:
	if not is_instance_valid(world):
		return
	for i in range(cards.size()):
		var card: Button = cards[i]
		var id: String = BOSS_IDS[i]
		card.disabled = not world.raid.supports(id)
		if card.icon == null and DisplayServer.get_name() != "headless":
			card.icon = _native_portrait(id)
		card.text = BOSS_NAMES[i]
		if card.disabled:
			card.text += "\nChưa mở"
		elif card.icon == null and DisplayServer.get_name() != "headless":
			card.text += "\nChưa có ảnh"
		card.tooltip_text = "Boss hoặc bản đồ gốc chưa sẵn sàng." if card.disabled else BOSS_NAMES[i]
	if not has_selection():
		selected = -1
		for i in range(cards.size()):
			if not cards[i].disabled:
				select_boss(i)
				break
	if not has_selection():
		_selection_label.text = "Chưa có boss khả dụng."

func has_selection() -> bool:
	return selected >= 0 and selected < cards.size() and not cards[selected].disabled

func selected_id() -> String:
	return BOSS_IDS[selected] if has_selection() else ""

func select_boss(index: int) -> void:
	if index < 0 or index >= cards.size() or cards[index].disabled:
		return
	selected = index
	for i in range(cards.size()):
		cards[i].set_pressed_no_signal(i == selected)
	_selection_label.text = "Đã chọn: " + BOSS_NAMES[selected]
	selection_changed.emit(selected)

func _native_portrait(boss_id: String) -> Texture2D:
	# The existing RoVisual factory supplies the real game frame. Only exact
	# boss ID aliases and an explicitly named native sprite field are tried.
	var candidates: Array[String] = [boss_id, "mob_" + boss_id]
	var raid: Variant = GameData.RAIDS.get(boss_id, {})
	if raid is Dictionary:
		var declared: Variant = raid.get("sprite", "")
		if (declared is String or declared is StringName) and not str(declared).is_empty():
			candidates.append(str(declared))
	for key in candidates:
		if not RoAssets.has_sprite(key):
			continue
		var source = RoAssets.sprite([key])
		if source == null:
			continue
		var holder := Node3D.new()
		holder.visible = false
		add_child(holder)
		var visual := RoVisual.new()
		holder.add_child(visual)
		visual.setup(source, Color.WHITE, 40)
		var result: Texture2D = null
		if visual.sprite is Sprite3D and visual.sprite.texture != null:
			var frame: Image = visual.sprite.texture.get_image()
			if frame != null and not frame.is_empty():
				var bounds: Rect2i = frame.get_used_rect()
				if bounds.has_area():
					var cropped: Image = frame.get_region(bounds)
					# Keep a bounded, aspect-preserving thumbnail. No external files.
					var extent: Vector2i = cropped.get_size()
					var ratio: float = minf(1.0, 112.0 / float(maxi(extent.x, extent.y)))
					if ratio < 1.0:
						cropped.resize(maxi(1, int(extent.x * ratio)), maxi(1, int(extent.y * ratio)), Image.INTERPOLATE_NEAREST)
					result = ImageTexture.create_from_image(cropped)
		holder.queue_free()
		if result != null:
			sprite_keys[boss_id] = key
			return result
	return null
