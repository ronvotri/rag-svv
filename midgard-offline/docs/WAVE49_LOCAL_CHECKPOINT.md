# Wave 49 — Bản thử ngày 11/12/2026

Nhánh `fix/corrupt-input-vi-20261211` từ `9acae5a` (243010).
Chủ dự án yêu cầu hoàn thiện giao diện mobile trước khi đóng gói.
Đợt này chạy project Godot với profile thử riêng. Sequence phát hành vẫn là 243010.

## Rương Tha Hóa và màn nhỏ

Bàn phím, D-pad và cần analog đổi giữa Hel/Valhalla. Enter, Space hoặc nút A
đi qua callback gốc. Cửa sổ giữ khoảng chờ gốc và chặn callback lặp.
Chuột và chạm dùng nút hoặc vùng thẻ đúng lựa chọn.
Bản Việt hóa đổi tên rương, Lông Vũ Valkyrie, hai nội tại và mô tả,
giữ nguyên ID kỹ năng. Phần chữ hỗ trợ trong phòng tập cũng được dịch.

Web mobile và Android dùng chung cỡ chữ cho UI. Giao diện rương thu gọn
phần minh họa ở chế độ cảm ứng để tăng diện tích nút. Cần ảo tách vùng di
chuyển/camera, đồng thời xử lý chạm bị hủy. Phiên `76224b5408b4` có 39
kiểm tra qua, gồm 720×405 ngang, 390×844 dọc, chạm thật qua pipeline sự
kiện Godot, phím/tay cầm giả lập, và số Dấu Ấn/Lông Vũ cùng dấu nghiệp
sau callback native. Ảnh PNG nằm cạnh nhật ký trong work/wave43/sessions.
Chưa nghiệm thu thao tác vật lý, Android APK, trình duyệt và PC installer.

## Lịch Prontera

Sau hết ngày 30/12/2026 (giờ Việt Nam), lần vào lại Prontera sẽ dùng
bản đồ thường. Ngưỡng là 1798650000 UTC epoch, tức 31/12 lúc 00:00 UTC+7.
Kiểm tra ba thời điểm sát ngưỡng đã qua. Trận đang chơi và nội dung sự kiện
được tách khỏi lựa chọn bản đồ trang trí.

## 0.3.6.1 — Nền thử riêng

Manifest chính thức:
https://raw.githubusercontent.com/Gon-Analista/midgard-survivors-updates/main/manifest.json

Đã dùng đầu vào 0.2.11 đã pin, áp bridge 0.3.1 rồi patch 0.3.6.1.
Hai BIN khớp SHA-256 trong manifest, gói ghép có SHA-256
`4739b72f66eb2e2cd995281711e8c9fa14759b7c8f0a61016c160e9de69a9870`.
Các file PCK, project recovered và playtest ở work/w49-update/ và không nằm
trong Git. Đây là chuỗi patch PC, Android upstream có gói riêng.

Các helper đã chuyển tiếp nhánh xử lý rương, lưu đồng đội, lịch Prontera,
Bloody Branch gộp và cửa sổ Điểm đến mới. Giữ bộ Việt hóa hiện hành và thêm
nhóm chuỗi Einherjar/phòng tập. Catalog mới còn nhiều chuỗi chưa Việt hóa.
Rương, hai nội tại và callback native trên bản thử đã qua ở phiên
`a250c1c05f21`. Co-op Phiêu lưu mã sáu số trong hai tiến trình local
`coop-adventure-fd4fb44db9` qua hai phía, giữ nghề, roster và đồng bộ di chuyển.
Đây là loopback, chưa thử Wi-Fi trên hai thiết bị.

## 243011 / 0.3.6.1-vv49-beta1

- Bổ sung batch 075–076 cho phần phòng tập, quản lý build, tùy chọn và các
  chế độ mới. Vẫn còn chuỗi tiếng Anh trong catalog 0.3.6.1.
