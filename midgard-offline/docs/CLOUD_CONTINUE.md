# Tiếp tục phát triển và cập nhật từ Cloud

**Mốc hiện hành 01/12/2026:** Wave 43 đã ghép lên `release/ragnarok-web`,
nhánh này cũng là mặc định của repo. Chủ dự án đã yêu cầu phát hành Web và
chuẩn bị xuất PC/Android trực tiếp từ GitHub. Đọc
[GITHUB_RELEASE_GUIDE.md](GITHUB_RELEASE_GUIDE.md) trước khi dùng các workflow
lịch sử bên dưới. PC/Android hiện dùng `native-client-release.yml`, chung nền
0.2.13, khóa ký đã có trong Actions Secrets; native phát hành beta, chưa nghiệm
thu Android trên máy thật. Không dùng `original-client.yml` nền cũ để xuất bản mới.


Nhánh phát hành Web: `release/ragnarok-web`. Đợt phát hành này dùng client
0.2.13 và co-op từ PR #26, tiếp nối lịch sử nhánh phát hành 0.2.11. Trạng thái
deploy thực tế phải kiểm tra ở Actions và `https://rag-svv-web.pages.dev/asset-map.json`;
không coi commit đã push là trang đã đổi bản.

## Đoạn nhắn để tiếp quản

```text
Tiếp tục dự án https://github.com/ronvotri/rag-svv.
Lấy release/ragnarok-web làm nền mới nhất, kiểm tra HEAD trước khi sửa.
Đọc AGENTS.md, midgard-offline/docs/CLOUD_CONTINUE.md,
GITHUB_RELEASE_GUIDE.md, OFFLINE_WIFI_COOP.md và SAVE_PORTABILITY.md.

Giữ client gốc/sprite, Việt hóa, co-op phiêu lưu/Emp/World Boss,
đồng đội AI, điều khiển tay cầm và save hiện có.
Làm thay đổi trên nhánh riêng; kiểm tra rồi mới ghép lên nhánh phát hành.
Không quay lại pipeline legacy 0.2.0/0.2.5 cho bản Web hiện tại.
Không đổi domain, game.html, namespace lưu hoặc reset profile người chơi.
Khi phát hành, theo dõi workflow publish đến khi thành công và đối chiếu
asset-map.json trên trang với đúng commit được phát hành.
```

Phiên Cloud cần truy cập repo để đọc/sửa mã; Actions chạy build và deploy trên
runner, không dùng ổ E: hoặc thư mục game ở máy ban đầu. Nếu phiên chat không
có quyền ghi GitHub, vẫn có thể chuẩn bị patch/PR và áp dụng bằng GitHub web.

## Khi tác giả ra bản game mới

Không tự chép đè bản mới lên addon hoặc save. Từ Cloud có thể kiểm tra release
chính thức, tạo nhánh nâng nền từ nhánh phát hành hiện tại, cập nhật pin/hash và
helper nâng nền có chủ đích, rồi chạy lại QA. Hiện bản Web 0.2.13 dùng luồng
`review/run-web-export-probe.py --upstream-candidate`; luồng này đọc pin nền
0.2.11 và patch 0.2.13 đã kiểm tra. Lần nâng nền tiếp theo phải cập nhật đồng
bộ manifest, công cụ và kiểm tra phiên bản trong workflow, không chỉ đổi nhãn.

Sau khi ghép thay đổi vào `release/ragnarok-web`, workflow
`.github/workflows/original-web-publish.yml` tự build/deploy khi sửa mã client,
addon, bản dịch, config hoặc công cụ liên quan. Chỉ nhánh phát hành được tự
publish và vẫn giữ opt-in cùng môi trường production của repo. Nhánh tính năng
không tự thay trang chơi. Secrets Cloudflare ở GitHub Actions; không đưa vào
chat, mã nguồn hoặc file cấu hình công khai.

Nếu tác giả đổi cấu trúc game, shader/engine hoặc nguồn tải, nâng nền có thể
cần sửa helper và chạy lại QA trên Cloud. Máy/điện thoại thật cần cho kiểm tra
tay cầm, cảm ứng, hiệu năng và Wi-Fi giữa thiết bị; không bắt buộc phải dùng
đúng máy Windows ban đầu.

## Giữ save khi cập nhật Web

Giữ origin `https://rag-svv-web.pages.dev`, entry `game.html`, custom user dir
`VotriValley/MidgardSVVMVPPreview` và profile `profile_offline_test` của bản Web
hiện tại. Đây là tên lịch sử; không đổi sang profile khác chỉ vì bỏ nhãn test.
Giữ IndexedDB, rescue localStorage, bản dự phòng và khóa định dạng tương thích.
Service Worker chỉ cập nhật tài nguyên game; không xóa dữ liệu người chơi.

Trước khi cập nhật/đổi máy, người chơi có thể xuất JSON bằng nút Sao lưu.
Save vẫn ở trình duyệt/thiết bị; phát triển bằng Cloud không tự đồng bộ save
giữa các máy. Xem `SAVE_PORTABILITY.md` để xuất/nhập đúng cách.
