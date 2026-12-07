"""Explicit opt-in: isolated playtest, or same-namespace Web release.

Apply AFTER the existing W45/W46 installers; the only changes are allowlisted
feature guards and a new separate user-dir. Normal QA flags remain unchanged.
Fixture flags never become active merely because the playtest is active.
"""
from pathlib import Path
import importlib.util
import re

ROOT = Path(__file__).resolve().parents[1]
USER_DIR = "VotriValley/MidgardSVVWave46Playtest"
SETTING = "config/svv_wave46_playtest"
RELEASE_USER_DIR = "VotriValley/MidgardSVVMVPPreview"
RELEASE_SETTING = "config/svv_wave46_release"
SCOPE = 'preload("res://addons/svv_offline/friend_playtest_scope.gd").active()'
FLAGS = (
    "--offline-test", "--friend-encounter-qa", "--friend-schedule-qa",
    "--friend-journal-qa", "--friend-party-bonds-qa", "--friend-story-qa",
    "--friend-story8-qa", "--friend-support6-qa", "--friend-defense6-qa",
    "--friend-control6-qa", "--friend-recovery6-qa", "--friend-bond8-qa",
    "--friend-ultimate10-qa",
)
# These are only authored scripts installed by W45/W46, not arbitrary
# recovered source. Deliberately exclude QA scene files and fixture controls.
ADDON_FILES = (
    "friend_encounter_runtime", "friend_encounter_native", "friend_encounter_scheduler",
    "friend_mira_quest", "friend_elowen_native", "friend_elowen_quest",
    "friend_eira_native", "friend_eira_quest", "friend_lumi_native", "friend_lumi_quest",
    "friend_nao_native", "friend_nao_quest", "friend_alden_native", "friend_alden_quest",
    "friend_mino_native", "friend_mino_quest", "friend_riku_native", "friend_riku_quest",
    "friend_cole_native", "friend_cole_quest", "friend_kira_native", "friend_kira_quest",
    "friend_haneul_native", "friend_haneul_quest",
    "friend_party_bond_native", "friend_story4_native", "friend_support6_native",
)
CORE_FILES = ("scripts/core/main.gd", "scripts/core/player.gd",
              "scripts/core/hero_input.gd", "addons/svv_offline/offline_assistant.gd")
GATE_SCRIPT = '''extends RefCounted
static func active() -> bool:
	if not bool(ProjectSettings.get_setting("application/config/svv_wave46_playtest",false)):
		return false
	if str(ProjectSettings.get_setting("application/config/custom_user_dir_name","")) != "VotriValley/MidgardSVVWave46Playtest":
		return false
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.contains("fixture") or arg.ends_with("-qa"):
			return false
	return (OS.has_feature("web") and OS.has_feature("svv_wave46_playtest")) or (args.has("--offline-test") and args.has("--wave46-playtest"))
'''

# Release has a distinct export feature and never changes the old Web user
# directory, app name, profile path, or native build defaults. The native
# path is only for a disposable explicit release smoke process.
RELEASE_GATE_SCRIPT = '''extends RefCounted
static func active() -> bool:
	if not bool(ProjectSettings.get_setting("application/config/svv_wave46_release",false)):
		return false
	if str(ProjectSettings.get_setting("application/config/custom_user_dir_name","")) != "VotriValley/MidgardSVVMVPPreview":
		return false
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.contains("fixture") or arg.ends_with("-qa"):
			return false
	if OS.has_feature("web"):
		return OS.has_feature("svv_mvp_preview") and OS.has_feature("svv_wave46_release") and bool(ProjectSettings.get_setting("application/config/svv_local_mvp_preview",false))
	return args.has("--offline-test") and args.has("--wave46-playtest") and args.has("--wave46-release-smoke") and OS.get_environment("SVV_W46_RELEASE_SMOKE") == "1"
'''

