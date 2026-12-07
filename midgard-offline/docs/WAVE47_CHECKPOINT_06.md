# W47-06 - Tương tác nhiệm vụ bằng tay cầm

- Candidate từ release 243007; không đổi Save, tỷ lệ gặp NPC, điều kiện nhiệm vụ hay Donate policy.
- Cả 11 adapter gặp bạn bè dùng chung panel thấp hơn tâm camera, rộng tối đa 350, co theo viewport; vẫn chạm/click được.
- E bàn phím / nút dưới (Godot JOY_BUTTON_A) tay cầm chỉ ưu tiên tác vụ đang hiện, không bị khóa, thuộc world hiện tại. Không kích hoạt khi pause/menu/modal, ngoài vùng tương tác hoặc nếu nhiều adapter cùng tranh quyền. Không thay callback interact() hay điều kiện quest.
- QA: synthetic controller rescue, keyboard join, distant rejection, lower layout, controller pickup, save persistence. Cần kiểm chứng CI và thiết bị thật trước phát hành.
