# Wave 45 — Những mối duyên Midgard (Bonds of Midgard)

Trạng thái: thiết kế, chưa triển khai. Ý tưởng chủ dự án ngày 02/12/2026:
không nhận NPC chỉ bằng cách cộng số quái/lượt chơi từ menu. NPC phải gắn
với map, có sự kiện gặp mặt/giải cứu, đồng hành thật và nhiệm vụ riêng.
Hiển thị map tìm NPC ngay cả khi chưa mở khóa để người chơi chủ động săn gặp
qua nhiều lượt phiêu lưu tại map đó.

Nền tài liệu: release/ragnarok-web 52807bc. Trước khi làm gameplay, lấy HEAD
mới nhất và tích hợp phần sửa bản sắc NPC/Việt hóa Wave 44 đã qua QA.
Không thay thế client Godot gốc hoặc tài nguyên Ragnarok.

## Sổ tay Bạn bè và chọn map

- Mỗi hồ sơ có encounter_stage_id ổn định, ánh xạ đến tên/map thực tế của
  client; không dùng tên bản đồ hiển thị làm ID lưu.
- Chưa gặp: hiển thị chân dung tối, độ hiếm/nghề, trạng thái Chưa gặp mặt,
  khu vực có thể tìm thấy và lời đồn. Có thể chọn giấu tên cho bí ẩn;
  không giấu map cần săn. Chỉ dẫn không tiết lộ tọa độ hay phút xuất hiện.
- Đã gặp / Đang làm nhiệm vụ / Đã kết bạn là trạng thái tách biệt.
- Map selector hiển thị số đã gặp/tổng NPC thuộc map và số còn chưa gặp;
  chi tiết cho biết nhiệm vụ nào đang tiếp tục ở map này. Không đếm NPC
  chưa đủ điều kiện thực sự là NPC có thể gặp ngay.
- Ví dụ UX: Payon Forest — Bạn bè đã gặp 0/2, còn 2 nhân vật. Con số 2
  chỉ minh họa, chưa khẳng định dữ liệu native hoặc phân bổ cuối cùng.

## Gặp gỡ và săn NPC

- Roll sự kiện theo lượt phiêu lưu đủ điều kiện của chính map, không theo
  tổng thời gian chơi hoặc số quái toàn tài khoản.
- Tối đa một sự kiện gặp NPC mới mỗi lượt; khi roll thành công, xuất hiện
  NPC/sự kiện thật tại vị trí hợp lệ trên map, có chỉ báo để tìm và tương tác.
- Tỷ lệ đề xuất trước cân bằng: Thường 20%, Hiếm 8%, Siêu hiếm 2% cho
  sự kiện theo nhóm NPC còn đủ điều kiện, không cộng chồng mỗi NPC;
  Mira lần đầu được bảo đảm tại map khởi đầu. Cần chốt bảng xác suất
  nếu nhiều nhóm cùng đủ điều kiện; không mặc định các tỷ lệ độc lập.
- Pity theo map/nhóm đủ điều kiện; chỉ tăng sau lượt chơi hợp lệ. Một lượt
  được roll một lần; resume giữ nguyên kết quả và tiến độ, không reroll
  qua thoát/vào lại. Chưa chốt ngưỡng thời gian, pity, điều kiện rare.
- NPC gặp lại được nếu thất bại. Không xóa vĩnh viễn NPC hay pet.
- Không tự mở khóa kết bạn chỉ vì gặp NPC hoặc thắng MVP.

## Chuỗi sự kiện và nhiệm vụ cá nhân

Gợi ý thiết kế (không phải danh mục map/drop đã xác minh):
| NPC | Sự kiện | Yêu cầu cá nhân |
| --- | --- | --- |
| Mira | Bị quái bao vây | Giải cứu, hộ tống và vật phẩm chữa thương |
| Alden | Giữ phòng tuyến | Bảo vệ cùng NPC, đánh mini-boss |
| Eira | Thí nghiệm thất bại | Nguyên liệu phép thuật + hạ quái đúng loại |
| Elowen | Săn quái trong rừng | Payon Forest là ví dụ map gặp; săn mục tiêu trên các map phù hợp |
| Riku | Bị truy đuổi | Tìm bảo vật bị rơi từ quái đặc biệt |
| Mino | Xe hàng bị phục kích | Thu hồi hàng, vật liệu sửa xe + hộ tống |
| Nao | Lạc đường | Bảo vệ đến cuối lượt, chiến đấu cùng tân binh |
| Cole | Hợp đồng săn thưởng | Chiến lợi phẩm + MVP |
| Haneul | Luyện võ | Thử thách chiến đấu nhiều map |
| Kira | Sự kiện bí mật | Mật thư, vật phẩm hiếm + MVP |
| Lumi | Cứu sinh vật nhỏ | Pet phù hợp + thức ăn + hạ quái, không tiêu hao pet |

Trước khi khóa danh sách, rà GameData.STAGES, map spawn, drop/item/pet ID,
quest/boss contracts từ source 0.2.13 đã ghim. Không đoán ID hoặc dùng map
chưa chơi được. Chọn phân bổ NPC hợp lý theo tiến độ mở map. Mỗi nhiệm vụ
phải có nguồn nguyên liệu và đường hoàn thành thật, không chỉ đổi văn bản.

