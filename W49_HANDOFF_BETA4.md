# Bàn giao W49 beta4 (12/12/2026)

## Trạng thái đã xác minh
- Nhánh: `integration/w49-ui-community`. Commit của bản build: `3c74935` (commit sau đó chỉ thêm tài liệu này).
- Phiên bản `0.3.6.1-vv49-beta4`, sequence 243014.
- Actions run 48939151648: PASS toàn bộ (web, windows, android, launcher, verify-draft, publish-test).
- Bản thử công khai (prerelease): https://github.com/ronvotri/rag-svv/releases/tag/native-client-243014
- Kênh thử: release `test-channel`; người chơi bật "Nhận bản thử" trong Tùy chọn → Trò chơi → Cập nhật game.
- Kênh chính thức (`releases/latest`) vẫn 404. Web public https://rag-svv-web.pages.dev chưa được deploy lại.

## Cập nhật tải theo đoạn (mới)
- File: `midgard-offline/tools/delta_index.py`, `original-addons/client_update_delta.gd`, `tools/publish-test-channel.py`.
- `windows-game.zip` để STORED để ghép lại được. Có lỗi bất kỳ thì tự tải trọn gói.
- Chỉ có tác dụng từ 243014 lên bản sau. Mới test trên gói giả lập trong Godot, CHƯA đo trên gói thật.

## Chưa nghiệm thu (cần máy thật)
- Android cài đè và giữ Save; PC cài đè và giữ Save/cấu hình.
- Joystick ở Prontera và World Boss; ẩn/hiện khi cắm tay cầm; nút bật lại fullscreen.
- Màn chờ Votri Valley; Tủ ngoại hình.
- Chữ mobile 11–13 px còn nhỏ; chuỗi hoặc ảnh tiếng Anh từ client gốc.
- Co-op Wi-Fi hai thiết bị; Web nâng cấp giữ Save.
- Ảnh màn chờ có số "8" nhỏ cạnh logo RAGNAROK, cần chủ dự án xác nhận.

## Ra bản tiếp theo
1. Gom mọi sửa đổi vào MỘT lần push lên nhánh tích hợp.
2. Tăng sequence và version ở mọi nơi: `git grep -n -E "243014|vv49-beta4"`. Trong `review/w49-private-install-qa.py`
   và `review/w49-updater-network-probe.gd`, bản "cũ" đang là 243012.
3. `midgard-offline/config/test-channel.json` phải ghi đúng sequence mới thì CI mới công khai lên kênh thử.
4. KHÔNG push thêm lên nhánh khi build đang chạy: run 243013 rớt ở lệnh đổi tên draft, nghi do HEAD đổi giữa chừng
   (chưa chứng minh).

## Việc nên làm sau
- Cho web/windows/android chạy song song (`max-parallel`) và dùng chung gói PCK để giảm khoảng 75 phút hiện tại.
- Draft "PRIVATE QA" cũ và draft 243012/243013 có thể dọn, chỉ khi chủ dự án đồng ý.
- Workflow "Original client - cloud build" lỗi từ trước, không do đợt này.

## Quy tắc giữ nguyên
Chỉ phát hành stable và deploy web sau khi chủ dự án nghiệm thu và xác nhận. Không Donate. Không đổi khóa ký,
application ID, namespace Save. Không reset hoặc force push.
