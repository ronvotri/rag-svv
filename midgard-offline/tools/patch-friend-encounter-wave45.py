"""Install only the native friend encounter slice into an isolated QA copy."""
from pathlib import Path
import importlib.util
import re
import shutil

ROOT = Path(__file__).resolve().parents[1]
MARK = "svv_w45_guest_job"


def patch_party(source):
    # Verified by the 0.2.13 appearance API audit, not a guessed profile format.
    header = re.search(r"(?m)^func _add_party_hero\(class_id: String, at: Vector3, profile: = \{\}\) -> void\s*:\s*\n", source)
    if not header:
        raise ValueError("Native party hero signature changed")
    end = re.search(r"(?m)^(?:static )?func ", source[header.end():])
    end = header.end() + end.start() if end else len(source)
    body = source[header.end():end]
    lines = list(re.finditer(r"(?m)^(\t+)h\.setup\([^\n]+\)[ \t]*$", body))
    if len(lines) != 1 or MARK in source:
        raise ValueError("Native party setup anchor changed or already patched")
    line = lines[0]
    indent = line.group(1)
    addition = (indent + 'if str(get_meta("svv_w45_guest_job", "")) == class_id:\n'
                + indent + '\th.set_meta("svv_w45_guest_job", class_id)\n'
                + indent + 'elif str(get_meta("svv_w45_guest_job", "")) == "novice" and class_id == "super_novice":\n'
                + indent + '\th.set_meta("svv_w45_guest_job", "novice")\n')
    pos = header.end() + line.start()
    return source[:pos] + addition + source[pos:]


def patch_quest_steering(source):
    """Native BotHero goal branch previously verified by Festival patch.
    Inject only into the existing goal chain. Never rewrite movement,
    collisions, combat or the player's autopilot. Fail closed on drift.
    """
    anchor = '\t\telif raid_goal != Vector3.INF:\n\t\t\tgoal = raid_goal\n'
    if source.count(anchor) != 1 or "svv_w45_guard_goal" in source:
        raise ValueError("Native BotHero goal anchor changed or already patched")
    # Require the actual existing inner BotHero class; no substitute.
    header = re.search(r"(?m)^class BotHero\b[^\n]*:", source)
    if header is None or source.index(anchor) < header.end():
        raise ValueError("Native BotHero class anchor changed")
    guard = (
        '\t\telif hero.has_meta("svv_w45_guard_goal") and Save._name == "profile_offline_test" and OS.get_cmdline_user_args().has("--offline-test") and OS.get_cmdline_user_args().has("--friend-encounter-qa") and world.running and hero != world.player and not world.training and not world.festival_mode and not world.showcase and world.tower_start == 0 and not world.raid.active() and not world.morroc.active() and world.net.mode == "" and world.net.eos() == null and not world.cloud._enabled() and preload("res://addons/svv_offline/friend_quest_guard.gd").goal_for(hero, int(world.get_meta("svv_w45_run_serial", 0)), str(world.stage_id)) != Vector3.INF:\n'
        '\t\t\tgoal = preload("res://addons/svv_offline/friend_quest_guard.gd").goal_for(hero, int(world.get_meta("svv_w45_run_serial", 0)), str(world.stage_id))\n'
        '\t\t\thero.set_meta("svv_w45_guard_steers", int(hero.get_meta("svv_w45_guard_steers", 0)) + 1)\n'
    )
    return source.replace(anchor, anchor + guard, 1)


