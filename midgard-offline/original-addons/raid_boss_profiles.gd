extends RefCounted
## Authored encounter guidance for the existing native raid mechanics.
## IDs are checked against the recovered client; no replacement boss assets.
const PROFILES := {
	"baphomet": {"title": "Baphomet · Lưỡi hái bóng tối", "hint": "Né phía trước · Vào Kyrie khi sét phủ đấu trường",
		"intro": "Lưỡi hái đã giương lên. Đừng đứng trước mặt Baphomet!",
		"alerts": {"brandish": "ĐÒN QUÉT: ra sau lưng hoặc lùi xa Baphomet!", "charge": "LAO TỚI: bước sang bên, tránh vệt thẳng!",
		"lov": "SÉT TOÀN SÂN: vào vùng Kyrie của nữ tu!", "summon": "Baphomet Jr. xuất hiện — dọn quái nhỏ!",
		"curse": "LỜI NGUYỀN: tới Sanctuary để thanh tẩy!", "darkness": "MƯA BÓNG TỐI: ra khỏi các vòng tròn!",
		"rifts": "KHE NỨT: đứng giữa các vệt chém!", "towers": "PHONG ẤN: chia nhau giẫm hết dấu ấn trước khi nổ!",
		"abyss_leap": "NHẢY VỰC SÂU: bóng đuổi theo bạn — chạy, chờ khóa rồi né!"}},
	"osiris": {"title": "Osiris · Lời nguyền kim tự tháp", "hint": "Thanh tẩy lời nguyền · Không đứng trong cát độc",
		"intro": "Cát nguyền đã thức giấc. Hãy nhớ vị trí Sanctuary!",
		"alerts": {"rain": "CÁT NGUYỀN: ra khỏi những vòng tròn dưới chân!", "curse": "LỜI NGUYỀN: vào Sanctuary để thanh tẩy!",
		"summon": "Xác ướp thức dậy — dọn quái, giữ đường tới Sanctuary!", "soul": "LINH HỒN TRUY ĐUỔI: dẫn nó vào Osiris, đừng để chạm bạn!",
		"wall": "TƯỜNG CÁT: đi qua khe hở!", "rifts": "KHE CÁT: đứng giữa các vệt sáng!",
		"brand": "CÁT NGUYỀN: đưa dấu nguyền ra rìa, tránh đặt lên đường đi!"}},
	"eddga": {"title": "Eddga · Khu rừng bốc cháy", "hint": "Núp sau đá khi gầm · Lên chỗ cao khi rừng cháy",
		"intro": "Rừng sắp cháy. Tìm đá che chắn trước khi Eddga gầm!",
		"alerts": {"slam": "HAMMER FALL: ra khỏi vòng tròn!", "roar": "TIẾNG GẦM: nấp sau tảng đá, cắt đường nhìn!",
		"summon": "Bầy thú tới — giữ khoảng trống để né!", "charge": "HỔ VỒ: né sang bên!",
		"burn": "RỪNG CHÁY: lên những tảng đá an toàn!", "rifts": "VUỐT HỔ: đứng giữa các vệt chém!",
		"tether": "XÍCH HỔ: ở gần cột totem, đừng kéo căng dây!", "stalk": "HỔ RÌNH: đứng yên khi hiệu lệnh kết thúc!"}},
	"mistress": {"title": "Mistress · Nữ hoàng bầy ong", "hint": "Chạy khi bầy ong đuổi · Phá bong bóng độc đúng lúc",
		"intro": "Tiếng vo ve đang tới gần. Đừng để bầy ong bắt kịp!",
		"alerts": {"starfall": "BẦY ONG TRUY ĐUỔI: tiếp tục chạy, tránh đường cũ!", "rain": "MƯA NGÒI ĐỘC: ra khỏi các vòng tròn!",
		"mark": "ĐỘC HOÀNG GIA: phá các bong bóng trước khi hết giờ!", "summon": "Bầy ong xuất hiện — dọn bớt để mở đường!",
		"charge": "LAO XUỐNG: né sang bên!", "rifts": "SÉT: đứng giữa những khe sáng!",
		"volley": "MƯA TÊN: đứng giữa các đường bắn!", "buzz": "ONG CHÚA RA LỆNH: xem hiệu lệnh CHẠY hoặc ĐỨNG YÊN!"}},
	"maya": {"title": "Maya · Nữ chúa tổ kiến", "hint": "Mở đường qua đàn kiến · Tránh vùng đất và độc",
		"intro": "Tổ kiến đã khép lối. Đừng để đàn kiến vây kín đội!",
		"alerts": {"summon": "ĐÀN KIẾN: tập trung dọn một hướng để mở lối!", "starfall": "ĐẤT TRUY ĐUỔI: tiếp tục chạy, tránh đường cũ!",
		"slam": "ĐẬP ĐẤT: rời vòng cảnh báo!", "charge": "MAYA LAO TỚI: né khỏi đường thẳng!",
		"acid": "PHUN AXIT: nấp sau tảng đá, cắt đường nhìn!",
		"rifts": "NỨT ĐẤT: đứng giữa các vệt nứt!", "towers": "TỔ KIẾN: giẫm từng tổ trước khi trứng nở!",
		"cave_in": "HANG SẬP: tiếp tục DI CHUYỂN khi hiệu lệnh kết thúc!"}},
	"dark_lord": {"title": "Dark Lord · Nghi lễ hủy diệt", "hint": "Né mưa phép · Giữ đường tới vùng bảo hộ",
		"intro": "Nghi lễ đã bắt đầu. Giữ khoảng trống để né thiên thạch!",
		"alerts": {"hail": "THIÊN THẠCH: ra khỏi vòng tròn, tránh chạy chồng lên nhau!", "meteor": "METEOR STORM: vào vùng Pneuma của nữ tu!",
		"tombs": "MỘ PHẦN: phá mộ trước khi xác sống trỗi dậy!", "curse": "LỜI NGUYỀN: vào Sanctuary để thanh tẩy!",
		"soul": "LINH HỒN TRUY ĐUỔI: dẫn nó vào Dark Lord, đừng để chạm bạn!", "rifts": "GIÁO BĂNG: đứng giữa các vệt sáng!",
		"frost": "SÀN BĂNG: cẩn thận trượt vào vùng nguy hiểm!", "still": "ĐÓNG BĂNG: phải tiếp tục di chuyển!",
		"brand": "DẤU NGUYỀN: đưa vũng độc ra rìa, tránh chặn đường đội!", "twilight": "ÁNH SÁNG / BÓNG TỐI: tới vùng trùng màu hiệu lệnh!"}},
}

