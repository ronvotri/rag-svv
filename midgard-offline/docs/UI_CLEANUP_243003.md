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

## Đã phát hành

- Web: https://rag-svv-web.pages.dev/game.html
- Source Web: `6df628a0b14757691096ccd7e012dfa96d35b027`.
  Workflow 46711387027 thành công; asset-map public đã đối chiếu đúng SHA.
- PC/Android: https://github.com/ronvotri/rag-svv/releases/tag/native-client-243003
  Version **0.2.13-vv43-beta2**, sequence/versionCode **243003**.
  Source native: `b604b642c8106988a5a44ce66ae386d1fa9c243f`.
  Workflow 46708068928 thành công, 9 assets public. Lần sửa QA sau đó
  không thay đổi code game so với native beta này.
- Cài PC bằng `VotriValley-PC.zip`; Android dùng `VotriValley-Android.apk`,
  cài đè, không gỡ app. App ID, chứng thư, profile và namespace đã audit;
  xem `ANDROID_UPDATE_IDENTITY_243003.json`. Chưa thử cài đè trên điện thoại thật.
- Hai manifest cập nhật public được kiểm tra chữ ký RSA bằng public key
  đã pin: version/sequence/platform/URL đúng. Beta chưa kích hoạt feed stable
  `/releases/latest`.

CI Web: native gameplay 111 marker, class navigation 29 marker,
controller UI 185 marker đều qua; không có lỗi script. File tóm tắt
`RELEASE_VERIFICATION_243003.json`. Đây là kiểm tra native/export, không
nhận là đã chơi bản Web mới trong trình duyệt hoặc thử điện thoại thật.

Lượt Web 46708068922 trước đó dừng vì kiểm tra cũ còn đòi Discord toolbar
phải hiện. Đã đổi sang kiểm tra không trùng Discord/Friends ở màn chọn
nhân vật; controller suite xác nhận Discord trong trình đơn. Không bỏ cổng QA.

Web giữ nguyên origin, game.html, namespace và profile hiện hành.
Không reset hoặc thay dữ liệu save. Mốc Android 243002 dùng cùng danh tính;
không bảo đảm các APK debug rất cũ do pipeline khác từng tạo sẽ ký cùng khóa.