def patch_appearance(source):
    anchor = "\tappearance = profile.look\n"
    if source.count(anchor) != 1 or MARK in source:
        raise ValueError("Native appearance assignment changed or already patched")
    addition = (
        '\tvar svv_w45_guest: String = str(get_meta("svv_w45_guest_job", ""))\n'
        '\tif svv_w45_guest in ["acolyte", "archer", "mage", "novice", "swordsman", "merchant", "thief", "gunslinger", "taekwon", "ninja"]:\n'
        '\t\tvar svv_w45_identity: Dictionary = SVVCompanionTown._resolved_look(svv_w45_guest)\n'
        '\t\tif not svv_w45_identity.is_empty():\n'
        '\t\t\tappearance = appearance.duplicate(true)\n'
        '\t\t\tfor svv_w45_key in ["gender", "hair", "hair_color", "cloth"]:\n'
        '\t\t\t\tappearance[svv_w45_key] = svv_w45_identity[svv_w45_key]\n'
        '\telif svv_w45_guest == "doram" and (OS.get_cmdline_user_args().has("--lumi-pet-native-qa") or OS.get_cmdline_user_args().has("--friend-schedule-qa")):\n'
        '\t\tappearance = appearance.duplicate(true)\n'
        '\t\tappearance.merge({"gender":"f", "hair":1, "hair_color":0, "cloth":0}, true)\n'
    )
    return source.replace(anchor, anchor + addition, 1)


