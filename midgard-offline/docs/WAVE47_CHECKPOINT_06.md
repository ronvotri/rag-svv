# W47-06 - Tương tác nhiệm vụ bằng tay cầm

- Candidate từ release 243007; không đổi Save, tỷ lệ gặp NPC, điều kiện nhiệm vụ hay Donate policy.
- Cả 11 adapter gặp bạn bè dùng chung panel thấp hơn tâm camera, rộng tối đa 350, co theo viewport; vẫn chạm/click được.
- E bàn phím / nút dưới (Godot JOY_BUTTON_A) tay cầm chỉ ưu tiên tác vụ đang hiện, không bị khóa, thuộc world hiện tại. Không kích hoạt khi pause/menu/modal, ngoài vùng tương tác hoặc nếu nhiều adapter cùng tranh quyền. Không thay callback interact() hay điều kiện quest.
- QA: synthetic controller rescue, keyboard join, distant rejection, lower layout, controller pickup, save persistence. Cần kiểm chứng CI và thiết bị thật trước phát hành.

- Báo lỗi bảng kết bạn Kira không tự biến mất: 10 adapter còn thiếu timeout hoàn thành dùng chung timer 4 giây thời gian thực; Nao giữ xử lý đã có. Khi resume phase friend/chapter_done, ẩn bảng ngay. Không đổi guest, receipt, quest phase, tim hoặc namespace Save.
- QA đợt đầu: A cứu Mira, nhặt túi, E mời Mira PASS; bố cục lower_visible FAIL. Sửa bố cục bằng geometry viewport tường minh, bổ sung log, giữ assertion. Thêm matrix Kira, yêu cầu thông báo tự ẩn và giữ NPC/2 tim thật.
