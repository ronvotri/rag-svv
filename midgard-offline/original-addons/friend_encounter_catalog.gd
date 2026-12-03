extends RefCounted
## Authored NPC/map design based on hash-verified GameData stage metadata.
## Source audit run 46724539819 (0.2.13). The stage keys and map codes were
## observed in the native catalog; distribution is a proposed gameplay choice.
## No kill/item/pet IDs invented, no encounter or quest enabled by this file.
const STAGE_DATA := {
	"prontera": {"map":"prt_fild08","label":"Prontera Field"},
	"payon": {"map":"pay_fild07","label":"Payon Forest"},
	"pay_cave": {"map":"pay_dun04","label":"Payon Cave"},
	"orc": {"map":"gef_fild14","label":"Orc Village"},
	"pyramid": {"map":"moc_pryd03","label":"Pyramid"},
	"mjolnir": {"map":"mjo_dun01","label":"Mjolnir Dead Pit"},
	"turtle": {"map":"tur_dun02","label":"Turtle Island"},
	"niflheim": {"map":"niflheim","label":"Niflheim"},
}
const FRIEND_DATA := {
	"acolyte": {"stage":"prontera","rumor":"Có người nghe thấy tiếng cầu cứu của một tu sĩ trên đồng cỏ.","encounter":"Giải cứu tu sĩ bị quái bao vây","quest_type":"rescue_item"},
	"novice": {"stage":"prontera","rumor":"Một tân binh thường đi lạc khi tập chiến đấu ngoài thành.","encounter":"Tìm và hộ tống tân binh","quest_type":"escort"},
	"archer": {"stage":"payon","rumor":"Trong rừng có một cung thủ bí ẩn đang truy dấu quái hiếm.","encounter":"Tham gia cuộc săn","quest_type":"map_monsters"},
	"doram": {"stage":"payon","rumor":"Đôi khi người ta nghe tiếng thú nhỏ bên cạnh một lữ khách bí ẩn.","encounter":"Cứu sinh vật nhỏ cùng người lạ","quest_type":"pet_item_monsters"},
	"mage": {"stage":"pay_cave","rumor":"Có ánh sáng phép thuật bất thường phát ra từ hang động.","encounter":"Giúp thuật sĩ sau thí nghiệm thất bại","quest_type":"item_monsters"},
	"swordsman": {"stage":"orc","rumor":"Một vệ binh đang một mình cầm chân bầy Orc.","encounter":"Giữ phòng tuyến với vệ binh","quest_type":"defense_boss"},
	"merchant": {"stage":"orc","rumor":"Hàng hóa của một thương đoàn bị thất lạc quanh làng Orc.","encounter":"Giúp thương nhân thu hồi hàng","quest_type":"escort_item"},
	"thief": {"stage":"pyramid","rumor":"Có người đang tìm một bảo vật bị đánh rơi trong kim tự tháp.","encounter":"Giải mã bia đá và tìm bảo vật","quest_type":"relic_puzzle"},
	"gunslinger": {"stage":"mjolnir","rumor":"Tiếng súng vang lên trong hầm mỏ; một thợ săn đang truy đuổi mục tiêu.","encounter":"Hỗ trợ hợp đồng săn thưởng","quest_type":"timed_bounty"},
	"taekwon": {"stage":"turtle","rumor":"Một võ sư đến đảo để tìm đối thủ xứng tầm.","encounter":"Cùng vượt thử thách võ đạo","quest_type":"martial_trials"},
	"ninja": {"stage":"niflheim","rumor":"Một bóng người thoắt ẩn thoắt hiện giữa miền sương mù.","encounter":"Thu thập mật thư và phá cuộc phục kích","quest_type":"secret_intelligence"},
}

# Keep authored friendship/portrait IDs stable. Native gameplay has the
# Super Novice class, not the earlier placeholder "novice".
static func native_job(job: String) -> String:
	return "super_novice" if job == "novice" else job

static func resolve(native_stages: Dictionary) -> Dictionary:
	# Verify all source bindings; no partially enabled progression if the
	# installed upstream stage table changes. Training also uses prontera,
	# so the run adapter must check actual ordinary-adventure mode separately.
	for stage in STAGE_DATA:
		var actual: Variant = native_stages.get(stage, {})
		if not actual is Dictionary or str(actual.get("map", "")) != str(STAGE_DATA[stage]["map"]):
			return {}
	var result: Dictionary = {}
	for job in FRIEND_DATA:
		result[job] = str(FRIEND_DATA[job]["stage"])
	return result


static func allowed_stages(native_stages: Dictionary) -> Dictionary:
	if resolve(native_stages).is_empty():
		return {}
	var result: Dictionary = {}
	for stage in STAGE_DATA:
		result[stage] = true
	return result


static func hint(job: String) -> Dictionary:
	if not FRIEND_DATA.has(job):
		return {}
	var record: Dictionary = FRIEND_DATA[job]
	var stage: String = str(record["stage"])
	return {"stage": stage, "location": STAGE_DATA[stage]["label"], "rumor": record["rumor"]}