def patch_run_save(source):
    """Retain native snapshot data, but do not promote a guest into the roster.

    RunSave.resume already restores offline_party in order. The explicit
    encounter adapter restores a separately recorded guest after that API.
    All other snapshots and existing fields remain byte-for-byte unchanged.
    """
    anchor = '\t\toffline_party.append(offline_record)\n'
    if source.count(anchor) != 1 or '"svv_w45_guest"' in source:
        raise ValueError("Offline party snapshot anchor changed or already patched")
    addition = (
        '\t\tif offline_hero.has_meta("svv_w45_guest_job"):\n'
        '\t\t\tvar svv_w45_serial: int = int(w.get_meta("svv_w45_run_serial", 0))\n'
        '\t\t\tvar svv_w45_job: String = str(offline_hero.get_meta("svv_w45_guest_job", ""))\n'
        '\t\t\tif svv_w45_serial <= 0 or d.has("svv_w45_guest") or d.has("svv_w45_elowen_guest") or d.has("svv_w45_eira_guest") or d.has("svv_w45_lumi_guest") or d.has("svv_w45_nao_guest") or d.has("svv_w45_alden_guest") or d.has("svv_w45_mino_guest") or d.has("svv_w45_riku_guest") or d.has("svv_w45_cole_guest") or d.has("svv_w45_haneul_guest") or d.has("svv_w45_kira_guest"):\n'
        '\t\t\t\treturn false\n'
        '\t\t\tif svv_w45_job == "acolyte":\n'
        '\t\t\t\td["svv_w45_guest"] = {"schema": 1, "serial": svv_w45_serial, "hero": offline_record}\n'
        '\t\t\telif svv_w45_job == "archer":\n'
        '\t\t\t\tvar svv_w45_stage: String = str(w.stage_id)\n'
        '\t\t\t\tvar svv_w45_phase: String = str(offline_hero.get_meta("svv_w45_elowen_phase", ""))\n'
        '\t\t\t\tif svv_w45_stage not in ["payon", "pay_cave"] or svv_w45_phase not in ["hunt", "chapter_done"]:\n'
        '\t\t\t\t\treturn false\n'
        '\t\t\t\td["svv_w45_elowen_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": svv_w45_stage, "phase": svv_w45_phase, "hero": offline_record}\n'
        '\t\t\telif svv_w45_job == "mage":\n'
        '\t\t\t\tvar svv_eira_phase: String = str(offline_hero.get_meta("svv_w45_eira_phase", ""))\n'
        '\t\t\t\tif str(w.stage_id) != "pay_cave" or svv_eira_phase not in ["research", "friend"]:\n'
        '\t\t\t\t\treturn false\n'
        '\t\t\t\td["svv_w45_eira_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "pay_cave", "phase": svv_eira_phase, "hero": offline_record}\n'
        '\t\t\telif svv_w45_job == "doram":\n'
        '\t\t\t\tvar svv_lumi_phase: String = str(offline_hero.get_meta("svv_w45_lumi_phase", ""))\n'
        '\t\t\t\tif str(w.stage_id) != "payon" or svv_lumi_phase not in ["rescue", "friend"]:\n'
        '\t\t\t\t\treturn false\n'
        '\t\t\t\td["svv_w45_lumi_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "payon", "phase": svv_lumi_phase, "hero": offline_record}\n'
        '\t\t\telif svv_w45_job == "novice":\n'
        '\t\t\t\tvar svv_nao_phase: String = str(offline_hero.get_meta("svv_w45_nao_phase", ""))\n'
        '\t\t\t\tif str(w.stage_id) != "prontera" or svv_nao_phase not in ["escort", "friend"]:\n'
        '\t\t\t\t\treturn false\n'
        '\t\t\t\td["svv_w45_nao_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "prontera", "phase": svv_nao_phase, "hero": offline_record}\n'
        '\t\t\telif svv_w45_job == "swordsman":\n'
        '\t\t\t\tvar svv_alden_phase: String = str(offline_hero.get_meta("svv_w45_alden_phase", ""))\n'
        '\t\t\t\tif str(w.stage_id) != "orc" or svv_alden_phase not in ["defense", "friend"]:\n'
        '\t\t\t\t\treturn false\n'
        '\t\t\t\td["svv_w45_alden_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "orc", "phase": svv_alden_phase, "hero": offline_record}\n'
        '\t\t\telif svv_w45_job == "merchant":\n'
        '\t\t\t\tvar svv_mino_phase: String = str(offline_hero.get_meta("svv_w45_mino_phase", ""))\n'
        '\t\t\t\tvar svv_mino_cargo: Variant = offline_hero.get_meta("svv_w45_mino_cargo", {})\n'
        '\t\t\t\tif str(w.stage_id) != "orc" or svv_mino_phase not in ["cargo", "friend"] or not svv_mino_cargo is Dictionary or svv_mino_cargo.is_empty():\n'
        '\t\t\t\t\treturn false\n'
        '\t\t\t\td["svv_w45_mino_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "orc", "phase": svv_mino_phase, "hero": offline_record, "cargo": svv_mino_cargo.duplicate(true)}\n'
        '\t\t\telif svv_w45_job == "thief":\n'
        '\t\t\t\tvar svv_riku_phase: String = str(offline_hero.get_meta("svv_w45_riku_phase", ""))\n'
        '\t\t\t\tvar svv_riku_relic: Variant = offline_hero.get_meta("svv_w45_riku_relic", {})\n'
        '\t\t\t\tif str(w.stage_id) != "pyramid" or svv_riku_phase not in ["relic", "friend"] or not svv_riku_relic is Dictionary or svv_riku_relic.is_empty():\n'
        '\t\t\t\t\treturn false\n'
        '\t\t\t\td["svv_w45_riku_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "pyramid", "phase": svv_riku_phase, "hero": offline_record, "relic": svv_riku_relic.duplicate(true)}\n'
        '\t\t\telif svv_w45_job == "gunslinger":\n'
        '\t\t\t\tvar svv_cole_phase: String = str(offline_hero.get_meta("svv_w45_cole_phase", ""))\n'
        '\t\t\t\tvar svv_cole_bounty: Variant = offline_hero.get_meta("svv_w45_cole_bounty", {})\n'
        '\t\t\t\tif str(w.stage_id) != "mjolnir" or svv_cole_phase not in ["bounty", "friend"] or not svv_cole_bounty is Dictionary or svv_cole_bounty.is_empty():\n'
        '\t\t\t\t\treturn false\n'
        '\t\t\t\td["svv_w45_cole_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "mjolnir", "phase": svv_cole_phase, "hero": offline_record, "bounty": svv_cole_bounty.duplicate(true)}\n'
        '\t\t\telif svv_w45_job == "taekwon":\n'
        '\t\t\t\tvar svv_haneul_phase: String = str(offline_hero.get_meta("svv_w45_haneul_phase", ""))\n'
        '\t\t\t\tvar svv_haneul_martial: Variant = offline_hero.get_meta("svv_w45_haneul_martial", {})\n'
        '\t\t\t\tif str(w.stage_id) != "turtle" or svv_haneul_phase not in ["martial", "friend"] or not svv_haneul_martial is Dictionary or svv_haneul_martial.is_empty():\n'
        '\t\t\t\t\treturn false\n'
        '\t\t\t\td["svv_w45_haneul_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "turtle", "phase": svv_haneul_phase, "hero": offline_record, "martial": svv_haneul_martial.duplicate(true)}\n'
        '\t\t\telif svv_w45_job == "ninja":\n'
        '\t\t\t\tvar svv_kira_phase: String = str(offline_hero.get_meta("svv_w45_kira_phase", ""))\n'
        '\t\t\t\tvar svv_kira_intel: Variant = offline_hero.get_meta("svv_w45_kira_intel", {})\n'
        '\t\t\t\tif str(w.stage_id) != "niflheim" or svv_kira_phase not in ["intel", "friend"] or not svv_kira_intel is Dictionary or svv_kira_intel.is_empty():\n'
        '\t\t\t\t\treturn false\n'
        '\t\t\t\td["svv_w45_kira_guest"] = {"schema": 1, "serial": svv_w45_serial, "stage": "niflheim", "phase": svv_kira_phase, "hero": offline_record, "intel": svv_kira_intel.duplicate(true)}\n'
        '\t\t\telse:\n'
        '\t\t\t\treturn false\n'
        '\t\t\tcontinue\n'
    )
    return source.replace(anchor, addition + anchor, 1)


