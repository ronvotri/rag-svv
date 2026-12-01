# Prompt giao việc cho Codex

Tiếp quản dự án Ragnarok: Quái Vật Trỗi Dậy của Votri Valley.
Repo https://github.com/ronvotri/rag-svv. Checkout nhánh `handoff/codex-wave42-gameplay`, nền gameplay exact `4050cac33e43961011ba8f02c4c5bdbae18c12f6` (Web Candidate #31 SUCCESS). Đọc AGENTS.md và midgard-offline/docs/CODEX_HANDOFF_WAVE42.md trước, rồi kiểm HEAD và git status. Không lấy nhánh release cũ làm nền.

Tôi muốn Codex hoàn thiện GAMEPLAY bằng cách chạy trực tiếp client Godot gốc trên máy, không lặp cách làm trên Cloud chỉ sửa vài dòng rồi chờ build. Giữ sprite/map/skill của Ragnarok 0.2.13, không dùng prototype HTML/JS. Tận dụng tài nguyên và tools hợp lệ đã có local; tái lập từ pin đúng nếu thiếu, không commit tài nguyên gốc. Godot 4.7.2, GDRE 2.7.4.

Việc cần làm theo thứ tự:
1. Chạy thật Wave 42, tái lập các vấn đề Emp/World Boss, ghi log và frame time. Xác nhận cơ chế đang có, không viết lại những gì đã PASS.
2. Hoàn thiện World Boss: 3 phase, khiên, đệ thật, kỹ năng/telegraph khác nhau cho cả sáu boss, party NPC hỗ trợ thực sự, có né đòn và nguy cơ thua. Tránh boss như bao cát; target khoảng 90–180s cho đội phù hợp nhưng không ép timer thắng hoặc tăng HP vô hạn. Cân bằng theo nghề/gear/party, đo thực tế. Hiện Baphomet 70.9–78.7s, 9 đệ, QA PASS; chỉ Baphomet đã full-combat QA.
3. Hoàn thiện Emp: rõ mục tiêu phá Emperium, đồng hồ 60s, điểm, phần thưởng/đổi điểm, lượt còn lại; xử lý lag/crash thực tế, nhất là Web/mobile. Giữ 3 lượt/ngày VN.
4. Hoàn thiện vòng progression: Bloody Branch thật kiếm từ Phiêu lưu, 1 vé/trận; test rơi tự nhiên, cancel/retry/resume, chống cộng/nhận thưởng trùng. Kiểm cân bằng phần thưởng và chỉ dùng item/card gốc có đường nhận xác minh. Không cấp đồ giả.
5. Rà toàn bộ UI liên quan, Esc/Back, tay cầm, touch, bố cục HUD, ẩn NPC bạn bè ở Prontera theo yêu cầu cũ (giữ chức năng bạn/party), icon Discord/link, tiếng Việt. Trong UI dùng "Tìm party" thay AI/bot, giữ tên item/skill EN.
6. Chạy test đích tại máy sau từng nhóm sửa, sau đó full native + Web/Chromium + Save + LAN regression. Đưa bản chơi thử trực tiếp, ảnh/clip/log và số liệu cho tôi. Ghi thay đổi vào helper/addon trong repo, cập nhật checkpoint docs và commit có ý nghĩa.

Giữ nguyên save schema, origin, entry, namespace Web `VotriValley/MidgardSVVMVPPreview`, profile `profile_offline_test`, sao lưu/nhập và tương thích save cũ. Tất cả QA chạy profile riêng/bản sao, không chạm save đang chơi. Giữ game offline và co-op Wi-Fi, không bật lại login hay server dịch vụ gốc.

Làm việc trên nhánh mới từ handoff; không merge/release/deploy công khai cho đến khi tôi duyệt bản chơi thử. Không tự hạ cổng QA. Không báo đã hoàn thành nếu chỉ có build SUCCESS; nêu rõ gameplay nào đã chơi, vấn đề còn lại, phạm vi thiết bị chưa thử, số liệu trước/sau. Nếu thiếu resource local, kiểm repo helper và pin trước, chỉ báo đúng thứ thiếu; không bắt tôi cung cấp lại toàn bộ lịch sử.

Bắt đầu ngay bằng kiểm tra môi trường và chạy bản hiện tại, ưu tiên sửa gameplay thật. Sau mỗi mốc cập nhật GitHub để tôi có thể tiếp tục ở Cloud nếu cần.
