# Bàn giao Cloud: UI, tay cầm và nền 0.2.13

Tiếp tục trên `feature/wave35-native-upstream-0213`, PR #25. Nhánh gốc Cloud là `feature/unified-destinations-wave35`. Chưa gộp hoặc phát hành khi workflow candidate/kiểm tra trình duyệt chưa đạt. Giữ mọi thay đổi mới của Cloud khi ghép nhánh.

## Phần đã sửa

- Bốn mũi tên chọn nhân vật dùng chung cỡ icon/viền; hai nút trong thẻ vẫn đổi thứ tự nhân vật và lưu qua callback gốc.
- Một thanh công cụ dùng chung cho Bạn bè, Sao lưu, hoạt động offline và Discord. Loại dải nút gốc/biểu tượng tim bị chồng; chừa 64px phía phải cho fullscreen HTML. Icon fullscreen dùng SVG; nút nổi chỉ hiện ở màn chọn nhân vật và ẩn khi vào thị trấn, chiến đấu hoặc modal để không che minimap/HUD.
- `original-addons/ui_accessibility.gd` quản lý bố cục và phạm vi focus của modal; `ui_window_input.gd` nhận input tay cầm trong các Window/PopupMenu. `tools/patch-original-gamepad.py` giữ hệ điều khiển gốc, bổ sung phạm vi UI riêng và hỗ trợ slider.
- L3 (nhấn cần trái) mở menu tay cầm ngay từ Prontera hoặc màn chọn nhân vật; các mục Bạn bè, Sao lưu, Điểm đến và Tùy chọn dùng lại hành động gốc. Đóng menu khôi phục trạng thái tạm dừng.
- D-pad trái/phải chọn nhân vật; lên/xuống vào các nút điều hướng. A chọn/mở, B quay lại. Thanh trượt nhận trái/phải khi đang chọn. Danh sách thả xuống giữ ID/callback gốc.
- Tổ đội bot thật được giữ khi vào Festival/Training; MVP dùng chiến đấu/bot gốc. Điểm tổ đội AI tách điểm solo. Không tạo bản sao build khác nghề cho bot.

## Build và kiểm tra trên GitHub

Workflow `wave35-candidate-web.yml` tải nền chính thức đã pin 0.2.11, áp bản vá 0.2.13 đã kiểm hash, recover rồi cài các helper/addon. Web dùng đường chiến đấu GDScript; thư viện C++ mới của Windows không được ép vào WASM.

Candidate phải qua Python/Node, import Godot, gameplay Training/Festival, mũi tên và controller UI thật qua Xvfb trước khi export. `controller-ui-report.json` chứa kết quả nhỏ để xem từ Cloud. Thất bại/script error chặn export. Đây là artifact để review, chưa tự deploy production.

Các kiểm tra controller dùng sự kiện joypad trong engine. Tay cầm vật lý, trình chọn tệp do trình duyệt/hệ điều hành cung cấp và thiết bị Android vẫn cần kiểm tra riêng. Rà browser desktop/mobile, offline restart và xuất/nhập save trước khi cập nhật `release/ragnarok-web`.

## Giữ save và tiến độ Cloud

Giữ Beta namespace `VotriValley/MidgardSVVMVPPreview` và `profile_offline_test`. Không xóa IndexedDB/localStorage/cache của người chơi để sửa UI. Dùng profile APPDATA/XDG riêng với `--offline-test` cho mọi QA. Save manager vẫn có bảo vệ flush/rescue/rollback hiện có.

Sửa source tự viết trong `original-addons/`, `patches/`, `tools/`, `review/`; runner tự tải công cụ và client. Không cần thư mục game hay máy Codex này để tiếp tục. Không commit PCK, EXE, dump source hoặc tài nguyên gốc vào repo.
