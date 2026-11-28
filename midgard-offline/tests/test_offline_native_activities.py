"""Native activity adapter contracts and executable Godot service boundaries."""
from pathlib import Path
import importlib.util
import os
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("native_activities", ROOT / "tools/patch-offline-native-activities.py")
activities = importlib.util.module_from_spec(spec)
spec.loader.exec_module(activities)


FIXTURE = '''extends Node
func show_teleporter(class_id: String) -> void:
	_teleport_card(_start_training.bind(class_id))
	show_festival()
func _start_training(class_id: String) -> void:
	world.training = true
	world.set_stage(GameData.TRAINING_STAGE)
	show_loading(func(): world.start_run(class_id, true))
func show_festival() -> void:
	var saved = Save.tower_builds()
	_festival_records({})
	_festival_go(0)
func _festival_go(i: int) -> void:
	world.net.ask_festival()
func _festival_records(fr: Dictionary) -> void:
	world.board.fetch()
func _festival_submit(res: Dictionary, place: Label) -> void:
	world.board.submit_festival(res)
func _festival_daily_row(col: Control, checks: int) -> void:
	world.board.claim_festival_daily()
func show_festival_result(res: Dictionary, _fest: Node) -> void:
	var i = 0
	show_loading(func(): world.start_festival(i))
func untouched() -> void:
	pass
'''


