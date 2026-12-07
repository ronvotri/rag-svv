# Wave 44 — Mô tả kỹ năng (Ủng hộ đã hủy)

Nền release/ragnarok-web 52807bc; nhánh feature/support-menu-skill-vi-wave44.
Chưa phát hành, không tăng sequence/version, không thay đổi save hoặc gameplay.

- 07/12/2026: chủ dự án hủy tính năng Ủng hộ. Đã bỏ hàng menu, cửa sổ, dữ liệu chuyển khoản và clipboard; không được đưa lại khi merge.
- Batch 074 dịch hai mô tả tiếng Anh nhìn thấy ở màn nâng cấp (Recognized Spell, DEX). Giữ tên skill. Hai khóa được thêm vào supplemental catalog để cả source ID và lời gọi tr() bằng tiếng Anh có bản dịch.
- Rà toàn bộ catalog hiện hành để tìm mô tả combat/skill còn thiếu, xuất hàng đợi có giới hạn trong báo cáo QA; không tự coi các tên skill là lỗi. Đây là phần rà tự động có nghi vấn, không phải tuyên bố đã dịch sạch mọi chuỗi hay xác nhận trong game.
- Giữ unit tests mô tả kỹ năng; loại bỏ kiểm tra yêu cầu hiển thị Donate.
