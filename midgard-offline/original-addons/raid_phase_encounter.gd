extends RefCounted
## Host only; exact native monster IDs verified in 0.2.13 preflight #46.
const Rules = preload("res://addons/svv_offline/raid_phase_rules.gd")
const CANDIDATES := {
	"baphomet": ["baphomet_jr", "wraith"],
	"osiris": ["mummy", "isis", "matyr", "minorous"],
	"eddga": ["bigfoot", "smokie", "wolf"],
	"mistress": ["hornet", "argiope"],
	"maya": ["andre", "deniro", "piere", "vitata"],
	"dark_lord": ["evil_druid", "wraith", "ghoul", "khalitzburg"],
}
const FLOOR_META := "svv_raid_hp_floor"
const ADD_META := "svv_raid_phase_token"
const GUARD_META := "svv_raid_guard"
# Provisional tuning from actual #3 combat (1.79m HP in 9.247s, 1.78m
# in 8.406s). A soft saturation curve, NOT a minimum-duration gate:
# low damage is unchanged; extreme burst still deals positive damage.
const BOSS_BURST := 0.03
const BOSS_REFILL := 0.012
const BOSS_OVERFLOW := 0.02
const ADD_BURST := 0.20
const ADD_REFILL := 0.15
const ADD_OVERFLOW := 0.08
const ADD_MIN_HP_RATIO := 0.03
var rules = Rules.new()
var summon_ids: Array[String] = []
var summons: Dictionary = {}
var boss: Enemy
var token := ""
var total_spawned := 0
var total_defeated := 0
var deferred_reinforcements := 0
var failed := false
var failure_reason := ""
var encounter_id := ""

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
	# Preflight #46 verified spawn_enemy reads MONSTERS. Other dictionaries
	# (PETS, LOOT, MONSTER_ELEMENTS) are not valid combat definitions.
	var selected: Variant = script.get_script_constant_map().get("MONSTERS")
	if not selected is Dictionary:
		return {}
	if not _monster_row(selected.get(id)):
		return {}
	var ids: Array[String] = []
	for candidate in CANDIDATES[id]:
		if not _monster_row(selected.get(candidate)):
			return {}
		ids.append(str(candidate))
	return {"name": "MONSTERS", "ids": ids, "boss": id}


func begin(enemy: Enemy, battle_token: String, resolved: Dictionary) -> bool:
	if not is_instance_valid(enemy) or resolved.is_empty():
		return false
	boss = enemy
	token = battle_token
	summon_ids.assign(resolved.ids)
	encounter_id = str(resolved.get("boss", ""))
	_install_guard(boss, BOSS_BURST, BOSS_REFILL, BOSS_OVERFLOW)
	_set_floor()
	return not summon_ids.is_empty()

static func _install_guard(enemy: Enemy, burst: float, refill: float, overflow: float) -> void:
	var capacity: float = maxf(1.0, enemy.max_hp * burst)
	enemy.set_meta(GUARD_META, {"capacity": capacity, "remaining": capacity,
		"refill_per_second": enemy.max_hp * refill, "overflow": overflow})

