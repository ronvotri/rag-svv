# W47-06 - Tương tác nhiệm vụ bằng tay cầm

- Candidate từ release 243007; không đổi Save, tỷ lệ gặp NPC, điều kiện nhiệm vụ hay Donate policy.
- Cả 11 adapter gặp bạn bè dùng chung panel thấp hơn tâm camera, rộng tối đa 350, co theo viewport; vẫn chạm/click được.
- E bàn phím / nút dưới (Godot JOY_BUTTON_A) tay cầm chỉ ưu tiên tác vụ đang hiện, không bị khóa, thuộc world hiện tại. Không kích hoạt khi pause/menu/modal, ngoài vùng tương tác hoặc nếu nhiều adapter cùng tranh quyền. Không thay callback interact() hay điều kiện quest.
- QA: synthetic controller rescue, keyboard join, distant rejection, lower layout, controller pickup, save persistence. Cần kiểm chứng CI và thiết bị thật trước phát hành.

- Báo lỗi bảng kết bạn Kira không tự biến mất: 10 adapter còn thiếu timeout hoàn thành dùng chung timer 4 giây thời gian thực; Nao giữ xử lý đã có. Khi resume phase friend/chapter_done, ẩn bảng ngay. Không đổi guest, receipt, quest phase, tim hoặc namespace Save.
- QA đợt đầu: A cứu Mira, nhặt túi, E mời Mira PASS; bố cục lower_visible FAIL. Sửa bố cục bằng geometry viewport tường minh, bổ sung log, giữ assertion. Thêm matrix Kira, yêu cầu thông báo tự ẩn và giữ NPC/2 tim thật.

## Acceptance and release 243008

- QA #2 (47766287001), commit `a52816d0d10de54ba00ff9ddd66237028ca08449`: all candidate, mira and kira groups PASS, zero import/runtime script errors. Native synthetic E/A rescue, join, pickup and distant rejection PASS; lower panel geometry PASS; Kira completion visible once and auto-hide with guest/2 hearts preserved PASS in both direct and managed quest paths.
- Release 0.2.13-vv47.2, sequence 243008: same QA-tested source plus version/notes. Publish through existing Web production and native signed beta workflows. Do not promote stable without owner acceptance. Physical controller/mobile touch and every NPC completion path have not been individually tested. Legacy cloud build uses a mismatched old archive; do not change the pinned 0.2.13 source or bypass hash validation.
