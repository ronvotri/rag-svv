"""Install the accepted W46 friendship system in private PC/Android exports.

PC's existing launcher deliberately selects profile_offline_test. Android
uses profile_offline. Neither the launcher nor Save routing is patched.
Reuse the reviewed friendship installers; add only native platform scope.
Before export run genuine native legacy-seed/reload and integration probes
in disposable data roots. Never ship the probes or their profiles.
"""
from pathlib import Path
import importlib.util
import json
import os
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
W49_GUEST_QA = ("w49_live_heart_icons","w49_failure_notice_visible","w49_failure_notice_before_10s","w49_failure_notice_hidden_no_save_change","w49_mira_failed_run_closed","w49_mira_retry_worst_roll_preserves_progress","w49_mira_retry_real_map","w49_objective_beacon_visible","w49_objective_distance_hint","w49_objective_removed_no_stale_hint","w49_objective_hidden_on_failure")
NATIVE_SETTING = "config/svv_wave46_native_release"
FEATURE = "svv_wave46_native_release"
NAMESPACE = "VotriValley/MidgardSVVMVPPreview"
SCOPE = 'preload("res://addons/svv_offline/friend_playtest_scope.gd").active()'
GATE = '''extends RefCounted
static func active() -> bool:
	if not bool(ProjectSettings.get_setting("application/config/svv_wave46_native_release",false)):
		return false
	if str(ProjectSettings.get_setting("application/config/custom_user_dir_name","")) != "VotriValley/MidgardSVVMVPPreview":
		return false
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.contains("fixture") or arg.ends_with("-qa"):
			return false
	if OS.has_feature("web"):
		return false
	if OS.has_feature("svv_wave46_native_release"):
		if OS.has_feature("windows"):
			return args.has("--offline-test")
		if OS.has_feature("android"):
			return not args.has("--offline-test") and OS.has_feature("svv_native_release") and bool(ProjectSettings.get_setting("application/config/svv_native_release",false))
		return false
	# The Linux editor is used only for disposable native acceptance. No
	# Windows/Android export may activate this headless smoke-only route.
	if OS.get_name() != "Linux" or not OS.has_feature("editor") or OS.get_environment("SVV_W46_NATIVE_SMOKE") != "1":
		return false
	if args.has("--wave46-native-smoke=windows"):
		return args.has("--offline-test")
	if args.has("--wave46-native-smoke=android"):
		return not args.has("--offline-test") and bool(ProjectSettings.get_setting("application/config/svv_native_release",false))
	return false
'''


