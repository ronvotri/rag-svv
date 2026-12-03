# W46-02 — Tình bạn và phối hợp Party

Nhánh feature/wave46-friendship-bonds tách từ W45 tại 6625275. Không merge, deploy Web, hay mở write profile thật.

## Đã triển khai ở tầng rules
- friend_party_bonds.gd (a3ae439): kế hoạch giao dịch thuần, dùng lại svv_friend_bonds_v1, giữ schema cũ và trường không liên quan.
- Điểm mỗi lần thắng Phiêu lưu thường: +2; bonus +5 lần đầu thắng map cùng từng NPC. Tối đa 100 điểm/10 tim. Tám stage đã kiểm chứng của W45.
- Chỉ bạn đã kết bạn nằm trong roster đầu trận và roster xác minh cuối trận nhận điểm. Không lấy class_id của người chơi/guest làm bằng chứng nhận dạng NPC. Không nhận thêm khi reload, không thưởng trận thua/bỏ cuộc, không tính serial đã đóng.
- Mốc 2/4/6/8/10 và tên hiển thị; chưa cấp hành vi chiến đấu thực tế. Romance không tự kích hoạt.
- QA fixture b7a32b5, runner 5881cef, workflow 9f0ade7: kiểm tra hồi quy W45 và bộ fixture W46 riêng.

## Còn thiếu / tiêu chí tiếp quản
1. Xác minh identity NPC thật trong Party (bao gồm novice -> super_novice), serial native bền vững, đường victory/loss/abort/suspend. Không dùng serial encounter làm bằng chứng duy nhất: quest có thể đóng sớm.
2. Gắn adapter chỉ vào profile_offline_test, dùng Save.flush và kiểm tra stale snapshot/import/save failure. Kiểm thử chạy thật trên native, gồm reload và kết thúc quest giữa trận. Không đụng save thật.
3. Hiển thị điểm/mốc tim trong Sổ tay. Quyền lợi 4/6/8/10: sự kiện, hỗ trợ theo nghề, nhiệm vụ/kỷ vật, phối hợp đặc trưng. Chỉ hiện quyền lợi đã triển khai hoặc gắn nhãn chưa khả dụng.
4. Hệ thống quà tặng, điểm sự kiện +10 và nhiệm vụ +15 vẫn là đề xuất cân bằng. Không implement romance/hẹn hò/kết hôn ở W46.

CI đã thêm cấu hình; chưa xác nhận kết quả ở thời điểm ghi checkpoint. Fixture không thay thế kiểm thử runtime.
