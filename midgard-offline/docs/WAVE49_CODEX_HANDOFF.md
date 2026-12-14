# W49 — bàn giao tích hợp UI cho Codex

**Dự án:** Ragnarok: Quái Vật Trỗi Dậy · ronvotri/rag-svv
**Trạng thái:** gói mã nguồn ứng viên, không phải bản phát hành. Không phát hành tự động từ nhánh bàn giao.
**Mốc gốc:** release/ragnarok-web · 9acae5a0985f8be8e87b815ef4c972d499d47050 · 0.2.13-vv48.2 / sequence 243010.
**Mốc gameplay đã QA:** 5aae0b48e6a9223e81071558f344a224a9b0d89d.
**Nhánh bàn giao:** handoff/w49-community. Chỉ ghép trên nhánh tích hợp mới từ công việc UI thật của Codex; xác nhận nhánh/worktree đang dùng, không suy đoán từ tên nhánh cũ.

## Phạm vi cần giữ nguyên

- Thất bại nhiệm vụ 11 NPC: ẩn sau 10 giây thực, thành công vẫn 4 giây, không xóa tiến độ đã xác nhận. Mira chắc chắn gặp lại trong chuyến Prontera đủ điều kiện đến khi kết bạn. NPC đã gặp chưa xong ưu tiên luân phiên, không bỏ điều kiện pet/map/party, không reroll cùng serial.
- 10 TextureRect trái tim được tạo runtime trên HUD nhiệm vụ và Sổ tay; không phụ thuộc glyph hoặc SVG.
- Marker vật phẩm/mốc nhiệm vụ: biển vàng viền tối, vòng sáng, khoảng cách/hướng tương đối theo camera; chỉ các vật phẩm thật. Tắt khi nhặt, thất bại, hoàn thành, đổi map. Chưa tích hợp minimap gốc.
- Việt hóa 074/075: Provoke theo ảnh; toàn bộ 81 ứng viên còn thiếu được xử lý (80 bản dịch + nhãn Plagiarism đếm số giữ nguyên). Sword Mastery đã có nguyên văn. Giữ tên Skill, card, item, tên riêng, placeholder, thông số, phím điều khiển.
- Không khôi phục Donate/Ko-fi/cửa hàng online. Giftcode miễn phí, 10 mã và cơ chế chống nhận trùng giữ nguyên.

## Bằng chứng kiểm thử

| Hạng mục | Kết quả | Nguồn |
|---|---|---|
| Luật NPC/Sổ tay | 1257 checks, 0 errors | QA #9, job 149941440618 |
| Native candidate + candidateguest, fail 10s, Mira gặp lại, tim, marker | PASS, 0 errors | QA #9 |
| Mira drop thật, nhặt, xóa marker, suspend/resume | PASS 3 phases, 0 errors | QA #9, job 149941440364 |
| Kiểm kê mô tả skill gốc | 380 SKILLS, 121 EVOLUTIONS; 567 prose candidates, 486 đã có, 81 thiếu | skill audit #1, job 149944274150 |
| Batch 075 | 81 key, kiểm tra placeholder và %% đã làm; CI #2 vấp nhãn trung tính Plagiarism, đã sửa phân loại; chờ CI cuối | skill audit branch |
| UI Codex / Web export / thiết bị thật | Chưa QA tích hợp | Không được suy ra từ native fixture |

QA gameplay: https://github.com/ronvotri/rag-svv/actions/runs/48772936359
Kiểm kê skill: https://github.com/ronvotri/rag-svv/actions/runs/48773773705
CI nhãn trung tính: https://github.com/ronvotri/rag-svv/actions/runs/48778427675

## Tích hợp với Codex (không merge thẳng release)

1. Commit/checkpoint phần UI của Codex trước. Fetch origin và xác minh head của nhánh UI; tạo nhánh integration mới. Đọc AGENTS.md và các checkpoint W49. Dùng merge --no-ff origin/handoff/w49-community trên nhánh integration nếu có ancestry đúng; nếu UI được xây trên mốc khác, so diff/cherry-pick các commit W49 theo thứ tự. Không reset/force-push nhánh UI. 
2. Rà các điểm có thể đụng nhau: original-addons/ui_accessibility.gd (layout quest panel, heart strip, beacons, failure timer), offline_assistant.gd, tools/patch-friend-journal-wave45.py, localization dictionaries/tests, AGENTS.md, native/Web QA gates. Giữ logic W49 và layout mới của Codex; đừng chọn ours/theirs cho cả file. Không tự thay anchor hoặc nới QA gate cho build chạy.
3. Chạy unit localization, audit skill lại trên PCK đã pin; xác minh 80 bản dịch và nhãn trung tính. Chạy journal fixture, native candidate, mira group, các bài test UI của Codex; kiểm tra thật bảng chọn skill đầu, Provoke/Sword Mastery, tooltip nâng cấp, portrait/landscape, tim 0–10, marker, thất bại 10s và gặp lại Mira; kiểm cả gamepad/keyboard/touch, Giftcode và Save cũ. Web test cache mới + offline restart. QA kết hợp trên đúng commit cuối, không dùng PASS của một nhánh làm PASS cho nhánh merge.
4. Chỉ sau khi owner duyệt: chọn sequence tiếp theo lớn hơn mọi build hiện có (243011 chỉ là dự kiến, kiểm tra trước); cập nhật config/client-updates.json và release notes đúng một lần. Build Web/PC/Android cùng commit, giữ signed input pin. Web lỗi không chặn native nếu độc lập và đạt gate; báo trạng thái riêng từng nền tảng.

## Auto Update và phát hành cộng đồng

- PC và Android: giữ app ID / profile namespace / signing keys / signature verification. Không xóa save, không đổi mã Giftcode. Giữ Android package com.votrivalley.midgardsvvoffline; Windows profile_offline_test / VotriValley/MidgardSVVMVPPreview; Android profile_offline. Kiểm lại guide hiện hành và manifest.
- Public đúng một APK VotriValley-Android.apk và một PC ZIP VotriValley-PC.zip làm tải chính; không đưa artifact QA cho người chơi. Native beta ký sẵn; cài đè bản cũ và xác minh dữ liệu trên PC/Android thật trước khi chuyển đúng release thành stable/latest. Không rebuild lại chỉ để promote. 
- GitHub releases/latest kiểm tra khi bàn giao vẫn 404. Chưa có feed stable hoạt động. Sau promote kiểm tra hai endpoint thực: releases/latest/download/updates-windows.json và releases/latest/download/updates-android.json; cả hai trả HTTP 200, JSON sequence/version đúng, URL asset đúng, chữ ký/hash đúng; kiểm thử updater bản cũ phát hiện và cài đè, Save còn nguyên. Không báo Auto Update PASS chỉ vì manifest có trong beta.
- Không tự deploy trước khi Codex hoàn tất UI và owner nghiệm thu. Ghi commit/CI/release URL, kiểm Web thực tại https://rag-svv-web.pages.dev/ . Chia sẻ với cộng đồng sau khi kiểm feed stable. 
- Nếu quyền phát hành/connector không hỗ trợ promote, owner đổi Pre-release -> latest qua GitHub UI sau nghiệm thu. Không thay signing hay feed để lách quyền.
