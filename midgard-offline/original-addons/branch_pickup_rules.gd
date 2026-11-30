extends RefCounted
## In-memory identity guard for the real native pickup object, not loot rolls.
## Cross-crash exactly-once requires verifying native persisted pickup IDs.
var dictionaries: Array[Dictionary] = []
var instances: Dictionary = {}

static func eligible(kind: String, running: bool, training: bool, festival: bool, client: bool, local_collector: bool, activity: bool) -> bool:
	return kind == "bloody" and running and not training and not festival and not client and local_collector and not activity

func available(pickup: Variant) -> bool:
	if pickup is Dictionary:
		for previous in dictionaries:
			if is_same(previous, pickup):
				return false
		return dictionaries.size() < 9999
	if pickup is Object and is_instance_valid(pickup):
		return not instances.has(pickup.get_instance_id()) and instances.size() < 9999
	return false

func remember(pickup: Variant) -> bool:
	if not available(pickup):
		return false
	if pickup is Dictionary:
		dictionaries.append(pickup)
	else:
		instances[pickup.get_instance_id()] = true
	return true

func clear() -> void:
	dictionaries.clear()
	instances.clear()