def load(name):
    spec = importlib.util.spec_from_file_location(name, ROOT / "tools" / (name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod

def widen(source, authored=True):
    # For recovered core files, only lines mentioning a friend flag may
    # change. Do not rewrite unrelated offline-test/profile behavior.
    changed = 0
    output = []
    pattern = re.compile(r'(?:OS\.get_cmdline_user_args\(\)|args)\.has\("(' + "|".join(map(re.escape, FLAGS)) + r')"\)')
    for line in source.splitlines(keepends=True):
        if authored or any(flag in line for flag in FLAGS if flag != "--offline-test"):
            line, n = pattern.subn(lambda m: "(" + m.group(0) + " or " + SCOPE + ")", line)
            changed += n
        output.append(line)
    return "".join(output), changed

def enable(project, release=False):
    project = Path(project).resolve()
    config = project / "project.godot"
    if ROOT / "work" not in project.parents or not config.is_file():
        raise ValueError("Wave46 playtest requires private work project")
    addon = project / "addons/svv_offline"
    gate = addon / "friend_playtest_scope.gd"
    if gate.exists():
        raise ValueError("Wave46 playtest already configured")
    staged = {}
    for stem in ADDON_FILES:
        path = addon / (stem + ".gd")
        staged[path], count = widen(path.read_text(encoding="utf-8"))
        if not count:
            raise ValueError("Missing authored friendship gate: " + stem)
    for name in CORE_FILES:
        path = project / name
        staged[path], count = widen(path.read_text(encoding="utf-8"), authored=False)
        if not count:
            raise ValueError("Missing native friendship gate: " + name)
    preparer = load("prepare-original-offline")
    text = config.read_text(encoding="utf-8")
    if release:
        for expected in ('config/custom_user_dir_name="'+RELEASE_USER_DIR+'"',
                         'config/use_custom_user_dir=true',
                         'config/svv_local_mvp_preview=true'):
            if len(re.findall(r"(?m)^"+re.escape(expected)+r"[ \t]*$",text))!=1:
                raise ValueError("Existing Web save namespace/configuration drift")
        # Insert one line without set_setting's section-whitespace rewrite.
        if text.count("[application]\n")!=1 or RELEASE_SETTING+"=" in text or SETTING+"=" in text:
            raise ValueError("W46 release application gate already configured")
        text = text.replace("[application]\n","[application]\n"+RELEASE_SETTING+"=true\n",1)
    else:
        text = preparer.set_setting(text, "application", SETTING, "true")
        text = preparer.set_setting(text, "application", "config/custom_user_dir_name", '"' + USER_DIR + '"')
        text = preparer.set_setting(text, "application", "config/use_custom_user_dir", "true")
        text = preparer.set_setting(text, "application", "config/name", '"Ragnarok - Wave46 Playtest"')
    staged[config] = text
    staged[gate] = RELEASE_GATE_SCRIPT if release else GATE_SCRIPT
    for path, content in staged.items():
        path.write_text(content,encoding="utf-8",newline="\n")
    # Both the integrated candidate runner and final export use this gate.
    # Install identical friend identity hooks in both, exactly once.
    load("patch-friend-identity-wave47").install(project)
    print("W46_RELEASE_SCOPE enabled existing_web_user_dir=true" if release else "W46_PLAYTEST_SCOPE enabled isolated_user_dir=true",flush=True)

def install(project, reuse_death_observer=False, release=False):
    # The underlying installers are anchored and fail closed. Their probe
    # scenes are only retained for native QA, not the Web export.
    load("patch-friend-encounter-wave45").install(project, reuse_death_observer=reuse_death_observer)
    for name in ("patch-friend-journal-wave45",
                 "patch-friend-party-wave46","patch-friend-control-wave46",
                 "patch-friend-defense-wave46","patch-friend-support-wave46"):
        load(name).install(project)
    enable(project, release=release)

def strip_friend_probes(project):
    folder = Path(project) / "addons/svv_offline/qa"
    for pattern in ("friend_*", "wave45_load_probe.*"):
        for path in folder.glob(pattern):
            if path.is_file():
                path.unlink()