def load_wave46():
    spec = importlib.util.spec_from_file_location("w46_reviewed_scope", ROOT / "tools/enable-friend-playtest-wave46.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def replace_once(source, old, new):
    if source.count(old) != 1:
        raise ValueError("Native W46 patch anchor drift: " + old[:100])
    return source.replace(old, new, 1)


def widen_profile(source, authored):
    """Only friendship-scope profile guards; never rewrite Save._name."""
    pos = 'Save._name == "profile_offline_test"'
    neg = 'save.get("_name") != "profile_offline_test"'
    lines = []
    count = 0
    for line in source.splitlines(keepends=True):
        if authored or SCOPE in line:
            n = line.count(pos) + line.count(neg)
            if n:
                line = line.replace(pos, '(' + pos + ' or (Save._name == "profile_offline" and ' + SCOPE + '))')
                line = line.replace(neg, '(' + neg + ' and not (save.get("_name") == "profile_offline" and ' + SCOPE + '))')
                count += n
        lines.append(line)
    return "".join(lines), count


def native_preset(text, target):
    if target not in ("windows", "android"):
        raise ValueError("Unsupported native export target")
    name = "Windows Offline" if target == "windows" else "Android Offline"
    matches = list(re.finditer(r'(?m)^\[preset\.\d+\]\n', text))
    found = 0
    for match in reversed(matches):
        start = match.end()
        end = text.find("\n[preset.", start)
        if end == -1:
            end = len(text)
        block = text[start:end]
        if '\nname="' + name + '"\n' not in '\n' + block:
            continue
        expected = 'custom_features="offline"' if target == "windows" else 'custom_features="offline,svv_native_release"'
        changed = replace_once(block, expected, expected[:-1] + ',' + FEATURE + '"')
        text = text[:start] + changed + text[end:]
        found += 1
    if found != 1:
        raise ValueError("Expected exactly one native export preset")
    return text


def install(project, target):
    wave = load_wave46()
    # Same installer and native death observer as successful Web release.
    wave.install(project, reuse_death_observer=True, release=True)
    return enable_prepared(project, target)


def enable_prepared(project, target):
    """Scope an already ported friendship project for a native candidate."""
    wave = load_wave46()
    save = project / "scripts/autoload/save.gd"
    before = save.read_bytes()
    config = project / "project.godot"
    text = config.read_text(encoding="utf-8")
    text = replace_once(text, wave.RELEASE_SETTING + "=true\n", NATIVE_SETTING + "=true\n")
    if 'config/custom_user_dir_name="' + NAMESPACE + '"' not in text:
        raise ValueError("Existing native save namespace changed")
    config.write_text(text, encoding="utf-8")
    addon = project / "addons/svv_offline"
    gate = addon / "friend_playtest_scope.gd"
    if gate.read_text(encoding="utf-8") != wave.RELEASE_GATE_SCRIPT:
        raise ValueError("Reviewed release gate drift")
    gate.write_text(GATE, encoding="utf-8")
    changed = {}
    for name, authored in [(f"addons/svv_offline/{stem}.gd", True) for stem in wave.ADDON_FILES] + [(p, False) for p in wave.CORE_FILES]:
        path = project / name
        body, count = widen_profile(path.read_text(encoding="utf-8"), authored)
        if count:
            path.write_text(body, encoding="utf-8", newline="\n")
            changed[name] = count
    # These native adapters must all be able to access Android's existing
    # normal profile. Missing an adapter is a build error, not a silent port.
    for stem in ("friend_encounter_runtime","friend_encounter_native","friend_encounter_scheduler","friend_mira_quest","friend_elowen_native","friend_elowen_quest","friend_eira_native","friend_eira_quest","friend_lumi_native","friend_lumi_quest","friend_nao_native","friend_nao_quest","friend_alden_native","friend_alden_quest","friend_mino_native","friend_mino_quest","friend_riku_native","friend_riku_quest","friend_cole_native","friend_cole_quest","friend_kira_native","friend_kira_quest","friend_haneul_native","friend_haneul_quest","friend_party_bond_native"):
        if changed.get("addons/svv_offline/" + stem + ".gd") != 1:
            raise ValueError("Missing exact native profile guard: " + stem)
    for name in ("scripts/core/main.gd","scripts/core/hero_input.gd","addons/svv_offline/offline_assistant.gd"):
        if not changed.get(name):
            raise ValueError("Missing native core profile guard: " + name)
    preset = project / "export_presets.cfg"
    preset.write_text(native_preset(preset.read_text(encoding="utf-8"), target), encoding="utf-8")
    if save.read_bytes() != before:
        raise ValueError("Native W46 must not modify save selector or paths")
    print("W46_NATIVE_RELEASE_SCOPE", target, "profile guards", sum(changed.values()), flush=True)
    return changed


def _isolated_env(work, name):
    base = (work / name).resolve()
    if not base.is_relative_to((ROOT / "work").resolve()) or base.exists():
        raise ValueError("Require a new private QA data root")
    base.mkdir()
    env = dict(os.environ, SVV_W46_NATIVE_SMOKE="1")
    for key in ("APPDATA","XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME"):
        path = base / key.lower()
        path.mkdir()
        env[key] = str(path)
    # Old Windows launcher's genuine activity configuration, not a new
    # player save path or a public-world QA fixture.
    env["SVV_WORLD_BOSS_QA_SANDBOX"]="1"
    env.pop("SVV_UPDATE_ROOT", None)
    env.pop("SVV_UPDATE_BOOT_TOKEN", None)
    return env


def _run(godot, project, env, args, log, markers=(), prefix=""):
    result = subprocess.run([str(godot), "--headless", "--path", str(project), *args],
        env=env, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=600)
    output = result.stdout + result.stderr
    log.write_text(output, encoding="utf-8")
    if prefix:
        for line in result.stdout.splitlines():
            if line.startswith(prefix) and len(line)<500:
                print(line, flush=True)
    if result.returncode or "SCRIPT ERROR:" in output or any(marker not in result.stdout for marker in markers):
        raise ValueError("Native W46 isolated acceptance failed: " + log.name)


def prepare(godot, project, work, target):
    if target not in ("windows","android"):
        raise ValueError("Unsupported native target")
    project, work = Path(project).resolve(), Path(work).resolve()
    if not project.is_relative_to(work) or not work.is_relative_to((ROOT / "work").resolve()):
        raise ValueError("Native acceptance only in disposable work project")
    profile = "profile_offline_test" if target == "windows" else "profile_offline"
    args = ["--no-native","--wave46-native-smoke="+target]
    if target == "windows":
        args += ["--offline-test","--offline-native-destinations","--offline-mvp-menu-preview","--offline-mvp-wallet-preview"]
    migration_env = _isolated_env(work, "w46-old-save")
    integration_env = _isolated_env(work, "w46-integration")
    guest_env = _isolated_env(work, "w46-guest")
    seed = project / "svv_w46_native_migration_qa.gd"
    scene = seed.with_suffix(".tscn")
    legacy = (ROOT / "review/w46-legacy-save-qa.gd").read_text(encoding="utf-8")
    old_guard = 'Save._name=="profile_offline_test" and args.has("--offline-test") and args.has("--wave46-release-smoke") and OS.get_environment("SVV_W46_RELEASE_SMOKE")=="1"'
    new_guard = 'Save._name=="' + profile + '" and ' + ('args.has("--offline-test")' if target == "windows" else 'not args.has("--offline-test")') + ' and args.has("--wave46-native-smoke=' + target + '") and OS.get_environment("SVV_W46_NATIVE_SMOKE")=="1"'
    seed.write_text(replace_once(legacy, old_guard, new_guard), encoding="utf-8")
    scene.write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://'+seed.name+'" id="1"]\n[node name="NativeLegacySaveQA" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
    _run(godot,project,migration_env,["--editor","--import","--quit"],work/"w46-old-import.log")
    _run(godot,project,migration_env,["res://"+scene.name,"--",*args,"--seed-legacy"],
        work/"w46-old-seed.log",("W46_LEGACY_SAVE_QA SEED_PASS","W46_LEGACY_SAVE_QA COMPLETE errors=0"),"W46_LEGACY_SAVE_QA ")
    guards = install(project,target)
    probe = project / "addons/svv_offline/qa/friend_party_native_probe.gd"
    body = probe.read_text(encoding="utf-8")
    probe.write_text(replace_once(body,'Save._name == "profile_offline_test", "w46_disposable_profile"','Save._name == "'+profile+'", "w46_disposable_profile"'),encoding="utf-8")
    _run(godot,project,integration_env,["--editor","--import","--quit"],work/"w46-new-import.log")
    migration = ("legacy_profile_reloaded","legacy_run_snapshot_reloaded","legacy_native_resume","legacy_resume_no_new_awards","legacy_friends_and_party_preserved","legacy_journal_two_hearts","legacy_journal_readonly_migration","legacy_new_run_migrates","legacy_unrelated_settings_preserved","legacy_migration_disk")
    _run(godot,project,migration_env,["res://"+scene.name,"--",*args],work/"w46-legacy-migration.log",
        tuple("W46_LEGACY_SAVE_QA PASS "+key for key in migration)+("W46_LEGACY_SAVE_QA COMPLETE errors=0",),"W46_LEGACY_SAVE_QA ")
    required = ("party_started","scheduler_started","both_perks","heal_and_save","scheduler_preserved","both_snapshots","both_closed","journal")
    scene_path = "res://addons/svv_offline/qa/friend_party_native_probe.tscn"
    _run(godot,project,integration_env,[scene_path,"--",*args,"--wave46-playtest"],work/"w46-integration.log",
        tuple("W45_NATIVE_QA PASS w46_candidate_"+key for key in required)+tuple("W45_NATIVE_QA PASS "+key for key in ("w47_recruited_identity_acolyte","w47_recruited_identity_swordsman","w47_recruited_identity_archer","w47_recruited_party_identity","w47_square_portrait_1280","w47_readable_back_1280","w47_square_portrait_844","w47_readable_back_844","w47_square_portrait_390","w47_readable_back_390","w47_web_heart_icons","w47_no_donation_in_town","w48_giftcode_native_menu","w48_giftcode_reward_persisted","w48_giftcode_duplicate_rejected","w48_giftcode_bad_code_rejected","w48_giftcode_keypad","w48_giftcode_dialog_open","w48_giftcode_class_visible","w48_giftcode_class_open","w48_cloud_heading_removed","w48_spanish_ui_copy","w48_artist_button_hidden","w48_native_town_shop_hidden","w48_native_town_shop_stays_hidden"))+("W45_NATIVE_QA COMPLETE errors=0",),"W45_NATIVE_QA ")
    guest = ("party_started","mira_selected","real_rescue_wave","cached_before_ultimate","ward_available","ward_durable","rescue_after_party_write","not_permanent_party","preserve_party_ledger","snapshot_saved","separate_snapshot","disk")
    _run(godot,project,guest_env,[scene_path,"--",*args,"--wave46-playtest","--wave46-guest-smoke"],work/"w46-guest.log",
        tuple("W45_NATIVE_QA PASS w46_guest_"+key for key in guest)
        +tuple("W45_NATIVE_QA PASS "+key for key in W49_GUEST_QA)
        +("W45_NATIVE_QA COMPLETE errors=0",),"W45_NATIVE_QA ")
    for path in (seed,scene,seed.with_suffix(".gd.uid"),scene.with_suffix(".tscn.uid")):
        path.unlink(missing_ok=True)
    wave = load_wave46()
    wave.strip_friend_probes(project)
    qa = project / "addons/svv_offline/qa"
    if any(qa.glob("friend_*")) or any(qa.glob("wave45_load_probe.*")) or seed.exists() or scene.exists():
        raise ValueError("W46 test scene survived export cleanup")
    print("W46_NATIVE_RELEASE_ACCEPTED",target,profile,flush=True)
    return {"wave46_native_release":True,"legacy_migration_passed":True,"friend_integration_passed":True,
            "guest_rescue_and_save_passed":True,"friend_probes_removed":True,
            "native_profile":profile,"save_namespace":NAMESPACE,
            "native_scope_profile_guard_count":sum(guards.values()),
            "acceptance_environment":"isolated Linux Godot native runtime; not physical Windows/Android device"}
