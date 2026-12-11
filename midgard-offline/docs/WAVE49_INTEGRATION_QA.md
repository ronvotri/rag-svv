# W49 — checkpoint tích hợp UI và gameplay

- Nhánh tích hợp: integration/w49-ui-community. Hai nguồn: UI Codex và PR #33 (handoff/w49-community).
- Ứng viên riêng: Godot 4.7.2, nền 0.3.6.1, sequence 243011 / 0.3.6.1-vv49-beta1. Mốc 243010 là bản beta native công khai đã dùng để đối chiếu.
- Batch 074–075 từ bàn giao giữ nguyên. Phần bổ sung UI Codex nằm ở 078–079. Hai mô tả trùng của kỹ năng dùng cách dịch của 075. Kiểm kê trên 0.3.6.1 phát hiện thêm 169 mục tiếng Anh trong phạm vi kỹ năng mà công cụ quét. Provoke và Sword Mastery đã có bản dịch.

## Kết quả kiểm thử cục bộ

- 217 bài Python, 71 bài Node và 14 tình huống riêng của updater Windows đạt.
- Godot chạy qua các pha NPC với save thử tách biệt. Kiểm marker túi vật phẩm thật, nhặt và dọn marker, làm thất bại nhiệm vụ, thông báo 10 giây, gặp lại Mira, lưu/khôi phục giữa chuyến, 10 ô tim, Sổ tay và điều hướng tay cầm mô phỏng. Mục cửa hàng nhà phát hành đã được kiểm tra ẩn cả khi HUD thử hiện lại.
- Bài UI mobile có 77 kiểm tra qua thao tác cảm ứng mô phỏng, gồm Điện Einherjar, Kafra, Valkyrie, Gray, trang bị, hồ sơ, bộ sưu tập, chọn kỹ năng ba ô và ẩn hai cần ảo khi có tay cầm. Phiên dùng chuột/cảm ứng kiểm tra bằng cửa sổ hiển thị thật của Godot.
- Hai phiên native trên cùng máy kiểm mã 6 số cho Phiêu lưu, Emp và World Boss. Emp ghi thưởng cá nhân và chặn nhận lần hai. Cả hai người trong phiên World Boss thắng, sống và nhận thưởng. Chưa thay cho kiểm tra hai thiết bị thật trên Wi-Fi.
- Save thử từ 0.2.13 của Phiêu lưu được 0.3.6.1 mở lại đúng nhân vật, tổ đội và hồ sơ. Bản ghi lượt chơi cũ được lưu nguyên byte, bản ghi mới được mã hóa. Phạm vi không bao gồm lượt Tháp/Horde đang tạm dừng.
- APK riêng đã xác minh SHA-256 của chứng thư, package com.votrivalley.midgardsvvoffline, versionCode 243011, profile profile_offline và namespace VotriValley/MidgardSVVMVPPreview. Save không chọn theo IP Wi-Fi. Manifest của APK được trình xác minh Godot chấp nhận cùng SHA-256 gói, và trình xác minh từ chối chữ ký đã sửa lẫn sai nền tảng. Chưa cài đè trên Android thật hoặc kiểm thao tác cài từ updater Android.

- Rương Tha Hóa đã chạy thử trên client Godot, gồm chọn Hel/Valhalla và đối chiếu thưởng với nghiệp lực, điều khiển bàn phím/tay cầm mô phỏng/chuột/cảm ứng, và hai mô tả nội tại trong màn nâng kỹ năng.
- Web build riêng đã mở đến Chọn nhân vật trong Edge mobile mô phỏng. Xoay ngang bỏ chặn đúng cách. Cache hoàn tất, mở lại khi chặn mạng vẫn vào Chọn nhân vật. Đo tại máy QA: khởi động 31,5 giây lần đầu và 24,9 giây khi mở offline. Số đo chỉ đại diện phiên thử loopback này.

## Gói thử riêng

Web đã stage thành thư mục Pages cục bộ. Windows đã đóng gói ZIP với launcher, PCK và thư viện WebRTC, xác minh ZIP, ký manifest và thấy tín hiệu khởi động từ chính game sau khi launcher mở. APK đã ký kèm manifest cục bộ. Các đầu ra nằm trong work/w49-integrated-builds trên ổ dự án E; GitHub chỉ lưu mã nguồn và checkpoint.

## Điều kiện phát hành

Phiên QA này tách khỏi Web công khai và GitHub Releases. Các feed stable releases/latest/download/updates-windows.json và releases/latest/download/updates-android.json trả HTTP 404 lúc kiểm tra. Bản 243010 đang là pre-release. Sau khi chủ dự án duyệt và thiết bị thật đạt QA, xác minh sequence phát hành, chốt một bộ build, rồi kiểm HTTP 200, manifest ký, hash, tải thực, cập nhật tại chỗ và mở lại save trước khi báo cộng đồng.

Luồng Cloud hiện còn pin nền 0.2.13. Tham khảo WAVE49_LOCAL_CHECKPOINT.md về bridge 0.3.1, gói 0.3.6.1 và các file tạm. Khi đưa Cloud lên nền mới, dùng bộ đầu vào đã kiểm SHA và chạy lại QA trên output của chính luồng đó.
