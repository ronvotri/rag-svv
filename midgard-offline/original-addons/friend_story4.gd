extends RefCounted
## W46-05: authored platonic four-heart stories; pure transaction rules.
const Bonds = preload("friend_bonds.gd")
const Party = preload("friend_party_bonds.gd")
const Quest = preload("friend_mira_quest.gd")
const Catalog = preload("friend_encounter_catalog.gd")
const MIN_POINTS := 40
const AWARD_POINTS := 10
const DATA := {
	"acolyte": {
		"name": "Mira",
		"title": "Người chữa lành cũng cần được nghỉ",
		"stage": "prontera",
		"scene": "Mira ngồi xuống cạnh túi băng gạc, khẽ xoa cổ tay.",
		"line": "Cứ thấy ai bị thương là tôi chạy tới. Đến lúc tự thấy mệt thì lại quên mất mình cũng cần nghỉ.",
		"choices": {
			"a": {
				"text": "Hôm nay để tôi canh chừng cho.",
				"reply": "Vậy cho tôi nghỉ đúng một lát nhé. Có người đáng tin trông chừng cũng tốt thật."
			},
			"b": {
				"text": "Cậu không cần lo cho cả thế giới một mình đâu.",
				"reply": "Cảm ơn cậu. Lần sau nếu tôi cố quá, nhớ nhắc tôi nhé."
			}
		}
	},
	"swordsman": {
		"name": "Alden",
		"title": "Sau tấm khiên",
		"stage": "orc",
		"scene": "Alden kiểm tra vết nứt trên tấm khiên đã từng giữ phòng tuyến.",
		"line": "Trước đây tôi cứ nghĩ bảo vệ đồng đội nghĩa là đứng chắn mọi đòn. Hôm ở làng Orc, cậu đã cho tôi thấy mình không phải đứng một mình.",
		"choices": {
			"a": {
				"text": "Lần sau chúng ta cùng giữ phòng tuyến.",
				"reply": "Được. Một người giữ tuyến trước, một người yểm trợ. Không ai bị bỏ lại."
			},
			"b": {
				"text": "Cậu cũng có quyền lùi lại khi cần.",
				"reply": "Tôi sẽ nhớ. Một người biết lùi đúng lúc mới đủ sức bảo vệ người khác."
			}
		}
	},
	"mage": {
		"name": "Eira",
		"title": "Thí nghiệm không hoàn hảo",
		"stage": "pay_cave",
		"scene": "Eira ngắm một mảnh tinh thể ma lực đã nguội.",
		"line": "Tôi từng muốn mọi thí nghiệm phải hoàn hảo. Nhưng nếu lần đó không thất bại, chắc chúng ta chẳng gặp nhau.",
		"choices": {
			"a": {
				"text": "Thất bại cũng là dữ liệu mà.",
				"reply": "Chính xác! Cuối cùng cũng có người hiểu cách tôi nghiên cứu."
			},
			"b": {
				"text": "Lần sau nhớ gọi tôi trước khi làm nổ hang nhé.",
				"reply": "Tôi hứa sẽ báo trước. Còn việc có nổ hay không... chưa dám hứa."
			}
		}
	},
	"archer": {
		"name": "Elowen",
		"title": "Khoảng lặng của thợ săn",
		"stage": "payon",
		"scene": "Elowen dừng bước dưới tán cây và hạ cây cung xuống.",
		"line": "Trước đây đi săn một mình, tôi phải nghe từng tiếng lá động. Có đồng đội bên cạnh, tôi mới dám để ý tiếng chim hót.",
		"choices": {
			"a": {
				"text": "Đôi lúc đi chậm cũng đáng mà.",
				"reply": "Ừ. Không phải cuộc săn nào cũng cần kết thúc bằng chiến lợi phẩm."
			},
			"b": {
				"text": "Tôi sẽ trông phía sau cho cậu.",
				"reply": "Thế thì tôi trông phía trước. Có cậu đi cùng, tôi yên tâm hơn hẳn."
			}
		}
	},
	"thief": {
		"name": "Riku",
		"title": "Thứ không thể đánh cắp",
		"stage": "pyramid",
		"scene": "Riku xoay một đồng xu cũ giữa các ngón tay.",
		"line": "Kho báu thì có thể cất đi, có thể đem bán. Nhưng có người tin mình giữa một nơi đầy bẫy... cái đó tôi không biết định giá.",
		"choices": {
			"a": {
				"text": "Lòng tin không phải thứ để mua bán.",
				"reply": "Biết rồi. Lần này tôi chẳng cần giấu thứ gì trong túi cả."
			},
			"b": {
				"text": "Thế nên đừng làm mất nó nha.",
				"reply": "Yên tâm, tôi không định đánh cắp lòng tin của cậu đâu."
			}
		}
	},
	"merchant": {
		"name": "Mino",
		"title": "Món hàng vô giá",
		"stage": "orc",
		"scene": "Mino lật sổ hàng hóa, dừng ở trang ghi chuyến xe từng thất lạc.",
		"line": "Hàng hóa mất còn kiếm lại được. Chuyến đó tôi cứ nghĩ mình sẽ phải tự kéo xe về. May mà có người chịu ở lại giúp.",
		"choices": {
			"a": {
				"text": "Đồng đội đâu có tính phí theo giờ.",
				"reply": "Được rồi, mục này ghi là nợ một lời cảm ơn. Không tính lãi!"
			},
			"b": {
				"text": "Lần sau nhớ gọi tôi trước khi xe hỏng.",
				"reply": "Chốt đơn! Nhưng lần tới tôi sẽ kiểm tra bánh xe trước."
			}
		}
	},
	"novice": {
		"name": "Nao",
		"title": "Tân binh ngày ấy",
		"stage": "prontera",
		"scene": "Nao tập lại tư thế cầm vũ khí rồi bật cười.",
		"line": "Hồi mới đi phiêu lưu tôi chạy lạc cả đường về. Giờ vẫn có lúc run, nhưng ít nhất tôi biết mình có thể nhờ ai giúp.",
		"choices": {
			"a": {
				"text": "Ai cũng có lần đầu mà.",
				"reply": "Vậy tôi cứ tập từng chút một. Có ngày tôi sẽ chỉ đường cho người khác!"
			},
			"b": {
				"text": "Cậu tiến bộ hơn lần trước nhiều rồi.",
				"reply": "Thật à? Vậy lần sau để tôi dẫn đường nhé. Cậu nhớ nhắc nếu tôi đi sai."
			}
		}
	},
	"gunslinger": {
		"name": "Cole",
		"title": "Hợp đồng không tiền thưởng",
		"stage": "mjolnir",
		"scene": "Cole cất tờ hợp đồng đã hoàn thành vào túi.",
		"line": "Hồi trước tôi chỉ nhận việc có tiền thưởng. Dạo này lại có vài chuyến đi mà tôi chẳng buồn hỏi giá.",
		"choices": {
			"a": {
				"text": "Đi cùng bạn bè đâu phải lúc nào cũng là công việc.",
				"reply": "Chuẩn. Cứ coi đây là hợp đồng không có ngày hết hạn."
			},
			"b": {
				"text": "Thế lần này chia nhau việc canh gác nhé.",
				"reply": "Thỏa thuận vậy đi. Tôi lo tầm xa, cậu cứ tập trung phần của mình."
			}
		}
	},
	"taekwon": {
		"name": "Haneul",
		"title": "Đối thủ lớn nhất",
		"stage": "turtle",
		"scene": "Haneul thả lỏng chân sau một bài tập, nhìn về phía biển.",
		"line": "Tôi cứ tìm người mạnh hơn để đấu. Sau này mới hiểu đôi khi đối thủ khó nhất là cái tính nóng vội của mình.",
		"choices": {
			"a": {
				"text": "Thắng chính mình cũng là một chiến thắng.",
				"reply": "Hay đấy. Hôm nay tập kiên nhẫn, không tập đá thật mạnh."
			},
			"b": {
				"text": "Chúng ta luyện nhịp phối hợp thay vì so thắng thua nhé.",
				"reply": "Chốt! Lần này tôi sẽ chờ đúng nhịp của cậu."
			}
		}
	},
	"ninja": {
		"name": "Kira",
		"title": "Bí mật được sẻ chia",
		"stage": "niflheim",
		"scene": "Kira mở tờ mật thư đã giải mã, rồi gấp nó lại.",
		"line": "Tôi quen giữ mọi chuyện cho riêng mình. Nhưng lúc phá phục kích, có người biết kế hoạch của tôi lại khiến mọi việc dễ hơn.",
		"choices": {
			"a": {
				"text": "Cậu có thể chia sẻ những gì cậu thấy thoải mái.",
				"reply": "Cảm ơn. Không cần biết hết bí mật mới có thể là bạn."
			},
			"b": {
				"text": "Tôi sẽ giữ kín chuyện cậu giao cho tôi.",
				"reply": "Tôi tin cậu. Lần sau chúng ta sẽ chuẩn bị kế hoạch cùng nhau."
			}
		}
	},
	"doram": {
		"name": "Lumi",
		"title": "Một mái nhà cho cục bông",
		"stage": "payon",
		"scene": "Lumi ngồi xuống ngắm vết chân nhỏ trên đất.",
		"line": "Cục bông từng sợ tiếng quái lắm. Tôi cũng vậy, nhưng giả vờ mình chẳng sợ để nó yên tâm. Có bạn đi cùng thì cả hai đỡ run hơn.",
		"choices": {
			"a": {
				"text": "Mình cùng chăm sóc nó nhé.",
				"reply": "Được! Nhưng nhớ nhẹ tay, nó thích được đối xử dịu dàng."
			},
			"b": {
				"text": "Không cần giả vờ mạnh mẽ suốt đâu.",
				"reply": "Vậy nếu tôi thấy sợ, tôi sẽ nói. Cậu cũng thế nha."
			}
		}
	}
}

