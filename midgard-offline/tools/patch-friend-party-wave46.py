"""Install W46 Party bond hooks only into the disposable W45 QA client."""
from pathlib import Path
import shutil
import importlib.util

ROOT = Path(__file__).resolve().parents[1]

def replace_once(source, old, new):
    if source.count(old) != 1:
        raise ValueError("W46 native anchor drift: " + old[:80])
    return source.replace(old, new, 1)

def patch_main(source):
    if "svv_w46_party_start" in source:
        raise ValueError("W46 already installed")
    if 'heroes.back().set_meta("svv_bot_class", c)' not in source:
        spec = importlib.util.spec_from_file_location("coop_party", ROOT / "tools/patch-local-coop-party.py")
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        source = mod.transform(source)
    source = replace_once(source, '\t_svv_w45_runtime_start()\n',
                          '\t_svv_w46_party_start()\n\t_svv_w45_runtime_start()\n')
    source = replace_once(source, '\t_svv_w45_runtime_finish(victory, false)\n',
                          '\t_svv_w45_runtime_finish(victory, false)\n\t_svv_w46_party_finish(victory, false)\n')
    source = replace_once(source, '\t_svv_w45_runtime_finish(false, true)\n',
                          '\t_svv_w45_runtime_finish(false, true)\n\t_svv_w46_party_finish(false, true)\n')
    return source + '''
func _svv_w46_party_enabled() -> bool:
	var args := OS.get_cmdline_user_args()
	return Save._name == "profile_offline_test" and args.has("--offline-test") and args.has("--friend-party-bonds-qa")

func _svv_w46_party_start() -> void:
	if not _svv_w46_party_enabled():
		return
	var previous := get_node_or_null("SVVW46Party")
	if is_instance_valid(previous):
		previous.call("retire")
		remove_child(previous)
		previous.queue_free()
	var script: Script = load("res://addons/svv_offline/friend_party_bond_native.gd")
	if script == null or not script.can_instantiate():
		push_error("W46 Party adapter cannot instantiate")
		return
	var runtime: Node = script.new()
	runtime.name = "SVVW46Party"
	add_child(runtime)
	var pending: bool = has_meta("svv_w46_resume_pending")
	var data: Dictionary = get_meta("svv_w46_resume_pending", {})
	runtime.call("arm", self, data, pending)

func _svv_w46_party_finish(victory: bool, preserve_suspend: bool) -> void:
	if not _svv_w46_party_enabled():
		return
	var runtime := get_node_or_null("SVVW46Party")
	if is_instance_valid(runtime):
		runtime.call("finish", victory, preserve_suspend)
'''

def patch_snapshot(source):
    if '"svv_w46_party_bond"' in source:
        raise ValueError("W46 snapshot already installed")
    source = replace_once(source, '\td["offline_party"] = offline_party\n', '''\td["offline_party"] = offline_party
	var svv_party_runtime := w.get_node_or_null("SVVW46Party")
	if is_instance_valid(svv_party_runtime):
		var svv_party_decision: Dictionary = svv_party_runtime.call("snapshot_decision")
		if not svv_party_decision.is_empty():
			d["svv_w46_party_bond"] = svv_party_decision
''')
    return replace_once(source, '\tw.start_run(str(d["class"]))\n', '''\tif w._svv_w46_party_enabled():
		w.set_meta("svv_w46_resume_pending", d.duplicate(true))
	w.start_run(str(d["class"]))
	if w.has_meta("svv_w46_resume_pending"):
		w.remove_meta("svv_w46_resume_pending")
''')

def install(project):
    project = Path(project).resolve()
    if "work" not in project.parts or not (project / "project.godot").is_file():
        raise ValueError("W46 requires disposable work project")
    main = project / "scripts/core/main.gd"
    save = project / "scripts/core/run_save.gd"
    main_text = patch_main(main.read_text(encoding="utf-8"))
    save_text = patch_snapshot(save.read_text(encoding="utf-8"))
    addon = project / "addons/svv_offline"
    for name in ("friend_party_bonds", "friend_party_bond_native", "friend_story4", "friend_story8", "friend_story4_native", "friend_support6", "friend_support6_native"):
        shutil.copyfile(ROOT / "original-addons" / (name + ".gd"), addon / (name + ".gd"))
    shutil.copyfile(ROOT / "review/friend-party-native-probe.gd", addon / "qa/friend_party_native_probe.gd")
    (addon / "qa/friend_party_native_probe.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://addons/svv_offline/qa/friend_party_native_probe.gd" id="1"]\n[node name="PartyQA" type="Node"]\nscript = ExtResource("1")\n', encoding="utf-8")
    main.write_text(main_text, encoding="utf-8", newline="\n")
    save.write_text(save_text, encoding="utf-8", newline="\n")