- Phiên `save-upgrade-8eb0efd9` tạo save bằng client 0.2.13 trong profile
  QA riêng rồi dùng 0.3.6.1 để đọc đồ, Zeny, tùy chọn và tiếp tục Phiêu lưu
  cùng đồng đội. Trước khi đổi định dạng file chạy dở, giữ bản plaintext
  nguyên byte có hậu tố `.legacy-<sha256>`. Có thể chạy probe
  `review/w46-legacy-save-qa.gd` với `--wave49-legacy-upgrade`.
  Upstream giữ quy tắc BUILD_CUT_AT cho Tower/Horde: một số trận đang dở
  quá cũ không tiếp tục được, build Tower cũ chuyển vào kho riêng.
- Co-op sáu số loopback: Phiêu lưu và Emp qua hai phía. Emp chốt thưởng
  một lần và giữ số liệu sau khi đọc lại save (`coop-festival-4d9e7b23b0`).
  World Boss qua đến phase 3, hai người thua, game ghi kết quả thua và
  không trả thưởng (`coop-world_boss-607ed766a3`). Thắng và nhận thưởng
  World Boss vẫn cần kiểm tra. Wi-Fi hai thiết bị thật cũng còn mở.
- Web dùng URL PCK theo hash của đoạn, với ranh giới theo nội dung. Trong
  phép đo hai PCK, giữ lại 171.980.088 byte khi cả hai dùng định dạng mới,
  so với 0 byte ở cách chia cố định cũ. Khi đổi định dạng lần đầu, trình
  duyệt có thể vẫn tải lại PCK. Giữ nguyên dữ liệu IndexedDB.
- PC khởi động từ launcher đã xác minh manifest, dùng profile test.
  APK ký cùng chứng thư đã pin, giữ ID `com.votrivalley.midgardsvvoffline`,
  namespace `VotriValley/MidgardSVVMVPPreview`, profile `profile_offline`
  và không chọn save theo IP. Chưa kiểm tra cài đè trên thiết bị thật.
  Bộ thử updater `qa-6134886b7e` qua 14 trường hợp. Hai feed ứng viên
  ký sẵn chỉ nằm tại máy này, feed công khai chưa bật cho ứng viên.

Gói thử và nhật ký nằm tại `work/w49-update/trial-243011/`. Chuẩn bị từ
`package-preflight`, Godot 4.7.2 và các template cùng phiên bản. Bản PC
dùng `tools/build-native-update-package.py`. Android dùng
`tools/create-original-android-preset.py` và
`tools/export-original-android.py --release` cùng khóa APK đã pin.
Các patch upstream, tài nguyên khôi phục, khóa, save, gói cài và log
đều giữ ở kho cục bộ. Pipeline Cloud vẫn pin 0.2.13; cần chuyển chuỗi
nguồn trước khi merge vào nhánh phát hành. Không kích hoạt phát hành
từ checkpoint ứng viên.

## Điện Einherjar và Lông vũ Valkyrie trên mobile

Batch 077 dịch các phần Điện, hạng và danh hiệu, cửa sổ Lông vũ Valkyrie,
và một số chữ còn sót trong Bộ sưu tập. Tên riêng Sword Wings, Endless Tower và Naght Sieger
theo bộ thuật ngữ hiện hành. Cài qua `tools/install-original-assistant.py`.

Mobile dùng màn ngang. Điện xem từng nghề bằng nút lớn, bảng chi tiết
cuộn riêng và thanh công cụ tạm ẩn. Cửa sổ Valkyrie giữ nút Quay lại ngoài
vùng cuộn, kể cả khi đã có cánh và hiện danh sách nâng cấp. Web chặn tương
tác với canvas ở chiều dọc và hiện hướng dẫn xoay. APK 243011 xác nhận
màn chơi đã khai báo hướng ngang trong AndroidManifest.

