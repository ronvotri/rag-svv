# Wave 44 — Ủng hộ và mô tả kỹ năng

Nền release/ragnarok-web 52807bc; nhánh feature/support-menu-skill-vi-wave44.
Chưa phát hành, không tăng sequence/version, không thay đổi save hoặc gameplay.

- Hàng Ủng hộ theo ngay hàng Discord trong menu Prontera gốc. Cửa sổ Godot gốc có thông tin do chủ dự án cung cấp, nút sao chép, phản hồi clipboard và phương án chọn thủ công; không tích hợp dịch vụ thanh toán, không trao phần thưởng in-game.
- Batch 074 dịch hai mô tả tiếng Anh nhìn thấy ở màn nâng cấp (Recognized Spell, DEX). Giữ tên skill. Hai khóa được thêm vào supplemental catalog để cả source ID và lời gọi tr() bằng tiếng Anh có bản dịch.
- Rà toàn bộ catalog hiện hành để tìm mô tả combat/skill còn thiếu, xuất hàng đợi có giới hạn trong báo cáo QA; không tự coi các tên skill là lỗi. Đây là phần rà tự động có nghi vấn, không phải tuyên bố đã dịch sạch mọi chuỗi hay xác nhận trong game.
- Thêm unit tests cho menu tái lập/idempotent, khóa dịch và báo cáo; thêm marker QA native cho cửa sổ, thông tin, clipboard và nút B đóng. Chưa kiểm tra clipboard Web hoặc Android vật lý.