static func valid(id: String, data: Dictionary) -> bool:
	if not PROFILES.has(id) or not data.get("abilities") is Array:
		return false
	var found := {}
	for ability in data.abilities:
		if not ability is Dictionary or not PROFILES[id].alerts.has(str(ability.get("id", ""))):
			return false
		found[str(ability.id)] = true
	return found.size() == PROFILES[id].alerts.size()

static func configure(id: String, data: Dictionary) -> void:
	if not PROFILES.has(id):
		return
	var profile: Dictionary = PROFILES[id]
	data.title = profile.title
	data.intro = profile.intro
	# Align the native attack unlocks with the escort phase gates, rather
	# than having two different sets of phase thresholds in the same fight.
	data.phases = [1.0, 0.70, 0.35]
	data.phase_shouts = ["", "Giai đoạn 2! Hạ hộ vệ rồi tiếp tục đánh boss!", "Giai đoạn 3! Boss dồn chiêu — giữ đường né!"]
	for ability in data.abilities:
		if profile.alerts.has(str(ability.id)):
			ability.alert = profile.alerts[str(ability.id)]

static func hint(id: String, raid: MvpRaid) -> String:
	var profile: Dictionary = PROFILES.get(id, {})
	var ability: Dictionary = raid._cast.get("ab", {})
	if not ability.is_empty():
		var text: String = str(profile.get("alerts", {}).get(str(ability.id), ability.get("alert", "Né vùng cảnh báo!")))
		return "%s · %.1fs" % [text, maxf(0.0, float(raid._cast.get("t", 0.0)))]
	return str(profile.get("hint", "Né chiêu · Hạ hộ vệ để phá khiên"))
