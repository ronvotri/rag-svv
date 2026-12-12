# W49 beta5 — hotfix theo ảnh 12/12/2026

- Nền f63c5f8; beta4 243014 ở test-channel, stable/Web public giữ nguyên.
- Candidate 0.3.6.1-vv49-beta5 / 243015. Dịch các đoạn Đền Aruna, altar và nearQ trong ảnh, giữ tên item/thần/skill. Các mô tả chưa nhìn thấy phải tiếp tục rà trên client thật.
- Lydia: bỏ heading/row Prontera trực tuyến, chuyển Tạo phòng/Tham gia bằng mã vào SVVLocalCoop, chuyển Tìm party nhanh sang Chơi cùng NPC. Không thêm online matchmaking. Khi có lượt lưu, báo lý do thay vì xóa tiến trình. Web vẫn dùng ghép thủ công WebRTC; native ưu tiên mã Wi-Fi 6 số.
- Tăng chữ ở Tủ ngoại hình và màn progression mobile. Không thay asset màn chờ đã cài từ beta4 hoặc layout PC. Giữ QA joystick và sáu tab.
- Matrix max-parallel 3, không bỏ bước kiểm thử; Windows wrapper vẫn chờ matrix. Không công khai PCK trung gian. Thêm report W49_DELTA_QA.json đo số byte dự kiến từ index gói thật 243014/243015; không coi là lượt tải thực qua HTTP trên thiết bị.
- Giữ application ID, chứng thư, namespace Save, không Donate. Không publish stable hoặc deploy Web trước owner xác nhận. Chỉ mở test prerelease nếu tất cả QA qua.
- Khi commit được tạo: chưa có kết quả CI hoặc nghiệm thu runtime/máy thật. Cần xem log từng gate; kiểm trực tiếp Lydia, hai thiết bị Wi-Fi, chữ/ảnh còn sót, joystick, Tủ ngoại hình, màn chờ, cài đè/mở Save và delta trên thiết bị.
