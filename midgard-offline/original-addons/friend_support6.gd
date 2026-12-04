extends RefCounted
## W46-06A: limited combat support, independent from story and recruitment.
const Bonds = preload("friend_bonds.gd")
const Party = preload("friend_party_bonds.gd")
const Quest = preload("friend_mira_quest.gd")
const KEY := "support6_v1"
const MIN_POINTS := 60
const CHARGES := 2
const COOLDOWN := 30.0
const DATA := {
	"acolyte":{"title":"Hồi phục khẩn cấp","description":"Khi đồng đội còn không quá 35% HP và ở gần, nâng lượng hồi của Mira từ 17% lên 30% HP tối đa."},
	"archer":{"title":"Dấu ngắm đồng đội","description":"Elowen đánh dấu quái vừa bắn trúng; đòn tiếp theo của người chơi trong 8 giây được cộng 20% sát thương."},
	"swordsman":{"title":"Che chắn","description":"Alden đứng gần đồng đội và giảm 35% sát thương của một đòn quái gây ít nhất 15% HP tối đa."},
	"mage":{"title":"Ấn suy yếu","description":"Eira đánh dấu quái vừa trúng đòn của mình; đòn kế tiếp của quái lên đồng đội trong 6 giây giảm 25% sát thương."},
	"thief":{"title":"Lách đòn nguy hiểm","description":"Riku ở gần đồng đội và giảm 70% sát thương khi đòn quái có nguy cơ hạ gục hoặc khiến HP còn không quá 20%."},
	"merchant":{"title":"Túi tiếp tế","description":"Sau 5 giây không có quái sống trong bán kính 8m, Mino ở gần hồi 15% HP tối đa cho người chơi đang còn không quá 60% HP. Không tiêu hao hay tạo vật phẩm."},
	"novice":{"title":"Đứng dậy cùng nhau","description":"Khi một đồng đội ở gần Nao vừa hồi sinh bằng cơ chế gốc, Nao hồi thêm 15% HP tối đa. Không tự hồi sinh người đã gục."},
	"doram":{"title":"Linh thú hộ vệ","description":"Lumi và Pet đang đồng hành ở gần người chơi: giảm 25% sát thương của đòn quái gây ít nhất 10% HP tối đa khi người chơi còn không quá 50% HP."},
	"gunslinger":{"title":"Hỏa lực yểm trợ","description":"Cole bắn trúng quái thường đang ở gần đồng đội yếu máu: thử làm choáng 1,5 giây."},
	"taekwon":{"title":"Mở đường","description":"Haneul đánh trúng quái thường khi đồng đội bị nhiều quái áp sát: thử làm choáng mục tiêu 2 giây."},
	"ninja":{"title":"Nghi binh","description":"Kira đánh trúng quái thường trong lúc đồng đội yếu máu bị vây: thử đóng băng mục tiêu 1,5 giây."},
}
# Pending native verification: a status name alone is not evidence of
# gameplay behavior. These never affect a boss, dummy, or raid target.
const CONTROL := {
	"gunslinger":{"kind":"stun","seconds":1.5},
	"taekwon":{"kind":"stun","seconds":2.0},
	"ninja":{"kind":"freeze","seconds":1.5},
}

static func _record(state: Dictionary, serial: int) -> Dictionary:
	var party := Party._record(state)
	if party.is_empty() or not Party._serial(serial, 1):
		return {}
	var active: Dictionary = party["active"]
	if active.is_empty() or int(active["serial"]) != serial:
		return {}
	var raw: Variant = state.get(KEY, {"version":1,"serial":serial,"counts":{}})
	if not raw is Dictionary or raw.get("version") != 1 or not Party._serial(raw.get("serial"), 1) or not raw.get("counts") is Dictionary or int(raw["serial"]) > serial:
		return {}
	for job in raw["counts"]:
		if not DATA.has(job) or not Party._serial(raw["counts"][job], 0) or int(raw["counts"][job]) > CHARGES:
			return {}
	if int(raw["serial"]) < serial:
		return {"version":1,"serial":serial,"counts":{}}
	return raw.duplicate(true)

static func available(state: Dictionary, serial: int, job: String, live_jobs: Array, recruited: bool) -> bool:
	if not recruited or not DATA.has(job) or not Party._jobs(live_jobs) or not live_jobs.has(job):
		return false
	var row := Bonds.profile(state, job)
	if row.get("status") != "friend" or int(row.get("points",0)) < MIN_POINTS:
		return false
	var record := _record(state, serial)
	if record.is_empty():
		return false
	var active: Dictionary = Party._record(state)["active"]
	return active["jobs"].has(job) and int(record["counts"].get(job,0)) < CHARGES

static func spent(state: Dictionary, serial: int, job: String) -> int:
	var record := _record(state, serial)
	return CHARGES if record.is_empty() else int(record["counts"].get(job,0))

