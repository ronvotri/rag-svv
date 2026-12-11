extends Node
## Shared mobile type sizes and Web adaptive raster quality.

const HIGH_LANDSCAPE := Vector2i(600, 338)
const MEDIUM_LANDSCAPE := Vector2i(560, 315)
const LOW_LANDSCAPE := Vector2i(520, 293)
const FPS_TARGET := 60
const SAMPLE_SECONDS := 5.0
# Dense progression screens use the compact sizes approved for their cards.
const TEXT_SCALE := 0.75
const TEXT_MIN_SIZE := 14
const TEXT_MAX_SIZE := 24
const GENERAL_TEXT_SCALE := 1.18
const GENERAL_TEXT_MIN_SIZE := 16

var _mobile_web: bool = false
var _mobile_text: bool = false
var _quality: int = 2
var _timer: float = -8.0 # Skip shader/scene startup spikes.
var _slow_samples: int = 0
var _fast_samples: int = 0


func _ready() -> void:
	if not OS.has_feature("web"):
		if MouseWalk.touch():
			_enable_mobile_text()
		return
	# User agent decides display quality only: no network, account changes,
	# cookies, or player-save writes. Touch tablets also qualify.
	var detected: Variant = JavaScriptBridge.eval(
		"Boolean((navigator.userAgentData && navigator.userAgentData.mobile) || " +
		"/Android|iPhone|iPad|iPod|Mobile/i.test(navigator.userAgent) || " +
		"(navigator.maxTouchPoints > 1 && Math.min(screen.width, screen.height) <= 1024))"
	)
	if detected != true:
		# Letterbox non-16:9 browser/fullscreen windows instead of cropping
		# the two-panel region-selection UI at the left/right edges.
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		return
	_mobile_web = true
	Engine.max_fps = FPS_TARGET
	_enable_mobile_text()
	get_window().size_changed.connect(_apply_mobile_scale)
	_apply_mobile_scale()
	set_process(true)


func _process(delta: float) -> void:
	if not _mobile_web or get_tree().paused:
		return
	_timer += delta
	if _timer < SAMPLE_SECONDS:
		return
	_timer = 0.0
	var fps: int = Engine.get_frames_per_second()
	if fps <= 0:
		return
	if fps < 28:
		_slow_samples += 1
		_fast_samples = 0
		if _slow_samples >= 2 and _quality > 0:
			_quality -= 1
			_slow_samples = 0
			_apply_mobile_scale()
	elif fps >= 52:
		_fast_samples += 1
		_slow_samples = 0
		if _fast_samples >= 3 and _quality < 2:
			_quality += 1
			_fast_samples = 0
			_apply_mobile_scale()
	else:
		# Hysteresis: transient level-up/map effects never trigger oscillation.
		_slow_samples = 0
		_fast_samples = 0


func _apply_mobile_scale() -> void:
	if not _mobile_web:
		return
	var window: Window = get_window()
	var landscape: Vector2i = HIGH_LANDSCAPE
	if _quality == 1:
		landscape = MEDIUM_LANDSCAPE
	elif _quality == 0:
		landscape = LOW_LANDSCAPE
	var target: Vector2i = landscape
	if window.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT and window.content_scale_size == target:
		return
	# Keep all HUD and edge controls visible on wide, notched phones.
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	window.content_scale_size = target
	print("SVV mobile Web target: ", target, " at up to ", FPS_TARGET, " FPS")

# Batch only newly added controls. Combat scene changes must not trigger
# a full scan of all HUD, popup and world nodes.
var _pending_controls: Array[WeakRef] = []


func _enable_mobile_text() -> void:
	_mobile_text = true
	get_tree().node_added.connect(_on_ui_node_added)
	for node in get_tree().root.find_children("*", "Control", true, false):
		_on_ui_node_added(node)


func _on_ui_node_added(node: Node) -> void:
	if not _mobile_text or not node is Control:
		return
	if _pending_controls.is_empty():
		_refresh_ui_text.call_deferred()
	_pending_controls.append(weakref(node))


func _refresh_ui_text() -> void:
	var pending := _pending_controls
	_pending_controls = []
	for reference in pending:
		var control := reference.get_ref() as Control
		if is_instance_valid(control) and not control.is_queued_for_deletion() and not _is_world_space_control(control):
			_apply_readable_font(control)


func _is_world_space_control(control: Control) -> bool:
	# Floating enemy labels, damage numbers and in-world UI must not be
	# enlarged. CanvasLayer marks the explicit screen-space HUD boundary.
	var parent: Node = control.get_parent()
	while parent != null:
		if parent is CanvasLayer:
			return false
		if parent is Node2D:
			return true
		parent = parent.get_parent()
	return false


func _apply_readable_font(control: Control) -> void:
	if control.has_meta("svv_mobile_text_scaled"):
		return
	var compact := _uses_compact_text(control)
	if control is Label:
		var label: Label = control as Label
		if label.label_settings != null and label.label_settings.font_size > 0:
			# LabelSettings outrank theme overrides; duplicate to avoid changing
			# shared fonts/theme resources and native platform appearance.
			var style: LabelSettings = label.label_settings.duplicate() as LabelSettings
			style.font_size = _target_text_size(style.font_size, compact)
			label.label_settings = style
		else:
			_scale_theme_font(control, "font_size", compact)
	elif control is RichTextLabel:
		for key in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]:
			_scale_theme_font(control, key, compact)
	elif control is Button or control is CheckBox or control is CheckButton or control is OptionButton or control is MenuButton or control is LinkButton or control is LineEdit or control is TextEdit or control is ItemList or control is Tree or control is TabBar:
		_scale_theme_font(control, "font_size", compact)
	else:
		return
	control.set_meta("svv_mobile_text_scaled", true)


func _uses_compact_text(control: Control) -> bool:
	var node: Node = control
	while node is Control:
		if node.has_meta("svv_compact_mobile_text"):
			return true
		node = node.get_parent()
	return false


func _scale_theme_font(control: Control, theme_key: String, compact: bool) -> void:
	var original: int = control.get_theme_font_size(theme_key)
	if original > 0:
		control.add_theme_font_size_override(theme_key, _target_text_size(original, compact))


func _target_text_size(original: int, compact: bool = true) -> int:
	if not compact:
		return maxi(original, clampi(roundi(float(original) * GENERAL_TEXT_SCALE), GENERAL_TEXT_MIN_SIZE, 28))
	return clampi(roundi(float(original) * TEXT_SCALE), TEXT_MIN_SIZE, TEXT_MAX_SIZE)