static func event_id(job: String) -> String:
	return "w46_friend4_" + job if DATA.has(job) else ""

static func scene(job: String) -> Dictionary:
	return DATA[job].duplicate(true) if DATA.has(job) else {}

static func status(state: Dictionary, job: String, recruited: bool) -> String:
	if not recruited or not DATA.has(job) or not Bonds._valid(state) or Party._record(state).is_empty():
		return "unavailable"
	var row := Bonds.profile(state, job)
	if row.get("status") != "friend":
		return "unavailable"
	var awards: Dictionary = row.get("story_awards", {})
	if awards.has(event_id(job)):
		return "completed" if awards[event_id(job)] == true else "unavailable"
	return "ready" if int(row["points"]) >= MIN_POINTS else "locked"

static func eligible(state: Dictionary, serial: int, stage: String, job: String, live_jobs: Array, recruited: bool) -> bool:
	if status(state, job, recruited) != "ready" or not Party._serial(serial, 1) or not Party._jobs(live_jobs) or not live_jobs.has(job):
		return false
	var record := Party._record(state)
	var active: Dictionary = record.get("active", {})
	return not active.is_empty() and int(active["serial"]) == serial and active["stage"] == stage and active["jobs"].has(job) and DATA[job]["stage"] == stage

static func plan_complete(profile: Dictionary, expected: Dictionary, serial: int, stage: String, job: String, live_jobs: Array, choice: String) -> Dictionary:
	var state := Party._state(profile, expected)
	if state.is_empty():
		return Quest.reject("stale_or_invalid_profile")
	var settings: Dictionary = profile.get("settings", {})
	var legacy: Array = settings.get(Quest.LEGACY_FRIENDS, [])
	if not eligible(state, serial, stage, job, live_jobs, legacy.has(job)):
		return Quest.reject("story_not_eligible")
	if not DATA[job]["choices"].has(choice):
		return Quest.reject("invalid_story_choice")
	var before: int = int(Bonds.profile(state, job)["points"])
	if not Bonds.award_story_bond(state, job, event_id(job), AWARD_POINTS):
		return Quest.reject("story_award_rejected")
	var row := Bonds.profile(state, job)
	row["story4_choice"] = choice
	state["friends"][job] = row
	return Party._receipt(profile, state, "story_completed", true, {job:{"points":int(row["points"]) - before, "event":event_id(job), "choice":choice}})

static func journal_hint(state: Dictionary, job: String, recruited: bool) -> Dictionary:
	var progress := status(state, job, recruited)
	if progress not in ["ready", "completed"]:
		return {}
	var row := scene(job)
	return {"status":progress, "title":row["title"], "location":Catalog.STAGE_DATA[row["stage"]]["label"]}
