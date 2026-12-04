extends RefCounted
## Platonic, two-stage journeys. No item or combat-stat writes.
const Bonds = preload("friend_bonds.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const MIN_POINTS := 80
const AWARD_POINTS := 15
const KEY := "story8_v1"
const DATA := {
	"acolyte":{"title":"Bình yên sau cơn bão","maps":["prontera","pay_cave"],"steps":["Cùng Mira trở lại đồng cỏ nơi hai người từng giúp nhau.","Cùng Mira vượt hang Payon và trở về an toàn."],"keepsake":"Dải băng của Mira","note":"Người chữa lành cũng cần được chăm sóc."},
	"swordsman":{"title":"Bên kia tấm khiên","maps":["orc","turtle"],"steps":["Cùng Alden vượt khu Orc.","Cùng Alden thử sức ở Đảo Rùa, chiến đấu bên nhau."],"keepsake":"Huy hiệu tấm khiên","note":"Không ai phải một mình đứng trước nguy hiểm."},
	"mage":{"title":"Bài nghiên cứu không có đáp án","maps":["pay_cave","mjolnir"],"steps":["Cùng Eira khảo sát lại hang Payon.","Cùng Eira vượt Mjolnir để hoàn thành chuyến nghiên cứu."],"keepsake":"Sổ tay đầy nét vẽ","note":"Một trang riêng cho những phát hiện của cả hai."},
	"archer":{"title":"Hai người, một đường chân trời","maps":["payon","turtle"],"steps":["Cùng Elowen đi hết rừng Payon.","Cùng Elowen khám phá Đảo Rùa."],"keepsake":"Mũi tên khắc tên","note":"Kỷ niệm của một chuyến đi không cần vội."},
	"thief":{"title":"Kho báu không bán được","maps":["pyramid","payon"],"steps":["Cùng Riku quay lại Kim Tự Tháp.","Cùng Riku vượt rừng Payon để khép lại cuộc truy tìm."],"keepsake":"Đồng xu may mắn","note":"Thứ Riku nhất quyết không đem bán."},
	"merchant":{"title":"Chuyến hàng cuối ngày","maps":["orc","mjolnir"],"steps":["Cùng Mino vượt khu Orc trên tuyến buôn bán cũ.","Cùng Mino vượt Mjolnir để kết thúc hành trình."],"keepsake":"Thẻ khách hàng đặc biệt","note":"Không có giá tiền, chỉ có tên một người bạn."},
	"novice":{"title":"Không còn là tân binh","maps":["prontera","payon"],"steps":["Cùng Nao hoàn thành chuyến đi ở đồng cỏ Prontera.","Cùng Nao vượt Payon, chứng minh cả hai đã trưởng thành."],"keepsake":"Huy chương tập sự","note":"Cậu vẫn giữ huy chương ngày đầu gặp bạn."},
	"gunslinger":{"title":"Hợp đồng của hai người","maps":["mjolnir","pyramid"],"steps":["Cùng Cole trở lại Mjolnir.","Cùng Cole vượt Kim Tự Tháp và trở về."],"keepsake":"Vỏ đạn khắc dấu","note":"Một hợp đồng không cần tiền thưởng."},
	"taekwon":{"title":"Đi xa hơn hôm qua","maps":["turtle","orc"],"steps":["Cùng Haneul vượt Đảo Rùa.","Cùng Haneul vượt khu Orc, đặt an toàn đồng đội lên trước."],"keepsake":"Dây đai tập luyện","note":"Mỗi nút thắt đánh dấu một lần tiến bộ."},
	"ninja":{"title":"Bí mật không cần giấu","maps":["niflheim","payon"],"steps":["Cùng Kira vượt Niflheim.","Cùng Kira trở về rừng Payon."],"keepsake":"Mảnh giấy gấp hình hạc","note":"Một món quà không có mật mã hay nhiệm vụ bí mật."},
	"doram":{"title":"Đường về của cục bông","maps":["payon","prontera"],"steps":["Cùng Lumi vượt rừng Payon.","Cùng Lumi vượt đồng cỏ Prontera."],"keepsake":"Chuông nhỏ của Lumi","note":"Âm thanh gợi nhớ những người luôn đợi nhau trở về."},
}

static func event_id(job: String) -> String:
	return "w46_friend8_" + job

static func progress(state: Dictionary, job: String, recruited: bool) -> Dictionary:
	if not recruited or not Bonds._valid(state) or not DATA.has(job):
		return {}
	var row := Bonds.profile(state,job)
	if row.get("status") != "friend":
		return {}
	var awards: Dictionary = row.get("story_awards",{})
	var raw: Variant = row.get(KEY,0)
	if not (raw is int or raw is float) or not is_finite(float(raw)) or float(raw) != floorf(float(raw)) or int(raw) < 0 or int(raw) > 2:
		return {}
	var step := int(raw)
	if awards.get(event_id(job),false) != (step == 2):
		return {}
	var cfg: Dictionary = DATA[job]
	var result := {"title":cfg["title"],"step":step,"total":2,"status":"locked","keepsake":"","note":"","stage":"","objective":""}
	if step == 2:
		result["status"] = "completed"
		result["keepsake"] = cfg["keepsake"]
		result["note"] = cfg["note"]
		return result
	if int(row["points"]) < MIN_POINTS:
		return result
	if awards.get("w46_friend4_" + job,false) != true:
		result["status"] = "need_story4"
		return result
	var stage: String = cfg["maps"][step]
	if not Catalog.STAGE_DATA.has(stage):
		return {}
	result["status"] = "ready"
	result["stage"] = stage
	result["objective"] = cfg["steps"][step]
	return result

static func capture(state: Dictionary, stage: String, jobs: Array) -> Dictionary:
	var result: Dictionary = {}
	for job in jobs:
		var row := progress(state,job,true)
		if row.get("status") == "ready" and row.get("stage") == stage:
			result[job] = int(row["step"])
	return result

static func advance(state: Dictionary, job: String, stage: String, expected_step: int) -> Dictionary:
	var model := progress(state,job,true)
	if model.get("status") != "ready" or model.get("stage") != stage or int(model.get("step",-1)) != expected_step:
		return {}
	var row := Bonds.profile(state,job)
	var before: int = int(row["points"])
	if expected_step == 1:
		if not Bonds.award_story_bond(state,job,event_id(job),AWARD_POINTS):
			return {}
		row = Bonds.profile(state,job)
	row[KEY] = expected_step+1
	state["friends"][job] = row
	return {"step":expected_step+1,"complete":expected_step==1,"bonus":int(row["points"])-before,"keepsake":DATA[job]["keepsake"] if expected_step==1 else ""}
