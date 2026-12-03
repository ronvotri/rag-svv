# Kiểm thử native theo nhóm NPC

Chạy từ thư mục gốc của repo. Runner cần gói client cố định như lượt QA đầy đủ.

```bash
python midgard-offline/review/run-friend-encounter-native-qa.py --list-groups
python midgard-offline/review/run-friend-encounter-native-qa.py --group kira
python midgard-offline/review/run-friend-encounter-native-qa.py --group haneul --group cole
```

Trên GitHub, đẩy commit cần kiểm tra lên nhánh `qa/wave45-<tên-nhóm>`, ví dụ
`qa/wave45-kira`. Push vào `feature/wave45-map-friend-encounters` tiếp tục chạy
đầy đủ. Mỗi lượt vẫn chuẩn bị và kiểm tra client Godot bản cố định, sau đó chỉ
chạy các giai đoạn của nhóm đã chọn. Kira, Cole, Nao và Riku chạy cả gặp trực
tiếp lẫn luồng bốc gặp. Cả hai lượt của Kira đều lưu giữa phục kích và tải lại.

File `wave45-native-qa-<nhóm>.json` ghi rõ nhóm, các giai đoạn và kết quả
`selected_groups_passed`. File `wave45-native-qa.json` cùng cờ
`native_encounter_passed` là kết quả dùng để chốt bộ kiểm thử đầy đủ.