## Đồng hành và tương thích

- NPC đồng hành tạm thời phải dùng AI native, đúng giới tính, tóc và ngoại
  hình theo hồ sơ chung với chân dung/party. Không tạo bot ngẫu nhiên thay NPC.
- Giữ giới hạn party 4 gồm người chơi, bot, người chơi LAN; nếu đầy thì
  thiết kế tương tác/đồng hành không làm mất đồng đội, không tự ép đổi party.
  Cần quyết định và QA cách xử lý full party trước triển khai.
- Tiến độ nhiệm vụ theo mục tiêu/map/NPC đang đồng hành thực tế, không lấy
  toàn bộ số quái tài khoản làm tiến độ. Có nhiệm vụ giao item hoặc sở hữu pet.
- Bạn bè đã kết bạn trong save cũ giữ nguyên quyền mời. Giữ khóa save cũ,
  bổ sung state có version theo cách tương thích, không reset save.
- Tìm party nhanh Emp/World Boss giữ độc lập; không cấp kết bạn tự động
  thông qua đồng đội ngẫu nhiên của các mode đó. Bloody Branch giữ nguyên.
- Không bật lại NPC kết bạn thường trú Prontera đã ẩn. Không thay package,
  ký APK, updater, origin Web hoặc đường dẫn save. Không deploy từ tài liệu.

## Cổng nghiệm thu trước phát hành

1. Audit map, tài nguyên và khả năng spawn native; khóa phân bổ NPC/map.
2. Một vertical slice Mira (gặp -> cứu -> đồng hành -> nhiệm vụ -> kết bạn)
   và một NPC săn gặp ngẫu nhiên ở map khác; test save/resume/party đầy.
3. Mở rộng tất cả NPC theo dữ liệu đã kiểm chứng; test quest theo từng map,
   item/pet/kill/boss, thất bại/gặp lại, chống trùng thưởng.
4. QA UI sổ tay + selector, chuỗi Việt hóa, tay cầm và màn hình nhỏ.
5. Test native và LAN 2 người, save cũ không mất bạn, không ảnh hưởng raid.
6. Build và chơi thử thực tế trước yêu cầu phát hành. Mỗi bước ghi rõ
   đã code, đã test, đã build hoặc đã chơi; không suy ra từ CI xanh.

Đây là bản thiết kế được ghi lại để triển khai sau Wave 44. Chưa chốt tỷ lệ,
map ID, vật phẩm, pet hay mốc thời gian; chưa chỉnh code gameplay.

## Lộ trình mở rộng — tình cảm và kết hôn

Ý tưởng bổ sung của chủ dự án: NPC sau khi gặp, kết bạn và đồng hành có thể
phát triển tình cảm lâu dài, tiến tới yêu đương và trở thành bạn đời. Đây là
giai đoạn mở rộng sau khi cơ chế gặp gỡ theo map, nhiệm vụ cá nhân, party
và nhận diện NPC hoạt động ổn định. Không phải điều kiện bắt buộc để mở
khóa bạn bè hoặc hoàn thành nội dung Wave 45 ban đầu.

### Quyết định của chủ dự án: 10 tim

Thang quan hệ chính thức gồm **10 tim**, không dùng 6 tim. Mỗi tim có
10 điểm thân thiết, tổng tối đa 100 điểm; mốc điểm là thiết kế khởi đầu
để có thể cân bằng sau. Giai đoạn đầu chỉ triển khai gặp gỡ/kết bạn và
lõi tiến độ; chưa mở các nút tình cảm khi chưa có sự kiện native.

| Tim | Mốc đề xuất |
| --- | --- |
| 0 | Chưa gặp |
| 1 | Quen biết sau sự kiện |
| 2 | Kết bạn, hoàn tất nhiệm vụ tuyển mộ |
| 3–4 | Thân thiết, mở chuyện cá nhân |
| 5–6 | Bạn thân / tri kỷ |
| 7–8 | Có thể chọn tuyến tình cảm nếu đủ điều kiện |
| 9 | Có thể đính hôn sau sự kiện riêng |
| 10 | Có thể kết hôn sau sự kiện riêng, hoặc vẫn là tri kỷ |

Điểm thân thiết và trạng thái yêu đương tách biệt: có thể đạt 10 tim
vẫn chỉ là bạn. Không tự phát sinh người yêu/đính hôn/kết hôn từ điểm.
NPC đã kết bạn ở save cũ giữ quyền mời, khởi tạo tối thiểu 2 tim; giữ
nguyên khóa và tiến độ nhiệm vụ cũ. Nhiệm vụ đã nhận trước update cần
đường hoàn thành tương thích, không bắt làm lại từ đầu. Chỉ triển khai
tuyến tình cảm cho nhân vật trưởng thành đã xác minh và người chơi tự chọn.

### Thiết kế đề xuất (chưa duyệt chi tiết)