def _patch_method(source, name, anchor, addition):
    header = re.search(r"(?m)^(?:static )?func " + re.escape(name) + r"\([^\n]*\)[^\n]*:\s*\n", source)
    if not header:
        raise ValueError("Missing native lifecycle method " + name)
    end = re.search(r"(?m)^(?:static )?func ", source[header.end():])
    stop = header.end() + end.start() if end else len(source)
    body = source[header.end():stop]
    if body.count(anchor) != 1:
        raise ValueError("Ambiguous native lifecycle anchor " + name)
    return source[:header.end()] + body.replace(anchor, addition, 1) + source[stop:]


def patch_lifecycle(source):
    if "svv_w45_runtime_start" in source:
        raise ValueError("Lifecycle already patched")
    source = _patch_method(source, "start_run", "\trunning = true\n",
                           "\trunning = true\n\t_svv_w45_runtime_start()\n")
    source = _patch_method(source, "_end_run", "\trunning = false\n",
                           "\t_svv_w45_runtime_finish(victory, false)\n\trunning = false\n")
    source = _patch_method(source, "enter_town", "\trunning = false\n",
                           "\t_svv_w45_runtime_finish(false, true)\n\trunning = false\n")
    return source + '''
func _svv_w45_runtime_enabled() -> bool:
	var args := OS.get_cmdline_user_args()
	return Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--friend-encounter-qa") and args.has("--friend-schedule-qa")

func _svv_w45_runtime_start() -> void:
	if not _svv_w45_runtime_enabled():
		return
	var previous := get_node_or_null("SVVW45Runtime")
	if is_instance_valid(previous):
		previous.call("retire")
		remove_child(previous)
		previous.queue_free()
	var script: Script = load("res://addons/svv_offline/friend_encounter_runtime.gd")
	if script == null or not script.can_instantiate():
		push_error("W45 runtime script cannot instantiate")
		return
	var runtime: Node = script.new()
	runtime.name = "SVVW45Runtime"
	add_child(runtime)
	var is_resume: bool = has_meta("svv_w45_resume_pending")
	var snapshot: Dictionary = get_meta("svv_w45_resume_pending", {})
	if is_resume:
		remove_meta("svv_w45_resume_pending")
	runtime.call("arm", self, snapshot, is_resume)

func _svv_w45_runtime_finish(victory: bool, preserve_suspend: bool) -> void:
	if not _svv_w45_runtime_enabled():
		return
	var runtime := get_node_or_null("SVVW45Runtime")
	if is_instance_valid(runtime):
		runtime.call("finish", victory, preserve_suspend)
'''