static func _refill_guard(enemy: Enemy, delta: float) -> void:
	if not is_instance_valid(enemy) or not enemy.has_meta(GUARD_META) or delta <= 0.0:
		return
	var guard: Dictionary = enemy.get_meta(GUARD_META)
	guard.remaining = minf(float(guard.capacity), float(guard.remaining) + float(guard.refill_per_second) * delta)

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
	_refill_guard(boss, delta)
	for instance in summons:
		var enemy: Variant = summons[instance]
		if not is_instance_valid(enemy) or not w.enemies.has(enemy):
			failed = true
			failure_reason = "unconfirmed_add_despawn"
			return
		_refill_guard(enemy as Enemy, delta)
	rules.observe_hp(boss.hp / boss.max_hp)
	var count: int = rules.tick(delta)
	if count > 0:
		var optional_final: bool = rules.phase == 3 and rules.state == "fight" and count == 2
		failure_reason = ""
		var actual: int = _spawn_wave(w, count)
		if actual != count:
			# A native spawn may return without adding an enemy (e.g. a
			# busy registry). Do not make the already unlocked final phase
			# unwinnable solely because an optional reinforcement missed.
			# Track any real partial add, retry after it dies, never count
			# a missing add as killed. Ambiguous/malformed spawns are fatal.
			if optional_final and failure_reason == "native_spawn_registry_0" and actual == summons.size() and rules.reinforcement_deferred(actual):
				deferred_reinforcements += 1
				failure_reason = ""
				_set_floor()
				return
			failed = true
			if failure_reason.is_empty():
				failure_reason = "native_spawn_count_%d_of_%d" % [actual, count]
			return
		if not rules.wave_started(actual):
			failed = true
			failure_reason = "native_wave_registration_rejected"
			return
	_set_floor()

# Authored placement patterns, not new native attacks. All positions stay
# close to the boss and use the actual map height.
static func formation_offset(id: String, index: int, count: int) -> Vector3:
	var angle: float = TAU * float(index) / float(maxi(1, count))
	match id:
		"baphomet":
			return Vector3(cos(angle) * 3.5, 0.0, sin(angle) * 3.5)
		"osiris":
			return Vector3(-3.0 if index % 2 == 0 else 3.0, 0.0, -2.0 if index < 2 else 2.0)
		"eddga":
			return Vector3((float(index) - float(count - 1) * 0.5) * 1.6, 0.0, 3.5)
		"mistress":
			return Vector3(cos(angle) * 4.5, 0.0, sin(angle) * 4.5)
		"maya":
			return Vector3(-2.5 if index < 2 else 2.5, 0.0, -1.2 if index % 2 == 0 else 1.2)
		"dark_lord":
			var radius: float = 2.5 if index % 2 == 0 else 4.0
			return Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
	return Vector3(cos(angle) * 3.5, 0.0, sin(angle) * 3.5)

func _spawn_wave(w: World, count: int) -> int:
	if count <= 0 or count > 4 or not summons.is_empty() or summon_ids.is_empty() or w.map == null:
		return 0
	var created := 0
	for i in range(count):
		var before: Array = w.enemies.duplicate()
		var id: String = summon_ids[(total_spawned + i) % summon_ids.size()]
		var offset: Vector3 = formation_offset(encounter_id, i, count)
		var point: Vector3 = boss.position + offset
		point.y = w.map.height_at(point)
		if not point.is_finite():
			failure_reason = "invalid_map_spawn_position"
			break
		w.spawn_enemy(id, point, false)
		var fresh: Array[Enemy] = []
		for enemy in w.enemies:
			if is_instance_valid(enemy) and enemy is Enemy and not before.has(enemy):
				fresh.append(enemy)
		if fresh.size() != 1:
			failure_reason = "native_spawn_registry_%d" % fresh.size()
			break
		var add: Enemy = fresh[0]
		if add == boss or add.dead or add.hp <= 0.0:
			failure_reason = "invalid_native_add"
			break
		# At the real spawn boundary only, make the escort a meaningful
		# combat target even for an end-game party. Never heal it afterwards.
		add.max_hp = maxf(add.max_hp, boss.max_hp * ADD_MIN_HP_RATIO)
		add.hp = add.max_hp
		_install_guard(add, ADD_BURST, ADD_REFILL, ADD_OVERFLOW)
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
	if enemy.has_meta(GUARD_META):
		enemy.remove_meta(GUARD_META)

func clear() -> void:
	if is_instance_valid(boss):
		if boss.has_meta(FLOOR_META):
			boss.remove_meta(FLOOR_META)
		if boss.has_meta(GUARD_META):
			boss.remove_meta(GUARD_META)
	for enemy in summons.values():
		if is_instance_valid(enemy) and enemy.has_meta(GUARD_META):
			enemy.remove_meta(GUARD_META)
	summons.clear()
	boss = null
