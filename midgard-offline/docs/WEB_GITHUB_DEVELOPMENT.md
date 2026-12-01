# Phát triển và xuất game từ GitHub

Tài liệu hiện hành: [GITHUB_RELEASE_GUIDE.md](GITHUB_RELEASE_GUIDE.md).

Nhánh mặc định là `release/ragnarok-web`, gồm client Godot gốc 0.2.13 và các
thay đổi Wave 43. Nhánh `feature/original-offline`, `main` và workflow
`original-client.yml` / `original-android-qa.yml` là lịch sử, dùng nền cũ;
không dùng chúng để phát hành tính năng hiện tại.

Web do `original-web-publish.yml` build và deploy khi ghép source lên nhánh
phát hành. PC/Android dùng `native-client-release.yml`: xuất file tải thử,
phát hành beta hoặc phát hành stable đã duyệt. Toàn bộ bản nền và công cụ có
pin/hash; Actions có quyền đọc bản nháp đầu vào riêng cùng Secrets ký số.
Không cần ổ E: hoặc đúng máy Windows ban đầu.

Sửa bản dịch trong `patches/`, tính năng trong `original-addons/` và các helper
`tools/`. Không sửa prototype HTML/JS để thay đổi client Godot. Source recovered,
PCK, profile và khóa cá nhân không nằm trong Git. Tài nguyên được tái dựng trong
runner; bản đóng gói được xuất qua Actions/Release theo lựa chọn phát hành.

Có thể làm việc bằng Cloud với GitHub có quyền ghi; nếu chỉ có quyền đọc thì
chuẩn bị patch và áp bằng GitHub web. Build diễn ra ở Actions, không cần phiên
chat có terminal cục bộ. Chỉ phần nghiệm thu cảm ứng, tay cầm, cài đè và Wi-Fi
thực tế cần thiết bị phù hợp; không bắt buộc dùng đúng máy ban đầu.
