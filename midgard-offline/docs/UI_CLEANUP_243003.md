# Giao diện gọn lại — 02/12/2026

Yêu cầu hiện hành của chủ dự án: bỏ mục Các kênh, Báo lỗi trong menu
Prontera và thanh Chưa vào kênh. Giữ icon Discord gốc trong trình đơn,
mở cộng đồng của chủ dự án: https://discord.gg/z36Hb9775K. Bỏ icon Discord
riêng ở góc phải.

Màn chọn nhân vật chỉ dùng Bạn bè trên thanh bên trái, mở cùng bảng
đồng đội NPC trước đây ở nút phía trên. Không còn giao diện bạn bè online
khác ở cùng lối vào. Trong Prontera, Điểm đến / Bạn bè / Sao lưu cùng
một hàng gọn, cỡ gần các nút HUD gốc, ưu tiên vị trí sát cụm bên phải.
Khi thiếu chỗ, thử hàng khác và bố cục ít cột; không che nút gốc.

Helper tái lập: `tools/patch-offline-menu-cleanup.py`, gọi từ installer
addon sau các bản vá gameplay. Không sửa Save, inventory, vật phẩm,
profile, namespace, package ID hay chứng thư Android.

## Kiểm tra

- Client Godot gốc 4.7.2, project private dưới work/, profile QA riêng.
- `review/controller-ui-qa.gd`: A mở Bạn bè từ rail gốc, B/Esc đóng,
  focus nằm trong bảng NPC; trở lại vẫn chọn nhân vật được.
- Kiểm tra menu mới, ẩn thanh kênh, Friends từ menu mở đúng bảng NPC,
  ba nút town và bỏ icon Discord trùng; hình học ở landscape/portrait.
- Đã chạy toàn bộ UI/controller suite sau thay đổi chức năng: 0 lỗi
  (session e6c06e2d8800). Sau yêu cầu thu nhỏ/canh phải, chạy lại riêng
  phần giao diện vừa thay đổi: 146 kiểm tra qua, 0 lỗi script
  (session 74058a86767a); không lặp toàn bộ kiểm tra boss.
- Helper áp trên bản prepared 0.2.13: giữ mọi member declaration,
  áp lần hai không thay đổi kết quả.
- Sự kiện tay cầm tổng hợp trong engine; không nhận là đã thử tay cầm
  vật lý hay điện thoại thật. Cảnh QA có cảnh báo tài nguyên khi thoát.

## Phát hành

Native tiếp theo: sequence 243003, version 0.2.13-vv43-beta2.
Theo dõi workflow và kiểm tra asset-map Web trước khi nói đã phát hành.
Build beta chưa kích hoạt feed stable `/releases/latest`.

Mốc trước: public beta 243002 tại
https://github.com/ronvotri/rag-svv/releases/tag/native-client-243002,
source f22e1023c27ae44a67815b584bc61636c557db78.
Web trước đợt UI này đã chạy ở cùng origin với source
ac4092c95af9ee6bdbe804a8d31c6804442c62c5; đã quan sát profile hiện có
được nạp. Xem `ANDROID_UPDATE_IDENTITY_243002.json` về danh tính APK.

Source UI: b604b642c. Web run 46708068922; native run 46708068928.
Chỉ đánh dấu phát hành sau khi các lượt này hoàn tất.

Native 243003 đã public: https://github.com/ronvotri/rag-svv/releases/tag/native-client-243003
Native workflow 46708068928 thành công, có 9 assets, gồm báo cáo danh tính APK.
Web lượt đầu dừng đúng ở class-navigation: kiểm tra cũ đòi icon Discord
trên toolbar vẫn hiện. Đổi yêu cầu sang không có Discord/Friends trùng
ở màn chọn nhân vật; controller suite kiểm tra Discord trong menu riêng.
Native binary không đổi trong lần sửa QA này.