- Các mốc quan hệ: Người xa lạ -> Quen biết -> Bạn bè -> Bạn thân ->
  Tri kỷ -> Người yêu -> Bạn đời. Từ Tri kỷ, người chơi được chọn tiếp tục
  tình bạn hoặc bắt đầu tuyến tình cảm. Điểm thân thiết không tự biến
  tình bạn thành yêu đương. Tỏ tình, đính hôn và kết hôn cần sự kiện,
  lựa chọn rõ ràng và sự đồng ý của NPC.
- Tình bạn/tình yêu phát triển qua đồng hành thật, hội thoại, nhiệm vụ riêng,
  quà phù hợp sở thích, sự kiện cá nhân và hẹn hò; không chỉ cộng tổng số
  quái hoặc cho phép spam quà. Độ hiếm gặp NPC không quyết định giá trị
  tình cảm hoặc sức mạnh của bạn đời.
- Sở thích gợi ý: Mira chữa trị; Alden bảo vệ đồng đội; Eira nghiên cứu
  phép thuật; Elowen săn quái trong rừng; Riku tìm kho báu; Mino giao
  thương/sưu tầm; Nao luyện tập; Cole săn MVP; Haneul rèn võ; Kira xây
  dựng lòng tin và khám phá bí mật; Lumi chăm pet. Đây là gợi ý tình
  bạn, không mặc định tất cả NPC đều đủ điều kiện yêu đương.
- Chỉ NPC trưởng thành đã xác định hồ sơ mới có tuyến tình cảm/kết hôn.
  Không suy tuổi từ nghề hoặc chân dung. Đề xuất cho phép kết hôn bất kể
  giới tính nhân vật người chơi; giới hạn số bạn đời, vật phẩm cầu hôn,
  cơ chế chia tay và chi tiết kinh tế chưa chốt.
- Đề xuất sự kiện cầu hôn và lễ cưới tại nhà thờ Prontera nếu tài nguyên/
  scene native phù hợp; nhẫn cưới, danh hiệu, hội thoại riêng và nhật ký
  kỷ niệm, kỹ năng phối hợp vừa phải. Nhà riêng hoặc trang trí để mở rộng
  sau, không giả định game gốc đã có nhà ở. Không ép cưới để đạt build
  tối ưu hoặc khóa nội dung chiến đấu.
- Giữ hồ sơ NPC và ID ổn định xuyên suốt portrait, gặp gỡ, party và lễ
  cưới. Quan hệ độc lập với điểm kết bạn cũ: người đã có bạn bè giữ
  nguyên quyền mời, không tự động có người yêu hoặc bạn đời. Dữ liệu
  quan hệ cần version, giao dịch an toàn, phục hồi qua save/load.
- Quan hệ thuộc hồ sơ người chơi offline, không bị party ngẫu nhiên
  Emp/World Boss hay ghép LAN thay đổi. Không thêm phần thưởng lặp,
  tăng slot party, thay Bloody Branch, reset save, thay ID APK/updater
  hoặc tự deploy.
- Cổng QA tương lai: chọn tình bạn, tỏ tình/đồng ý/từ chối, không mất
  bạn cũ, đủ điều kiện trưởng thành, hẹn hò/kết hôn đồng giới, resume
  không lặp sự kiện, không ảnh hưởng người chơi LAN và save cũ.

Ưu tiên: hoàn thiện Wave 44 (nhận diện NPC và Việt hóa), Wave 45
(gặp gỡ theo map, đồng hành và nhiệm vụ riêng), rồi mới mở rộng
hệ thống tình cảm. Chưa lập trình gameplay tình cảm hay kết hôn;
các chi tiết trên là đề xuất thiết kế để tiếp tục trao đổi.

## W45-01 — initial map distribution

Static source audit at 20fbb2b, Actions 46724539819: hash-pinned native
0.2.13 GameData.STAGES yielded 23 stage records and zero unresolved
entries. Actual map names/IDs below are source-observed; NPC allocation is
a design decision, not upstream content. Stored and runtime-checked in
friend_encounter_catalog.gd. These maps have not all been playtested.

| Native map | Stage key | Map resource ID | NPC |
| --- | --- | --- | --- |
| Prontera Field | prontera | prt_fild08 | Mira, Nao |
| Payon Forest | payon | pay_fild07 | Elowen, Lumi |
| Payon Cave | pay_cave | pay_dun04 | Eira |
| Orc Village | orc | gef_fild14 | Alden, Mino |
| Pyramid | pyramid | moc_pryd03 | Riku |
| Mjolnir Dead Pit | mjolnir | mjo_dun01 | Cole |
| Turtle Island | turtle | tur_dun02 | Haneul |
| Niflheim | niflheim | niflheim | Kira |

All 11 keep their existing portraits, names, rarity and job IDs.
Payon Forest intentionally has a common archer encounter and a rare
Doram discovery (Ultra Rare); quest may require pet and item later, not
before the player can ever meet Lumi. Stage binding alone is insufficient:
native TRAINING_STAGE is prontera, so only eligible ordinary adventure
runs roll encounters. No changes to training, raid, festival, tower or LAN
entry routes in this foundation.