Probe `review/mobile-progression-qa.gd` chạy Godot 4.7.2 với `--offline-test
--touch --mobile-progression-qa`. Phiên `work/w49-update/mobile-progression-landscape-qa`
qua hai cỡ màn ngang 720×405 và 600×338, gồm chạm đổi nghề, cuộn,
kiểm tra chữ Việt, đóng Điện và quay lại từ Valkyrie. Save và ảnh QA
nằm trong thư mục thử cục bộ.

Bộ sưu tập Thẻ dùng danh sách chọn mục gọn, có nút Xem thẻ và thu gọn
bộ lọc. Cửa sổ xem thẻ giữ nút Đóng ngoài vùng cuộn. Hai bảng chọn kỹ
năng đầu trận và khi lên cấp dùng ba cột trên màn nhỏ, giữ mô tả gốc
và cho phép kéo cuộn mà không xác nhận lựa chọn. Probe kiểm tra cả ba
đường dẫn trên save QA riêng. Xem ảnh và log tại
`work/w49-update/mobile-card-skill-acceptance/`.

Nhóm màn thẻ, kỹ năng và tiến độ dùng cỡ chữ gọn với sàn 14 và trần 24
theo đơn vị giao diện Godot. Vùng chạm vẫn theo kích thước
các nút. Phiên `work/w49-update/mobile-compact-text-qa/` kiểm tra lại các
màn trên với cỡ chữ mới.

Các màn mobile còn lại dùng cỡ chữ chung có sàn 16. Trình đơn Prontera
cuộn riêng danh sách chức năng và giữ nút Đóng. Thanh Điểm đến, Bạn bè và
Sao lưu có vùng chạm cao 44, dùng cơ chế tìm chỗ trống quanh HUD hiện có.
Trong trận, HUD mobile có thanh HP/SP gọn, cùng nút Trang bị, Tạm dừng
và Bản đồ. Bản đồ và trạng thái chi tiết mở theo yêu cầu. Vòng cần ảo
vẽ nhỏ và mờ hơn, giữ vùng nhận chạm hiện có. Cửa sổ tạm dừng cuộn nội
dung bên dưới nút Tiếp tục. Phiên QA chạm vào ô thứ ba ở cả hai bảng
chọn kỹ năng, mở/đóng bản đồ và trở lại trận sau khi tạm dừng. Trong
cảnh thử 520×293 logic, các khung đục được đo chiếm khoảng 17% khung
hình, chưa tính cần ảo trong suốt. Ảnh và log ở
`work/w49-update/mobile-clear-combat-final-qa/`.

## Menu nhân vật, NPC và tay cầm trên mobile

Chỉ số, Bộ trang bị, Kho đồ và Hồ sơ trên mobile có vùng cuộn và
nút thao tác riêng. Kho đồ có hai mục Trang bị và Kho đồ. Bộ trang bị
giữ cuộn ngang cho các bảng rộng để chữ không bị thu quá nhỏ. Menu NPC
mobile dùng chân dung nhỏ trong hộp thoại. Gray gộp nhóm khế ước vào
danh sách chọn. Bổ sung bản dịch mô tả và các nhãn còn sót thấy trong ảnh.

Khi Godot báo có tay cầm, mobile ẩn hai cần ảo và xóa thao tác kéo cần
đang dở. Nút kỹ năng cảm ứng vẫn dùng được. Hai cần hiện lại khi ngắt
thiết bị cuối cùng. Chỉ điện thoại và máy tính bảng nhận bố cục Web
mobile. PC có màn cảm ứng vẫn dùng bố cục PC.

`work/w49-update/mobile-hub-acceptance/` có ảnh và nhật ký của Chỉ số,
Bộ trang bị, Kho đồ, Hồ sơ, Gray, Kafra và Valkyrie. Kiểm tra tay cầm
dùng danh sách thiết bị mô phỏng trong Godot. Kiểm tra riêng
`work/w49-update/controller-desktop-qa/` xác nhận HUD PC giữ bảng thông
tin, hitbox và minimap kiểu cũ.
