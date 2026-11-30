extends RefCounted
## Host only; native spawn and kill are mandatory. Alias list is provisional.
const Rules = preload("res://addons/svv_offline/raid_phase_rules.gd")
const CANDIDATES := {
	"baphomet": ["baphomet_jr", "deviruchi", "wraith"],
	"osiris": ["mummy", "isis", "matyr", "minorous"],
	"eddga": ["bigfoot", "smokie", "wolf"],
	"mistress": ["hornet", "mantis", "argiope"],
	"maya": ["andre", "deniro", "piere", "vitata"],
	"dark_lord": ["evil_druid", "wraith", "ghoul", "khalitzburg"],
}
const FLOOR_META := "svv_raid_hp_floor"
const ADD_META := "svv_raid_phase_token"
var rules = Rules.new()
var summon_ids: Array[String] = []
var summons: Dictionary = {}
var boss: Enemy
var token := ""
var total_spawned := 0
var total_defeated := 0
var failed := false

static func _monster_row(row: Variant) -> bool:
	if not row is Dictionary:
		return false
	var hp: Variant = row.get("hp", row.get("max_hp", 0))
	return (hp is int or hp is float) and is_finite(float(hp)) and float(hp) > 0.0 and not bool(row.get("dummy", false))

static func resolve(id: String) -> Dictionary:
	if not CANDIDATES.has(id):
		return {}
	var script: Script = load("res://scripts/autoload/game_data.gd") as Script
	if script == null:
		return {}
	var constants: Dictionary = script.get_script_constant_map()
	var found: Array[Dictionary] = []
	for key in constants:
		var table: Variant = constants[key]
		if not table is Dictionary:
			continue
		var all_bosses := true
		for native_boss in CANDIDATES:
			if not _monster_row(table.get(native_boss)):
				all_bosses = false
				break
		if all_bosses:
			found.append({"name": str(key), "table": table})
	if found.size() != 1:
		return {}
	var selected: Dictionary = found[0].table
	var ids: Array[String] = []
	for candidate in CANDIDATES[id]:
		if not CANDIDATES.has(candidate) and _monster_row(selected.get(candidate)):
			ids.append(str(candidate))
	return {"name": found[0].name, "ids": ids} if not ids.is_empty() else {}

func begin(enemy: Enemy, battle_token: String, resolved: Dictionary) -> bool:
	if not is_instance_valid(enemy) or resolved.is_empty():
		return false
	boss = enemy
	token = battle_token
	summon_ids.assign(resolved.ids)
	_set_floor()
	return not summon_ids.is_empty()

func _set_floor() -> void:
	if is_instance_valid(boss):
		var floor_hp: float = boss.max_hp * rules.floor_ratio()
		if floor_hp > 0.0:
			boss.set_meta(FLOOR_META, floor_hp)
		elif boss.has_meta(FLOOR_META):
			boss.remove_meta(FLOOR_META)

func step(w: World, delta: float) -> void:
	if failed or not is_instance_valid(boss) or boss.dead or boss.max_hp <= 0.0:
		return
	for instance in summons:
		var enemy: Variant = summons[instance]
		if not is_instance_valid(enemy) or not w.enemies.has(enemy):
			failed = true
			return
	rules.observe_hp(boss.hp / boss.max_hp)
	var count: int = rules.tick(delta)
	if count > 0:
		var actual: int = _spawn_wave(w, count)
		if actual != count or not rules.wave_started(actual):
			failed = true
			return
	_set_floor()

func _spawn_wave(w: World, count: int) -> int:
	if count <= 0 or count > 4 or not summons.is_empty() or summon_ids.is_empty() or w.map == null:
		return 0
	var created := 0
	for i in range(count):
		var before: Array = w.enemies.duplicate()
		var id: String = summon_ids[(total_spawned + i) % summon_ids.size()]
		var angle: float = TAU * float(i) / float(count)
		var point: Vector3 = boss.position + Vector3(cos(angle) * 3.5, 0.0, sin(angle) * 3.5)
		point.y = w.map.height_at(point)
		if not point.is_finite():
			break
		w.spawn_enemy(id, point, false)
		var fresh: Array[Enemy] = []
		for enemy in w.enemies:
			if is_instance_valid(enemy) and enemy is Enemy and not before.has(enemy):
				fresh.append(enemy)
		if fresh.size() != 1:
			break
		var add: Enemy = fresh[0]
		if add == boss or add.dead or add.hp <= 0.0:
			break
		add.set_meta(ADD_META, token)
		add.set_meta("svv_raid_add_id", id)
		summons[add.get_instance_id()] = add
		created += 1
	total_spawned += created
	return created

func killed(enemy: Enemy) -> void:
	if not is_instance_valid(enemy) or enemy.hp > 0.0 or str(enemy.get_meta(ADD_META, "")) != token:
		return
	var id: int = enemy.get_instance_id()
	if not summons.has(id) or summons[id] != enemy:
		return
	summons.erase(id)
	if rules.add_defeated():
		total_defeated += 1
		_set_floor()

func clear() -> void:
	if is_instance_valid(boss) and boss.has_meta(FLOOR_META):
		boss.remove_meta(FLOOR_META)
	summons.clear()
	boss = null
