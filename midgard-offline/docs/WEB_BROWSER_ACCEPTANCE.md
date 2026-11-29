# Wave 36 — Kiểm tra Web đang phát hành bằng trình duyệt thật

Nền bàn giao: release/ragnarok-web, commit 111e82465a2386924619070f03fb7e25e36891ae.
Publish #22 (46215639877) SUCCESS, export nền 0.2.13, Pages 64 file và hai tài
nguyên chia phần. Log deploy không thay cho việc đọc manifest của domain chính.

Nhánh feature/web-browser-acceptance-wave36 thêm QA, tài liệu và kiểm tra
tính nhất quán của gói Pages; không chỉnh game, service worker, nơi lưu,
profile, workflow publish hay dữ liệu người chơi. Không cần credential
Cloudflare hoặc tải client gốc để kiểm tra.

Workflow Wave 36 - live Web browser acceptance:
- Resolve release SHA (hoặc nhập SHA đầy đủ khi chạy thủ công).
- Đọc asset-map.json từ domain chính qua HTTPS, xác minh version, cấu trúc
  chunk, SHA-256/kích thước file tĩnh và header build của service worker.
  Đây không phải phép hash toàn bộ PCK/WASM đang phục vụ.
- Chromium với WebGL phần mềm, context mới không có hồ sơ người chơi:
  cold start từ root, mở trực tiếp game.html khi đã có cache, xác nhận WASM
  và PCK đã truyền qua Service Worker, canvas hiện và màn hình tải đã ẩn.
- Chỉ thử restart offline sau khi marker cache đầy đủ có đúng version và
  xác minh request chưa cache thực sự không truy cập mạng.
- Ghi metadata, lỗi và trạng thái từng bước; không upload game, save, ảnh
  tài nguyên hay dữ liệu của người chơi.

Chạy tại repo root (môi trường có mạng và Chromium):
  python midgard-offline/review/run-live-web-qa.py --self-test
  python midgard-offline/review/run-live-web-qa.py --expected <full-release-sha>
  python midgard-offline/review/run-live-web-qa.py --expected <full-release-sha> --browser

PASS chỉ xác nhận điều kiện khởi động/truyền dữ liệu và restart offline trên
Chromium CI. Không khẳng định đã vào map, chiến đấu, IndexedDB save/import
trên browser, gamepad vật lý, hiệu năng mobile hay Web/PC/APK crossplay.
Không xóa cache, IndexedDB, localStorage hoặc đổi origin/profile game thật.
Kết quả runtime cần đọc từ artifact; chưa có kết luận browser trước khi chạy.

Tiếp theo sau QA: sửa lỗi quan sát được trên nhánh riêng; bổ sung kiểm thử
Save trong hồ sơ trình duyệt cô lập, kiểm tra mobile/tay cầm và co-op thiết bị
thật. Đối chiếu danh sách chuỗi chưa dịch trên client 0.2.13 thay vì dùng
thống kê prototype cũ. Không phát hành lại bản hiện tại chỉ để chạy QA.

QA #1: runner confirmed asset-map version 111e824 exactly; HTTP probe stopped
at a static response larger than expected before identifying its filename.
Next revision records canonical URL path, observed and expected length/hash,
and response encoding for each mismatch. The Chromium probe can diagnose the
same verified deployment even after an HTTP mismatch, but the overall gate
still fails if any static asset is inconsistent. No production fix assumed.

QA #2: manifest và header worker đúng commit 111e824; 11 file tĩnh khớp.
Sai lệch duy nhất là PREVIEW-NOT-RELEASED.txt (manifest 238 byte nhưng Pages
trả HTML 6306 byte). Tool cũ xóa marker sau khi stage, làm manifest lỗi thời.
Bản sửa giữ cảnh báo review ở thư mục package riêng, loại khỏi public ngay
trước khi ghi manifest, và kiểm tra inventory/hash file tĩnh trước khi giữ
package. Không thay đổi quyền phân phối hay deploy production. Test fixture
xác nhận marker vẫn còn riêng tư, file bị xóa/sửa/chèn sau stage bị phát hiện.
Playwright 1.51 không hỗ trợ ubuntu26.04-x64 trên ubuntu-latest; ghim runner
ubuntu-24.04 để chạy browser QA. Live HTTP QA vẫn phải báo FAIL cho tới khi
bản đóng gói sửa lỗi thực sự được phát hành. Không nới lỏng gate.