class NativeActivities(unittest.TestCase):
    def test_training_observer_preserves_native_hp_reset_and_damage(self):
        source = 'func hurt(amount: float, push: Vector3):\n\thp -= amount\n\tshove(push)\n'
        observed = activities.instrument_training_damage_review(source)
        self.assertEqual(observed.count('hp -= amount'), 1)
        self.assertNotIn('hp = ', observed)
        self.assertIn('set_meta("svv_activity_hit_hp", hp)', observed)
        self.assertIn('shove(push)', observed)
        with self.assertRaises(ValueError):
            activities.instrument_training_damage_review(observed)

    def test_keeps_native_training_build_picker_and_card_builder(self):
        changed = activities.transform(FIXTURE)
        for name in ("show_teleporter", "show_festival", "untouched"):
            self.assertEqual(activities.method_body(changed, name).rstrip(), activities.method_body(FIXTURE, name).rstrip())
        training = activities.method_body(changed, "_start_training")
        self.assertIn('world.start_run(class_id, true)', training)
        self.assertLess(training.index('RunSave.exists()'), training.index('world.training = true'))
        for name in activities.METHODS:
            body = activities.method_body(changed, name)
            self.assertNotIn('world.board.', body)
            self.assertNotIn('world.net.ask_festival', body)
        self.assertNotIn('Save.add_tower_build', changed)
        self.assertNotIn('Save.add_zeny', changed)
        self.assertNotIn('Save.take_festival_daily', changed)
        self.assertIn('_svv_start_festival_offline(i)', activities.method_body(changed, 'show_festival_result'))

    def test_changed_contract_and_double_patch_fail_closed(self):
        for source in (FIXTURE.replace('_festival_go(i: int)', '_festival_go(i: String)'),
                       FIXTURE.replace('world.start_run(class_id, true)', 'world.other(class_id)'),
                       FIXTURE.replace('Save.tower_builds()', 'Save.unrelated()'),
                       activities.transform(FIXTURE)):
            with self.assertRaises(ValueError):
                activities.transform(source)

    def test_godot_adapter_preserves_build_and_uses_actual_completed_result(self):
        candidate = os.environ.get('SVV_GODOT')
        if not candidate:
            pinned = ROOT / 'work/tools/godot-4.7.2/Godot_v4.7.2-stable_win64_console.exe'
            candidate = str(pinned) if pinned.exists() else shutil.which('godot')
        if not candidate:
            self.skipTest('Set SVV_GODOT for runtime adapter QA')
        executable = str(Path(candidate).resolve())
        (ROOT / 'work').mkdir(exist_ok=True)
        with tempfile.TemporaryDirectory(prefix='native-adapter-qa-', dir=ROOT / 'work') as temporary:
            root = Path(temporary)
            def write(name, content):
                (root / name).write_text(content, encoding='utf-8')
            write('project.godot', '''config_version=5
[application]
config/name="Native Activity Adapter QA"
[autoload]
Save="*res://save.gd"
[rendering]
renderer/rendering_method="gl_compatibility"
''')
            write('save.gd', '''extends Node
var builds: Array = [{"class":"mage","level":40,"gear":[{"id":"fixture","refine":3}]}]
var settings: Dictionary = {}
func tower_builds(): return builds
func setting(key, fallback): return settings.get(key, fallback)
func set_setting(key, value): settings[key] = value
func flush(): pass
''')
            write('player.gd', 'extends Node\nclass_name Player\nvar class_id := "mage"\nvar input: RefCounted\n')
            write('hero_input.gd', 'extends RefCounted\nclass_name HeroInput\nclass BotHero extends RefCounted:\n\tpass\n')
            write('game_data.gd', 'extends RefCounted\nclass_name GameData\nconst CLASSES = {"mage":{}}\nconst FESTIVAL_STAGE = {"map":"fixture-native-map"}\n')
            write('run_save.gd', 'extends RefCounted\nclass_name RunSave\nstatic var suspended := false\nstatic func exists(): return suspended\n')
            write('native.gd', '''extends Node
var state := "done"
var checks := 2
var damage := 170.0
func score(): return damage
''')
            write('world.gd', '''extends Node
var running := false
var net: Node
var cloud: Node
var player: Player
var festival: Node
var festival_mode := true
var heroes: Array = []
var coop_classes: Array[String] = ["acolyte", "archer"]
var started := 0
var roster_at_start: Array[String] = []
var applied_builds: Array = []
func start_festival(_index):
	started += 1
	roster_at_start.assign(coop_classes)
func _festival_hero(ally, build):
	applied_builds.append({"class": ally.class_id, "build": build})
''')
            write('offline.gd', '''extends Node
var mode := ""
func eos(): return null
func _enabled(): return false
''')
            def method(name, args, body):
                return 'func ' + name + '(' + args + ') -> void:\n' + '\n'.join('\t' + line if line else '' for line in body.splitlines()) + '\n'
            write('adapter.gd', '''extends Node
var world: Node
var notices := 0
func show_loading(callback, _maps): callback.call()
func show_npc_line(_name, _sprite, _message): notices += 1
''' + method('_festival_go', 'i: int', activities.GO)
                  + method('_svv_start_festival_offline', 'i: int', activities.START_OFFLINE)
                  + method('_festival_submit', 'res: Dictionary, place: Label', activities.SUBMIT))
            write('qa.gd', '''extends SceneTree
func _initialize(): call_deferred("run_checks")
func run_checks():
	var save = root.get_node("Save")
	var world = load("res://world.gd").new()
	root.add_child(world)
	world.net = load("res://offline.gd").new()
	world.cloud = load("res://offline.gd").new()
	world.player = Player.new()
	world.heroes = [world.player]
	world.festival = load("res://native.gd").new()
	var adapter = load("res://adapter.gd").new()
	adapter.world = world
	root.add_child(adapter)
	var builds_before = JSON.stringify(save.builds)
	adapter._festival_go(-1)
	assert(world.started == 0, "Invalid saved-build index never starts")
	RunSave.suspended = true
	adapter._festival_go(0)
	assert(world.started == 0 and adapter.notices == 1, "Suspended adventure is protected")
	RunSave.suspended = false
	adapter._festival_go(0)
	assert(world.started == 1 and world.roster_at_start == ["acolyte", "archer"], "Native Festival receives selected AI roster")
	assert(world.coop_classes == ["acolyte", "archer"], "Adventure roster preserved")
	assert(JSON.stringify(save.builds) == builds_before, "Saved build remains byte equivalent")
	var label = Label.new()
	adapter._festival_submit({"dmg":999999999,"checks":999}, label)
	var record = save.settings.svv_native_festival_records.mage
	assert(record.damage == 170.0 and record.checks == 2, "Only completed native combat result is recorded")
	world.festival.damage = 5.0
	adapter._festival_submit({}, label)
	assert(save.settings.svv_native_festival_records.mage.damage == 170.0, "Repeated result cannot lower or duplicate record")
	assert(save.settings.size() == 1, "No online reward or title is invented")
	world.festival.remove_meta("svv_local_record_saved")
	world.festival.state = "fight"
	world.festival.damage = 200.0
	adapter._festival_submit({}, label)
	assert(save.settings.svv_native_festival_records.mage.damage == 170.0, "Unfinished fight cannot settle")
	world.net.mode = "host"
	adapter._festival_go(0)
	assert(world.started == 1, "Network session cannot enter offline adapter")
	world.net.mode = ""
	var bot = Player.new()
	bot.class_id = "archer"
	bot.input = HeroInput.BotHero.new()
	world.heroes.append(bot)
	adapter._festival_go(0)
	assert(world.applied_builds.is_empty(), "Never copy mage build into archer companion")
	save.builds.append({"class":"archer", "level":35})
	adapter._festival_go(0)
	assert(world.applied_builds.size() == 1 and world.applied_builds[0].build.class == "archer", "Bot uses only its own saved class build")
	world.festival.remove_meta("svv_local_record_saved")
	world.festival.state = "done"
	adapter._festival_submit({}, label)
	assert(save.settings.svv_native_festival_records.has("mage+ai:archer"), "AI party records are separate from solo")
	assert(save.settings.svv_native_festival_records.mage.damage == 170.0, "Party result preserves solo record")
	print("NATIVE_ACTIVITY_ADAPTER_QA_OK")
	quit(0)
''')
            env = {**os.environ, 'APPDATA': str(root / 'data'), 'XDG_DATA_HOME': str(root / 'data')}
            for arguments in (['--editor', '--import', '--quit'], ['--script', 'qa.gd']):
                completed = subprocess.run([executable, '--headless', '--path', str(root), *arguments],
                                           capture_output=True, text=True, encoding='utf-8', errors='replace',
                                           env=env, timeout=45)
                result = completed.stdout + completed.stderr
                self.assertEqual(completed.returncode, 0, result[-4500:])
                self.assertNotIn('SCRIPT ERROR', result, result[-4500:])
            self.assertIn('NATIVE_ACTIVITY_ADAPTER_QA_OK', result)


if __name__ == '__main__':
    unittest.main()
