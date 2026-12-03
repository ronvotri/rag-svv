extends CanvasLayer
## QA-only map conversation with the existing recruited native Party member.
## No teleport, spawn, battle pause, new loot, romance or normal-profile access.
const Story = preload("friend_story4.gd")
const Party = preload("friend_party_bonds.gd")
const Quest = preload("friend_mira_quest.gd")
const TALK_RADIUS := 4.0
const SAFE_RADIUS := 7.0
var runtime: Node
var world: World
var panel: PanelContainer
var body: VBoxContainer
var heading: Label
var dialogue: Label
var open_button: Button
var choice_a: Button
var choice_b: Button
var finish_button: Button
var cancel_button: Button
var selected_job := ""
var selected_choice := ""
var phase := "idle"
var last_award: Dictionary = {}
var elapsed := 0.0

func arm(w: World, adapter: Node) -> void:
	world = w
	runtime = adapter

func _ready() -> void:
	layer = 8
	panel = PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	panel.offset_top = 120
	panel.offset_bottom = 120
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	panel.add_child(body)
	heading = Label.new()
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(heading)
	dialogue = Label.new()
	dialogue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(dialogue)
	open_button = _button("Trò chuyện", _open)
	choice_a = _button("", _choose.bind("a"))
	choice_b = _button("", _choose.bind("b"))
	finish_button = _button("Kết thúc câu chuyện", _complete)
	cancel_button = _button("Để lúc khác", _cancel)
	panel.hide()

func _button(label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y = 40
	body.add_child(button)
	button.pressed.connect(callback)
	return button

func _allowed() -> bool:
	return is_instance_valid(runtime) and is_instance_valid(world) and OS.get_cmdline_user_args().has("--friend-story-qa") and bool(runtime.call("_ordinary")) and not get_tree().paused and world.player.hp > 0.0 and not world.player.downed and str(runtime.get("status")) in ["new", "existing"]

func _near_jobs() -> Array:
	if not _allowed():
		return []
	var roster: Dictionary = runtime.call("_roster")
	if roster.is_empty():
		return []
	var result: Array = []
	for enemy in world.enemies:
		if is_instance_valid(enemy) and enemy is Enemy and enemy.is_inside_tree() and not enemy.dead and enemy.hp > 0.0 and enemy.global_position.distance_to(world.player.global_position) <= SAFE_RADIUS:
			return []
	for hero in world.heroes:
		if not is_instance_valid(hero) or hero == world.player or hero.has_meta("svv_w45_guest_job") or not hero.has_meta("svv_bot_class") or hero.downed or hero.hp <= 0.0:
			continue
		var native_job: String = str(hero.get_meta("svv_bot_class"))
		var job := "novice" if native_job == "super_novice" else native_job
		if roster["jobs"].has(job) and hero.global_position.distance_to(world.player.global_position) <= TALK_RADIUS:
			result.append(job)
	return result

func _eligible_jobs() -> Array:
	var nearby := _near_jobs()
	if nearby.is_empty():
		return []
	var state: Dictionary = runtime.call("_state")
	var decision: Dictionary = runtime.get("decision")
	var result: Array = []
	var legacy: Variant = Save.setting(Quest.LEGACY_FRIENDS, [])
	if not legacy is Array:
		return result
	for job in nearby:
		if Story.eligible(state, int(decision.get("serial", 0)), str(world.stage_id), job, nearby, legacy.has(job)):
			result.append(job)
	return result

func _render() -> void:
	var width := minf(480.0, maxf(220.0, get_viewport().get_visible_rect().size.x - 24.0))
	panel.offset_left = -width / 2.0
	panel.offset_right = width / 2.0
	open_button.visible = phase == "prompt"
	choice_a.visible = phase == "choice"
	choice_b.visible = phase == "choice"
	finish_button.visible = phase == "reply"
	cancel_button.visible = phase in ["choice", "reply"]
	dialogue.visible = phase in ["choice", "reply"]
	var row := Story.scene(selected_job)
	heading.text = str(row["name"]) + " · " + str(row["title"])
	if phase == "choice":
		dialogue.text = str(row["scene"]) + "\n\n" + str(row["name"]) + ": " + str(row["line"])
		choice_a.text = row["choices"]["a"]["text"]
		choice_b.text = row["choices"]["b"]["text"]
	elif phase == "reply":
		dialogue.text = str(row["name"]) + ": " + str(row["choices"][selected_choice]["reply"])
	panel.show()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed < 0.2:
		return
	elapsed = 0.0
	var jobs := _eligible_jobs()
	if jobs.is_empty():
		_cancel()
		return
	if not jobs.has(selected_job):
		_cancel()
		selected_job = str(jobs[0])
		phase = "prompt"
		_render()
	elif phase == "idle":
		phase = "prompt"
		_render()

func _open() -> void:
	if phase != "prompt" or not _eligible_jobs().has(selected_job):
		return
	phase = "choice"
	_render()

func _choose(choice: String) -> void:
	if phase != "choice" or choice not in ["a","b"] or not _eligible_jobs().has(selected_job):
		return
	selected_choice = choice
	phase = "reply"
	_render()

func _complete() -> void:
	if phase != "reply" or not _eligible_jobs().has(selected_job) or not bool(runtime.call("_ready_save")):
		_cancel()
		return
	var state: Dictionary = runtime.call("_state")
	var decision: Dictionary = runtime.get("decision")
	var receipt := Story.plan_complete(Save.data, state, int(decision.get("serial",0)), str(world.stage_id), selected_job, _near_jobs(), selected_choice)
	if bool(runtime.call("_commit", receipt)):
		last_award = receipt.get("awards", {})
		print("W46_STORY_COMPLETE ", selected_job)
	_cancel()

func _cancel() -> void:
	phase = "idle"
	selected_job = ""
	selected_choice = ""
	if is_instance_valid(panel):
		panel.hide()

func retire() -> void:
	_cancel()
	set_process(false)