static func plan_spend(profile: Dictionary, expected: Dictionary, serial: int, job: String, live_jobs: Array) -> Dictionary:
	var state := Party._state(profile, expected)
	if state.is_empty():
		return Quest.reject("stale_or_invalid_profile")
	var legacy: Array = profile.get("settings",{}).get(Quest.LEGACY_FRIENDS,[])
	if not available(state, serial, job, live_jobs, legacy.has(job)):
		return Quest.reject("support_not_available")
	var record := _record(state, serial)
	record["counts"][job] = int(record["counts"].get(job,0)) + 1
	state[KEY] = record
	return Party._receipt(profile,state,"support_spent",true,{})

static func mira_heal(hp: float, max_hp: float, base: float, distance: float) -> float:
	if not is_finite(hp) or not is_finite(max_hp) or not is_finite(base) or not is_finite(distance) or max_hp <= 0.0 or hp <= 0.0 or hp / max_hp > 0.35 or base <= 0.0 or distance < 0.0 or distance > 8.0:
		return base
	return maxf(base, minf(max_hp - hp, ceilf(max_hp * 0.30)))

static func marked_damage(base: Variant) -> Variant:
	if not (base is float or base is int) or not is_finite(float(base)) or float(base) <= 0.0:
		return base
	return base + floori(float(base) * 0.20) if base is int else float(base) * 1.20

# One support effect per incoming hit. Priority: critical Riku, heavy Alden,
# then Eira's enemy-specific seal. No guaranteed survival or full immunity.
static func defensive_choice(hp: float, maximum: float, damage: float, nearby_jobs: Array, weakened: bool, pet_guard: bool = false) -> String:
	if not is_finite(hp) or not is_finite(maximum) or not is_finite(damage) or hp <= 0.0 or maximum <= 0.0 or hp > maximum or damage <= 0.0:
		return ""
	if nearby_jobs.has("thief") and damage >= maximum * 0.05 and (damage >= hp or (hp <= maximum * 0.45 and hp - damage <= maximum * 0.20)):
		return "thief"
	if nearby_jobs.has("swordsman") and damage >= maximum * 0.15:
		return "swordsman"
	if nearby_jobs.has("mage") and weakened:
		return "mage"
	if nearby_jobs.has("doram") and pet_guard and hp <= maximum * 0.50 and damage >= maximum * 0.10:
		return "doram"
	return ""

static func reduced_damage(base: Variant, job: String) -> Variant:
	if not (base is int or base is float) or not is_finite(float(base)) or float(base) <= 0.0:
		return base
	var reduction: float = float({"swordsman":0.35,"mage":0.25,"thief":0.70,"doram":0.25}.get(job,0.0))
	if reduction <= 0.0:
		return base
	return mini(int(base), maxi(1, ceili(float(base) * (1.0 - reduction) - 0.000000001))) if base is int else minf(float(base), maxf(0.01, float(base) * (1.0 - reduction)))

# Recovery helpers never revive or reward arbitrary health writes.
static func recovery_amount(hp: float, maximum: float, fraction: float) -> float:
	if not is_finite(hp) or not is_finite(maximum) or maximum <= 0.0 or hp <= 0.0 or hp >= maximum or not is_finite(fraction) or fraction <= 0.0 or fraction > 1.0:
		return 0.0
	return minf(maximum-hp, ceilf(maximum*fraction))

static func supply_ready(hp: float, maximum: float, safe_seconds: float, distance: float) -> bool:
	return is_finite(hp) and is_finite(maximum) and is_finite(safe_seconds) and is_finite(distance) and maximum > 0.0 and hp > 0.0 and hp <= maximum*0.60 and safe_seconds >= 5.0 and distance >= 0.0 and distance <= 5.0

static func recovery_ready(was_downed: bool, now_downed: bool, hp: float, maximum: float, distance: float) -> bool:
	return was_downed and not now_downed and is_finite(distance) and distance >= 0.0 and distance <= 6.0 and recovery_amount(hp,maximum,0.15) > 0.0

static func control_ready(job: String, regular_enemy: bool, hp_ratio: float, source_distance: float, ally_distance: float, nearby_enemies: int) -> bool:
	if not regular_enemy or not CONTROL.has(job) or not is_finite(hp_ratio) or not is_finite(source_distance) or not is_finite(ally_distance) or hp_ratio <= 0.0 or hp_ratio > 1.0 or source_distance < 0.0 or ally_distance < 0.0 or nearby_enemies < 1:
		return false
	match job:
		"gunslinger":
			return hp_ratio <= 0.50 and source_distance >= 3.0 and source_distance <= 12.0 and ally_distance <= 5.0
		"taekwon":
			return source_distance <= 3.0 and ally_distance <= 4.0 and nearby_enemies >= 2
		"ninja":
			return hp_ratio <= 0.40 and source_distance <= 5.0 and ally_distance <= 4.0 and nearby_enemies >= 3
	return false

static func journal_hint(state: Dictionary, job: String, recruited: bool) -> Dictionary:
	if not recruited or not DATA.has(job) or not Bonds._valid(state) or Party._record(state).is_empty() or Bonds.profile(state,job).get("status") != "friend":
		return {}
	var result: Dictionary = DATA[job].duplicate(true)
	result["ready"] = Bonds.hearts(state,job) >= 6
	result["control_candidate"] = CONTROL.has(job)
	return result