def patch_schedule_snapshot(source):
    if '"svv_w45_schedule"' in source:
        raise ValueError("Schedule snapshot already patched")
    source = _patch_method(source, "save", '\td["offline_party"] = offline_party\n',
                            '''	d["offline_party"] = offline_party
	var svv_runtime := w.get_node_or_null("SVVW45Runtime")
	if is_instance_valid(svv_runtime):
		var svv_decision: Dictionary = svv_runtime.call("snapshot_decision")
		if not svv_decision.is_empty():
			d["svv_w45_schedule"] = svv_decision
''')
    return _patch_method(source, "resume", '\tw.start_run(str(d["class"]))\n',
                         '''	if w._svv_w45_runtime_enabled():
		w.set_meta("svv_w45_resume_pending", d.duplicate(true))
	w.start_run(str(d["class"]))
	if w.has_meta("svv_w45_resume_pending"):
		w.remove_meta("svv_w45_resume_pending")
''')


def install(project, reuse_death_observer=False):
    project = Path(project).resolve()
    if "work" not in project.parts or not (project / "project.godot").is_file():
        raise ValueError("Requires disposable project under work/")
    main = project / "scripts/core/main.gd"
    player = project / "scripts/core/player.gd"
    enemy = project / "scripts/core/enemy.gd"
    run_save = project / "scripts/core/run_save.gd"
    hero_input = project / "scripts/core/hero_input.gd"
    new_hero_input = patch_quest_steering(hero_input.read_text(encoding="utf-8"))
    new_run_save = patch_schedule_snapshot(patch_run_save(run_save.read_text(encoding="utf-8")))
    new_main = patch_lifecycle(patch_party(main.read_text(encoding="utf-8")))
    new_player = patch_appearance(player.read_text(encoding="utf-8"))
    spec = importlib.util.spec_from_file_location("native_death_observer", ROOT / "tools/run-world-boss-map-qa.py")
    observer = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(observer)
    enemy_source = enemy.read_text(encoding="utf-8")
    if reuse_death_observer:
        # The base Web preview already installed the same observer. Prove
        # byte-identical round-trip to the existing helper, not marker alone.
        match = re.search(r"(?m)^func die\(\s*\)(?:\s*->\s*void)?\s*:[ \t]*\n", enemy_source)
        if match is None:
            raise ValueError("Shared native death observer header drift")
        at = match.end()
        indent_match = re.match(r"([ \t]+)\S", enemy_source[at:])
        if indent_match is None:
            raise ValueError("Shared native death observer indent drift")
        indent = indent_match.group(1)
        header = "func die() -> void:\n"
        tail = indent + "pass\n"
        sample = observer.instrument_native_death(header + tail)
        block = sample[len(header):-len(tail)] if sample else ""
        if not block or enemy_source[at:at+len(block)] != block or observer.instrument_native_death(enemy_source[:at] + enemy_source[at+len(block):]) != enemy_source:
            raise ValueError("Shared native death observer differs")
        new_enemy = enemy_source
    else:
        new_enemy = observer.instrument_native_death(enemy_source)
        if new_enemy is None:
            raise ValueError("Native Enemy.die observer contract changed")
    # Only this disposable QA project gets these scoped source edits.
    for path, content in [(main, new_main), (player, new_player), (enemy, new_enemy), (run_save, new_run_save), (hero_input, new_hero_input)]:
        path.write_text(content, encoding="utf-8", newline="\n")
    addon = project / "addons/svv_offline"
    for name in ("friend_bonds", "friend_encounter_catalog", "friend_mira_quest", "friend_encounter_native", "friend_elowen_quest", "friend_elowen_native", "friend_encounter_scheduler", "friend_encounter_runtime", "friend_eira_quest", "friend_eira_native", "friend_lumi_quest", "friend_lumi_pet_native", "friend_lumi_native", "friend_nao_quest", "friend_nao_escort_tracker", "friend_nao_native", "friend_alden_quest", "friend_alden_defense_tracker", "friend_alden_native", "friend_quest_guard", "friend_mino_quest", "friend_mino_native", "friend_riku_quest", "friend_riku_native", "friend_cole_quest", "friend_cole_clock", "friend_cole_native", "friend_haneul_quest", "friend_haneul_reaction", "friend_haneul_native", "friend_kira_quest", "friend_kira_intel_tracker", "friend_kira_native"):
        shutil.copyfile(ROOT / "original-addons" / (name + ".gd"), addon / (name + ".gd"))
    shutil.copyfile(ROOT / "review/friend-kira-native-probe.gd", addon / "qa/friend_kira_native_probe.gd")
    (addon / "qa/friend_kira_native_probe.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n'
        '[ext_resource type="Script" path="res://addons/svv_offline/qa/friend_kira_native_probe.gd" id="1"]\n'
        '[node name="KiraNativeProbe" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
    shutil.copyfile(ROOT / "review/friend-haneul-native-probe.gd", addon / "qa/friend_haneul_native_probe.gd")
    (addon / "qa/friend_haneul_native_probe.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n'
        '[ext_resource type="Script" path="res://addons/svv_offline/qa/friend_haneul_native_probe.gd" id="1"]\n'
        '[node name="HaneulNativeProbe" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
    shutil.copyfile(ROOT / "review/friend-cole-native-probe.gd", addon / "qa/friend_cole_native_probe.gd")
    (addon / "qa/friend_cole_native_probe.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n'
        '[ext_resource type="Script" path="res://addons/svv_offline/qa/friend_cole_native_probe.gd" id="1"]\n'
        '[node name="ColeNativeProbe" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
    shutil.copyfile(ROOT / "review/friend-riku-native-probe.gd", addon / "qa/friend_riku_native_probe.gd")
    (addon / "qa/friend_riku_native_probe.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n'
        '[ext_resource type="Script" path="res://addons/svv_offline/qa/friend_riku_native_probe.gd" id="1"]\n'
        '[node name="RikuNativeProbe" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
    shutil.copyfile(ROOT / "review/friend-mino-native-probe.gd", addon / "qa/friend_mino_native_probe.gd")
    (addon / "qa/friend_mino_native_probe.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n'
        '[ext_resource type="Script" path="res://addons/svv_offline/qa/friend_mino_native_probe.gd" id="1"]\n'
        '[node name="MinoNativeProbe" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
    shutil.copyfile(ROOT / "review/friend-alden-native-probe.gd", addon / "qa/friend_alden_native_probe.gd")
    (addon / "qa/friend_alden_native_probe.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n'
        '[ext_resource type="Script" path="res://addons/svv_offline/qa/friend_alden_native_probe.gd" id="1"]\n'
        '[node name="AldenNativeProbe" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
    shutil.copyfile(ROOT / "review/friend-nao-native-probe.gd", addon / "qa/friend_nao_native_probe.gd")
    (addon / "qa/friend_nao_native_probe.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n'
        '[ext_resource type="Script" path="res://addons/svv_offline/qa/friend_nao_native_probe.gd" id="1"]\n'
        '[node name="NaoNativeProbe" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
    shutil.copyfile(ROOT / "review/friend-lumi-pet-probe.gd", addon / "qa/friend_lumi_pet_probe.gd")
    (addon / "qa/friend_lumi_pet_probe.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n'
        '[ext_resource type="Script" path="res://addons/svv_offline/qa/friend_lumi_pet_probe.gd" id="1"]\n'
        '[node name="LumiPetProbe" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
    shutil.copyfile(ROOT / "review/friend-encounter-native-qa.gd", addon / "qa/friend_encounter_native_qa.gd")
    shutil.copyfile(ROOT / "review/friend-encounter-native-load-probe.gd", addon / "qa/wave45_load_probe.gd")
    (addon / "qa/wave45_load_probe.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n'
        '[ext_resource type="Script" path="res://addons/svv_offline/qa/wave45_load_probe.gd" id="1"]\n'
        '[node name="Wave45LoadProbe" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
    (addon / "qa/friend_encounter_native_qa.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n'
        '[ext_resource type="Script" path="res://addons/svv_offline/qa/friend_encounter_native_qa.gd" id="1"]\n'
        '[node name="FriendEncounterQA" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
